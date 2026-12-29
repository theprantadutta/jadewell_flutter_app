package com.pranta.jadewell.splash

import android.animation.ValueAnimator
import android.annotation.SuppressLint
import android.content.Context
import android.content.res.Configuration
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.PorterDuff
import android.graphics.Typeface
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.Process
import android.provider.Settings
import android.util.Log
import android.view.Choreographer
import android.view.SurfaceControl
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.ViewGroup
import com.pranta.jadewell.splash.KoiScene.Companion.settle
import com.pranta.jadewell.splash.KoiScene.Companion.span
import kotlin.math.roundToInt

/**
 * The animated splash, laid over the Flutter view while Flutter starts.
 *
 * It opens on the launch window's pose (flat water, blossom in the middle),
 * plays the pond in, idles gently, and fades out over Flutter's first frame,
 * which paints this scene's still pose. It never takes a touch, and two timers
 * ([MAX_WAIT_MS], [MAX_AFTER_READY_MS]) remove it even if nothing else does.
 *
 * Flutter starts on the main thread and blocks it for tens of milliseconds at
 * a time, so the scene has its own surface and is drawn from its own thread,
 * paced by that thread's vsync. Everything under "render thread" below runs
 * there; the main thread only posts to it.
 */
@SuppressLint("ViewConstructor")
internal class KoiSplashView(context: Context, private val wordmarkAsset: String) : SurfaceView(context), SurfaceHolder.Callback {
    private val night =
        resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
    private val still = !animationsEnabled(context)

    private val thread = HandlerThread("koi-splash", Process.THREAD_PRIORITY_DISPLAY).apply { start() }
    private val render = Handler(thread.looper)

    // Main thread.
    private var begun = false
    private var ready = false
    private var done = false
    private val beginLate = Runnable { begin(null, 1f) }
    private val giveUp = Runnable { finish() }

    private val surfaceLock = Any()
    private var surfaceAlive = false

    // Render thread. Declared before init, which already posts to that thread.
    private val perf = SplashPerf.create()
    private val pose = ScenePose()
    private var scene: KoiScene? = null
    private var layer: SurfaceControl? = null
    private var launch: BloomSpot? = null
    private var openFrom = 1f
    private var shown: (() -> Unit)? = null
    private var sized = false
    private var running = false
    private var flutterReady = false

    // Moves by at most MAX_STEP_MS a frame: a late frame slows the motion
    // instead of making it jump.
    private var clock = 0f
    private var lastFrame = 0L
    private var fadeClock = 0f
    private val tick = Choreographer.FrameCallback(::frame)

    init {
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
        isClickable = false
        isFocusable = false
        // Above the window, so above Flutter's own surface; nothing shows until the first frame is drawn.
        setZOrderOnTop(true)
        holder.setFormat(PixelFormat.TRANSLUCENT)
        holder.addCallback(this)
        render.post { scene = KoiScene(night, wordmark(context.applicationContext, wordmarkAsset)) }
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        postDelayed(giveUp, MAX_WAIT_MS)
        // Android 12+ reports when the system splash is done; begin anyway if it never does.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) post(beginLate) else postDelayed(beginLate, BEGIN_WAIT_MS)
    }

    override fun onDetachedFromWindow() {
        removeCallbacks(giveUp)
        removeCallbacks(beginLate)
        super.onDetachedFromWindow()
        thread.quitSafely()
    }

    /**
     * Starts the scene. [icon] is where the system splash showed the blossom
     * (null: the middle of the window) and [opened] how far it had opened.
     * [onShown] runs on the main thread once the scene is on screen.
     */
    fun begin(icon: BloomSpot?, opened: Float, onShown: () -> Unit = {}) {
        if (begun || done) return onShown()
        begun = true
        removeCallbacks(beginLate)
        val spot = icon ?: windowMiddle()
        render.post {
            launch = spot
            openFrom = opened
            shown = onShown
            start()
        }
    }

    /** Flutter has drawn its first frame: leave as soon as the scene has arrived. */
    fun flutterReady() {
        if (ready || done) return
        ready = true
        postDelayed(giveUp, MAX_AFTER_READY_MS)
        render.post {
            flutterReady = true
            if (still) post(::finish)
        }
    }

    private fun windowMiddle(): BloomSpot {
        val at = IntArray(2).also(::getLocationInWindow)
        val root = rootView
        return BloomSpot(root.width / 2f - at[0], root.height / 2f - at[1], KoiScene.LAUNCH_SCALE * resources.displayMetrics.density)
    }

    private fun finish() {
        if (done) return
        done = true
        (parent as? ViewGroup)?.removeView(this)
    }

    override fun surfaceCreated(holder: SurfaceHolder) {
        val control = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) surfaceControl else null
        synchronized(surfaceLock) { surfaceAlive = true }
        render.post { layer = control }
    }

    override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
        render.post {
            scene?.resize(width, height)
            if (!sized && !still) warmUp()
            sized = true
            start()
        }
    }

    /** The surface is gone when this returns, so it waits for a frame being drawn. */
    override fun surfaceDestroyed(holder: SurfaceHolder) {
        synchronized(surfaceLock) { surfaceAlive = false }
    }

    // ---- Render thread ------------------------------------------------------

    /**
     * Draws every part once, too faint to see, while the system splash is
     * still up: the first koi otherwise costs a frame in mid-motion.
     */
    private fun warmUp() {
        val scene = scene ?: return
        val arriving = ScenePose().apply {
            bigKoi = 0.3f
            smallKoi = 0.3f
            pads = 0.5f
            lotus = 0.5f
            word = 0.5f
        }
        synchronized(surfaceLock) {
            if (!surfaceAlive || !holder.surface.isValid) return
            try {
                val canvas = holder.surface.lockHardwareCanvas()
                try {
                    fadedScene(canvas, scene, arriving, BloomSpot(0f, 0f, 1f), 1f / 255f)
                } finally {
                    holder.surface.unlockCanvasAndPost(canvas)
                }
            } catch (e: RuntimeException) {
                Log.w("KoiSplash", "splash warm-up skipped", e)
            }
        }
    }

    private fun start() {
        if (running || !sized || launch == null) return
        running = true
        if (still) {
            // Reduced motion: the finished scene, then a cut to the same picture in Flutter.
            draw()
        } else {
            frame(System.nanoTime())
        }
    }

    private fun frame(now: Long) {
        val from = System.nanoTime()
        step(now)
        arrive()
        val drawn = draw()
        perf?.frame(now, from, System.nanoTime())
        if (drawn && fadeClock < FADE_MS) {
            Choreographer.getInstance().postFrameCallback(tick)
        } else {
            running = false
            perf?.report()
            post(::finish)
        }
    }

    private fun step(now: Long) {
        val dt = if (lastFrame == 0L) 0f else ((now - lastFrame) / 1e6f).coerceIn(0f, MAX_STEP_MS)
        lastFrame = now
        clock += dt
        if (flutterReady && clock >= ARRIVED_MS) fadeClock += dt
        // First: the koi and ripples settle to rest. Driver: Flutter's first frame.
        // Ending: this view is gone and the same still scene is Flutter's.
        pose.life = span(clock, ARRIVED_MS, 600f) * (1f - settle(span(fadeClock, 0f, 160f)))
        pose.time = (clock - ARRIVED_MS).coerceAtLeast(0f) / 1000f
    }

    // First: the blossom finishes opening and rises; water, ripples (from the
    // centre out), koi, pads and the name follow it.
    // Driver: time since the system splash let go.
    // Ending: every part decelerates into the still scene, then only a slow
    // current moves it.
    private fun arrive() {
        // At clock 0 this is the launch pose.
        pose.open = (openFrom + clock / KoiScene.OPEN_MS).coerceAtMost(1f)
        pose.rise = settle(span(clock, 40f, 520f))
        pose.water = span(clock, 0f, 260f)
        for (j in 0 until ScenePose.RINGS) pose.rings[j] = settle(span(clock, 100f + 34f * j, 370f))
        pose.bigKoi = settle(span(clock, 120f, 500f))
        pose.smallKoi = settle(span(clock, 170f, 470f))
        pose.pads = settle(span(clock, 160f, 400f))
        pose.lotus = settle(span(clock, 260f, 380f))
        pose.word = settle(span(clock, 220f, 340f))
    }

    /** Puts one frame on the surface. False once the surface is gone. */
    private fun draw(): Boolean {
        val scene = scene ?: return false
        val spot = launch ?: return false
        val p = span(fadeClock, 0f, FADE_MS)
        val alpha = 1f - p * p * (3f - 2f * p)
        synchronized(surfaceLock) {
            if (!surfaceAlive || !holder.surface.isValid) return false
            val fader = layer
            // The compositor fades the whole surface for free; before Android 10 the canvas does it.
            if (fader != null && fader.isValid && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && alpha < 1f) {
                SurfaceControl.Transaction().use { it.setAlpha(fader, alpha).apply() }
            }
            try {
                val canvas = holder.surface.lockHardwareCanvas()
                try {
                    if (fader == null && alpha < 1f) fadedScene(canvas, scene, pose, spot, alpha) else scene.draw(canvas, pose, spot)
                } finally {
                    holder.surface.unlockCanvasAndPost(canvas)
                }
            } catch (e: RuntimeException) {
                // The surface went away under us; Flutter's own splash is right behind.
                Log.w("KoiSplash", "splash surface lost", e)
                return false
            }
        }
        shown?.let { post { it() } }
        shown = null
        return true
    }

    private fun fadedScene(canvas: Canvas, scene: KoiScene, pose: ScenePose, spot: BloomSpot, alpha: Float) {
        canvas.drawColor(Color.TRANSPARENT, PorterDuff.Mode.CLEAR)
        canvas.saveLayerAlpha(null, (255 * alpha).roundToInt())
        scene.draw(canvas, pose, spot)
        canvas.restore()
    }

    companion object {
        /** When every part has arrived: the least time the scene is shown. */
        const val ARRIVED_MS = 640f
        private const val FADE_MS = 220f
        private const val MAX_STEP_MS = 34f
        private const val BEGIN_WAIT_MS = 400L
        private const val MAX_WAIT_MS = 8000L
        private const val MAX_AFTER_READY_MS = 1500L

        /** False when the system's animator duration scale is 0 ("Remove animations"). */
        private fun animationsEnabled(context: Context): Boolean =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                ValueAnimator.areAnimatorsEnabled()
            } else {
                Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) != 0f
            }

        /** The app's own Outfit Bold, straight from the Flutter assets. */
        private fun wordmark(context: Context, assetKey: String): Typeface? = try {
            Typeface.createFromAsset(context.assets, assetKey)
        } catch (e: RuntimeException) {
            Log.w("KoiSplash", "wordmark font missing: $assetKey", e)
            Typeface.DEFAULT_BOLD
        }
    }
}
