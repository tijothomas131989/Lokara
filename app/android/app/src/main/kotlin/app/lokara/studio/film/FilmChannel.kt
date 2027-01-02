package app.lokara.studio.film

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/** What the film page needs from Android. Reading and copying happen off the main thread. */
class FilmChannel(messenger: BinaryMessenger, private val activity: Activity) :
    MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, "app.lokara.studio/film")
    private val files = FilmFiles(activity.applicationContext)
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "folder" -> result.success(files.folder.path)
            "look" -> background(result, "The finished film could not be read.") {
                files.look(call.arguments as String)
            }
            "save" -> background(result, "The film could not be saved. Is the storage full?") {
                files.saveToGallery(call.arguments as String).toString()
            }
            "play" -> play(call.arguments as String, result)
            "awake" -> {
                awake(call.arguments as Boolean)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        awake(false)
        worker.shutdown()
    }

    private fun background(result: MethodChannel.Result, problem: String, work: () -> Any) {
        worker.execute {
            val answer = runCatching(work)
            main.post {
                answer.fold(result::success) {
                    // The kind of fault only: messages can contain paths.
                    Log.w(TAG, "$problem ${it.javaClass.simpleName}")
                    result.error("film", problem, null)
                }
            }
        }
    }

    private fun play(uri: String, result: MethodChannel.Result) {
        val view = Intent(Intent.ACTION_VIEW)
            .setDataAndType(Uri.parse(uri), FilmFiles.MIME)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        try {
            activity.startActivity(view)
            result.success(null)
        } catch (_: ActivityNotFoundException) {
            result.error("player", "This phone has no app that plays videos.", null)
        }
    }

    private fun awake(on: Boolean) {
        val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        if (on) activity.window.addFlags(flag) else activity.window.clearFlags(flag)
    }

    private companion object {
        const val TAG = "LokaraFilm"
    }
}
