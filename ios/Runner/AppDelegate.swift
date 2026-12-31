import UIKit
import Flutter
import GoogleMobileAds
import google_mobile_ads

@UIApplicationMain
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    FLTGoogleMobileAdsPlugin.registerNativeAdFactory(
      self, factoryId: "movieDiaryCompact", nativeAdFactory: MovieDiaryNativeAdFactory())
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

/// Auto Layout bounds every registered asset inside the actual SDK root.
final class MovieDiaryNativeAdFactory: NSObject, FLTNativeAdFactory {
  func createNativeAd(_ nativeAd: GADNativeAd,
                      customOptions: [AnyHashable: Any]? = nil) -> GADNativeAdView? {
    let root = GADNativeAdView()
    // Flutter owns the outer MovieDiary card. A clear SDK root prevents a
    // second rounded boundary from appearing inside that card.
    root.backgroundColor = .clear
    func label(_ text: String?, _ size: CGFloat, lines: Int = 1) -> UILabel {
      let view = UILabel()
      view.text = text
      view.font = .systemFont(ofSize: size)
      view.textColor = UIColor(red: 23/255, green: 32/255, blue: 51/255, alpha: 1)
      view.numberOfLines = lines
      view.lineBreakMode = .byTruncatingTail
      return view
    }
    func place(_ view: UIView, left: CGFloat, top: CGFloat, height: CGFloat, width: CGFloat? = nil) {
      view.translatesAutoresizingMaskIntoConstraints = false
      root.addSubview(view)
      var constraints = [
        view.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: left),
        view.topAnchor.constraint(equalTo: root.topAnchor, constant: top),
        view.heightAnchor.constraint(equalToConstant: height)
      ]
      if let width = width {
        constraints.append(view.widthAnchor.constraint(equalToConstant: width))
      } else {
        constraints.append(view.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -8))
      }
      NSLayoutConstraint.activate(constraints)
    }
    place(label("Sponsored", 12), left: 8, top: 8, height: 16, width: 120)
    let media = GADMediaView()
    media.mediaContent = nativeAd.mediaContent
    media.layer.cornerRadius = 16
    media.clipsToBounds = true
    place(media, left: 8, top: 32, height: 120, width: 120)
    root.mediaView = media
    let headline = label(nativeAd.headline, 15, lines: 2)
    headline.font = .systemFont(ofSize: 15, weight: .semibold)
    place(headline, left: 140, top: 32, height: 40)
    root.headlineView = headline
    let advertiser = label(nativeAd.advertiser, 12)
    advertiser.textColor = UIColor(red: 89/255, green: 101/255, blue: 122/255, alpha: 1)
    advertiser.isHidden = nativeAd.advertiser?.isEmpty ?? true
    place(advertiser, left: 140, top: 76, height: 20)
    root.advertiserView = advertiser
    let cta = UIButton(type: .system)
    cta.setTitle(nativeAd.callToAction, for: .normal)
    cta.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
    cta.titleLabel?.lineBreakMode = .byTruncatingTail
    cta.setTitleColor(.white, for: .normal)
    cta.backgroundColor = UIColor(red: 77/255, green: 85/255, blue: 217/255, alpha: 1)
    cta.layer.cornerRadius = 20
    cta.isHidden = nativeAd.callToAction?.isEmpty ?? true
    cta.isUserInteractionEnabled = false
    place(cta, left: 140, top: 108, height: 44)
    root.callToActionView = cta
    let choices = GADAdChoicesView()
    choices.translatesAutoresizingMaskIntoConstraints = false
    root.addSubview(choices)
    NSLayoutConstraint.activate([
      choices.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -8),
      choices.topAnchor.constraint(equalTo: root.topAnchor, constant: 8),
      choices.widthAnchor.constraint(equalToConstant: 24),
      choices.heightAnchor.constraint(equalToConstant: 24)
    ])
    root.adChoicesView = choices
    root.nativeAd = nativeAd
    return root
  }
}
