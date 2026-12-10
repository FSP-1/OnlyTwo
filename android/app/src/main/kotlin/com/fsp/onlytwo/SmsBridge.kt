package com.fsp.onlytwo

import android.Manifest
import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Telephony
import android.telephony.SmsManager
import android.telephony.SubscriptionManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.UUID

internal class SmsBridge(private val activity: Activity, messenger: BinaryMessenger) {
    private val probeChannel = MethodChannel(messenger, "onlytwo/sms_probe")
    private val encryptedChannel = MethodChannel(messenger, "onlytwo/encrypted_sms")
    private val handler = Handler(Looper.getMainLooper())
    private val sentAction = "${activity.packageName}.SMS_PROBE_SENT"
    private val permissions = arrayOf(Manifest.permission.SEND_SMS, Manifest.permission.RECEIVE_SMS)
    private var permissionResult: MethodChannel.Result? = null
    private var sendResult: MethodChannel.Result? = null
    private var sentIntent: PendingIntent? = null
    private var sendingId: String? = null
    private var probeCode: String? = null
    private val sendTimeout = Runnable {
        finishSend(error = "Android no confirmó el envío. Comprueba el otro móvil antes de reintentar.")
    }

    private val incoming = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
            val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent)
            val body = parts.singleOrNull()?.messageBody ?: return
            val code = probePattern.matchEntire(body)?.groupValues?.get(1)
            if (code != null) {
                probeChannel.invokeMethod("received", code)
            } else if (encryptedPattern.matches(body)) {
                encryptedChannel.invokeMethod("received", body)
            }
        }
    }

    private val outgoing = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            val id = sendingId ?: return
            if (intent.action != sentAction || intent.dataString != "onlytwo:$id") return
            if (resultCode == Activity.RESULT_OK) {
                finishSend()
            } else {
                finishSend(error = "Android rechazó el envío (código $resultCode). Comprueba la cobertura y la SIM.")
            }
        }
    }

    init {
        val receiveFilter = IntentFilter(Telephony.Sms.Intents.SMS_RECEIVED_ACTION)
        val sentFilter = IntentFilter(sentAction)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            activity.registerReceiver(incoming, receiveFilter, Manifest.permission.BROADCAST_SMS, null, Context.RECEIVER_EXPORTED)
            activity.registerReceiver(outgoing, sentFilter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            activity.registerReceiver(incoming, receiveFilter, Manifest.permission.BROADCAST_SMS, null)
            activity.registerReceiver(outgoing, sentFilter)
        }
        probeChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "enable" -> requestPermissions(result)
                "send" -> {
                    val code = UUID.randomUUID().toString().take(8).uppercase()
                    send(call.arguments as? String, "ONLYTWO-PROBE:$code", result, code)
                }
                else -> result.notImplemented()
            }
        }
        encryptedChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "enable" -> requestPermissions(result)
                "send" -> handleEncryptedSend(call.arguments, result)
                else -> result.notImplemented()
            }
        }
    }

    private fun handleEncryptedSend(arguments: Any?, result: MethodChannel.Result) {
        val fields = arguments as? Map<*, *>
        val body = fields?.get("frame") as? String
        if (body == null || !encryptedPattern.matches(body)) {
            result.error("frame", "El sobre cifrado no es válido.", null)
            return
        }
        send(fields["destination"] as? String, body, result)
    }

    private fun hasPermissions() = permissions.all {
        activity.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
    }

    private fun requestPermissions(result: MethodChannel.Result) {
        if (hasPermissions()) {
            result.success(null)
        } else if (permissionResult != null) {
            result.error("busy", "Ya hay una solicitud de permisos en curso.", null)
        } else {
            permissionResult = result
            activity.requestPermissions(permissions, PERMISSION_REQUEST)
        }
    }

    fun onPermissionsResult() {
        val result = permissionResult ?: return
        permissionResult = null
        if (hasPermissions()) {
            result.success(null)
        } else {
            result.error("permission", "Permisos SMS denegados. Revisa los permisos de OnlyTwo en Ajustes.", null)
        }
    }

    @Suppress("DEPRECATION")
    private fun send(
        destination: String?,
        body: String,
        result: MethodChannel.Result,
        code: String? = null
    ) {
        if (destination == null || !destinationPattern.matches(destination)) {
            result.error("destination", "Introduce un número con prefijo internacional.", null)
            return
        }
        if (!hasPermissions()) {
            result.error("permission", "Pulsa Habilitar permisos SMS antes de enviar.", null)
            return
        }
        if (sendResult != null) {
            result.error("busy", "Ya hay un envío en curso.", null)
            return
        }

        val subscription = SubscriptionManager.getDefaultSmsSubscriptionId()
        if (subscription < 0) {
            result.error("subscription", "Selecciona una SIM predeterminada para SMS en Ajustes.", null)
            return
        }

        val id = UUID.randomUUID().toString()
        val intent = Intent(sentAction)
            .setPackage(activity.packageName)
            .setData(android.net.Uri.parse("onlytwo:$id"))
        val callback = PendingIntent.getBroadcast(activity, 0, intent, PendingIntent.FLAG_IMMUTABLE)
        sendingId = id
        probeCode = code
        sentIntent = callback
        sendResult = result
        handler.postDelayed(sendTimeout, 30_000)

        try {
            val manager = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                activity.getSystemService(SmsManager::class.java).createForSubscriptionId(subscription)
            } else {
                SmsManager.getSmsManagerForSubscriptionId(subscription)
            }
            if (manager.divideMessage(body).size != 1) {
                finishSend(error = "Este móvil necesita más de un segmento para el mensaje.")
                return
            }
            manager.sendTextMessage(destination, null, body, callback, null)
        } catch (_: RuntimeException) {
            finishSend(error = "Android no pudo enviar el SMS. Comprueba los permisos, la SIM y la cobertura.")
        }
    }

    private fun finishSend(error: String? = null) {
        handler.removeCallbacks(sendTimeout)
        sentIntent?.cancel()
        sentIntent = null
        sendingId = null
        val code = probeCode
        probeCode = null
        val result = sendResult
        sendResult = null
        if (error == null) result?.success(code) else result?.error("send", error, null)
    }

    fun close() {
        probeChannel.setMethodCallHandler(null)
        encryptedChannel.setMethodCallHandler(null)
        permissionResult?.error("closed", "La pantalla de prueba se cerró.", null)
        permissionResult = null
        finishSend(error = "La pantalla de prueba se cerró.")
        activity.unregisterReceiver(incoming)
        activity.unregisterReceiver(outgoing)
    }

    companion object {
        const val PERMISSION_REQUEST = 101
        private val destinationPattern = Regex("""\+[1-9][0-9]{6,14}""")
        private val encryptedPattern = Regex("O[TC]5:[A-Za-z0-9_-]{66,156}")
        private val probePattern = Regex("ONLYTWO-PROBE:([0-9A-F]{8})")
    }
}
