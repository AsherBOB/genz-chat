package com.gnz.app

import android.content.Context
import android.media.AudioManager
import android.os.Bundle
import android.view.WindowManager
import com.twilio.voice.Call
import com.twilio.voice.CallException
import com.twilio.voice.CallInvite
import com.twilio.voice.ConnectOptions
import com.twilio.voice.RegistrationException
import com.twilio.voice.RegistrationListener
import com.twilio.voice.Voice
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val SCREEN_GUARD_CHANNEL = "com.gnz.app/screen_guard"
    private val VOIP_METHOD_CHANNEL = "com.gnz.app/voip_call"
    private val VOIP_EVENT_CHANNEL = "com.gnz.app/voip_events"

    private var activeCall: Call? = null
    private var pendingInvite: CallInvite? = null
    private var eventSink: EventChannel.EventSink? = null
    private lateinit var audioManager: AudioManager

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // 1. Secret Chat ScreenGuard (FLAG_SECURE screenshot & screen-recording blocker)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SCREEN_GUARD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "enable" -> {
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        result.success(true)
                    }
                    "disable" -> {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        // 2. Twilio Programmable Voice SDK Event Stream
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, VOIP_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })

        // 3. Twilio Programmable Voice SDK Method Bridge
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, VOIP_METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "register" -> {
                        val token = call.argument<String>("accessToken")
                        val fcmToken = call.argument<String>("fcmToken")
                        if (token.isNullOrBlank() || fcmToken.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "accessToken and fcmToken required", null)
                            return@setMethodCallHandler
                        }
                        Voice.register(
                            token,
                            Voice.RegistrationChannel.FCM,
                            fcmToken,
                            object : RegistrationListener {
                                override fun onRegistered(accessToken: String, fcmToken: String) {
                                    emitEvent("registered", mapOf("status" to "ok"))
                                    result.success(true)
                                }

                                override fun onError(
                                    error: RegistrationException,
                                    accessToken: String,
                                    fcmToken: String
                                ) {
                                    result.error("REGISTER_FAILED", error.message, null)
                                }
                            }
                        )
                    }

                    "makeCall" -> {
                        val token = call.argument<String>("accessToken") ?: ""
                        val to = call.argument<String>("to") ?: ""
                        val params = hashMapOf("To" to to)
                        val options = ConnectOptions.Builder(token).params(params).build()
                        audioManager.mode = AudioManager.MODE_IN_COMMUNICATION
                        activeCall = Voice.connect(this, options, callListener)
                        result.success(true)
                    }

                    "acceptCall" -> {
                        pendingInvite?.let { invite ->
                            audioManager.mode = AudioManager.MODE_IN_COMMUNICATION
                            activeCall = invite.accept(this, callListener)
                            pendingInvite = null
                            result.success(true)
                        } ?: result.error("NO_INVITE", "No pending call invite", null)
                    }

                    "hangup" -> {
                        activeCall?.disconnect()
                        pendingInvite?.reject(this)
                        activeCall = null
                        pendingInvite = null
                        audioManager.mode = AudioManager.MODE_NORMAL
                        result.success(true)
                    }

                    "setMuted" -> {
                        val muted = call.argument<Boolean>("muted") ?: false
                        activeCall?.mute(muted)
                        result.success(muted)
                    }

                    "setHold" -> {
                        val hold = call.argument<Boolean>("hold") ?: false
                        activeCall?.hold(hold)
                        result.success(hold)
                    }

                    "setSpeaker" -> {
                        val speaker = call.argument<Boolean>("speaker") ?: false
                        audioManager.isSpeakerphoneOn = speaker
                        result.success(speaker)
                    }

                    "sendDigits" -> {
                        val digits = call.argument<String>("digits") ?: ""
                        activeCall?.sendDigits(digits)
                        result.success(true)
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun emitEvent(type: String, payload: Map<String, Any?>) {
        runOnUiThread {
            eventSink?.success(payload + ("type" to type))
        }
    }

    private val callListener = object : Call.Listener {
        override fun onConnectFailure(call: Call, error: CallException) {
            emitEvent("failed", mapOf("message" to error.message))
            audioManager.mode = AudioManager.MODE_NORMAL
            activeCall = null
        }

        override fun onRinging(call: Call) {
            emitEvent("ringing", mapOf("sid" to call.sid))
        }

        override fun onConnected(call: Call) {
            emitEvent("connected", mapOf("sid" to call.sid))
        }

        override fun onReconnecting(call: Call, callException: CallException) {
            emitEvent("reconnecting", mapOf("sid" to call.sid))
        }

        override fun onReconnected(call: Call) {
            emitEvent("connected", mapOf("sid" to call.sid))
        }

        override fun onDisconnected(call: Call, error: CallException?) {
            emitEvent("disconnected", mapOf("sid" to call.sid, "error" to error?.message))
            audioManager.mode = AudioManager.MODE_NORMAL
            activeCall = null
        }
    }
}
