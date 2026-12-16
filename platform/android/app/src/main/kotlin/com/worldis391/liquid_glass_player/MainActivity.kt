package com.worldis391.liquid_glass_player

import android.Manifest
import android.app.Dialog
import android.graphics.Color
import android.view.ViewGroup
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Button
import android.widget.LinearLayout
import org.json.JSONArray
import org.json.JSONObject
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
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
import io.flutter.plugin.common.EventChannel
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
        const val PICK_AUDIO = 1145
    }

    private var playlistDialog: Dialog? = null
    private var playlistWeb: WebView? = null
    private val playlistPrefs by lazy { getSharedPreferences("youtube_library", MODE_PRIVATE) }

    private var pendingImport: MethodChannel.Result? = null
    private var pendingPermission: MethodChannel.Result? = null
    private var motionSink: EventChannel.EventSink? = null
    private var sensorManager: SensorManager? = null
    private var accelerometer: Sensor? = null

    private val motionListener = object : SensorEventListener {
        override fun onSensorChanged(event: SensorEvent) {
            val x = (-event.values[0] / 9.81f).coerceIn(-1f, 1f)
            val y = (-event.values[1] / 9.81f).coerceIn(-1f, 1f)
            motionSink?.success(mapOf("x" to x, "y" to y))
        }

        override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit
    }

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
                    "importAudioFiles" -> pickAudio(result)
                    "readYouTubeLibrary" -> result.success(playlistPrefs.getString("library.v1", null))
                    "writeYouTubeLibrary" -> {
                        val value = call.arguments as? String
                        if (value == null || value.toByteArray().size > 2_000_000) {
                            result.error("save_library", "Cannot save this playlist library.", null)
                        } else {
                            playlistPrefs.edit().putString("library.v1", value).apply()
                            result.success(true)
                        }
                    }
                    "openBraveStore" -> {
                        result.success(runCatching {
                            startActivity(Intent(Intent.ACTION_VIEW,Uri.parse(
                                "https://play.google.com/store/apps/details?id=com.brave.browser")))
                            true
                        }.getOrDefault(false))
                    }
                    "openYouTube" -> {
                        val args = call.arguments as? Map<*, *>
                        val url = args?.get("url") as? String ?: ""
                        if (args?.get("useBrave") == true) {
                            result.success(openBrave(Uri.parse(url)))
                            return@setMethodCallHandler
                        }
                        val queue = (args?.get("queue") as? List<*>)?.filterIsInstance<String>().orEmpty()
                        val embedded = args?.get("website") != true &&
                            runCatching { showPlaylist(url, queue) }.getOrDefault(false)
                        result.success(embedded || openYouTube(url))
                    }
                    "scanSongs" -> MusicEngine.scan { songs -> result.success(songs) }
                    else -> {
                        if (!MusicEngine.handle(call.method, call.arguments, result)) {
                            result.notImplemented()
                        }
                    }
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.worldis391/motion")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    motionSink = events
                    sensorManager = getSystemService(Context.SENSOR_SERVICE) as? SensorManager
                    accelerometer = sensorManager?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
                    accelerometer?.let {
                        sensorManager?.registerListener(motionListener, it, SensorManager.SENSOR_DELAY_GAME)
                    }
                }

                override fun onCancel(arguments: Any?) {
                    sensorManager?.unregisterListener(motionListener)
                    motionSink = null
                }
            })
    }

    private fun openBrave(uri: Uri): Boolean {
        if (uri.scheme != "https" || uri.authority != "www.youtube.com" ||
            uri.path !in setOf("/watch", "/playlist")) return false
        return runCatching {
            startActivity(Intent(Intent.ACTION_VIEW, uri).setPackage("com.brave.browser"))
            true
        }.getOrDefault(false)
    }

    @android.annotation.SuppressLint("SetJavaScriptEnabled")
    private fun showPlaylist(url: String, queue: List<String>): Boolean {
        val uri = Uri.parse(url)
        if (uri.scheme != "https" || uri.authority != "www.youtube.com" ||
            uri.path !in setOf("/playlist", "/watch")) return false
        val list = uri.getQueryParameter("list")
        val video = uri.getQueryParameter("v")
        val validId = Regex("[a-zA-Z0-9_-]{11}")
        if (video != null && !validId.matches(video)) return false
        if (list != null) {
            if (list == "LL" || list == "WL" || !Regex("[a-zA-Z0-9_-]{2,128}").matches(list)) return false
        } else if (video == null || !queue.contains(video) || !queue.all { validId.matches(it) }) return false

        val origin = "https://$packageName"
        val vars = JSONObject().put("origin", origin).put("autoplay", 1)
            .put("controls", 1).put("playsinline", 1)
        if (list != null) {
            vars.put("listType", "playlist").put("list", list)
            uri.getQueryParameter("index")?.toIntOrNull()?.takeIf { it in 1..999999 }
                ?.let { vars.put("index", it - 1) }
            val stamp = uri.getQueryParameter("t")?.take(18).orEmpty()
            val seconds = Regex("([0-9]+)([hms]?)").findAll(stamp).sumOf {
                val n = it.groupValues[1].toLongOrNull()?.coerceAtMost(604800) ?: 0L
                n * when (it.groupValues[2]) { "h" -> 3600; "m" -> 60; else -> 1 }
            }
            vars.put("start", seconds.coerceAtMost(604800))
        }
        val options = JSONObject().put("width","100%").put("height","100%").put("playerVars",vars)
        if (video != null) options.put("videoId", video)
        if (list == null) options.put("queue", JSONArray(queue))
        val html = assets.open("flutter_assets/assets/youtube_player.html").bufferedReader().use {
            it.readText().replace("__PLAYER_OPTIONS__", options.toString())
        }
        playlistDialog?.dismiss()
        val dialog = Dialog(this, android.R.style.Theme_Material_NoActionBar)
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.rgb(19, 12, 39))
            if (Build.VERSION.SDK_INT >= 35) {
                setOnApplyWindowInsetsListener { view, insets ->
                    val bars = insets.getInsets(android.view.WindowInsets.Type.systemBars() or
                        android.view.WindowInsets.Type.displayCutout())
                    view.setPadding(bars.left, bars.top, bars.right, bars.bottom)
                    insets
                }
            }
        }
        val bar = LinearLayout(this)
        fun website() {
            if (!dialog.isShowing) return
            dialog.dismiss()
            openYouTube(url)
        }
        fun addButton(label: String, action: () -> Unit) {
            val button = Button(this).apply {
                text = label
                isAllCaps = false
                setTextColor(Color.WHITE)
                setBackgroundColor(Color.TRANSPARENT)
                setOnClickListener { action() }
            }
            bar.addView(button, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
        }
        addButton("Done") { dialog.dismiss() }
        addButton("YouTube") { website() }
        val web = WebView(this).apply {
            setBackgroundColor(Color.rgb(19, 12, 39))
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            settings.mediaPlaybackRequiresUserGesture = false
            settings.allowFileAccess = false
            settings.allowContentAccess = false
            webViewClient = object : WebViewClient() {
                override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                    if (!request.isForMainFrame) return false
                    val message = request.url
                    if (message.scheme == "liquid-player" && message.host == "screen-off") {
                        val id = message.getQueryParameter("v") ?: video
                        val link = if (id != null && validId.matches(id) &&
                            (list != null || id == video || id in queue)) {
                            val target = Uri.parse("https://www.youtube.com/watch").buildUpon()
                                .appendQueryParameter("v", id)
                            if (list != null) {
                                target.appendQueryParameter("list", list)
                                message.getQueryParameter("index")?.toIntOrNull()?.takeIf { it in 1..999999 }
                                    ?.let { target.appendQueryParameter("index", it.toString()) }
                            }
                            message.getQueryParameter("t")?.toIntOrNull()?.takeIf { it in 1..604800 }
                                ?.let { target.appendQueryParameter("t", it.toString()) }
                            target.build()
                        } else uri
                        view.post {
                            if (dialog.isShowing) {
                                if (openBrave(link)) dialog.dismiss() else view.evaluateJavascript("noBrave()", null)
                            }
                        }
                        return true
                    }
                    if (request.url.scheme == "liquid-player" || request.hasGesture()) {
                        view.post { website() }
                        return true
                    }
                    return request.url.scheme != "https"
                }
            }
        }
        layout.addView(bar)
        layout.addView(web, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))
        dialog.setContentView(layout)
        dialog.setOnDismissListener {
            layout.removeView(web)
            web.stopLoading()
            web.destroy()
            if (playlistDialog === dialog) {
                playlistDialog = null
                playlistWeb = null
            }
        }
        dialog.show()
        playlistDialog = dialog
        playlistWeb = web
        web.loadDataWithBaseURL("$origin/",html,"text/html","UTF-8",null)
        return true
    }

    override fun onPause() {
        playlistWeb?.onPause()
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        playlistWeb?.onResume()
    }

    override fun onDestroy() {
        playlistDialog?.dismiss()
        super.onDestroy()
    }

    private fun openYouTube(url: String): Boolean {
        val uri = Uri.parse(url)
        val registration = url == "https://accounts.google.com/SignUp?continue=https%3A%2F%2Fwww.youtube.com%2F"
        if (uri.scheme != "https" || (uri.authority != "www.youtube.com" && !registration)) return false
        val targets = if (registration || uri.path == "/signin") listOf(null) else listOf("com.google.android.youtube", null)
        for (target in targets) {
            try {
                startActivity(Intent(Intent.ACTION_VIEW, uri).setPackage(target))
                return true
            } catch (_: android.content.ActivityNotFoundException) {
                // A browser can handle the link if YouTube is absent.
            } catch (_: SecurityException) {
                // Some device profiles restrict specific packages.
            }
        }
        return false
    }

    private fun pickAudio(result: MethodChannel.Result) {
        if (pendingImport != null) {
            result.error("import_busy", "The file picker is already open.", null)
            return
        }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "audio/*"
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        pendingImport = result
        try {
            startActivityForResult(intent, PICK_AUDIO)
        } catch (error: RuntimeException) {
            pendingImport = null
            result.error("picker_unavailable", "Could not open the audio picker.", error.message)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != PICK_AUDIO) return
        val result = pendingImport ?: return
        pendingImport = null
        val uris = linkedSetOf<Uri>()
        if (resultCode == RESULT_OK) {
            data?.data?.let { uris.add(it) }
            data?.clipData?.let { clips ->
                for (i in 0 until clips.itemCount) clips.getItemAt(i).uri?.let { uris.add(it) }
            }
        }
        MusicEngine.importFiles(uris, result)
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

    fun importFiles(uris: Set<Uri>, result: MethodChannel.Result) {
        val context = appContext
        if (context == null || uris.isEmpty()) {
            result.success(emptyList<Any>())
            return
        }
        io.execute {
            val songs = uris.mapNotNull { uri ->
                val reader = MediaMetadataRetriever()
                try {
                    reader.setDataSource(context, uri)
                    fun field(key: Int) = reader.extractMetadata(key)?.trim()?.takeIf { it.isNotEmpty() }
                    val duration = field(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull()
                        ?: return@mapNotNull null
                    val name = context.contentResolver.query(
                        uri, arrayOf(android.provider.OpenableColumns.DISPLAY_NAME), null, null, null
                    )?.use { if (it.moveToFirst()) it.getString(0) else null }
                    val artist = field(MediaMetadataRetriever.METADATA_KEY_ARTIST) ?: "Unknown artist"
                    val album = field(MediaMetadataRetriever.METADATA_KEY_ALBUM) ?: "Files"
                    val artPath = runCatching {
                        reader.embeddedPicture?.let { bytes ->
                            File(context.cacheDir, "cover-" + uri.hashCode() + ".jpg").apply {
                                writeBytes(bytes)
                            }.absolutePath
                        }
                    }.getOrNull()
                    val mediaUri = if (Build.VERSION.SDK_INT >= 29) {
                        runCatching { MediaStore.getMediaUri(context, uri) }.getOrNull()
                    } else null
                    mapOf(
                        "id" to (mediaUri?.lastPathSegment ?: uri.toString()),
                        "uri" to uri.toString(),
                        "title" to (field(MediaMetadataRetriever.METADATA_KEY_TITLE)
                            ?: name?.substringBeforeLast('.') ?: "Audio"),
                        "artist" to artist, "album" to album,
                        "albumId" to "files:$album|$artist",
                        "durationMs" to duration, "artPath" to artPath
                    )
                } catch (_: Exception) {
                    null
                } finally {
                    runCatching { reader.release() }
                }
            }
            main.post {
                if (songs.isEmpty()) result.error("import_failed", "No readable audio files.", null)
                else result.success(songs)
            }
        }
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
