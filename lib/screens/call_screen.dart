import 'dart:async';
import 'package:flutter/material.dart';
import '../services/voip_service.dart';

class CallScreen extends StatefulWidget {
  final String peerName;
  final CallMode mode;
  final String? chatId;
  final String? calleeId;
  final String? destinationE164;
  final bool isEncrypted;

  const CallScreen({
    super.key,
    required this.peerName,
    required this.mode,
    this.chatId,
    this.calleeId,
    this.destinationE164,
    this.isEncrypted = false,
  });

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  final _voip = VoipService();
  CallPhase _phase = CallPhase.connecting;
  Duration _elapsed = Duration.zero;
  Timer? _timer;
  bool _showKeypad = false;

  @override
  void initState() {
    super.initState();
    _voip.phaseStream.listen((phase) {
      if (!mounted) return;
      setState(() => _phase = phase);
      if (phase == CallPhase.active && _timer == null) {
        _timer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) setState(() => _elapsed += const Duration(seconds: 1));
        });
      }
      if (phase == CallPhase.ended || phase == CallPhase.failed) {
        Navigator.of(context).pop();
      }
    });

    if (widget.mode == CallMode.twilioVoip && widget.destinationE164 != null) {
      _voip.startTwilioCall(widget.destinationE164!);
    } else if (widget.chatId != null && widget.calleeId != null) {
      _voip.startWebRtcCall(chatId: widget.chatId!, calleeId: widget.calleeId!);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _voip.dispose();
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF070A12),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 36),
            Text(
              widget.mode == CallMode.twilioVoip
                  ? 'Twilio Virtual Number VoIP'
                  : 'HD WebRTC Voice Call',
              style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 13),
            ),
            const SizedBox(height: 18),
            CircleAvatar(
              radius: 48,
              backgroundColor: const Color(0xFF141B2D),
              child: Text(
                widget.peerName.isNotEmpty ? widget.peerName[0].toUpperCase() : 'G',
                style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              widget.peerName,
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              _phase == CallPhase.active
                  ? _formatDuration(_elapsed)
                  : _phase.name.toUpperCase(),
              style: const TextStyle(color: Color(0xFF94A3B8), fontFamily: 'monospace'),
            ),
            if (widget.isEncrypted) ...[
              const SizedBox(height: 8),
              const Text(
                'DTLS-SRTP Encrypted Media',
                style: TextStyle(fontSize: 12, color: Color(0xFF34D399)),
              ),
            ],
            const Spacer(),
            if (_showKeypad && widget.mode == CallMode.twilioVoip)
              GridView.count(
                shrinkWrap: true,
                crossAxisCount: 3,
                padding: const EdgeInsets.symmetric(horizontal: 56),
                childAspectRatio: 1.6,
                children: ['1', '2', '3', '4', '5', '6', '7', '8', '9', '*', '0', '#']
                    .map((d) => TextButton(
                          onPressed: () => _voip.sendDtmf(d),
                          child: Text(d, style: const TextStyle(fontSize: 22)),
                        ))
                    .toList(),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _controlBtn(
                    icon: _voip.isMuted ? Icons.mic_off : Icons.mic,
                    label: 'Mute',
                    active: _voip.isMuted,
                    onTap: () async {
                      await _voip.toggleMute();
                      setState(() {});
                    },
                  ),
                  _controlBtn(
                    icon: Icons.volume_up,
                    label: 'Speaker',
                    active: _voip.isSpeakerOn,
                    onTap: () async {
                      await _voip.toggleSpeaker();
                      setState(() {});
                    },
                  ),
                  if (widget.mode == CallMode.twilioVoip)
                    _controlBtn(
                      icon: Icons.dialpad,
                      label: 'Keypad',
                      active: _showKeypad,
                      onTap: () => setState(() => _showKeypad = !_showKeypad),
                    ),
                ],
              ),
            ),
            FloatingActionButton.large(
              backgroundColor: const Color(0xFFDC2626),
              onPressed: _voip.hangup,
              child: const Icon(Icons.call_end, color: Colors.white),
            ),
            const SizedBox(height: 36),
          ],
        ),
      ),
    );
  }

  Widget _controlBtn({
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filledTonal(
          onPressed: onTap,
          iconSize: 26,
          style: IconButton.styleFrom(
            backgroundColor: active ? const Color(0xFF38BDF8) : const Color(0xFF1E293B),
            foregroundColor: active ? const Color(0xFF04101C) : Colors.white,
            minimumSize: const Size(56, 56),
          ),
          icon: Icon(icon),
        ),
        const SizedBox(height: 6),
        Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
      ],
    );
  }
}
