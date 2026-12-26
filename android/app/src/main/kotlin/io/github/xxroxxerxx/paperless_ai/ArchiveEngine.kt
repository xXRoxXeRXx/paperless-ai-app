package io.github.xxroxxerxx.paperless_ai

import android.content.Context
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.os.OperationCanceledException
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** What was asked for is gone, or its Account signed out. */
internal class ArchiveNotFound : IOException("Not found")

/** Dart could not do it; [message] is for the user, when there is one. */
internal class ArchiveFailure(message: String?) : IOException(message)

/**
 * The headless Flutter engine that talks to the Instance for
 * [ArchiveDocumentsProvider]: Android may start the provider without the
 * app, and all requests stay in Dart (ADR 0003, ADR 0010). It starts with
 * the first [call] and is let go of after [IDLE_MILLIS] without one.
 *
 * Its Dart side is `documentsProviderMain` with `ArchiveChannel` in
 * lib/features/documents_provider/background/.
 */
internal object ArchiveEngine {
    private const val CHANNEL = "paperless_ai/documents_provider"
    private const val LIBRARY =
        "package:paperless_ai/features/documents_provider/background/documents_provider_callback.dart"
    private const val ENTRY_POINT = "documentsProviderMain"
    private const val IDLE_MILLIS = 60_000L

    /** Longer than a request takes to time out in Dart. */
    const val REQUEST_MILLIS = 90_000L

    /** For files being sent. */
    const val TRANSFER_MILLIS = 30 * 60_000L

    private val main = Handler(Looper.getMainLooper())

    // Used on the main thread only.
    private var engine: FlutterEngine? = null
    private var channel: MethodChannel? = null
    private var ready = false
    private val waiting = ArrayList<Request>()
    private val running = HashSet<Request>()
    private val letGo = Runnable { if (running.isEmpty() && waiting.isEmpty()) destroy() }

    private class Request(val method: String, val arguments: Map<String, Any?>) :
        MethodChannel.Result {
        val done = CountDownLatch(1)

        /** The engine it waits for; used on the main thread only. */
        var engine: FlutterEngine? = null

        @Volatile
        var value: Any? = null

        @Volatile
        var failure: IOException? = null

        override fun success(result: Any?) {
            value = result
            finished()
        }

        override fun error(code: String, message: String?, details: Any?) {
            failure = if (code == "not_found") ArchiveNotFound() else ArchiveFailure(message)
            finished()
        }

        override fun notImplemented() {
            failure = ArchiveFailure(null)
            finished()
        }

        private fun finished() {
            running.remove(this)
            rest()
            done.countDown()
        }
    }

    /**
     * Asks Dart and waits for the answer. Never call it on the main thread:
     * the answer arrives there. Throws [ArchiveNotFound], [ArchiveFailure],
     * or [OperationCanceledException] when [signal] cancels the wait.
     */
    fun call(
        context: Context,
        method: String,
        arguments: Map<String, Any?>,
        timeoutMillis: Long = REQUEST_MILLIS,
        signal: CancellationSignal? = null,
    ): Any? {
        check(Looper.myLooper() != Looper.getMainLooper()) { "On the main thread" }
        signal?.throwIfCanceled()
        val app = context.applicationContext
        val request = Request(method, arguments)
        signal?.setOnCancelListener { request.done.countDown() }
        main.post { start(app, request) }
        val answered = try {
            request.done.await(timeoutMillis, TimeUnit.MILLISECONDS)
        } catch (_: InterruptedException) {
            throw ArchiveFailure(null)
        } finally {
            signal?.setOnCancelListener(null)
        }
        if (!answered || signal?.isCanceled == true) main.post { giveUp(request, !answered) }
        signal?.throwIfCanceled()
        if (!answered) throw ArchiveFailure(null)
        request.failure?.let { throw it }
        return request.value
    }

    private fun start(context: Context, request: Request) {
        main.removeCallbacks(letGo)
        waiting.add(request)
        if (engine == null) {
            try {
                launch(context)
            } catch (error: RuntimeException) {
                destroy()
                return
            }
        }
        request.engine = engine
        if (ready) sendWaiting()
    }

    /**
     * Nobody waits for [request] any more. When it [timedOut] on an engine
     * that never got ready, its Dart side failed to start: the next request
     * starts a new one.
     */
    private fun giveUp(request: Request, timedOut: Boolean) {
        waiting.remove(request)
        running.remove(request)
        if (timedOut && !ready && engine != null && engine === request.engine) destroy() else rest()
    }

    private fun launch(context: Context) {
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(context)
        loader.ensureInitializationComplete(context, null)
        // Registers the plugins, such as paperless_device and secure storage.
        val started = FlutterEngine(context)
        engine = started
        channel = MethodChannel(started.dartExecutor.binaryMessenger, CHANNEL).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "ready") {
                    ready = true
                    result.success(null)
                    sendWaiting()
                } else {
                    result.notImplemented()
                }
            }
        }
        started.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(loader.findAppBundlePath(), LIBRARY, ENTRY_POINT),
        )
    }

    private fun sendWaiting() {
        val requests = ArrayList(waiting)
        waiting.clear()
        for (request in requests) {
            running.add(request)
            channel?.invokeMethod(request.method, request.arguments, request)
        }
    }

    private fun rest() {
        main.removeCallbacks(letGo)
        main.postDelayed(letGo, IDLE_MILLIS)
    }

    private fun destroy() {
        engine?.destroy()
        engine = null
        channel = null
        ready = false
        val left = waiting + running
        waiting.clear()
        running.clear()
        for (request in left) {
            request.failure = ArchiveFailure(null)
            request.done.countDown()
        }
    }
}
