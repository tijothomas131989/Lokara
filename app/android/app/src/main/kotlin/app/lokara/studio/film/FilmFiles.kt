package app.lokara.studio.film

import android.content.ContentValues
import android.content.Context
import android.graphics.Bitmap
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.provider.MediaStore
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException

/** Finished films as files: looked at, and handed to the phone's gallery. */
class FilmFiles(private val context: Context) {
    /** The app's own folder, which no other app can read. */
    val folder = File(context.filesDir, "studio")

    /** Reads the film back the way any player would. */
    fun look(path: String): Map<String, Any> {
        val film = own(path)
        val extractor = MediaExtractor()
        val retriever = MediaMetadataRetriever()
        try {
            extractor.setDataSource(film.path)
            val track = (0 until extractor.trackCount).firstOrNull {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("video/") == true
            } ?: throw IOException("no video inside")
            val format = extractor.getTrackFormat(track)
            extractor.selectTrack(track)
            var frames = 0
            while (extractor.sampleTime >= 0) {
                frames++
                extractor.advance()
            }
            val lengthUs = format.getLong(MediaFormat.KEY_DURATION)
            retriever.setDataSource(film.path)
            val picture = retriever.getScaledFrameAtTime(
                lengthUs / 2, MediaMetadataRetriever.OPTION_CLOSEST, POSTER_SIDE, POSTER_SIDE,
            ) ?: throw IOException("no picture inside")
            val png = ByteArrayOutputStream()
            picture.compress(Bitmap.CompressFormat.PNG, 100, png)
            picture.recycle()
            return mapOf(
                "frames" to frames,
                "seconds" to lengthUs / 1e6,
                "width" to format.getInteger(MediaFormat.KEY_WIDTH),
                "height" to format.getInteger(MediaFormat.KEY_HEIGHT),
                "bytes" to film.length(),
                "poster" to png.toByteArray(),
            )
        } finally {
            extractor.release()
            retriever.release()
        }
    }

    /** Copies the film to Movies/LOKARA. An app may add its own films there without asking. */
    fun saveToGallery(path: String): Uri {
        val film = own(path)
        val store = context.contentResolver
        val about = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, film.name)
            put(MediaStore.Video.Media.MIME_TYPE, MIME)
            put(MediaStore.Video.Media.RELATIVE_PATH, "Movies/LOKARA")
            put(MediaStore.Video.Media.IS_PENDING, 1)
        }
        val place = MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val uri = store.insert(place, about) ?: throw IOException("the gallery gave no place")
        try {
            val out = store.openOutputStream(uri) ?: throw IOException("the gallery took nothing")
            out.use { target -> film.inputStream().use { it.copyTo(target) } }
            // Only now does the gallery show it, complete.
            store.update(uri, ContentValues().apply { put(MediaStore.Video.Media.IS_PENDING, 0) }, null, null)
        } catch (e: IOException) {
            store.delete(uri, null, null)
            throw e
        }
        return uri
    }

    private fun own(path: String): File {
        val file = File(path).canonicalFile
        if (!file.startsWith(folder.canonicalFile)) throw IOException("not one of our films")
        return file
    }

    companion object {
        const val MIME = "video/mp4"
        private const val POSTER_SIDE = 960
    }
}
