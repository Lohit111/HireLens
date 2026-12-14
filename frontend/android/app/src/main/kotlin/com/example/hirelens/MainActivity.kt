package com.example.hirelens

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import android.os.Build
import java.io.File

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.hirelens/file_picker"
    private var pendingResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickPdfFile" -> {
                        pendingResult = result
                        pickPdfFile()
                    }
                    "getFileSize" -> {
                        val filePath = call.argument<String>("filePath")
                        if (filePath != null) {
                            try {
                                val file = File(filePath)
                                result.success(file.length().toInt())
                            } catch (e: Exception) {
                                result.error("ERROR", "Failed to get file size", e.message)
                            }
                        } else {
                            result.error("ERROR", "File path is null", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun pickPdfFile() {
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/pdf"
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        startActivityForResult(intent, PDF_PICKER_REQUEST_CODE)
    }

    override fun onActivityResult(
        requestCode: Int,
        resultCode: Int,
        data: Intent?
    ) {
        super.onActivityResult(requestCode, resultCode, data)

        if (requestCode == PDF_PICKER_REQUEST_CODE) {
            if (resultCode == RESULT_OK && data != null) {
                val uri: Uri? = data.data
                if (uri != null) {
                    val filePath = getPathFromUri(uri)
                    pendingResult?.success(filePath)
                } else {
                    pendingResult?.error("ERROR", "No file selected", null)
                }
            } else {
                pendingResult?.error("CANCELLED", "File picker cancelled", null)
            }
            pendingResult = null
        }
    }

    private fun getPathFromUri(uri: Uri): String? {
        return try {
            // Try to get the file name and create a path
            val fileName = getFileNameFromUri(uri)
            val cacheDir = cacheDir
            val outputFile = File(cacheDir, fileName ?: "resume.pdf")

            // Copy the file from URI to cache
            contentResolver.openInputStream(uri)?.use { input ->
                outputFile.outputStream().use { output ->
                    input.copyTo(output)
                }
            }

            outputFile.absolutePath
        } catch (e: Exception) {
            e.printStackTrace()
            null
        }
    }

    private fun getFileNameFromUri(uri: Uri): String? {
        return try {
            if (uri.scheme == "content") {
                val cursor = contentResolver.query(uri, null, null, null, null)
                cursor?.use {
                    val nameIndex = it.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    it.moveToFirst()
                    it.getString(nameIndex)
                }
            } else {
                uri.path?.split("/")?.last()
            }
        } catch (e: Exception) {
            null
        }
    }

    companion object {
        private const val PDF_PICKER_REQUEST_CODE = 100
    }
}
