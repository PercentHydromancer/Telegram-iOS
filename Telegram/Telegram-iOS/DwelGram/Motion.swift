import Foundation
import Lottie
import SwiftUI

private let motionCache:NSCache<NSString,Lottie.Animation> = {
    let cache=NSCache<NSString,Lottie.Animation>()
    cache.countLimit=36
    return cache
}()

private let motionDecoders:OperationQueue = {
    let queue=OperationQueue()
    queue.name="org.dwelgram.animations"
    queue.maxConcurrentOperationCount=2
    queue.qualityOfService = .userInitiated
    return queue
}()

struct DwelMotion: UIViewRepresentable {
    @Environment(\.accessibilityReduceMotion) private var reduce
    final class Coordinator {
        var request:Operation?
        var name=""
        var play=false
        deinit {request?.cancel()}
    }
    func makeCoordinator()->Coordinator {Coordinator()}
    @AppStorage("dwelMotion") private var motion = true
    let name: String
    func makeUIView(context: Context) -> AnimationView {
        let view = AnimationView()
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .vertical)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        view.contentMode = .scaleAspectFit
        view.loopMode = name.hasPrefix("Tab") ? .playOnce:.loop
        // The original action glyphs use white fills on a colored surface.
        if ["PremiumStar","anim_flame_1","GiftUnpack","GiftUpgraded"].contains(name) {
            view.backgroundColor = name=="anim_flame_1" ? .systemOrange : .systemIndigo
            view.layer.cornerRadius=9
            view.clipsToBounds=true
        }
        view.backgroundBehavior = .pauseAndRestore
        return view
    }
    @available(iOS 16.0, *)
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: AnimationView, context: Context) -> CGSize? {
        let side = proposal.height ?? proposal.width ?? 100
        return CGSize(width: proposal.width ?? side, height: side)
    }
    func updateUIView(_ uiView: AnimationView, context: Context) {
        let state=context.coordinator
        let shouldResume = !state.play || name != state.name
        state.play=motion && !reduce
        if state.name != name {
            state.request?.cancel()
            state.name=name
            uiView.stop()
            uiView.animation=nil
            if let cached=motionCache.object(forKey:name as NSString) {
                uiView.animation=cached
            } else {
                let key=name
                let request=BlockOperation()
                request.addExecutionBlock { [weak uiView, weak request, weak state] in
                    guard request?.isCancelled==false,
                          let url=Bundle.main.url(forResource:key,withExtension:"json",subdirectory:"Animations"),
                          let bytes=try? Data(contentsOf:url),
                          let animation=try? JSONDecoder().decode(Lottie.Animation.self,from:bytes) else{return}
                    motionCache.setObject(animation,forKey:key as NSString)
                    DispatchQueue.main.async { [weak uiView, weak state, weak request] in
                        guard let state,let uiView,let request,state.request === request,!request.isCancelled else{return}
                        uiView.animation=animation
                        if state.play {uiView.play()} else {uiView.currentProgress=0.5}
                    }
                }
                state.request=request
                motionDecoders.addOperation(request)
            }
        }
        guard uiView.animation != nil else{return}
        if state.play {
            if !uiView.isAnimationPlaying && (shouldResume || !name.hasPrefix("Tab")) {uiView.play()}
        } else {
            uiView.pause()
            uiView.currentProgress=0.5
        }
    }
    static func dismantleUIView(_ uiView: AnimationView, coordinator: Coordinator) {
        coordinator.request?.cancel()
        uiView.stop()
        uiView.animation=nil
    }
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
