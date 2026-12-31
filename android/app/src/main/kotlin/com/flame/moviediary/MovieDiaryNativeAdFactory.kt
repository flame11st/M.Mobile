package com.flame.moviediary

import android.content.Context
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.text.TextUtils
import android.view.Gravity
import android.view.View
import android.widget.FrameLayout
import android.widget.TextView
import com.google.android.gms.ads.nativead.AdChoicesView
import com.google.android.gms.ads.nativead.MediaView
import com.google.android.gms.ads.nativead.NativeAd
import com.google.android.gms.ads.nativead.NativeAdView
import io.flutter.plugins.googlemobileads.GoogleMobileAdsPlugin

/** All assets belong to the SDK root; media stays 120x120 dp at every phone width. */
class MovieDiaryNativeAdFactory(private val context: Context) : GoogleMobileAdsPlugin.NativeAdFactory {
    private fun dp(value: Int) = (value * context.resources.displayMetrics.density + .5f).toInt()

    override fun createNativeAd(nativeAd: NativeAd, customOptions: MutableMap<String, Any>?): NativeAdView {
        val root = NativeAdView(context)
        // Flutter owns the outer MovieDiary card. Keeping the SDK root clear
        // avoids a second rounded boundary being composited inside that card.
        root.setBackgroundColor(Color.TRANSPARENT)
        fun place(view: View, width: Int, height: Int, left: Int, top: Int, right: Int = 0) {
            root.addView(view, FrameLayout.LayoutParams(if (width < 0) width else dp(width), dp(height)).apply {
                leftMargin = dp(left)
                topMargin = dp(top)
                rightMargin = dp(right)
            })
        }
        fun label(text: String?, size: Float, lines: Int = 1) = TextView(context).apply {
            this.text = text
            textSize = size
            setTextColor(Color.rgb(23, 32, 51))
            maxLines = lines
            ellipsize = TextUtils.TruncateAt.END
            gravity = Gravity.CENTER_VERTICAL
            includeFontPadding = false
        }
        place(label("Sponsored", 12f), 120, 16, 8, 8)
        val media = MediaView(context).apply {
            background = GradientDrawable().apply {
                setColor(Color.TRANSPARENT)
                cornerRadius = dp(16).toFloat()
            }
            clipToOutline = true
        }
        place(media, 120, 120, 8, 32)
        media.mediaContent = nativeAd.mediaContent
        root.mediaView = media
        val headline = label(nativeAd.headline, 15f, 2).apply { setTypeface(typeface, Typeface.BOLD) }
        place(headline, -1, 40, 140, 32, 8)
        root.headlineView = headline
        val advertiser = label(nativeAd.advertiser, 12f).apply {
            setTextColor(Color.rgb(89, 101, 122))
            visibility = if (nativeAd.advertiser.isNullOrBlank()) View.INVISIBLE else View.VISIBLE
        }
        place(advertiser, -1, 20, 140, 76, 8)
        root.advertiserView = advertiser
        val cta = label(nativeAd.callToAction, 14f).apply {
            gravity = Gravity.CENTER
            setTextColor(Color.WHITE)
            background = GradientDrawable().apply {
                setColor(Color.rgb(77, 85, 217))
                cornerRadius = dp(20).toFloat()
            }
            visibility = if (nativeAd.callToAction.isNullOrBlank()) View.INVISIBLE else View.VISIBLE
            setPadding(dp(8), 0, dp(8), 0)
        }
        place(cta, -1, 44, 140, 108, 8)
        root.callToActionView = cta
        val choices = AdChoicesView(context)
        root.addView(choices, FrameLayout.LayoutParams(dp(24), dp(24), Gravity.TOP or Gravity.END).apply {
            topMargin = dp(8)
            rightMargin = dp(8)
        })
        root.adChoicesView = choices
        root.setNativeAd(nativeAd)
        return root
    }
}
