package app.lokara.studio

import app.lokara.studio.device.DeviceChannel
import app.lokara.studio.engine.EngineView
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var engineView: EngineView? = null
    private var device: DeviceChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        engineView = EngineView(messenger, flutterEngine.renderer)
        device = DeviceChannel(messenger, applicationContext)
    }

    override fun onStart() {
        super.onStart()
        engineView?.onScreen = true
    }

    override fun onStop() {
        engineView?.onScreen = false
        super.onStop()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        engineView?.dispose()
        device?.dispose()
        engineView = null
        device = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
