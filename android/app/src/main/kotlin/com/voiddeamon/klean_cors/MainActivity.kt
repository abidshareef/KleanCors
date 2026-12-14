package com.voiddeamon.klean_cors

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    companion object {
        private const val SHARE_CHANNEL = "com.voiddeamon.klean_cors/share"
    }

    private var shareChannel: MethodChannel? = null
    private var pendingSharedContent: Map<String, String?>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        pendingSharedContent = extractSharedContent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInitialSharedContent" -> {
                        val payload = pendingSharedContent
                        pendingSharedContent = null
                        result.success(payload)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val payload = extractSharedContent(intent) ?: return
        val channel = shareChannel
        if (channel != null) {
            channel.invokeMethod("onSharedContent", payload)
        } else {
            pendingSharedContent = payload
        }
    }

    private fun extractSharedContent(intent: Intent?): Map<String, String?>? {
        if (intent == null) return null

        return when (intent.action) {
            Intent.ACTION_SEND -> {
                val text = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim()?.takeIf { it.isNotEmpty() }
                val streamUri = readStreamUri(intent)
                val imagePath = streamUri?.let { copyUriToCache(it) }
                if (text == null && imagePath == null) {
                    null
                } else {
                    mapOf("text" to text, "imagePath" to imagePath)
                }
            }
            Intent.ACTION_PROCESS_TEXT -> {
                val text = intent.getCharSequenceExtra(Intent.EXTRA_PROCESS_TEXT)
                    ?.toString()
                    ?.trim()
                    ?.takeIf { it.isNotEmpty() }
                if (text == null) null else mapOf("text" to text, "imagePath" to null)
            }
            else -> null
        }
    }

    private fun readStreamUri(intent: Intent): Uri? {
        val parcelableUri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
        }
        if (parcelableUri != null) return parcelableUri

        val clipData = intent.clipData
        if (clipData != null && clipData.itemCount > 0) {
            return clipData.getItemAt(0).uri
        }
        return null
    }

    private fun copyUriToCache(uri: Uri): String? {
        if (uri.scheme != "content" && uri.scheme != "file") {
            return null
        }

        return try {
            val mimeType = if (uri.scheme == "content") {
                contentResolver.getType(uri)
            } else {
                uri.lastPathSegment?.lowercase()
            }
            val extension = when {
                mimeType?.contains("png") == true -> "png"
                mimeType?.contains("webp") == true -> "webp"
                mimeType?.contains("gif") == true -> "gif"
                else -> "jpg"
            }
            val targetDir = File(cacheDir, "shared_images").apply { mkdirs() }
            val targetFile = File(targetDir, "shared_${System.currentTimeMillis()}.$extension")
            val inputStream = if (uri.scheme == "file") {
                val sourcePath = uri.path ?: return null
                val sourceFile = File(sourcePath)
                if (!sourceFile.exists() || !sourceFile.isFile) return null
                sourceFile.inputStream()
            } else {
                contentResolver.openInputStream(uri) ?: return null
            }
            inputStream.use { input ->
                FileOutputStream(targetFile).use { output ->
                    input.copyTo(output)
                }
            }
            targetFile.absolutePath
        } catch (_: Exception) {
            null
        }
    }
}
