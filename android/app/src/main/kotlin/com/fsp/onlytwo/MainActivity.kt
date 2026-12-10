package com.fsp.onlytwo

import android.content.pm.ApplicationInfo
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var smsProbe: SmsProbe? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if ((applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0) {
            smsProbe = SmsProbe(this, flutterEngine.dartExecutor.binaryMessenger)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == SmsProbe.PERMISSION_REQUEST) smsProbe?.onPermissionsResult()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        smsProbe?.close()
        smsProbe = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
