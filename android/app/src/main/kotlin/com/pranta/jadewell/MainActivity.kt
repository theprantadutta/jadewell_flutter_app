package com.pranta.jadewell

import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.util.Log
import android.view.Display
import android.view.View
import android.view.ViewGroup.LayoutParams
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.WindowInsetsController
import android.window.SplashScreenView
import androidx.annotation.RequiresApi
import com.pranta.jadewell.splash.BloomSpot
import com.pranta.jadewell.splash.KoiScene
import com.pranta.jadewell.splash.KoiSplashView
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterTextureView
import io.flutter.embedding.android.RenderMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.math.abs

class MainActivity : FlutterActivity() {
    private var splash: KoiSplashView? = null
    private var askedRenderMode = false
    private var textureView = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState) // starts the engine and adds the Flutter view
        darkBarIcons()
        // No grey scrim behind the navigation bar: the pond runs to the bottom edge.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) window.isNavigationBarContrastEnforced = false
        val loader = FlutterInjector.instance().flutterLoader()
        val font = loader.getLookupKeyForAsset("assets/fonts/Outfit-Bold.ttf")
        val view = KoiSplashView(this, font)
        splash = view
        addContentView(view, LayoutParams(MATCH_PARENT, MATCH_PARENT))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            splashScreen.setOnExitAnimationListener { system -> takeOver(system, view) }
        }
    }

    /** Dark status bar icons on the light pond; Flutter styles the bars from its first frame. */
    @Suppress("DEPRECATION")
    private fun darkBarIcons() {
        window.statusBarColor = Color.TRANSPARENT
        if (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val bars = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS
            window.insetsController?.setSystemBarsAppearance(bars, bars)
        } else {
            window.decorView.systemUiVisibility = window.decorView.systemUiVisibility or View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR
        }
    }

    /** Android 12+: carry on from the system splash, blossom for blossom. */
    @RequiresApi(Build.VERSION_CODES.S)
    private fun takeOver(system: SplashScreenView, view: KoiSplashView) {
        val icon: View? = system.iconView
        var spot: BloomSpot? = null
        var opened = 1f
        if (icon != null && icon.width > 0) {
            val iconAt = IntArray(2).also(icon::getLocationInWindow)
            val viewAt = IntArray(2).also(view::getLocationInWindow)
            spot = BloomSpot(
                x = iconAt[0] - viewAt[0] + icon.width / 2f,
                y = iconAt[1] - viewAt[1] + icon.height / 2f,
                scale = KoiScene.LAUNCH_SCALE * icon.width / ICON_CANVAS_DP,
            )
            val start = system.iconAnimationStart
            val length = system.iconAnimationDuration?.toMillis() ?: 0L
            if (start != null && length > 0) {
                opened = ((System.currentTimeMillis() - start.toEpochMilli()).toFloat() / length).coerceIn(0f, 1f)
            }
        }
        // The system splash stays until the scene covers it, or briefly if it never does.
        view.begin(spot, opened) { system.remove() }
        window.decorView.postDelayed(system::remove, TAKE_OVER_LIMIT_MS)
    }

    override fun onFlutterUiDisplayed() {
        super.onFlutterUiDisplayed()
        splash?.flutterReady()
        splash = null
    }

    /**
     * FlutterActivity asks this once to decide whether to block all drawing in
     * the window until Flutter's first frame, which would hide the splash view
     * too, and then again to create the (surface) Flutter view. Only the first
     * question gets "texture", which means "don't block".
     *
     * If a Flutter upgrade ever reorders the calls, a texture view is created
     * instead ([onFlutterTextureViewCreated]) and every later answer agrees
     * with it, so the worst case is slower rendering, never a blocked window.
     */
    override fun getRenderMode(): RenderMode {
        if (askedRenderMode && !textureView) return super.getRenderMode()
        askedRenderMode = true
        return RenderMode.texture
    }

    override fun onFlutterTextureViewCreated(flutterTextureView: FlutterTextureView) {
        textureView = true
        Log.w("MainActivity", "Flutter is rendering into a TextureView: check getRenderMode()")
        super.onFlutterTextureViewCreated(flutterTextureView)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jadewell/mail").setMethodCallHandler { call, result ->
            if (call.method != "compose") return@setMethodCallHandler result.notImplemented()
            val to = call.argument<String>("to").orEmpty()
            val subject = call.argument<String>("subject").orEmpty()
            val body = call.argument<String>("body").orEmpty()
            result.success(compose(to, subject, body))
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jadewell/display").setMethodCallHandler { call, result ->
            when (call.method) {
                "prefer" -> {
                    preferRefreshRate((call.arguments as? Number)?.toInt() ?: 0)
                    result.success(null)
                }
                "rates" -> result.success(screenRates())
                "openSettings" -> result.success(openDisplaySettings())
                else -> result.notImplemented()
            }
        }
    }

    private fun screen(): Display? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
        display
    } else {
        @Suppress("DEPRECATION")
        windowManager.defaultDisplay
    }

    /**
     * Every rate the screen has at this resolution. A Galaxy set to Standard or High lists only
     * that one mode for apps, and still names the other rate as its alternative.
     */
    private fun screenRates(): List<Double> {
        val screen = screen() ?: return emptyList()
        val now = screen.mode
        val modes = screen.supportedModes
            .filter { it.physicalWidth == now.physicalWidth && it.physicalHeight == now.physicalHeight }
        val more = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            modes.flatMap { it.alternativeRefreshRates.toList() + namedAlternatives(it) }
        } else {
            emptyList()
        }
        return (modes.map { it.refreshRate } + more).map { it.toDouble() }.distinct().sorted()
    }

    /** One UI empties the getter above but still prints the rates; no match just means none are known. */
    private fun namedAlternatives(mode: Display.Mode): List<Float> =
        Regex("alternativeRefreshRates=\\[([^]]*)]").find(mode.toString())?.groupValues?.get(1)
            ?.split(',')?.mapNotNull { it.trim().toFloatOrNull() }.orEmpty()

    /** Prefers the display mode with [hz] at the current resolution for this window; 0 leaves it to the phone. */
    private fun preferRefreshRate(hz: Int) {
        val screen = screen() ?: return
        val now = screen.mode
        val mode = screen.supportedModes
            .filter { it.physicalWidth == now.physicalWidth && it.physicalHeight == now.physicalHeight }
            .minByOrNull { abs(it.refreshRate - hz) }
            ?.takeIf { hz > 0 && abs(it.refreshRate - hz) < 1f }
            ?.modeId ?: 0
        val params = window.attributes
        if (params.preferredDisplayModeId == mode) return
        params.preferredDisplayModeId = mode
        window.attributes = params
    }

    /** The phone's display settings, where a screen's own refresh rate setting lives. */
    private fun openDisplaySettings(): Boolean = try {
        startActivity(Intent(Settings.ACTION_DISPLAY_SETTINGS))
        true
    } catch (_: ActivityNotFoundException) {
        false
    }

    /** Opens a new email in Gmail, or in any mail app when Gmail isn't installed. */
    private fun compose(to: String, subject: String, body: String): Boolean {
        fun intent() = Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:")).apply {
            putExtra(Intent.EXTRA_EMAIL, arrayOf(to))
            putExtra(Intent.EXTRA_SUBJECT, subject)
            putExtra(Intent.EXTRA_TEXT, body)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        return try {
            startActivity(intent().setPackage(GMAIL))
            true
        } catch (_: ActivityNotFoundException) {
            try {
                startActivity(intent())
                true
            } catch (_: ActivityNotFoundException) {
                false
            }
        }
    }

    private companion object {
        /** The size of a splash icon without a background, in dp. */
        const val ICON_CANVAS_DP = 288f
        const val TAKE_OVER_LIMIT_MS = 300L
        const val GMAIL = "com.google.android.gm"
    }
}
