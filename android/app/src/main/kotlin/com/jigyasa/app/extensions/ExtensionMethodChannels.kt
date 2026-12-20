package com.jigyasa.app.extensions

import android.content.Context
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

internal class ExtensionMethodChannels(
    context: Context,
    messenger: io.flutter.plugin.common.BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val host = ExtensionHostController(context.applicationContext)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val ready = CompletableDeferred<Unit>()
    private var eventJob: kotlinx.coroutines.Job? = null
    private var eventSink: EventChannel.EventSink? = null

    init {
        MethodChannel(messenger, "com.jigyasa.app/extensions").setMethodCallHandler(this)
        EventChannel(messenger, "com.jigyasa.app/extensions/events").setStreamHandler(this)
        scope.launch(Dispatchers.IO) {
            runCatching { host.initialize() }
                .onFailure { android.util.Log.w("VoyagerExtensions", "Initial extension refresh failed", it) }
            ready.complete(Unit)
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val arguments = call.arguments as? Map<String, Any?> ?: emptyMap()
        scope.launch {
            try {
                ready.await()
                val value = host.dispatch(call.method, arguments)
                result.success(value)
            } catch (error: Exception) {
                result.error("extension_error", error.message ?: "Extension operation failed", null)
            }
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        eventJob?.cancel()
        eventJob = scope.launch {
            ready.await()
            host.state.collect { eventSink?.success(it) }
        }
    }

    override fun onCancel(arguments: Any?) {
        eventJob?.cancel()
        eventJob = null
        eventSink = null
    }

    fun dispose() {
        eventJob?.cancel()
        scope.cancel()
    }
}
