import SwiftUI
import GoogleMobileAds

struct BannerAdView: UIViewRepresentable {

    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: AdSizeBanner)

        // Google's TEST banner ID — use this while developing.
        banner.adUnitID = "ca-app-pub-3940256099942544/2934735716"
        banner.load(Request())

        return banner
    }

    func updateUIView(_ uiView: BannerView, context: Context) {
    }
}
