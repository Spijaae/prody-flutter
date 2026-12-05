package com.prody.prody

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var bridge: BlockerBridge? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        intent?.getStringExtra(EXTRA_ROUTE)?.let { BlockerBridge.pendingRoute = it }
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        bridge = BlockerBridge(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        bridge?.dispose()
        bridge = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /** From the shield ("Back to focus" / "I really need it") or the ongoing notification. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val route = intent.getStringExtra(EXTRA_ROUTE) ?: return
        val b = bridge
        if (b == null) {
            BlockerBridge.pendingRoute = route
        } else {
            b.channel.invokeMethod("openRoute", route)
        }
    }

    companion object {
        const val EXTRA_ROUTE = "route"
    }
}
