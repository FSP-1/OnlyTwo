package com.fsp.onlytwo

import android.content.pm.ApplicationInfo
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var smsBridge: SmsBridge? = null
    private var bluetoothBridge: BluetoothBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        bluetoothBridge = BluetoothBridge(this, flutterEngine.dartExecutor.binaryMessenger)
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
    }

    override fun onStop() {
        bluetoothBridge?.stop()
        super.onStop()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        bluetoothBridge?.close()
        bluetoothBridge = null
        smsBridge?.close()
        smsBridge = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
