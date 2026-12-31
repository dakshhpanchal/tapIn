package com.tapin.app

import android.app.Activity
import android.graphics.Typeface
import android.os.Bundle
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.LeadingMarginSpan
import android.text.style.RelativeSizeSpan
import android.text.style.StyleSpan
import android.widget.ScrollView
import android.widget.TextView

/**
 * tapIn's privacy policy, for Health Connect's "privacy policy" links.
 *
 * Its own small screen, not the app: Health Connect asks from the middle of
 * its permission screen, and going back has to land there again. It reads the
 * file the in-app policy screen shows, see `privacy_policy_screen.dart`.
 */
class PrivacyPolicyActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val side = (20 * resources.displayMetrics.density).toInt()
        val text = TextView(this).apply {
            textSize = 15f
            setLineSpacing(0f, 1.25f)
            setTextIsSelectable(true)
            setPadding(side, side, side, side)
            text = policy()
        }
        setContentView(
            ScrollView(this).apply {
                fitsSystemWindows = true
                addView(text)
            },
        )
    }

    private fun policy(): CharSequence {
        val indent = (14 * resources.displayMetrics.density).toInt()
        val out = SpannableStringBuilder()
        val lines = assets.open(FILE).bufferedReader().use { it.readLines() }
        for (line in lines) {
            val start = out.length
            when {
                line.startsWith("# ") -> {
                    out.append(line.substring(2))
                    out.setSpan(StyleSpan(Typeface.BOLD), start, out.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                    out.setSpan(RelativeSizeSpan(1.2f), start, out.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                }
                line.startsWith("- ") -> {
                    out.append("•  ").append(line.substring(2))
                    out.setSpan(LeadingMarginSpan.Standard(0, indent), start, out.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                }
                else -> out.append(line)
            }
            out.append("\n")
        }
        return out
    }

    private companion object {
        const val FILE = "flutter_assets/assets/legal/privacy_policy.txt"
    }
}
