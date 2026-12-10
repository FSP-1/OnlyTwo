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

internal class SmsProbe(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "onlytwo/sms_probe")
    private val handler = Handler(Looper.getMainLooper())
    private val sentAction = "${activity.packageName}.SMS_PROBE_SENT"
    private val permissions = arrayOf(Manifest.permission.SEND_SMS, Manifest.permission.RECEIVE_SMS)
    private var permissionResult: MethodChannel.Result? = null
    private var sendResult: MethodChannel.Result? = null
    private var sentIntent: PendingIntent? = null
    private var sendingCode: String? = null
    private val sendTimeout = Runnable {
        finishSend(error = "Android no confirmó el envío. Comprueba el otro móvil antes de reintentar.")
    }

    private val incoming = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
            val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent)
            val body = parts.singleOrNull()?.messageBody ?: return
            val code = probePattern.matchEntire(body)?.groupValues?.get(1) ?: return
            channel.invokeMethod("received", code)
        }
    }

    private val outgoing = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            val code = sendingCode ?: return
            if (intent.action != sentAction || intent.dataString != "onlytwo:$code") return
            if (resultCode == Activity.RESULT_OK) {
                finishSend(code = code)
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
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "enable" -> requestPermissions(result)
                "send" -> send(call.arguments as? String, result)
                else -> result.notImplemented()
            }
        }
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
    private fun send(destination: String?, result: MethodChannel.Result) {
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

        val code = UUID.randomUUID().toString().take(8).uppercase()
        val intent = Intent(sentAction)
            .setPackage(activity.packageName)
            .setData(android.net.Uri.parse("onlytwo:$code"))
        val callback = PendingIntent.getBroadcast(activity, 0, intent, PendingIntent.FLAG_IMMUTABLE)
        sendingCode = code
        sentIntent = callback
        sendResult = result
        handler.postDelayed(sendTimeout, 30_000)

        try {
            val manager = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                activity.getSystemService(SmsManager::class.java).createForSubscriptionId(subscription)
            } else {
                SmsManager.getSmsManagerForSubscriptionId(subscription)
            }
            manager.sendTextMessage(destination, null, "ONLYTWO-PROBE:$code", callback, null)
        } catch (_: RuntimeException) {
            finishSend(error = "Android no pudo enviar el SMS. Comprueba los permisos, la SIM y la cobertura.")
        }
    }

    private fun finishSend(code: String? = null, error: String? = null) {
        handler.removeCallbacks(sendTimeout)
        sentIntent?.cancel()
        sentIntent = null
        sendingCode = null
        val result = sendResult
        sendResult = null
        if (error == null) result?.success(code) else result?.error("send", error, null)
    }

    fun close() {
        channel.setMethodCallHandler(null)
        permissionResult?.error("closed", "La pantalla de prueba se cerró.", null)
        permissionResult = null
        finishSend(error = "La pantalla de prueba se cerró.")
        activity.unregisterReceiver(incoming)
        activity.unregisterReceiver(outgoing)
    }

    companion object {
        const val PERMISSION_REQUEST = 101
        private val destinationPattern = Regex("""\+[1-9][0-9]{6,14}""")
        private val probePattern = Regex("ONLYTWO-PROBE:([0-9A-F]{8})")
    }
}
