package app.lokara.studio

import app.lokara.studio.device.DeviceChannel
import app.lokara.studio.engine.EngineView
import app.lokara.studio.film.FilmChannel
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var engineView: EngineView? = null
    private var device: DeviceChannel? = null
    private var film: FilmChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        engineView = EngineView(messenger, flutterEngine.renderer)
        device = DeviceChannel(messenger, applicationContext)
        film = FilmChannel(messenger, this)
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
        film?.dispose()
        engineView = null
        device = null
        film = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
