package com.tameplayer.tame_player

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object { @Volatile var inFront = false }

    override fun onResume() {
        super.onResume()
        inFront = true
    }

    override fun onPause() {
        inFront = false
        super.onPause()
    }

    private fun backOn(): Boolean {
        val on = android.provider.Settings.Secure.getString(contentResolver, "enabled_accessibility_services") ?: ""
        return on.split(":").any { it.startsWith("$packageName/") }
    }

    private val listenCode = 7301
    private val micCode = 7302
    private var heard: MethodChannel.Result? = null
    private var prompt = ""
    private var recognizer: SpeechRecognizer? = null
    private val work = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tame/tv").setMethodCallHandler { call, result ->
            when (call.method) {
                "apps" -> background(result) { installedApps() }
                "picture" -> background(result) { picture(call.arguments as String) }
                "open" -> result.success(openApp(call.arguments as String))
                "store" -> result.success(openStore(call.arguments as String))
                "maker" -> result.success(android.os.Build.MANUFACTURER + " " + android.os.Build.MODEL)
                "backOn" -> result.success(backOn())
                "backSettings" -> result.success(start(Intent(android.provider.Settings.ACTION_ACCESSIBILITY_SETTINGS)))
                "cacheDir" -> result.success(cacheDir.path)
                "mayInstall" -> result.success(mayInstall())
                "install" -> result.success(install(call.arguments as String))
                "saveBackup" -> background(result) { saveBackup(call.arguments as String) }
                "readBackup" -> readBackup(result)
                "lastCrash" -> background(result) { lastCrash() }
                "canListen" -> result.success(listenIntent("").resolveActivity(packageManager) != null || SpeechRecognizer.isRecognitionAvailable(this))
                "listen" -> listen(call.arguments as? String ?: "", result)
                else -> result.notImplemented()
            }
        }
    }

    private fun background(result: MethodChannel.Result, job: () -> Any?) {
        work.execute {
            val r = try { job() } catch (e: Exception) { null }
            runOnUiThread { result.success(r) }
        }
    }

    // ---- updates: Android lets an app install a new version of itself once you've said it may

    private fun mayInstall(): Boolean {
        if (android.os.Build.VERSION.SDK_INT < 26 || packageManager.canRequestPackageInstalls()) return true
        val s = android.provider.Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES
        if (!start(Intent(s, Uri.parse("package:$packageName")))) start(Intent(android.provider.Settings.ACTION_SECURITY_SETTINGS))
        return false
    }

    private fun install(path: String): Boolean {
        val uri = androidx.core.content.FileProvider.getUriForFile(this, "$packageName.files", java.io.File(path))
        return start(Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
    }

    // ---- backup

    private val backupName = "Tame Player backup.json"
    private val pickCode = 7303
    private var picking: MethodChannel.Result? = null

    private fun saveBackup(text: String): String {
        val f = java.io.File(filesDir, backupName)
        f.writeText(text)
        if (android.os.Build.VERSION.SDK_INT >= 29) try {
            val where = android.provider.MediaStore.Downloads.EXTERNAL_CONTENT_URI
            contentResolver.delete(where, "_display_name=?", arrayOf(backupName))
            val v = android.content.ContentValues()
            v.put("_display_name", backupName)
            v.put("mime_type", "application/json")
            contentResolver.insert(where, v)?.let { u -> contentResolver.openOutputStream(u)?.use { it.write(text.toByteArray()) } }
        } catch (e: Exception) { }
        return f.path
    }

    /** The one saved here; on a fresh install, one you pick from Downloads. */
    private fun readBackup(result: MethodChannel.Result) {
        val f = java.io.File(filesDir, backupName)
        if (f.exists()) return result.success(f.readText())
        picking?.success(null)
        picking = result
        try {
            startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*"), pickCode)
        } catch (e: Exception) {
            picking = null
            result.success(null)
        }
    }

    /** The last few times the app closed by itself, the newest first, and what Android says about them. */
    private fun lastCrash(): List<Map<String, Any?>> {
        if (android.os.Build.VERSION.SDK_INT < 30) return emptyList()
        val am = getSystemService(ACTIVITY_SERVICE) as android.app.ActivityManager
        val bad = mapOf(
            android.app.ApplicationExitInfo.REASON_CRASH to "app",
            android.app.ApplicationExitInfo.REASON_CRASH_NATIVE to "video",
            android.app.ApplicationExitInfo.REASON_ANR to "froze",
            android.app.ApplicationExitInfo.REASON_LOW_MEMORY to "memory",
            android.app.ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE to "power",
        )
        // running out of memory while it's in the background is normal, so only what happened on screen counts
        val list = am.getHistoricalProcessExitReasons(packageName, 0, 16).filter {
            bad.containsKey(it.reason) && it.importance <= android.app.ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND_SERVICE
        }.take(5)
        val day = java.text.SimpleDateFormat("MMM d, h:mm a", java.util.Locale.US)
        return list.mapIndexed { i, e ->
            mapOf(
                "when" to day.format(java.util.Date(e.timestamp)),
                "why" to bad[e.reason],
                "code" to "Android ${android.os.Build.VERSION.RELEASE}, signal ${e.status}, ${e.rss / 1024} MB",
                "trace" to if (i == 0) trace(e) else null,
            )
        }
    }

    /** The names of the parts that were running when it stopped. Nothing else is taken out: no addresses, no channel names. */
    private fun trace(e: android.app.ApplicationExitInfo): String? = try {
        if (e.reason == android.app.ApplicationExitInfo.REASON_CRASH_NATIVE && android.os.Build.VERSION.SDK_INT >= 31)
            e.traceInputStream?.use { Tombstone(it.readBytes()).short() }
        else null
    } catch (x: Throwable) { null }

    // ---- other apps

    private fun installedApps(): List<Map<String, String>> {
        val out = LinkedHashMap<String, Map<String, String>>()
        for (cat in listOf(Intent.CATEGORY_LEANBACK_LAUNCHER, Intent.CATEGORY_LAUNCHER)) {
            for (r in packageManager.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(cat), 0)) {
                val pkg = r.activityInfo.packageName
                if (pkg != packageName && !out.containsKey(pkg)) {
                    out[pkg] = mapOf("pkg" to pkg, "label" to r.activityInfo.applicationInfo.loadLabel(packageManager).toString())
                }
            }
        }
        return out.values.toList()
    }

    private fun launchIntent(pkg: String): Intent? =
        packageManager.getLeanbackLaunchIntentForPackage(pkg) ?: packageManager.getLaunchIntentForPackage(pkg)

    private fun picture(pkg: String): ByteArray? {
        val pm = packageManager
        val intent = launchIntent(pkg)
        val d: Drawable = (intent?.let { try { pm.getActivityBanner(it) } catch (e: Exception) { null } })
            ?: pm.getApplicationBanner(pkg) ?: pm.getApplicationIcon(pkg)
        val w0 = if (d.intrinsicWidth > 0) d.intrinsicWidth else 192
        val h0 = if (d.intrinsicHeight > 0) d.intrinsicHeight else 192
        val k = 640f / maxOf(w0, h0)
        val w = (w0 * k).toInt().coerceAtLeast(1)
        val h = (h0 * k).toInt().coerceAtLeast(1)
        val b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        d.setBounds(0, 0, w, h)
        d.draw(Canvas(b))
        val o = ByteArrayOutputStream()
        b.compress(Bitmap.CompressFormat.PNG, 100, o)
        b.recycle()
        return o.toByteArray()
    }

    private fun start(i: Intent): Boolean = try {
        startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); true
    } catch (e: Exception) { false }

    private fun openApp(pkg: String): Boolean = launchIntent(pkg)?.let { start(it) } ?: false

    private fun openStore(pkg: String): Boolean =
        start(Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$pkg"))) ||
            start(Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=$pkg")))

    // ---- voice search

    private fun listenIntent(p: String) = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
        .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
        .putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
        .putExtra(RecognizerIntent.EXTRA_PROMPT, p)

    private fun listen(p: String, result: MethodChannel.Result) {
        done(null) // only one at a time
        heard = result
        prompt = p
        // the box's own listening screen first; it brings its own microphone permission
        try {
            startActivityForResult(listenIntent(p), listenCode)
            return
        } catch (e: Exception) { }
        if (!SpeechRecognizer.isRecognitionAvailable(this)) return done(null)
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) direct()
        else requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), micCode)
    }

    private fun direct() {
        val r = SpeechRecognizer.createSpeechRecognizer(this)
        recognizer = r
        r.setRecognitionListener(object : RecognitionListener {
            override fun onResults(b: Bundle?) = done(b?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull())
            override fun onError(e: Int) = done(null)
            override fun onReadyForSpeech(b: Bundle?) {}
            override fun onBeginningOfSpeech() {}
            override fun onRmsChanged(v: Float) {}
            override fun onBufferReceived(b: ByteArray?) {}
            override fun onEndOfSpeech() {}
            override fun onPartialResults(b: Bundle?) {}
            override fun onEvent(t: Int, b: Bundle?) {}
        })
        r.startListening(listenIntent(prompt))
    }

    private fun done(text: String?) {
        heard?.success(text)
        heard = null
        recognizer?.destroy()
        recognizer = null
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, grants: IntArray) {
        super.onRequestPermissionsResult(code, permissions, grants)
        if (code == micCode) {
            if (grants.firstOrNull() == PackageManager.PERMISSION_GRANTED) direct() else done(null)
        }
    }

    override fun onActivityResult(code: Int, res: Int, data: Intent?) {
        super.onActivityResult(code, res, data)
        if (code == pickCode) {
            val text = try { data?.data?.let { u -> contentResolver.openInputStream(u)?.use { it.readBytes().toString(Charsets.UTF_8) } } } catch (e: Exception) { null }
            picking?.success(text)
            picking = null
        }
        if (code == listenCode) {
            done(if (res == Activity.RESULT_OK) data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull() else null)
        }
    }
}
