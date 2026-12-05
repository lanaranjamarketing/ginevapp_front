package com.example.gievapp_front

import android.Manifest
import android.content.pm.PackageManager
import android.media.MediaRecorder
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val channelName = "com.example.gievapp_front/audio_recorder"
    private var recorder: MediaRecorder? = null
    private var currentPath: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasPermission" -> {
                        val granted = ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.RECORD_AUDIO
                        ) == PackageManager.PERMISSION_GRANTED
                        if (!granted) {
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.RECORD_AUDIO),
                                1001
                            )
                        }
                        result.success(granted)
                    }

                    "start" -> {
                        try {
                            stopAndReleaseRecorder()
                            val pathArg = call.argument<String>("path")
                            val fieldKey = call.argument<String>("fieldKey") ?: "audio"
                            val safeKey = fieldKey.replace(Regex("[^a-zA-Z0-9_-]"), "_")

                            val outFile = if (!pathArg.isNullOrBlank()) {
                                File(pathArg)
                            } else {
                                val dir = File(filesDir, "ginevapp_offline/audios_voz")
                                dir.mkdirs()
                                File(dir, "voz_${safeKey}_${System.currentTimeMillis()}.m4a")
                            }
                            outFile.parentFile?.mkdirs()

                            val mr = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                MediaRecorder(this)
                            } else {
                                @Suppress("DEPRECATION")
                                MediaRecorder()
                            }

                            mr.apply {
                                setAudioSource(MediaRecorder.AudioSource.MIC)
                                setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
                                setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
                                setAudioEncodingBitRate(96000)
                                setAudioSamplingRate(44100)
                                setOutputFile(outFile.absolutePath)
                                prepare()
                                start()
                            }

                            recorder = mr
                            currentPath = outFile.absolutePath
                            result.success(currentPath)
                        } catch (e: Exception) {
                            stopAndReleaseRecorder()
                            result.error(
                                "RECORD_START_ERROR",
                                e.message ?: "Error al iniciar MediaRecorder",
                                null
                            )
                        }
                    }

                    "stop" -> {
                        try {
                            val savedPath = currentPath
                            recorder?.apply {
                                stop()
                                reset()
                                release()
                            }
                            recorder = null
                            currentPath = null
                            result.success(savedPath)
                        } catch (e: Exception) {
                            stopAndReleaseRecorder()
                            result.error(
                                "RECORD_STOP_ERROR",
                                e.message ?: "Error al detener MediaRecorder",
                                null
                            )
                        }
                    }

                    "dispose" -> {
                        stopAndReleaseRecorder()
                        result.success(null)
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun stopAndReleaseRecorder() {
        try {
            recorder?.reset()
            recorder?.release()
        } catch (_: Exception) {
        } finally {
            recorder = null
            currentPath = null
        }
    }

    override fun onDestroy() {
        stopAndReleaseRecorder()
        super.onDestroy()
    }
}