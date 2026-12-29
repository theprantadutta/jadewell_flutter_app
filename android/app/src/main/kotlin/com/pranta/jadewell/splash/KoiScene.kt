package com.pranta.jadewell.splash

import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import kotlin.math.PI
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/** Where the opening blossom sits: centre and scale in view pixels (74 units across at scale 1). */
internal class BloomSpot(val x: Float, val y: Float, val scale: Float)

/**
 * One moment of the splash. The defaults are the finished still scene, which is
 * exactly what lib/ui/screens/splash/splash_screen.dart paints on its first frame.
 */
internal class ScenePose {
    /** Flat launch colour (0) to pond gradient (1). */
    var water = 1f

    /** How far the top blossom has opened, 0..1. */
    var open = 1f

    /** The top blossom's way from its launch spot (0) to its seat above the wordmark (1). */
    var rise = 1f

    /** Arrival of ripple ring 0..5. */
    val rings = FloatArray(RINGS) { 1f }

    /** Arrival of the big koi, the small koi, the lily pads and the lotus. */
    var bigKoi = 1f
    var smallKoi = 1f
    var pads = 1f
    var lotus = 1f
    var word = 1f

    /** Idle life: 0 is perfectly still. */
    var life = 0f

    /** Seconds on the idle clock. */
    var time = 0f

    companion object {
        const val RINGS = 6
    }
}

/**
 * The Koi Garden splash, drawn with paths. Coordinates are the design's own:
 * a 390 x 824 canvas, scaled to fit and centred like the Flutter splash does
 * (SplashLayout in splash_screen.dart; keep the two in step).
 */
internal class KoiScene(private val night: Boolean, wordmark: Typeface?) {
    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private val line = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = 2f
        color = if (night) 0x1AFFFFFF else 0x99FFFFFF.toInt()
    }
    private val water = Paint()
    private val text = Paint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG or Paint.LINEAR_TEXT_FLAG).apply {
        hinting = Paint.HINTING_OFF // exact advances, like Flutter
        typeface = wordmark
        textSize = 48f
        color = if (night) 0xFFDDFBF2.toInt() else 0xFF084D50.toInt()
    }

    /**
     * Where each letter starts, centred on the word's ink. Paint.letterSpacing
     * pads the ends differently between Android versions, so it's done here.
     */
    private val letters = Rect().let { ink ->
        text.getTextBounds(WORD, 0, WORD.length, ink)
        val left = WORD_X - (ink.left + ink.right + TRACKING * (WORD.length - 1)) / 2f
        FloatArray(WORD.length) { left + text.measureText(WORD, 0, it) + TRACKING * it }
    }
    private val oval = RectF()

    private val fin = tone(0xFF58B5A4)
    private val body = tone(0xFFFFFEF2)
    private val patch = tone(0xFFFF6944)
    private val eye = 0xFF073D47.toInt()
    private val padDeep = tone(0xFF399D84)
    private val padFresh = tone(0xFF7AC899)
    private val lotusPale = tone(0xFFFFF1EB)
    private val lotusBlush = tone(0xFFFFD5CE)
    private val lotusHeart = tone(0xFFFFAC56)

    private var width = 0f
    private var height = 0f

    /** Pixels per design unit. */
    private var unit = 1f

    fun resize(w: Int, h: Int) {
        width = w.toFloat()
        height = h.toFloat()
        unit = min(width / 390f, height / 824f)
        water.shader = if (night) {
            // CSS radial-gradient(ellipse at 60% 46%, #17464a, #09272f 76%), farthest corner.
            RadialGradient(0f, 0f, 1f, intArrayOf(NIGHT_GLOW, NIGHT_DEEP), floatArrayOf(0f, 0.76f), Shader.TileMode.CLAMP).apply {
                setLocalMatrix(Matrix().apply {
                    setScale(0.6f * width * sqrt(2f), 0.54f * height * sqrt(2f))
                    postTranslate(0.6f * width, 0.46f * height)
                })
            }
        } else {
            LinearGradient(
                0f, 0f, 0f, height,
                intArrayOf(0xFFCDF2E7.toInt(), 0xFFEDF9F2.toInt(), 0xFFC2E9E2.toInt()), floatArrayOf(0f, 0.6f, 1f),
                Shader.TileMode.CLAMP,
            )
        }
    }

    fun draw(canvas: Canvas, pose: ScenePose, launch: BloomSpot) {
        canvas.drawColor(if (night) NIGHT_FLAT else DAY_FLAT)
        if (pose.water > 0f) {
            water.alpha = (255 * pose.water).toInt()
            canvas.drawRect(0f, 0f, width, height, water)
        }
        canvas.save()
        canvas.translate(width / 2f, height * MIDDLE / 824f)
        canvas.scale(unit, unit)
        canvas.translate(-195f, -MIDDLE)
        drawWord(canvas, pose.word)
        canvas.translate(0f, ART_TOP)
        drawArt(canvas, pose)
        canvas.restore()

        // The blossom travels in view pixels, from wherever the system left it.
        val seatX = width / 2f
        val seatY = height * MIDDLE / 824f + (BLOOM_Y - MIDDLE) * unit
        val breath = 1f + 0.015f * pose.life * wave(pose.time, 3.2f)
        drawBloom(
            canvas,
            lerp(launch.x, seatX, pose.rise),
            lerp(launch.y, seatY, pose.rise),
            lerp(launch.scale, BLOOM_SCALE * unit, pose.rise) * breath,
            pose.open,
        )
    }

    private fun drawWord(canvas: Canvas, arrive: Float) {
        if (arrive <= 0f) return
        text.alpha = (255 * arrive).toInt()
        val y = WORD_BASELINE + 10f * (1f - arrive)
        for (i in letters.indices) canvas.drawText(WORD, i, i + 1, letters[i], y, text)
    }

    private fun drawArt(canvas: Canvas, pose: ScenePose) {
        val life = pose.life
        val t = pose.time
        for (j in 0 until ScenePose.RINGS) {
            val p = pose.rings[j]
            if (p <= 0f) continue
            // A crest runs outward through the rings.
            val crest = life * wave(t, 2.8f, -j / 6f)
            val s = 0.78f + 0.22f * p
            val rx = (55 + 41 * j) * s + 2.4f * crest
            val ry = (28 + 21 * j) * s + 1.3f * crest
            line.alpha = ((if (night) 26 else 153) * p * (1f + 0.35f * crest)).toInt().coerceIn(0, 255)
            oval.set(195f - rx, 135f - ry, 195f + rx, 135f + ry)
            canvas.drawOval(oval, line)
        }
        drawKoi(canvas, 240f, 85f, -22f, 1f, pose.bigKoi, life, t)
        drawKoi(canvas, 147f, 157f, 158f, 0.82f, pose.smallKoi, life, t + 0.9f)

        val drift = life * 1.2f * wave(t, 4.4f)
        drawPad(canvas, 35f, 47f, 1f, padDeep, pose.pads, -1f, drift)
        drawPad(canvas, 75f, 81f, 0.56f, padFresh, pose.pads, -1f, -drift)
        drawPad(canvas, 351f, 180f, 1f, padDeep, pose.pads, 1f, -drift)
        drawPad(canvas, 306f, 215f, 0.6f, padFresh, pose.pads, 1f, drift)
        drawLotus(canvas, pose.lotus)
    }

    /** A koi facing [heading] degrees. It arrives along its own line, then hangs in the current. */
    private fun drawKoi(canvas: Canvas, x: Float, y: Float, heading: Float, scale: Float, arrive: Float, life: Float, t: Float) {
        if (arrive <= 0f) return
        val alpha = (arrive * 2.2f).coerceAtMost(1f)
        // The tail keeps beating while the koi glides in, harder at the start.
        val beat = life * wave(t, 1.5f) + (1f - arrive) * 1.6f * sin(arrive * 9f)
        canvas.save()
        canvas.translate(x, y)
        canvas.rotate(heading + life * 1.3f * wave(t, 3f))
        canvas.scale(scale, scale)
        canvas.translate(-70f * (1f - arrive) + life * 3f * wave(t, 3.4f), 0f)
        if (alpha < 1f) canvas.saveLayerAlpha(KOI_BOX, (255 * alpha).toInt())
        turned(canvas, -54f, -1f, 6f * beat) { canvas.drawPath(TAIL, paint(fin)) }
        turned(canvas, -25f, -10f, 4f * beat) { canvas.drawPath(FIN_LEFT, paint(fin)) }
        turned(canvas, -20f, 8f, -4f * beat) { canvas.drawPath(FIN_RIGHT, paint(fin)) }
        canvas.drawPath(BODY, paint(body))
        canvas.drawPath(PATCHES, paint(patch))
        canvas.drawCircle(31f, -12f, 3f, paint(eye))
        canvas.drawCircle(31f, 12f, 3f, paint(eye))
        if (alpha < 1f) canvas.restore()
        canvas.restore()
    }

    /** A lily pad that slides in from its own side of the pond ([side] -1 left, 1 right). */
    private fun drawPad(canvas: Canvas, x: Float, y: Float, scale: Float, color: Int, arrive: Float, side: Float, turn: Float) {
        if (arrive <= 0f) return
        canvas.save()
        canvas.translate(x + side * 30f * (1f - arrive), y)
        canvas.rotate(turn)
        canvas.scale(scale, scale)
        canvas.drawPath(PAD, paint(color, arrive))
        canvas.restore()
    }

    private fun drawLotus(canvas: Canvas, arrive: Float) {
        if (arrive <= 0f) return
        val s = 0.4f + 0.6f * arrive
        canvas.save()
        canvas.translate(57f, 56f)
        canvas.rotate(-24f * (1f - arrive))
        canvas.scale(s, s)
        for (j in 0 until 9) {
            canvas.save()
            canvas.rotate(40f * j)
            canvas.drawPath(LOTUS_PETAL, paint(if (j % 2 == 1) lotusBlush else lotusPale, arrive * 1.6f))
            canvas.restore()
        }
        canvas.drawCircle(0f, 0f, 7f, paint(lotusHeart, arrive * 1.6f))
        canvas.restore()
    }

    /** The launch blossom. [open] 0 is the bud in res/drawable-v31/splash_blossom_bud.xml. */
    private fun drawBloom(canvas: Canvas, x: Float, y: Float, scale: Float, open: Float) {
        // The three parts open on the same schedule as splash_blossom_open.xml.
        val petals = settle(span(open * OPEN_MS, 0f, 480f))
        val heart = settle(span(open * OPEN_MS, 80f, 440f))
        val core = settle(span(open * OPEN_MS, 40f, 440f))
        canvas.save()
        canvas.translate(x, y)
        canvas.scale(scale, scale)
        canvas.save()
        canvas.rotate(-30f * (1f - petals))
        lerp(0.68f, 1f, petals).let { canvas.scale(it, it) }
        for (j in 0 until 10) {
            canvas.drawPath(BLOOM_PETAL, paint(if (j % 2 == 1) 0xFFFF98A4.toInt() else 0xFFFFC4C9.toInt()))
            canvas.rotate(36f)
        }
        canvas.restore()
        canvas.save()
        canvas.rotate(24f * (1f - heart))
        lerp(0.35f, 1f, heart).let { canvas.scale(it, it) }
        for (j in 0 until 7) {
            canvas.drawPath(BLOOM_HEART, paint(0xFFFFF0E7.toInt()))
            canvas.rotate(51f)
        }
        canvas.restore()
        canvas.drawCircle(0f, 0f, 8f * lerp(0.6f, 1f, core), paint(0xFFFFAD48.toInt()))
        canvas.restore()
    }

    private inline fun turned(canvas: Canvas, px: Float, py: Float, degrees: Float, draw: () -> Unit) {
        canvas.save()
        canvas.rotate(degrees, px, py)
        draw()
        canvas.restore()
    }

    private fun paint(color: Int, alpha: Float = 1f): Paint {
        fill.color = color
        if (alpha < 1f) fill.alpha = (255 * alpha.coerceAtLeast(0f)).toInt()
        return fill
    }

    /** The artwork's night tone: saturate(.85) brightness(.92), like KoiInks in the theme. */
    private fun tone(argb: Long): Int {
        if (!night) return argb.toInt()
        val s = 0.85f
        val b = 0.92f
        val r = (argb shr 16 and 0xFF).toFloat()
        val g = (argb shr 8 and 0xFF).toFloat()
        val bl = (argb and 0xFF).toFloat()
        fun mix(lr: Float, lg: Float, lb: Float) = ((lr * r + lg * g + lb * bl) * b + 0.5f).toInt().coerceIn(0, 255)
        val red = mix(0.213f + 0.787f * s, 0.715f - 0.715f * s, 0.072f - 0.072f * s)
        val green = mix(0.213f - 0.213f * s, 0.715f + 0.285f * s, 0.072f - 0.072f * s)
        val blue = mix(0.213f - 0.213f * s, 0.715f - 0.715f * s, 0.072f + 0.928f * s)
        return (0xFF shl 24) or (red shl 16) or (green shl 8) or blue
    }

    companion object {
        /** How long the blossom takes to open (windowSplashScreenAnimationDuration). */
        const val OPEN_MS = 520f

        /** The launch blossom's scale in dp: 120 dp across. */
        const val LAUNCH_SCALE = 1.62f

        private const val WORD = "Jadewell"

        // Design positions on the 390 x 824 canvas (Koi-Garden.html, Splash).
        private const val MIDDLE = 436.5f
        private const val BLOOM_Y = 229f
        private const val BLOOM_SCALE = 66f / 78f
        private const val WORD_X = 195.25f
        private const val TRACKING = -2f
        private const val WORD_BASELINE = 321f
        private const val ART_TOP = 385f

        // @color/splash_water, day and night.
        private const val DAY_FLAT = 0xFFE8F8F0.toInt()
        private const val NIGHT_FLAT = 0xFF154145.toInt()
        private const val NIGHT_GLOW = 0xFF17464A.toInt()
        private const val NIGHT_DEEP = 0xFF09272F.toInt()

        private val KOI_BOX = RectF(-160f, -70f, 70f, 80f)

        private val TAIL = path("M-49 8Q-103-16-115 31Q-113 55-144 53L-123 43L-145 34Q-128 40-121 23Q-109-17-60-13")
        private val FIN_LEFT = path("M-13-12Q-36-50-51-32L-37-8")
        private val FIN_RIGHT = path("M-9 11Q-26 51-46 39L-32 6")
        private val BODY = path("M-101 7C-28-17-23-40 19-28C59-18 53 22 16 28Q-9 34-49 11Q-66 4-101 7")
        private val PATCHES = path("M4-30Q26-29 32-18Q19 12 4 7Q-13 3 4-30M-45-12L-26-22Q-8-13-22 6L-35 17L-50 11Z")
        private val BLOOM_PETAL = path("M0 0Q-21-17 0-37Q21-17 0 0")
        private val BLOOM_HEART = path("M0 0Q-15-13 0-23Q15-13 0 0")
        private val LOTUS_PETAL = path("M0 0Q-19-19 0-33Q19-19 0 0")

        /** M0 0L43-12A45 45 0 1 0 44 10Z: a round pad with a notch. */
        private val PAD = Path().apply {
            moveTo(0f, 0f)
            arcTo(RectF(-45.088f, -44.019f, 44.912f, 45.981f), -16.764f, -331.677f)
            close()
        }

        /** Absolute M, L, Q, C and Z, as the design file writes them. */
        fun path(d: String): Path {
            val tokens = Regex("[MLQCZ]|-?\\d+").findAll(d).map { it.value }.toList()
            val path = Path()
            var i = 0
            var command = ""
            fun n() = tokens[i++].toFloat()
            while (i < tokens.size) {
                if (tokens[i][0].isLetter()) command = tokens[i++]
                when (command) {
                    "M" -> path.moveTo(n(), n())
                    "L" -> path.lineTo(n(), n())
                    "Q" -> path.quadTo(n(), n(), n(), n())
                    "C" -> path.cubicTo(n(), n(), n(), n(), n(), n())
                    "Z" -> path.close()
                }
            }
            return path
        }

        fun lerp(a: Float, b: Float, p: Float) = a + (b - a) * p

        /** Progress of a step that starts at [from] and lasts [length] ms. */
        fun span(ms: Float, from: Float, length: Float) = ((ms - from) / length).coerceIn(0f, 1f)

        /** @interpolator/splash_settle. */
        private val SETTLE = android.view.animation.PathInterpolator(0.2f, 0f, 0f, 1f)

        fun settle(p: Float): Float = SETTLE.getInterpolation(p)

        private fun wave(t: Float, period: Float, phase: Float = 0f) = sin(2.0 * PI * (t / period + phase)).toFloat()
    }
}
