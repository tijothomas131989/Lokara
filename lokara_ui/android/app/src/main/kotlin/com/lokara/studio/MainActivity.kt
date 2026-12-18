package com.lokara.studio

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

/**
 * MainActivity with zero synchronous startup I/O or diagnostics in onCreate()
 * (Constitution Part VI.1). Native Google Filament SurfaceTexture and MediaCodec
 * channels register lazily on the Flutter engine.
 */
class MainActivity : FlutterActivity() {
    private var viewportPlugin: LokaraFilamentViewportPlugin? = null
    private var videoExporter: LokaraMediaCodecExporter? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        viewportPlugin = LokaraFilamentViewportPlugin(flutterEngine.renderer).also {
            it.register(flutterEngine)
        }
        videoExporter = LokaraMediaCodecExporter().also {
            it.register(flutterEngine)
        }
    }

    override fun onPause() {
        viewportPlugin?.onHostPause()
        super.onPause()
    }

    override fun onDestroy() {
        viewportPlugin?.onHostDestroy()
        videoExporter?.shutdown()
        super.onDestroy()
    }
}
