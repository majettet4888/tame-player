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

    /** The last time the app closed by itself, and what Android says about it. */
    private fun lastCrash(): String? {
        if (android.os.Build.VERSION.SDK_INT < 30) return null
        val am = getSystemService(ACTIVITY_SERVICE) as android.app.ActivityManager
        val bad = mapOf(
            android.app.ApplicationExitInfo.REASON_CRASH to "app error",
            android.app.ApplicationExitInfo.REASON_CRASH_NATIVE to "video error",
            android.app.ApplicationExitInfo.REASON_ANR to "froze",
            android.app.ApplicationExitInfo.REASON_LOW_MEMORY to "box ran out of memory",
            android.app.ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE to "used too much power",
        )
        // running out of memory while it's in the background is normal, so only what happened on screen counts
        val e = am.getHistoricalProcessExitReasons(packageName, 0, 12).firstOrNull {
            bad.containsKey(it.reason) && it.importance <= android.app.ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND_SERVICE
        } ?: return null
        val t = java.text.SimpleDateFormat("MMM d, h:mm a", java.util.Locale.US).format(java.util.Date(e.timestamp))
        return t + ": " + bad[e.reason] + (if (e.status != 0) " " + e.status else "")
    }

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
        if (code == listenCode) {
            done(if (res == Activity.RESULT_OK) data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull() else null)
        }
    }
}
