package com.prody.prody

import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

/**
 * D4: native blocked-app shield. Night background, title by category, "<N> minutes into
 * <session>. Your note: …", and two buttons only: Back to focus, I really need it.
 */
class ShieldActivity : Activity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        render()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        render()
    }

    private fun dp(v: Int) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), resources.displayMetrics).toInt()

    private fun render() {
        BlockerState.load(this)
        if (!BlockerState.isBlocking()) {
            finish()
            return
        }
        val pkg = intent.getStringExtra(EXTRA_PACKAGE) ?: ""
        val label = intent.getStringExtra(EXTRA_LABEL) ?: pkg
        val title = BlockerState.categoryTitles[pkg] ?: "$label can wait"
        val mins = ((System.currentTimeMillis() - BlockerState.startedAt) / 60000).coerceAtLeast(0)
        val note = BlockerState.note?.takeIf { it.isNotBlank() }?.let { " Your note: $it" } ?: ""
        val subtitle = "$mins minutes into ${BlockerState.sessionName}.$note"

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(28), dp(48), dp(28), dp(32))
            background = GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, intArrayOf(NAVY_DARK, NIGHT))
        }
        root.addView(View(this), LinearLayout.LayoutParams(0, 0, 1f))
        root.addView(TextView(this).apply {
            text = "🔒"
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 56f)
            gravity = Gravity.CENTER
        })
        root.addView(TextView(this).apply {
            text = title
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 28f)
            typeface = Typeface.create("sans-serif", Typeface.BOLD)
            gravity = Gravity.CENTER
            setPadding(0, dp(24), 0, dp(12))
        })
        root.addView(TextView(this).apply {
            text = subtitle
            setTextColor(Color.argb(184, 255, 255, 255))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
            gravity = Gravity.CENTER
            setLineSpacing(0f, 1.2f)
        })
        root.addView(View(this), LinearLayout.LayoutParams(0, 0, 1f))
        root.addView(button("Back to focus", primary = true) { openPrody("/session") }, buttonParams())
        root.addView(button("I really need it", primary = false) { openPrody("/session?exit=1") }, buttonParams().apply { topMargin = dp(10) })
        setContentView(root)
    }

    private fun buttonParams() = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(56))

    private fun button(text: String, primary: Boolean, onClick: () -> Unit) = Button(this).apply {
        this.text = text
        isAllCaps = false
        setTextSize(TypedValue.COMPLEX_UNIT_SP, 17f)
        typeface = Typeface.create("sans-serif", Typeface.BOLD)
        setTextColor(if (primary) Color.WHITE else Color.WHITE)
        stateListAnimator = null
        background = GradientDrawable().apply {
            cornerRadius = dp(28).toFloat()
            if (primary) setColor(NAVY) else {
                setColor(Color.argb(31, 255, 255, 255))
                setStroke(dp(1), Color.argb(61, 255, 255, 255))
            }
        }
        setOnClickListener { onClick() }
    }

    private fun openPrody(route: String) {
        startActivity(
            Intent(this, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
                .putExtra(MainActivity.EXTRA_ROUTE, route)
        )
        finish()
    }

    @Deprecated("Back leaves the blocked app: go home instead of revealing it.")
    override fun onBackPressed() {
        startActivity(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        finish()
    }

    companion object {
        const val EXTRA_PACKAGE = "package"
        const val EXTRA_LABEL = "label"
        private val NAVY = Color.parseColor("#1E3A8A")
        private val NAVY_DARK = Color.parseColor("#10245E")
        private val NIGHT = Color.parseColor("#16307A")
    }
}
