package com.lokara.studio

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

/**
 * MainActivity with zero synchronous startup I/O or diagnostics in onCreate()
 * (Constitution Part VI.1). Native Google Filament SurfaceTexture hooks attach lazily.
 */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
    }
}
