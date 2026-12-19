import Foundation
import Lottie
import SwiftUI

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
        if let url = Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "Animations"),
           let data = try? Data(contentsOf: url),
           let animation = try? JSONDecoder().decode(Lottie.Animation.self, from: data) {
            view.animation = animation
            if motion { view.play() } else { view.currentProgress = 0.5 }
        } else {
            let label = UILabel()
            label.text = name
            label.sizeToFit()
            view.addSubview(label)
        }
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
