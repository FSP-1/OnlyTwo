package com.fsp.onlytwo

import android.os.Handler
import android.os.SystemClock
import io.flutter.plugin.common.MethodChannel
import java.io.Closeable
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.IOException
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.Executor

internal class WifiDirectLink(
    private val address: InetAddress,
    private val owner: Boolean,
    private val handler: Handler,
    private val reader: Executor,
    private val writer: Executor,
    private val onState: (String, String) -> Unit,
    private val onFrame: (String) -> Unit,
    private val onDisconnect: (String) -> Unit
) {
    private val resources = Any()
    @Volatile private var closed = false
    private var server: ServerSocket? = null
    private var socket: Socket? = null
    private var send: PendingSend? = null

    fun start() {
        reader.execute {
            try {
                val connection = if (owner) acceptConnection() else connectToOwner()
                report { onState("ready", "Conexión Wi-Fi Direct lista.") }
                readFrames(connection)
                report { onDisconnect("El otro móvil cerró la conexión.") }
            } catch (_: IOException) {
                report { onDisconnect("Se interrumpió la conexión Wi-Fi Direct.") }
            } catch (_: InterruptedException) {
                Thread.currentThread().interrupt()
            }
        }
    }

    private fun acceptConnection(): Socket {
        val listener = ServerSocket()
        synchronized(resources) {
            if (closed) {
                listener.close()
                throw IOException()
            }
            server = listener
        }
        try {
            listener.reuseAddress = true
            listener.bind(InetSocketAddress(address, PORT), 1)
            report { onState("connecting", "Grupo creado. Esperando al otro móvil…") }
            return register(listener.accept())
        } finally {
            closeQuietly(listener)
            synchronized(resources) { if (server === listener) server = null }
        }
    }

    private fun connectToOwner(): Socket {
        val deadline = SystemClock.elapsedRealtime() + CONNECT_WINDOW_MS
        while (!closed && SystemClock.elapsedRealtime() < deadline) {
            val client = register(Socket())
            try {
                client.connect(InetSocketAddress(address, PORT), CONNECT_ATTEMPT_MS)
                return client
            } catch (_: IOException) {
                closeQuietly(client)
                if (!closed) Thread.sleep(350)
            }
        }
        throw IOException()
    }

    private fun register(connection: Socket): Socket = synchronized(resources) {
        if (closed) {
            connection.close()
            throw IOException()
        }
        socket = connection
        connection
    }

    private fun readFrames(connection: Socket) {
        val input = DataInputStream(connection.getInputStream())
        while (!closed) {
            val first = input.read()
            if (first < 0) return
            val deadline = SystemClock.elapsedRealtime() + FRAME_TIMEOUT_MS
            connection.soTimeout = FRAME_TIMEOUT_MS
            val length = (first shl 8) or input.readUnsignedByte()
            if (length !in MIN_FRAME_SIZE..MAX_FRAME_SIZE) throw IOException()
            val payload = ByteArray(length)
            var offset = 0
            while (offset < length) {
                val remaining = deadline - SystemClock.elapsedRealtime()
                if (remaining <= 0) throw IOException()
                connection.soTimeout = remaining.toInt()
                val count = input.read(payload, offset, length - offset)
                if (count < 0) throw IOException()
                offset += count
            }
            connection.soTimeout = 0
            val frame = payload.toString(Charsets.US_ASCII)
            if (isFrame(frame)) report { onFrame(frame) }
        }
    }

    fun send(frame: String, result: MethodChannel.Result) {
        val connection = synchronized(resources) { socket }
        if (closed || connection == null || !connection.isConnected || connection.isClosed) {
            result.error("connection", "Espera a que la conexión Wi-Fi Direct esté lista.", null)
            return
        }
        if (send != null) {
            result.error("busy", "Ya hay un envío en curso.", null)
            return
        }
        val operation = PendingSend(result)
        operation.timeout = Runnable {
            finish(operation, "El envío agotó el tiempo de espera.")
            onDisconnect("Se cerró la conexión tras agotar el tiempo de envío.")
        }
        send = operation
        handler.postDelayed(operation.timeout, FRAME_TIMEOUT_MS.toLong())
        writer.execute {
            try {
                val data = frame.toByteArray(Charsets.US_ASCII)
                val output = DataOutputStream(connection.getOutputStream())
                output.writeShort(data.size)
                output.write(data)
                output.flush()
                handler.post { finish(operation, null) }
            } catch (_: IOException) {
                handler.post {
                    if (send === operation) {
                        finish(operation, "La conexión se cerró durante el envío.")
                        onDisconnect("Se cerró la conexión Wi-Fi Direct.")
                    }
                }
            }
        }
    }

    private fun finish(operation: PendingSend, error: String?) {
        if (send !== operation) return
        send = null
        handler.removeCallbacks(operation.timeout)
        if (error == null) operation.result.success(null)
        else operation.result.error("send", error, null)
    }

    fun close() {
        synchronized(resources) {
            if (closed) return
            closed = true
            closeQuietly(server)
            closeQuietly(socket)
            server = null
            socket = null
        }
        send?.let { finish(it, "Se cerró la conexión Wi-Fi Direct.") }
    }

    private fun report(event: () -> Unit) {
        handler.post { if (!closed) event() }
    }

    private fun closeQuietly(resource: Closeable?) {
        try {
            resource?.close()
        } catch (_: IOException) {
            // The other device or a timeout may have already closed the socket.
        }
    }

    private class PendingSend(val result: MethodChannel.Result) {
        lateinit var timeout: Runnable
    }

    companion object {
        private const val PORT = 42427
        private const val MIN_FRAME_SIZE = 70
        private const val MAX_FRAME_SIZE = 1434
        private const val FRAME_TIMEOUT_MS = 10_000
        private const val CONNECT_ATTEMPT_MS = 2_000
        private const val CONNECT_WINDOW_MS = 15_000L
        private val framePattern = Regex("O[TC]7:[A-Za-z0-9_-]{66,1430}")

        fun isFrame(frame: String): Boolean =
            frame.length in MIN_FRAME_SIZE..MAX_FRAME_SIZE && framePattern.matches(frame)
    }
}
