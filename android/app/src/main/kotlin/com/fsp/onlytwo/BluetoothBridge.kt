package com.fsp.onlytwo

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothServerSocket
import android.bluetooth.BluetoothSocket
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.Closeable
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.IOException
import java.util.UUID
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicReference

@SuppressLint("MissingPermission")
internal class BluetoothBridge(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "onlytwo/bluetooth")
    private val handler = Handler(Looper.getMainLooper())
    private val receiver = Executors.newSingleThreadExecutor()
    private val sender = Executors.newSingleThreadExecutor()
    private val incoming = AtomicReference<BluetoothSocket?>()
    @Volatile private var listener: BluetoothServerSocket? = null
    private var outgoing: Outgoing? = null
    private var permissionResult: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "permission" -> requestPermission(result)
                    "settings" -> {
                        activity.startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS))
                        result.success(null)
                    }
                    "devices" -> availableAdapter(result)?.let { adapter ->
                        result.success(adapter.bondedDevices.map { device ->
                            mapOf("address" to device.address, "name" to (device.name ?: "Dispositivo Bluetooth"))
                        })
                    }
                    "listen" -> startListening(result)
                    "stopListening" -> {
                        stopListening()
                        result.success(null)
                    }
                    "stop" -> {
                        stop()
                        result.success(null)
                    }
                    "send" -> send(call.arguments as? Map<*, *>, result)
                    else -> result.notImplemented()
                }
            } catch (_: SecurityException) {
                result.error("permission", "Concede el permiso para dispositivos cercanos.", null)
            } catch (_: android.content.ActivityNotFoundException) {
                result.error("unavailable", "No se pudieron abrir los ajustes Bluetooth.", null)
            } catch (_: IOException) {
                result.error("socket", "No se pudo abrir la conexión Bluetooth.", null)
            }
        }
    }

    private fun hasPermission(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            activity.checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED

    private fun requestPermission(result: MethodChannel.Result) {
        if (hasPermission()) {
            result.success(null)
        } else if (permissionResult != null) {
            result.error("busy", "Ya hay una solicitud de permiso Bluetooth en curso.", null)
        } else {
            permissionResult = result
            activity.requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT), PERMISSION_REQUEST)
        }
    }

    fun onPermissionsResult() {
        val result = permissionResult ?: return
        permissionResult = null
        if (hasPermission()) {
            result.success(null)
        } else {
            result.error("permission", "Permiso Bluetooth denegado.", null)
        }
    }

    private fun availableAdapter(result: MethodChannel.Result): BluetoothAdapter? {
        val adapter = activity.getSystemService(BluetoothManager::class.java)?.adapter
        return when {
            adapter == null -> {
                result.error("unavailable", "Este móvil no ofrece Bluetooth.", null)
                null
            }
            !hasPermission() -> {
                result.error("permission", "Concede el permiso para dispositivos cercanos.", null)
                null
            }
            !adapter.isEnabled -> {
                result.error("disabled", "Activa Bluetooth en Ajustes.", null)
                null
            }
            else -> adapter
        }
    }

    private fun startListening(result: MethodChannel.Result) {
        val adapter = availableAdapter(result) ?: return
        if (listener == null) {
            val server = adapter.listenUsingRfcommWithServiceRecord("OnlyTwo", SERVICE_UUID)
            listener = server
            receiver.execute { acceptConnections(server) }
        }
        result.success(null)
    }

    private fun acceptConnections(server: BluetoothServerSocket) {
        try {
            while (listener === server) {
                val socket = server.accept()
                incoming.set(socket)
                val timeout = Runnable { closeQuietly(socket) }
                try {
                    if (listener !== server) return
                    handler.postDelayed(timeout, IO_TIMEOUT_MS)
                    val input = DataInputStream(socket.inputStream)
                    val size = input.readUnsignedShort()
                    if (size !in MIN_FRAME_SIZE..MAX_FRAME_SIZE) continue
                    val payload = ByteArray(size)
                    input.readFully(payload)
                    val frame = payload.toString(Charsets.US_ASCII)
                    if (!framePattern.matches(frame)) continue
                    handler.post {
                        if (listener === server) channel.invokeMethod("received", frame)
                    }
                    socket.outputStream.write(ACK)
                    socket.outputStream.flush()
                } catch (_: IOException) {
                    // A partial frame or a closed client does not stop the listener.
                } finally {
                    handler.removeCallbacks(timeout)
                    incoming.compareAndSet(socket, null)
                    closeQuietly(socket)
                }
            }
        } catch (_: IOException) {
            listenerFailed(server)
        } catch (_: SecurityException) {
            listenerFailed(server)
        }
    }

    private fun listenerFailed(server: BluetoothServerSocket) {
        handler.post {
            if (listener === server) {
                stopListening()
                channel.invokeMethod("listenerError", "Se interrumpió la recepción Bluetooth.")
            }
        }
    }

    private fun send(arguments: Map<*, *>?, result: MethodChannel.Result) {
        val frame = arguments?.get("frame") as? String
        val address = arguments?.get("address") as? String
        if (frame == null || !framePattern.matches(frame) || address == null) {
            result.error("frame", "Selecciona un dispositivo y un mensaje válido.", null)
            return
        }
        if (outgoing != null) {
            result.error("busy", "Ya hay un envío Bluetooth en curso.", null)
            return
        }
        val adapter = availableAdapter(result) ?: return
        val device = adapter.bondedDevices.firstOrNull { it.address == address }
        if (device == null) {
            result.error("device", "El otro móvil debe estar emparejado en Ajustes de Android.", null)
            return
        }
        val operation = Outgoing(device.createRfcommSocketToServiceRecord(SERVICE_UUID), result)
        operation.timeout = Runnable { finish(operation, "El otro móvil no respondió por Bluetooth.") }
        outgoing = operation
        handler.postDelayed(operation.timeout, IO_TIMEOUT_MS)
        sender.execute {
            val error = try {
                operation.socket.connect()
                val output = DataOutputStream(operation.socket.outputStream)
                val bytes = frame.toByteArray(Charsets.US_ASCII)
                output.writeShort(bytes.size)
                output.write(bytes)
                output.flush()
                if (operation.socket.inputStream.read() == ACK) null else "El otro móvil no confirmó la recepción de bytes."
            } catch (_: IOException) {
                "No se pudo conectar. Comprueba que el otro móvil esté recibiendo por Bluetooth."
            } catch (_: SecurityException) {
                "Se perdió el permiso Bluetooth."
            }
            handler.post { finish(operation, error) }
        }
    }

    private fun finish(operation: Outgoing, error: String?) {
        if (outgoing !== operation) return
        outgoing = null
        handler.removeCallbacks(operation.timeout)
        closeQuietly(operation.socket)
        if (error == null) operation.result.success(null)
        else operation.result.error("send", error, null)
    }

    private fun stopListening() {
        val server = listener
        listener = null
        closeQuietly(server)
        closeQuietly(incoming.getAndSet(null))
    }

    fun stop() {
        val wasListening = listener != null
        stopListening()
        outgoing?.let { finish(it, "Se cerró la conexión Bluetooth.") }
        if (wasListening) channel.invokeMethod("stopped", null)
    }

    fun close() {
        channel.setMethodCallHandler(null)
        stop()
        permissionResult?.error("closed", "La pantalla Bluetooth se cerró.", null)
        permissionResult = null
        receiver.shutdownNow()
        sender.shutdownNow()
    }

    private fun closeQuietly(resource: Closeable?) {
        try {
            resource?.close()
        } catch (_: IOException) {
            // The socket may already have been closed by Android or a timeout.
        }
    }

    private class Outgoing(val socket: BluetoothSocket, val result: MethodChannel.Result) {
        lateinit var timeout: Runnable
    }

    companion object {
        const val PERMISSION_REQUEST = 102
        private val SERVICE_UUID = UUID.fromString("1733b79f-bfd4-4a2d-b985-48a45297690b")
        private val framePattern = Regex("O[TC]6:[A-Za-z0-9_-]{66,747}")
        private const val MIN_FRAME_SIZE = 70
        private const val MAX_FRAME_SIZE = 751
        private const val IO_TIMEOUT_MS = 15_000L
        private const val ACK = 1
    }
}
