package com.worldis391.liquid_glass_player

import android.Manifest
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.AudioAttributes
import android.media.MediaMetadataRetriever
import android.media.MediaPlayer
import android.media.audiofx.Equalizer
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.MediaStore
import android.provider.Settings
import android.util.Size
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors

/**
 * Flutter host. Media scanning and playback live in [MusicEngine] so that an
 * Activity recreation (theme change, multi-window) does not kill audio.
 */
class MainActivity : FlutterActivity() {

    private companion object {
        const val CHANNEL = "com.worldis391/liquidmusic"
        const val PERMISSION_REQUEST = 1144
    }

    private var pendingPermission: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MusicEngine.attach(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasMediaPermission" -> result.success(hasMediaPermission())
                    "requestMediaPermission" -> requestMediaPermission(result)
                    "openSettings" -> {
                        openAppSettings()
                        result.success(true)
                    }
                    "scanSongs" -> MusicEngine.scan { songs -> result.success(songs) }
                    else -> {
                        if (!MusicEngine.handle(call.method, call.arguments, result)) {
                            result.notImplemented()
                        }
                    }
                }
            }
    }

    private fun hasMediaPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        val permission = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
        return checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED
    }

    private fun requestMediaPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M || hasMediaPermission()) {
            result.success(true)
            return
        }
        pendingPermission?.success(false)
        pendingPermission = result
        val permission = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
        requestPermissions(arrayOf(permission), PERMISSION_REQUEST)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == PERMISSION_REQUEST) {
            val granted = hasMediaPermission()
            pendingPermission?.success(granted)
            pendingPermission = null
        }
    }

    private fun openAppSettings() {
        try {
            val intent = Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", packageName, null)
            )
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
        } catch (_: Throwable) {
            // Some OEM builds block this intent; nothing else to do.
        }
    }
}

/**
 * Single audio engine for the process: MediaStore query + one MediaPlayer.
 */
object MusicEngine {

    private const val ART_SIZE = 512

    private var appContext: Context? = null
    private var player: MediaPlayer? = null
    private var completed = false
    private var volume = 1f
    private var equalizer: Equalizer? = null
    private var eqEnabled = true
    private var eqGains: IntArray = IntArray(0)

    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    fun attach(context: Context) {
        appContext = context.applicationContext
    }

    /** Returns true when the method belonged to the player. */
    fun handle(method: String, arguments: Any?, result: MethodChannel.Result): Boolean {
        when (method) {
            "play" -> {
                val uri = (arguments as? Map<*, *>)?.get("uri") as? String
                result.success(uri != null && play(uri))
            }
            "pause" -> {
                player?.let { if (it.isPlaying) it.pause() }
                result.success(null)
            }
            "resume" -> {
                player?.let { if (!it.isPlaying) it.start() }
                result.success(null)
            }
            "stop" -> {
                releasePlayer()
                completed = false
                result.success(null)
            }
            "seek" -> {
                val ms = (arguments as? Number)?.toLong() ?: 0L
                player?.let {
                    try {
                        it.seekTo(ms.toInt())
                    } catch (_: Throwable) {
                    }
                }
                result.success(null)
            }
            "state" -> result.success(state())
            "setVolume" -> {
                val value = ((arguments as? Number)?.toFloat() ?: 1f).coerceIn(0f, 1f)
                volume = value
                try {
                    player?.setVolume(value, value)
                } catch (_: Throwable) {
                }
                result.success(null)
            }
            "eqInfo" -> result.success(equalizerInfo())
            "setEq" -> {
                val args = arguments as? Map<*, *>
                eqEnabled = args?.get("enabled") as? Boolean ?: true
                val levels = args?.get("levels") as? List<*>
                eqGains = levels
                    ?.mapNotNull { (it as? Number)?.toInt() }
                    ?.toIntArray()
                    ?: IntArray(0)
                applyEqualizer()
                result.success(null)
            }
            else -> return false
        }
        return true
    }

    @Synchronized
    private fun play(uriString: String): Boolean {
        val context = appContext ?: return false
        return try {
            releasePlayer()
            completed = false
            val mediaPlayer = MediaPlayer()
            mediaPlayer.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build()
            )
            try {
                mediaPlayer.setWakeMode(context, PowerManager.PARTIAL_WAKE_LOCK)
            } catch (_: Throwable) {
            }
            mediaPlayer.setDataSource(context, Uri.parse(uriString))
            mediaPlayer.setOnCompletionListener { completed = true }
            mediaPlayer.setOnErrorListener { _, _, _ ->
                completed = true
                true
            }
            mediaPlayer.prepare()
            mediaPlayer.start()
            try {
                mediaPlayer.setVolume(volume, volume)
            } catch (_: Throwable) {
            }
            player = mediaPlayer
            attachEqualizer(mediaPlayer.audioSessionId)
            true
        } catch (t: Throwable) {
            releasePlayer()
            false
        }
    }

    @Synchronized
    private fun releasePlayer() {
        releaseEqualizer()
        player?.let {
            try {
                it.stop()
            } catch (_: Throwable) {
            }
            try {
                it.reset()
            } catch (_: Throwable) {
            }
            try {
                it.release()
            } catch (_: Throwable) {
            }
        }
        player = null
    }

    /** Attaches a system Equalizer to the playing audio session. */
    private fun attachEqualizer(audioSessionId: Int) {
        releaseEqualizer()
        if (audioSessionId == 0) return
        try {
            equalizer = Equalizer(0, audioSessionId)
            applyEqualizer()
        } catch (_: Throwable) {
            equalizer = null
        }
    }

    private fun releaseEqualizer() {
        val eq = equalizer ?: return
        equalizer = null
        try {
            eq.enabled = false
        } catch (_: Throwable) {
        }
        try {
            eq.release()
        } catch (_: Throwable) {
        }
    }

    private fun applyEqualizer() {
        val eq = equalizer ?: return
        try {
            eq.enabled = eqEnabled
            val range = eq.bandLevelRange
            val count = eq.numberOfBands.toInt()
            for (i in 0 until count) {
                if (i >= eqGains.size) break
                val level = eqGains[i].coerceIn(range[0].toInt(), range[1].toInt())
                eq.setBandLevel(i.toShort(), level.toShort())
            }
        } catch (_: Throwable) {
        }
    }

    private fun equalizerInfo(): Map<String, Any?> {
        equalizer?.let { return describe(it) }
        // Nothing is playing: probe the device with a throwaway effect on
        // session 0 so the UI can still draw the bands.
        val probe = try {
            Equalizer(0, 0)
        } catch (_: Throwable) {
            null
        } ?: return mapOf("available" to false)
        return try {
            describe(probe)
        } finally {
            try {
                probe.release()
            } catch (_: Throwable) {
            }
        }
    }

    private fun describe(eq: Equalizer): Map<String, Any?> {
        return try {
            val range = eq.bandLevelRange
            val count = eq.numberOfBands.toInt()
            val bands = ArrayList<Map<String, Any?>>(count)
            for (i in 0 until count) {
                bands.add(
                    mapOf(
                        "index" to i,
                        "frequencyHz" to eq.getCenterFreq(i.toShort()) / 1000,
                        "minMillibels" to range[0].toInt(),
                        "maxMillibels" to range[1].toInt()
                    )
                )
            }
            mapOf("available" to true, "bands" to bands)
        } catch (_: Throwable) {
            mapOf("available" to false)
        }
    }

    private fun state(): Map<String, Any?> {
        val mediaPlayer = player
        var position = 0
        var duration = 0
        var playing = false
        if (mediaPlayer != null) {
            try {
                position = mediaPlayer.currentPosition
            } catch (_: Throwable) {
            }
            try {
                duration = mediaPlayer.duration
            } catch (_: Throwable) {
            }
            try {
                playing = mediaPlayer.isPlaying
            } catch (_: Throwable) {
            }
        }
        if (position < 0) position = 0
        if (duration < 0) duration = 0
        val finished = completed
        if (finished) completed = false
        return mapOf(
            "playing" to playing,
            "positionMs" to position,
            "durationMs" to duration,
            "completed" to finished
        )
    }

    /** Async MediaStore scan; the callback is invoked on the platform main thread. */
    fun scan(onResult: (List<Map<String, Any?>>) -> Unit) {
        val context = appContext
        if (context == null) {
            onResult(emptyList())
            return
        }
        io.execute {
            var songs = query(context, musicOnly = true)
            if (songs.isEmpty()) {
                songs = query(context, musicOnly = false)
            }
            val payload = songs
            main.post { onResult(payload) }
        }
    }

    private fun query(context: Context, musicOnly: Boolean): List<Map<String, Any?>> {
        val out = ArrayList<Map<String, Any?>>()
        val collection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
        } else {
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        }
        val projection = arrayOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.ALBUM_ID,
            MediaStore.Audio.Media.DURATION
        )
        val filter = if (musicOnly) {
            "(${MediaStore.Audio.Media.IS_MUSIC} != 0 OR ${MediaStore.Audio.Media.IS_PODCAST} != 0)"
        } else {
            "1"
        }
        val selection = "$filter AND ${MediaStore.Audio.Media.DURATION} > 15000"
        val sort = "${MediaStore.Audio.Media.TITLE} COLLATE NOCASE ASC"

        try {
            context.contentResolver.query(collection, projection, selection, null, sort)?.use { cursor ->
                val idColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
                val titleColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
                val artistColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
                val albumColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM)
                val albumIdColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM_ID)
                val durationColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)

                val artCache = HashMap<Long, String?>()

                while (cursor.moveToNext()) {
                    val id = cursor.getLong(idColumn)
                    val albumId = cursor.getLong(albumIdColumn)
                    val trackUri = ContentUris.withAppendedId(collection, id).toString()
                    val artPath = if (artCache.containsKey(albumId)) {
                        artCache[albumId]
                    } else {
                        val resolved = albumArt(context, albumId, trackUri)
                        artCache[albumId] = resolved
                        resolved
                    }
                    out.add(
                        mapOf(
                            "id" to id.toString(),
                            "title" to (cursor.getString(titleColumn) ?: "Unknown title"),
                            "artist" to (cursor.getString(artistColumn) ?: "Unknown artist"),
                            "album" to (cursor.getString(albumColumn) ?: "Unknown album"),
                            "albumId" to albumId.toString(),
                            "durationMs" to cursor.getLong(durationColumn),
                            "uri" to trackUri,
                            "artPath" to artPath
                        )
                    )
                }
            }
        } catch (_: Throwable) {
            // Permission revoked mid-scan or provider unavailable.
        }
        return out
    }

    /**
     * Resolves cover art once per album into the cache directory.
     * API 29+ uses the media thumbnail API; older devices fall back to the
     * legacy album-art provider, then to embedded tags.
     */
    private fun albumArt(context: Context, albumId: Long, trackUri: String): String? {
        val dir = File(context.cacheDir, "albumart")
        if (!dir.exists() && !dir.mkdirs()) return null
        val file = File(dir, "$albumId.jpg")
        if (file.exists() && file.length() > 512) return file.absolutePath

        var bitmap: Bitmap? = null
        if (albumId > 0 && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                val albumUri = ContentUris.withAppendedId(
                    MediaStore.Audio.Albums.EXTERNAL_CONTENT_URI,
                    albumId
                )
                bitmap = context.contentResolver.loadThumbnail(albumUri, Size(ART_SIZE, ART_SIZE), null)
            } catch (_: Throwable) {
                bitmap = null
            }
        }
        if (bitmap == null && albumId > 0) {
            try {
                val legacyUri = ContentUris.withAppendedId(
                    Uri.parse("content://media/external/audio/albumart"),
                    albumId
                )
                context.contentResolver.openInputStream(legacyUri)?.use { stream ->
                    bitmap = BitmapFactory.decodeStream(stream)
                }
            } catch (_: Throwable) {
                bitmap = null
            }
        }
        if (bitmap == null) {
            bitmap = embeddedArt(context, trackUri)
        }
        val cover = bitmap ?: return null
        return try {
            FileOutputStream(file).use { stream ->
                cover.compress(Bitmap.CompressFormat.JPEG, 88, stream)
            }
            file.absolutePath
        } catch (_: Throwable) {
            null
        }
    }

    private fun embeddedArt(context: Context, trackUri: String): Bitmap? {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(context, Uri.parse(trackUri))
            val bytes = retriever.embeddedPicture ?: return null
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
        } catch (_: Throwable) {
            null
        } finally {
            try {
                retriever.release()
            } catch (_: Throwable) {
            }
        }
    }
}
