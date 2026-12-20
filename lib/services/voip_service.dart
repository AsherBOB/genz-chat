import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum CallMode { webrtc, twilioVoip }
enum CallPhase { idle, ringing, connecting, active, ended, failed }

class VoipService {
  static const _voipChannel = MethodChannel('com.gnz.app/voip_call');
  static const _voipEvents = EventChannel('com.gnz.app/voip_events');

  final _supabase = Supabase.instance.client;
  final _phaseController = StreamController<CallPhase>.broadcast();
  Stream<CallPhase> get phaseStream => _phaseController.stream;

  RTCPeerConnection? _pc;
  MediaStream? _localStream;
  RealtimeChannel? _signalingChannel;
  CallMode? _activeMode;
  bool _muted = false;
  bool _speaker = false;
  bool _onHold = false;

  bool get isMuted => _muted;
  bool get isSpeakerOn => _speaker;
  bool get isOnHold => _onHold;

  /// Registers the device's FCM token with Twilio Voice SDK using a freshly minted VoiceGrant JWT.
  Future<void> registerTwilioVoice(String fcmToken) async {
    final res = await _supabase.functions.invoke('twilio-voice-token');
    final token = res.data['token'] as String;
    await _voipChannel.invokeMethod('register', {
      'accessToken': token,
      'fcmToken': fcmToken,
    });

    _voipEvents.receiveBroadcastStream().listen((event) {
      final map = Map<String, dynamic>.from(event as Map);
      switch (map['type']) {
        case 'ringing':
          _phaseController.add(CallPhase.ringing);
          break;
        case 'connected':
          _phaseController.add(CallPhase.active);
          break;
        case 'disconnected':
          _phaseController.add(CallPhase.ended);
          break;
        case 'failed':
          _phaseController.add(CallPhase.failed);
          break;
      }
    });
  }

  /// Places an outbound PSTN call via the user's Twilio virtual number.
  Future<void> startTwilioCall(String destinationE164) async {
    _activeMode = CallMode.twilioVoip;
    _phaseController.add(CallPhase.connecting);
    final res = await _supabase.functions.invoke('twilio-voice-token');
    final token = res.data['token'] as String;
    await _voipChannel.invokeMethod('makeCall', {
      'accessToken': token,
      'to': destinationE164,
    });
  }

  /// Places an HD peer-to-peer WebRTC voice call inside a GNZ chat room
  /// using Twilio TURN/STUN credentials and Supabase Realtime SDP/ICE signaling.
  Future<void> startWebRtcCall({
    required String chatId,
    required String calleeId,
  }) async {
    _activeMode = CallMode.webrtc;
    _phaseController.add(CallPhase.connecting);

    final iceRes = await _supabase.functions.invoke('webrtc-ice-config');
    final config = {
      'iceServers': iceRes.data['iceServers'] ??
          [
            {'urls': 'stun:global.stun.twilio.com:3478'}
          ],
      'sdpSemantics': 'unified-plan',
    };

    _pc = await createPeerConnection(config);
    _localStream = await navigator.mediaDevices.getUserMedia({
      'audio': {
        'echoCancellation': true,
        'noiseSuppression': true,
        'autoGainControl': true,
      },
      'video': false,
    });
    for (final track in _localStream!.getAudioTracks()) {
      await _pc!.addTrack(track, _localStream!);
    }

    _signalingChannel = _supabase.channel('call:$chatId');
    _pc!.onIceCandidate = (candidate) {
      _signalingChannel!.sendBroadcastMessage(
        event: 'ice',
        payload: {'candidate': candidate.toMap(), 'from': _supabase.auth.currentUser!.id},
      );
    };
    _pc!.onConnectionState = (state) {
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _phaseController.add(CallPhase.active);
      } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        _phaseController.add(CallPhase.ended);
      }
    };

    _signalingChannel!
      ..onBroadcast(
        event: 'answer',
        callback: (payload) async {
          if (payload['from'] == _supabase.auth.currentUser!.id) return;
          final sdp = RTCSessionDescription(payload['sdp'] as String, 'answer');
          await _pc?.setRemoteDescription(sdp);
        },
      )
      ..onBroadcast(
        event: 'ice',
        callback: (payload) async {
          if (payload['from'] == _supabase.auth.currentUser!.id) return;
          final c = payload['candidate'] as Map<String, dynamic>;
          await _pc?.addCandidate(RTCIceCandidate(
            c['candidate'] as String?,
            c['sdpMid'] as String?,
            c['sdpMLineIndex'] as int?,
          ));
        },
      )
      ..subscribe();

    final offer = await _pc!.createOffer({'offerToReceiveAudio': true});
    await _pc!.setLocalDescription(offer);

    await _supabase.from('call_logs').insert({
      'chat_id': chatId,
      'caller_id': _supabase.auth.currentUser!.id,
      'callee_id': calleeId,
      'mode': 'webrtc',
      'direction': 'outbound',
      'status': 'ringing',
    });

    await _signalingChannel!.sendBroadcastMessage(
      event: 'offer',
      payload: {'sdp': offer.sdp, 'from': _supabase.auth.currentUser!.id},
    );
    _phaseController.add(CallPhase.ringing);
  }

  Future<void> toggleMute() async {
    _muted = !_muted;
    if (_activeMode == CallMode.twilioVoip) {
      await _voipChannel.invokeMethod('setMuted', {'muted': _muted});
    } else {
      _localStream?.getAudioTracks().forEach((t) => t.enabled = !_muted);
    }
  }

  Future<void> toggleSpeaker() async {
    _speaker = !_speaker;
    if (_activeMode == CallMode.twilioVoip) {
      await _voipChannel.invokeMethod('setSpeaker', {'speaker': _speaker});
    } else {
      await Helper.setSpeakerphoneOn(_speaker);
    }
  }

  Future<void> toggleHold() async {
    _onHold = !_onHold;
    if (_activeMode == CallMode.twilioVoip) {
      await _voipChannel.invokeMethod('setHold', {'hold': _onHold});
    }
  }

  Future<void> sendDtmf(String digit) async {
    if (_activeMode == CallMode.twilioVoip) {
      await _voipChannel.invokeMethod('sendDigits', {'digits': digit});
    }
  }

  Future<void> hangup() async {
    if (_activeMode == CallMode.twilioVoip) {
      await _voipChannel.invokeMethod('hangup');
    } else {
      await _localStream?.dispose();
      await _pc?.close();
      await _signalingChannel?.unsubscribe();
      _localStream = null;
      _pc = null;
    }
    _phaseController.add(CallPhase.ended);
  }

  void dispose() {
    _phaseController.close();
  }
}
