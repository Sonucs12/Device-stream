package com.example.device_stream

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.Image
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.SystemClock
import android.util.DisplayMetrics
import java.io.ByteArrayOutputStream
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Captures this phone's screen only after the user accepted Android's own
 * capture prompt, and while an ongoing notification is visible. Frames are
 * small JPEGs, throttled, and handed to [ScreenFrames].
 */
class ScreenCaptureService : Service() {
    private var projection: MediaProjection? = null
    private var display: VirtualDisplay? = null
    private var reader: ImageReader? = null
    private var thread: HandlerThread? = null
    private var lastFrame = 0L
    private var stopped = false
    private var handler: Handler? = null
    // The newest picture waits here until it is time to send it, so the last
    // change on screen is never lost when the screen then stays still.
    private var held: Image? = null
    private var scratch: Bitmap? = null
    private var scaled: Bitmap? = null
    private val scalePaint = Paint(Paint.FILTER_BITMAP_FLAG)
    private val out = ByteArrayOutputStream(128 * 1024)
    private val flush = Runnable { sendHeld() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopCapture()
            return START_NOT_STICKY
        }
        val code = intent?.getIntExtra("code", 0) ?: 0
        @Suppress("DEPRECATION")
        val data = intent?.getParcelableExtra<Intent>("data")
        if (data == null || projection != null) {
            stopCapture()
            return START_NOT_STICKY
        }
        val notification = buildNotification()
        // The projection type must be declared before the projection is created.
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(2, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
        } else {
            startForeground(2, notification)
        }
        try {
            start(code, data)
        } catch (_: Exception) {
            stopCapture()
        }
        return START_NOT_STICKY
    }

    private fun start(code: Int, data: Intent) {
        val worker = HandlerThread("devicestream-screen").also { it.start() }
        thread = worker
        val handler = Handler(worker.looper)
        this.handler = handler
        val manager = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
        // Android may return null if the capture authorization is unavailable.
        // Fail through onStartCommand's cleanup path instead of starting a display.
        val mediaProjection = manager.getMediaProjection(code, data)
            ?: throw IllegalStateException("Screen capture authorization is unavailable")
        projection = mediaProjection
        // Android 14 requires the callback before the virtual display exists.
        mediaProjection.registerCallback(object : MediaProjection.Callback() {
            override fun onStop() { stopCapture() }
        }, handler)

        val metrics = DisplayMetrics()
        val displays = getSystemService(Context.DISPLAY_SERVICE) as DisplayManager
        @Suppress("DEPRECATION")
        displays.getDisplay(0).getRealMetrics(metrics)
        val scale = minOf(1f, MAX_SIDE.toFloat() / maxOf(metrics.widthPixels, metrics.heightPixels))
        val width = (metrics.widthPixels * scale).toInt().coerceAtLeast(2) and 1.inv()
        val height = (metrics.heightPixels * scale).toInt().coerceAtLeast(2) and 1.inv()

        val imageReader = ImageReader.newInstance(width, height, PixelFormat.RGBA_8888, 3)
        reader = imageReader
        imageReader.setOnImageAvailableListener({ source ->
            val image = try { source.acquireLatestImage() } catch (_: Exception) { null }
            if (image != null) {
                held?.close()
                held = image
            }
            scheduleSend()
        }, handler)
        display = mediaProjection.createVirtualDisplay(
            "DeviceStream", width, height, metrics.densityDpi,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR, imageReader.surface, null, handler)
        running = true
    }

    private fun scheduleSend() {
        val worker = handler ?: return
        worker.removeCallbacks(flush)
        val wait = frameMs - (SystemClock.elapsedRealtime() - lastFrame)
        if (wait <= 0 && ScreenFrames.ready()) sendHeld()
        else worker.postDelayed(flush, if (wait > 0) wait else RETRY_MS)
    }

    private fun sendHeld() {
        val image = held ?: return
        if (!ScreenFrames.ready()) {
            handler?.postDelayed(flush, RETRY_MS)
            return
        }
        held = null
        // Measure cadence from the start of encoding, not its completion.
        lastFrame = SystemClock.elapsedRealtime()
        try {
            val plane = image.planes[0]
            val rowPadding = plane.rowStride - plane.pixelStride * image.width
            val paddedWidth = image.width + rowPadding / plane.pixelStride
            val padded = scratch?.takeIf { it.width == paddedWidth && it.height == image.height }
                ?: Bitmap.createBitmap(paddedWidth, image.height, Bitmap.Config.ARGB_8888).also {
                    scratch?.recycle()
                    scratch = it
                }
            padded.copyPixelsFromBuffer(plane.buffer)
            val ratio = minOf(1f, maxSide.toFloat() / maxOf(image.width, image.height))
            val width = (image.width * ratio).toInt().coerceAtLeast(2) and 1.inv()
            val height = (image.height * ratio).toInt().coerceAtLeast(2) and 1.inv()
            // Reuse the scaled/cropped bitmap; changing quality never recreates
            // the virtual display or requests MediaProjection consent again.
            val frame = if (rowPadding == 0 && width == image.width && height == image.height) padded else {
                val target = scaled?.takeIf { it.width == width && it.height == height }
                    ?: Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888).also {
                        scaled?.recycle()
                        scaled = it
                    }
                Canvas(target).drawBitmap(padded, Rect(0, 0, image.width, image.height),
                    Rect(0, 0, width, height), scalePaint)
                target
            }
            out.reset()
            val q = quality
            frame.compress(Bitmap.CompressFormat.JPEG, q, out)
            if (out.size() > MAX_FRAME_BYTES) {
                out.reset()
                frame.compress(Bitmap.CompressFormat.JPEG, (q - 15).coerceAtLeast(40), out)
            }
            if (out.size() <= MAX_FRAME_BYTES) ScreenFrames.deliver(out.toByteArray())
        } catch (_: Exception) {
            // One bad frame is skipped; the stream continues.
        } finally {
            image.close()
        }
    }

    private fun buildNotification(): Notification {
        val stop = PendingIntent.getService(
            this, 2,
            Intent(this, ScreenCaptureService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val builder = Notifications.builder(this, "screen", "Screen sharing", NotificationManager.IMPORTANCE_LOW)
            .setContentTitle("Sharing your screen")
            .setContentText("A paired device can see this screen.")
            .setOngoing(true)
        @Suppress("DEPRECATION")
        builder.addAction(android.R.drawable.ic_menu_close_clear_cancel, "Stop sharing", stop)
        return builder.build()
    }

    private fun stopCapture() {
        if (stopped) return
        stopped = true
        running = false
        handler?.removeCallbacksAndMessages(null)
        try { held?.close() } catch (_: Exception) {}
        held = null
        try { display?.release() } catch (_: Exception) {}
        try { reader?.setOnImageAvailableListener(null, null); reader?.close() } catch (_: Exception) {}
        try { projection?.stop() } catch (_: Exception) {}
        display = null
        reader = null
        projection = null
        thread?.quitSafely()
        thread = null
        handler = null
        scratch?.recycle()
        scratch = null
        scaled?.recycle()
        scaled = null
        ScreenFrames.stopped()
        @Suppress("DEPRECATION")
        stopForeground(true)
        stopSelf()
    }

    override fun onTaskRemoved(rootIntent: Intent?) { stopCapture() }

    override fun onDestroy() {
        stopCapture()
        super.onDestroy()
    }

    companion object {
        private const val ACTION_STOP = "devicestream.STOP_SCREEN"
        private const val MAX_SIDE = 1920
        private const val MAX_FRAME_BYTES = 2 * 1024 * 1024
        private const val RETRY_MS = 15L

        // Set from Dart as the viewer keeps up or falls behind.
        @Volatile private var frameMs = 50L
        @Volatile private var quality = 85
        @Volatile private var maxSide = MAX_SIDE

        fun tune(newQuality: Int, intervalMs: Int, side: Int) {
            maxSide = side.coerceIn(960, MAX_SIDE)
            quality = newQuality.coerceIn(30, 90)
            frameMs = intervalMs.toLong().coerceIn(33L, 500L)
        }

        @Volatile var running = false

        fun start(context: Context, code: Int, data: Intent) {
            val intent = Intent(context, ScreenCaptureService::class.java)
                .putExtra("code", code).putExtra("data", data)
            if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent)
            else context.startService(intent)
        }

        fun stop(context: Context) {
            if (!running) return
            context.startService(
                Intent(context, ScreenCaptureService::class.java).setAction(ACTION_STOP))
        }
    }
}

/** Hands frames to Dart one at a time, so a slow link never queues up frames. */
object ScreenFrames {
    private val inFlight = AtomicBoolean(false)
    @Volatile var sink: ((ByteArray, () -> Unit) -> Unit)? = null
    @Volatile var onStopped: (() -> Unit)? = null

    fun ready(): Boolean = sink != null && !inFlight.get()

    fun deliver(bytes: ByteArray) {
        val target = sink ?: return
        if (!inFlight.compareAndSet(false, true)) return
        target(bytes) { inFlight.set(false) }
    }

    fun stopped() {
        inFlight.set(false)
        onStopped?.invoke()
    }
}
