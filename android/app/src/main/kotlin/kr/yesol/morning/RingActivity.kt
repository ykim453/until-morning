package kr.yesol.morning

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.os.BatteryManager
import android.os.Build
import android.os.Bundle
import android.text.SpannableString
import android.text.Spanned
import android.text.style.RelativeSizeSpan
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.Window
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextClock
import android.widget.TextView
import kotlin.math.roundToInt

/** The alarm can appear before first unlock, without opening the main app. */
class RingActivity : Activity() {
    private val night = Color.rgb(16, 21, 40)
    private val dawn = Color.rgb(35, 39, 81)
    private val lilac = Color.rgb(199, 188, 255)
    private val Int.dp get() = (this * resources.displayMetrics.density).roundToInt()
    private lateinit var battery: TextView

    private val listener = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                Alarms.STOPPED -> if (!Alarms.isRinging) finish()
                Intent.ACTION_BATTERY_CHANGED -> {
                    val level = intent.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
                    val scale = intent.getIntExtra(BatteryManager.EXTRA_SCALE, -1)
                    if (scale > 0 && level in 0..scale) {
                        val percent = (level * 100.0 / scale).roundToInt()
                        battery.text = "현재 배터리  $percent%"
                        battery.visibility = View.VISIBLE
                    } else {
                        battery.visibility = View.GONE
                    }
                }
            }
        }
    }

    @Suppress("DEPRECATION")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        requestWindowFeature(Window.FEATURE_NO_TITLE)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        }

        val page = ScrollView(this).apply {
            isFillViewport = true
            isVerticalScrollBarEnabled = false
            background = GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, intArrayOf(night, dawn))
        }
        if (Build.VERSION.SDK_INT >= 30) {
            window.setDecorFitsSystemWindows(false)
            page.setOnApplyWindowInsetsListener { v, insets ->
                val edges = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
                v.setPadding(edges.left, edges.top, edges.right, edges.bottom)
                insets
            }
            window.insetsController?.setSystemBarsAppearance(
                0, WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or
                    WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
            )
        } else {
            window.decorView.systemUiVisibility = 0
            window.statusBarColor = night
            window.navigationBarColor = dawn
        }
        page.addView(content(), MATCH_PARENT, WRAP_CONTENT)
        setContentView(page)
    }

    private fun content(): View {
        val compact = resources.configuration.screenHeightDp < 520
        val inset = if (compact) 16.dp else 36.dp
        val stack = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(24.dp, inset, 24.dp, inset)
        }
        fun add(view: View, gap: Int, width: Int = WRAP_CONTENT) {
            stack.addView(view, LinearLayout.LayoutParams(width, WRAP_CONTENT).apply {
                topMargin = gap.dp
            })
        }
        fun label(value: String, size: Float, tint: Int) = TextView(this).apply {
            text = value
            textSize = size
            gravity = Gravity.CENTER
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
            setTextColor(tint)
        }

        add(label("아침까지", 17f, lilac).apply {
            val icon = getDrawable(R.drawable.ic_alarm)?.mutate()?.apply {
                setBounds(0, 0, 22.dp, 22.dp)
                setTint(lilac)
            }
            setCompoundDrawablesRelative(icon, null, null, null)
            compoundDrawablePadding = 8.dp
        }, 0)

        val clock = TextClock(this).apply {
            format24Hour = "HH:mm"
            format12Hour = SpannableString("a h:mm").apply {
                setSpan(RelativeSizeSpan(0.4f), 0, 1, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            }
            gravity = Gravity.CENTER
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
            letterSpacing = -0.04f
            setTextColor(Color.WHITE)
            includeFontPadding = false
            maxLines = 1
            setAutoSizeTextTypeUniformWithConfiguration(
                18, if (compact) 68 else 88, 1, TypedValue.COMPLEX_UNIT_SP
            )
        }
        add(clock, if (compact) 8 else 42, MATCH_PARENT)
        add(label("일어날 시간이에요", 23f, Color.WHITE), if (compact) 4 else 18)
        battery = label("", 16f, Color.rgb(191, 195, 224)).apply { visibility = View.GONE }
        add(battery, 6)

        val dismiss = Button(this).apply {
            text = "알람 끄기"
            textSize = 19f
            isAllCaps = false
            setTextColor(night)
            typeface = Typeface.DEFAULT_BOLD
            minHeight = 64.dp
            minWidth = 340.dp
            setPadding(24.dp, 16.dp, 24.dp, 16.dp)
            backgroundTintList = null
            background = RippleDrawable(
                ColorStateList.valueOf(0x33000000),
                GradientDrawable().apply {
                    setColor(lilac)
                    cornerRadius = 1000f
                },
                null
            )
            setOnClickListener {
                Alarms.dismiss(this@RingActivity)
                finish()
            }
        }
        add(dismiss, if (compact) 18 else 60)
        return stack
    }

    override fun onStart() {
        super.onStart()
        val filter = IntentFilter(Alarms.STOPPED).apply { addAction(Intent.ACTION_BATTERY_CHANGED) }
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(listener, filter, Context.RECEIVER_NOT_EXPORTED)
        else registerReceiver(listener, filter)
    }

    override fun onResume() {
        super.onResume()
        if (!Alarms.isRinging) finish()
    }

    override fun onStop() {
        unregisterReceiver(listener)
        super.onStop()
    }
}
