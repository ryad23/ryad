package com.ryad23.travel_color_map

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.InputStream
import java.io.OutputStream
import kotlin.concurrent.thread

/** 백업 파일을 휴대폰의 파일 창으로 저장하고 연다. 저장소 권한은 필요 없다. */
class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    private var source: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "travel_color_map/files")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "save" -> {
                        source = call.argument<String>("path")
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            .setType(call.argument<String>("mime") ?: "application/octet-stream")
                            .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                        ask(intent, SAVE, result)
                    }
                    "open" -> {
                        // 메신저나 드라이브를 거친 zip은 종류가 다르게 적히기도 해서 모든 파일을 보여 준다.
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            .setType("*/*")
                        ask(intent, OPEN, result)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun ask(intent: Intent, code: Int, result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", null, null)
            return
        }
        pending = result
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, code)
        } catch (e: ActivityNotFoundException) {
            pending = null
            result.error("no_app", null, null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != SAVE && requestCode != OPEN) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pending ?: return
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(if (requestCode == SAVE) false else null)
            return
        }
        thread {
            try {
                val done: Any = if (requestCode == SAVE) save(uri) else open(uri)
                runOnUiThread { result.success(done) }
            } catch (e: Exception) {
                runOnUiThread { result.error("io", e.message, null) }
            }
        }
    }

    private fun save(uri: Uri): Boolean {
        val out = contentResolver.openOutputStream(uri, "w") ?: throw IllegalStateException("no stream")
        out.use { o -> File(source!!).inputStream().use { i -> copy(i, o) } }
        return true
    }

    private fun open(uri: Uri): String {
        val to = File(cacheDir, "restore.zip")
        val input = contentResolver.openInputStream(uri) ?: throw IllegalStateException("no stream")
        input.use { i -> to.outputStream().use { o -> copy(i, o) } }
        return to.path
    }

    private fun copy(i: InputStream, o: OutputStream) {
        i.copyTo(o, 256 * 1024)
        o.flush()
    }

    private companion object {
        const val SAVE = 7301
        const val OPEN = 7302
    }
}
