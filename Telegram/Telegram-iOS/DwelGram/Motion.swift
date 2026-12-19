import Foundation
import Lottie
import SwiftUI

private let motionCache:NSCache<NSString,Lottie.Animation> = {
    let cache=NSCache<NSString,Lottie.Animation>()
    cache.countLimit=36
    return cache
}()

struct DwelMotion: UIViewRepresentable {
    @AppStorage("dwelMotion") private var motion = true
    let name: String
    func makeUIView(context: Context) -> AnimationView {
        let view = AnimationView()
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .vertical)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        view.contentMode = .scaleAspectFit
        view.loopMode = .loop
        // The original action glyphs use white fills on a colored surface.
        if ["PremiumStar","anim_flame_1","GiftUnpack","GiftUpgraded"].contains(name) {
            view.backgroundColor = name=="anim_flame_1" ? .systemOrange : .systemIndigo
            view.layer.cornerRadius=9
            view.clipsToBounds=true
        }
        if let cached=motionCache.object(forKey:name as NSString) {
            view.animation=cached
        } else if let url=Bundle.main.url(forResource:name,withExtension:"json",subdirectory:"Animations"),
                  let bytes=try? Data(contentsOf:url),
                  let decoded=try? JSONDecoder().decode(Lottie.Animation.self,from:bytes) {
            motionCache.setObject(decoded,forKey:name as NSString)
            view.animation=decoded
        }
        if motion {view.play()} else {view.currentProgress=0.5}
        return view
    }
    @available(iOS 16.0, *)
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: AnimationView, context: Context) -> CGSize? {
        let side = proposal.height ?? proposal.width ?? 100
        return CGSize(width: proposal.width ?? side, height: side)
    }
    func updateUIView(_ uiView: AnimationView, context: Context) {
        if motion {
            if !uiView.isAnimationPlaying { uiView.play() }
        } else {
            uiView.pause()
            uiView.currentProgress = 0.5
        }
    }
    static func dismantleUIView(_ uiView: AnimationView, coordinator: ()) { uiView.stop() }
}

struct MotionGallery: View {
    private let names: [String] = {
        guard let url = Bundle.main.url(forResource: "index", withExtension: "json", subdirectory: "Animations"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([String].self, from: data)) ?? []
    }()
    var body: some View {
        List(names, id: \.self) { name in
            HStack {
                DwelMotion(name: name).frame(width: 84, height: 84)
                Text(name).font(.caption)
            }
        }.navigationTitle("Анимации")
    }
}
