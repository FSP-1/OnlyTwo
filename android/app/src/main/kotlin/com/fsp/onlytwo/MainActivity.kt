package com.fsp.onlytwo

import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.os.Build
import android.os.Bundle
import android.os.PersistableBundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val isDebuggable: Boolean
        get() = (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
    private var sensitiveClipboard: MethodChannel? = null
    private var backupDocuments: LocalBackupDocuments? = null
    private var albumPhotoPicker: AlbumPhotoPicker? = null
    private var smsBridge: SmsBridge? = null
    private var bluetoothBridge: BluetoothBridge? = null
    private var wifiDirectBridge: WifiDirectBridge? = null
    private var localNotifications: LocalNotificationBridge? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        if (!isDebuggable) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        sensitiveClipboard = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger, "onlytwo/sensitive_clipboard"
        ).apply {
            setMethodCallHandler { call, result ->
                val text = call.arguments as? String
                when {
                    call.method != "copy" -> result.notImplemented()
                    text.isNullOrEmpty() -> result.error("clipboard", "El código está vacío.", null)
                    else -> try {
                        val clip = ClipData.newPlainText("OnlyTwo", text)
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                            clip.description.extras = PersistableBundle().apply {
                                putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true)
                            }
                        }
                        getSystemService(ClipboardManager::class.java).setPrimaryClip(clip)
                        result.success(null)
                    } catch (_: Exception) {
                        result.error("clipboard", "No se pudo copiar el código.", null)
                    }
                }
            }
        }
        backupDocuments = LocalBackupDocuments(this, flutterEngine.dartExecutor.binaryMessenger)
        albumPhotoPicker = AlbumPhotoPicker(this, flutterEngine.dartExecutor.binaryMessenger)
        bluetoothBridge = BluetoothBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        wifiDirectBridge = WifiDirectBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        localNotifications = LocalNotificationBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        if (isDebuggable) {
            smsBridge = SmsBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == LocalNotificationBridge.REQUEST) localNotifications?.onPermissionsResult()
        if (requestCode == SmsBridge.PERMISSION_REQUEST) smsBridge?.onPermissionsResult()
        if (requestCode == BluetoothBridge.PERMISSION_REQUEST) bluetoothBridge?.onPermissionsResult()
        if (requestCode == WifiDirectBridge.PERMISSION_REQUEST) wifiDirectBridge?.onPermissionsResult()
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == LocalBackupDocuments.REQUEST) backupDocuments?.onResult(resultCode, data)
        if (requestCode == AlbumPhotoPicker.REQUEST) albumPhotoPicker?.onResult(resultCode, data)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        localNotifications?.close()
        localNotifications = null
        sensitiveClipboard?.setMethodCallHandler(null)
        sensitiveClipboard = null
        backupDocuments?.close()
        backupDocuments = null
        albumPhotoPicker?.close()
        albumPhotoPicker = null
        wifiDirectBridge?.close()
        wifiDirectBridge = null
        bluetoothBridge?.close()
        bluetoothBridge = null
        smsBridge?.close()
        smsBridge = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
