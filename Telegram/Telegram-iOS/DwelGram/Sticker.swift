import SwiftUI
import ImageIO

struct DwelSticker:View {
    static let names=["sticker_lottie","DGVideo","DGRaster","sticker","DGClip","Celebrate","Cake","Diamond","GiftUnpack","GiftUpgraded","HandWaveEmoji","TwoFactorSetupMonkeyIdle","Dice_Rolling","Football_Bouncing","Basketball_Bouncing","PremiumStar"]
    static let gifts=StoreGift.all.map{"gift"+$0.key}
    static let models=StoreGift.collections.map{"model"+$0.key}
    static func message(_ name:String)->String {"[DwelGram:sticker:"+name+"]"}
    private static let identifiers=Dictionary(uniqueKeysWithValues:(names+gifts+models).map{(message($0),$0)})
    static func decode(_ text:String)->String? {text.hasPrefix("[DwelGram:") ? identifiers[text]:nil}
    let name:String
    var body:some View {
        Group {
            if name=="DGRaster" {bundledArt(name).resizable().scaledToFit()}
            else if name=="DGVideo" || name=="DGClip" {VideoSticker(name:name)}
            else {DwelMotion(name:name)}
        }.id(name).allowsHitTesting(false).accessibilityLabel("Стикер")
    }
}

private struct VideoSticker:UIViewRepresentable {
    let name:String
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("dwelMotion") private var motion=true
    func makeUIView(context:Context)->UIImageView {
        let view=UIImageView()
        view.contentMode = .scaleAspectFit
        view.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        view.setContentCompressionResistancePriority(.defaultLow,for:.vertical)
        guard let url=Bundle.main.url(forResource:name,withExtension:"apng"),
              let source=CGImageSourceCreateWithURL(url as CFURL,nil) else{return view}
        let frames=(0..<CGImageSourceGetCount(source)).compactMap { i in
            CGImageSourceCreateImageAtIndex(source,i,nil).map{UIImage(cgImage:$0)}
        }
        view.image=frames.first
        view.animationImages=frames
        view.animationDuration=Double(frames.count)/30
        return view
    }
    func updateUIView(_ view:UIImageView,context:Context) {
        if motion && !reduce && !view.isAnimating {view.startAnimating()}
        if !motion || reduce {view.stopAnimating()}
    }
    static func dismantleUIView(_ view:UIImageView,coordinator:()) {view.stopAnimating();view.animationImages=nil}
}

struct AnimatedLine:View {
    let text:String
    static func supported(_ text:String)->Bool {
        (1...4).contains(text.count) && text.allSatisfy{DwelEmoji.animated[String($0)] != nil}
    }
    var body:some View {
        HStack(spacing:2) {
            ForEach(Array(text.enumerated()),id:\.offset) { _,character in
                if let name=DwelEmoji.animated[String(character)] {
                    DwelMotion(name:name).id(name).frame(width:text.count==1 ? 90:44,height:text.count==1 ? 90:44)
                }
            }
        }.accessibilityLabel(text)
    }
}
