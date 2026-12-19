package com.jigyasa.app

import android.content.ActivityNotFoundException
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val mapsIntentChannel = "voyager/google_maps_intent"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, mapsIntentChannel)
            .setMethodCallHandler { call, result ->
                if (call.method != "openMapsIntent") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }

                val rawUrl = call.arguments as? String
                if (rawUrl == null) {
                    result.error("invalid_url", "Expected an intent URL string", null)
                    return@setMethodCallHandler
                }

                try {
                    val intent = Intent.parseUri(rawUrl, Intent.URI_INTENT_SCHEME)
                    val fallback = intent.getStringExtra("browser_fallback_url")
                    if (intent.resolveActivity(packageManager) != null) {
                        try {
                            startActivity(intent)
                            result.success(null)
                        } catch (_: ActivityNotFoundException) {
                            result.success(fallback ?: intent.dataString ?: httpsFallback(rawUrl))
                        }
                    } else {
                        result.success(fallback ?: intent.dataString ?: httpsFallback(rawUrl))
                    }
                } catch (_: Exception) {
                    result.success(httpsFallback(rawUrl))
                }
            }
    }

    private fun httpsFallback(url: String): String? {
        val target = url.substringBefore("#Intent;")
        return if (target.startsWith("intent://")) {
            target.replaceFirst("intent://", "https://")
        } else {
            null
        }
    }
}
