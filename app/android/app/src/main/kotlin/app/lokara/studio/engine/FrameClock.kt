package app.lokara.studio.engine

import android.os.Handler
import android.os.HandlerThread
import android.view.Choreographer

/** Calls [onFrame] in step with the screen, on a thread of its own. */
internal class FrameClock(private val onFrame: (Long) -> Unit) : Choreographer.FrameCallback {
    private val thread = HandlerThread("lokara-clock").apply { start() }
    private val handler = Handler(thread.looper)

    /** Only touched on the clock's own thread. */
    private var scheduled = false

    @Volatile
    var running = false
        set(value) {
            field = value
            if (value) handler.post(::schedule)
        }

    fun quit() {
        running = false
        thread.quitSafely()
    }

    private fun schedule() {
        if (running && !scheduled) {
            scheduled = true
            Choreographer.getInstance().postFrameCallback(this)
        }
    }

    override fun doFrame(frameTimeNanos: Long) {
        scheduled = false
        if (running) {
            onFrame(frameTimeNanos)
            schedule()
        }
    }
}
