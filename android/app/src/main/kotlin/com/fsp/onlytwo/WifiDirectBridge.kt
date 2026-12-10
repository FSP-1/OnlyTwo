package com.fsp.onlytwo

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.wifi.WifiManager
import android.net.wifi.p2p.WifiP2pConfig
import android.net.wifi.p2p.WifiP2pManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

@SuppressLint("MissingPermission")
internal class WifiDirectBridge(private val activity: Activity, messenger: BinaryMessenger) {
    private val methodChannel = MethodChannel(messenger, "onlytwo/wifi_direct")
    private val handler = Handler(Looper.getMainLooper())
    private val reader = Executors.newSingleThreadExecutor()
    private val writer = Executors.newSingleThreadExecutor()
    private var current: Session? = null
    private var closing: Session? = null
    private var permissionResult: MethodChannel.Result? = null

    init {
        methodChannel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "settings" -> {
                        activity.startActivity(Intent(Settings.ACTION_WIFI_SETTINGS))
                        result.success(null)
                    }
                    "permission" -> requestPermission(result)
                    "discover" -> discover(result)
                    "host" -> beginGroup(null, result)
                    "connect" -> {
                        val address = call.arguments as? String
                        if (address == null) result.error("peer", "Selecciona un móvil cercano.", null)
                        else beginGroup(address, result)
                    }
                    "send" -> send(call.arguments as? String, result)
                    "stop" -> {
                        stop()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: SecurityException) {
                result.error("permission", "Concede el permiso para Wi-Fi Direct.", null)
            } catch (_: ActivityNotFoundException) {
                result.error("settings", "No se pudieron abrir los ajustes Wi-Fi.", null)
            }
        }
    }

    private val requiredPermission: String
        get() = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.NEARBY_WIFI_DEVICES
        } else {
            Manifest.permission.ACCESS_FINE_LOCATION
        }

    private fun hasPermission() =
        activity.checkSelfPermission(requiredPermission) == PackageManager.PERMISSION_GRANTED

    private fun requestPermission(result: MethodChannel.Result) {
        if (hasPermission()) {
            result.success(null)
        } else if (permissionResult != null) {
            result.error("busy", "Ya hay una solicitud de permiso en curso.", null)
        } else {
            permissionResult = result
            val permissions = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                arrayOf(requiredPermission)
            } else {
                arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION, requiredPermission)
            }
            activity.requestPermissions(permissions, PERMISSION_REQUEST)
        }
    }

    fun onPermissionsResult() {
        val result = permissionResult ?: return
        permissionResult = null
        if (hasPermission()) result.success(null)
        else result.error("permission", "Permiso de Wi-Fi Direct denegado.", null)
    }

    private fun session(result: MethodChannel.Result): Session? {
        val manager = activity.getSystemService(WifiP2pManager::class.java)
        val wifi = activity.applicationContext.getSystemService(WifiManager::class.java)
        when {
            manager == null || !activity.packageManager.hasSystemFeature(PackageManager.FEATURE_WIFI_DIRECT) ->
                result.error("unavailable", "Este móvil no ofrece Wi-Fi Direct.", null)
            !hasPermission() ->
                result.error("permission", "Concede el permiso para Wi-Fi Direct.", null)
            wifi?.isWifiEnabled != true ->
                result.error("disabled", "Activa el Wi-Fi en Ajustes.", null)
            closing != null ->
                result.error("busy", "Android sigue cerrando el grupo anterior. Vuelve a intentarlo.", null)
            else -> {
                current?.let { return it }
                var initialized: Session? = null
                val channel = manager.initialize(activity, Looper.getMainLooper()) {
                    if (initialized != null && current === initialized) {
                        stop("Se perdió el servicio Wi-Fi Direct.")
                    }
                }
                if (channel == null) {
                    result.error("unavailable", "Android no pudo iniciar Wi-Fi Direct.", null)
                    return null
                }
                val session = Session(manager, channel)
                initialized = session
                val receiver = object : BroadcastReceiver() {
                    override fun onReceive(context: Context, intent: Intent) {
                        if (current !== session) return
                        try {
                            when (intent.action) {
                                WifiP2pManager.WIFI_P2P_PEERS_CHANGED_ACTION -> {
                                    if (!session.groupRequested) publishPeers(session)
                                }
                                WifiP2pManager.WIFI_P2P_CONNECTION_CHANGED_ACTION -> {
                                    if (session.groupRequested) checkConnection(session)
                                }
                                WifiP2pManager.WIFI_P2P_STATE_CHANGED_ACTION ->
                                    if (intent.getIntExtra(WifiP2pManager.EXTRA_WIFI_STATE, -1) ==
                                        WifiP2pManager.WIFI_P2P_STATE_DISABLED) stop("Wi-Fi Direct se desactivó.")
                            }
                        } catch (_: SecurityException) {
                            stop("Se perdió el permiso para Wi-Fi Direct.")
                        }
                    }
                }
                val filter = IntentFilter().apply {
                    addAction(WifiP2pManager.WIFI_P2P_PEERS_CHANGED_ACTION)
                    addAction(WifiP2pManager.WIFI_P2P_CONNECTION_CHANGED_ACTION)
                    addAction(WifiP2pManager.WIFI_P2P_STATE_CHANGED_ACTION)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    activity.registerReceiver(receiver, filter, Context.RECEIVER_EXPORTED)
                } else {
                    activity.registerReceiver(receiver, filter)
                }
                session.receiver = receiver
                current = session
                return session
            }
        }
        return null
    }

    private fun discover(result: MethodChannel.Result) {
        val session = session(result) ?: return
        if (session.groupRequested || session.checkingGroup) {
            result.error("busy", "Desconecta el grupo actual antes de buscar.", null)
            return
        }
        session.manager.discoverPeers(session.channel, object : WifiP2pManager.ActionListener {
            override fun onSuccess() {
                if (current === session) {
                    try {
                        publishPeers(session)
                        emitState("discovering", "Buscando dispositivos cercanos…")
                    } catch (_: SecurityException) {
                        stop("Se perdió el permiso para Wi-Fi Direct.")
                    }
                }
                result.success(null)
            }

            override fun onFailure(reason: Int) {
                result.error("discovery", "Android no pudo buscar ($reason). Comprueba el Wi-Fi y la ubicación del sistema.", null)
            }
        })
    }

    private fun publishPeers(session: Session) {
        session.manager.requestPeers(session.channel) { peers ->
            if (current === session && !session.groupRequested) {
                session.peers = peers.deviceList.associate { it.deviceAddress to it.deviceName }
                methodChannel.invokeMethod("peers", session.peers.map { (address, name) ->
                    mapOf("address" to address, "name" to name.ifBlank { "Dispositivo cercano" })
                })
            }
        }
    }

    private fun beginGroup(address: String?, result: MethodChannel.Result) {
        val session = session(result) ?: return
        if (session.groupRequested || session.checkingGroup) {
            result.error("busy", "Ya hay una conexión Wi-Fi Direct en curso.", null)
            return
        }
        if (address != null && address !in session.peers) {
            result.error("peer", "Vuelve a buscar el dispositivo cercano.", null)
            return
        }
        session.checkingGroup = true
        session.manager.requestGroupInfo(session.channel) { group ->
            session.checkingGroup = false
            if (current !== session) {
                result.error("closed", "La pantalla Wi-Fi Direct se cerró.", null)
            } else if (group != null) {
                result.error("group", "Android ya tiene un grupo Wi-Fi Direct. Ciérralo en Ajustes antes de continuar.", null)
            } else {
                startGroup(session, address, result)
            }
        }
    }

    private fun startGroup(session: Session, address: String?, result: MethodChannel.Result) {
        session.groupRequested = true
        val action = object : WifiP2pManager.ActionListener {
            override fun onSuccess() {
                if (current === session && session.link == null) {
                    emitState("connecting", "Esperando a que Android forme el grupo…")
                    try {
                        checkConnection(session)
                    } catch (_: SecurityException) {
                        stop("Se perdió el permiso para Wi-Fi Direct.")
                    }
                }
                result.success(null)
            }

            override fun onFailure(reason: Int) {
                if (current === session) {
                    session.groupRequested = false
                    session.groupTimeout?.let(handler::removeCallbacks)
                    session.groupTimeout = null
                }
                result.error("group", "Android no pudo iniciar la conexión Wi-Fi Direct ($reason).", null)
            }
        }
        val timeout = Runnable {
            if (current === session && session.link == null) stop("El grupo Wi-Fi Direct no se formó a tiempo.")
        }
        session.groupTimeout = timeout
        handler.postDelayed(timeout, GROUP_TIMEOUT_MS)
        try {
            if (address == null) {
                session.manager.createGroup(session.channel, action)
            } else {
                @Suppress("DEPRECATION")
                val config = WifiP2pConfig().apply {
                    deviceAddress = address
                    wps.setup = android.net.wifi.WpsInfo.PBC
                }
                session.manager.connect(session.channel, config, action)
            }
        } catch (_: SecurityException) {
            action.onFailure(WifiP2pManager.ERROR)
        }
    }

    private fun checkConnection(session: Session) {
        session.manager.requestConnectionInfo(session.channel) { info ->
            if (current !== session || !session.groupRequested) return@requestConnectionInfo
            val address = info.groupOwnerAddress
            if (!info.groupFormed) {
                if (session.link != null) stop("Android cerró el grupo Wi-Fi Direct.")
                return@requestConnectionInfo
            }
            if (session.link != null || address == null) return@requestConnectionInfo
            session.groupTimeout?.let(handler::removeCallbacks)
            session.groupTimeout = null
            val link = WifiDirectLink(
                address, info.isGroupOwner, handler, reader, writer,
                onState = { phase, message ->
                    if (current === session) emitState(phase, message)
                },
                onFrame = { frame ->
                    if (current === session) methodChannel.invokeMethod("received", frame)
                },
                onDisconnect = { message ->
                    if (current === session) stop(message)
                }
            )
            session.link = link
            link.start()
        }
    }

    private fun send(frame: String?, result: MethodChannel.Result) {
        if (frame == null || !WifiDirectLink.isFrame(frame)) {
            result.error("frame", "La trama Wi-Fi Direct no es válida.", null)
            return
        }
        val link = current?.link
        if (link == null) result.error("connection", "Espera a que la conexión esté lista.", null)
        else link.send(frame, result)
    }

    private fun emitState(phase: String, message: String) {
        methodChannel.invokeMethod("state", mapOf("phase" to phase, "status" to message))
    }

    fun stop(message: String = "Wi-Fi Direct desconectado.") {
        val session = current ?: return
        current = null
        session.groupTimeout?.let(handler::removeCallbacks)
        session.link?.close()
        activity.unregisterReceiver(session.receiver)
        emitState("idle", message)
        try {
            session.manager.stopPeerDiscovery(session.channel, null)
            if (session.groupRequested) {
                closing = session
                session.manager.cancelConnect(session.channel, null)
                val timeout = Runnable { finishClose(session) }
                session.closeTimeout = timeout
                handler.postDelayed(timeout, GROUP_CLOSE_TIMEOUT_MS)
                session.manager.removeGroup(session.channel, object : WifiP2pManager.ActionListener {
                    override fun onSuccess() = finishClose(session)
                    override fun onFailure(reason: Int) = finishClose(session)
                })
            } else {
                closeChannel(session)
            }
        } catch (_: SecurityException) {
            if (closing === session) finishClose(session) else closeChannel(session)
        }
    }

    private fun finishClose(session: Session) {
        if (closing !== session) return
        closing = null
        session.closeTimeout?.let(handler::removeCallbacks)
        closeChannel(session)
    }

    private fun closeChannel(session: Session) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) session.channel.close()
    }

    fun close() {
        methodChannel.setMethodCallHandler(null)
        stop()
        permissionResult?.error("closed", "La pantalla Wi-Fi Direct se cerró.", null)
        permissionResult = null
        reader.shutdownNow()
        writer.shutdownNow()
    }

    private class Session(val manager: WifiP2pManager, val channel: WifiP2pManager.Channel) {
        lateinit var receiver: BroadcastReceiver
        var checkingGroup = false
        var groupRequested = false
        var peers: Map<String, String> = emptyMap()
        var groupTimeout: Runnable? = null
        var closeTimeout: Runnable? = null
        var link: WifiDirectLink? = null
    }

    companion object {
        const val PERMISSION_REQUEST = 103
        private const val GROUP_TIMEOUT_MS = 30_000L
        private const val GROUP_CLOSE_TIMEOUT_MS = 5_000L
    }
}
