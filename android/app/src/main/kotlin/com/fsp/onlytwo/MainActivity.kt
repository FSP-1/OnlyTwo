package com.fsp.onlytwo

import android.content.Intent
import android.content.pm.ApplicationInfo
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var backupDocuments: LocalBackupDocuments? = null
    private var albumPhotoPicker: AlbumPhotoPicker? = null
    private var smsBridge: SmsBridge? = null
    private var bluetoothBridge: BluetoothBridge? = null
    private var wifiDirectBridge: WifiDirectBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        backupDocuments = LocalBackupDocuments(this, flutterEngine.dartExecutor.binaryMessenger)
        albumPhotoPicker = AlbumPhotoPicker(this, flutterEngine.dartExecutor.binaryMessenger)
        bluetoothBridge = BluetoothBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        wifiDirectBridge = WifiDirectBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        if ((applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0) {
            smsBridge = SmsBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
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
