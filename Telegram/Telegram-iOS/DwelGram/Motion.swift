import Foundation
import Lottie
import SwiftUI

struct DwelMotion: UIViewRepresentable {
    let name: String
    func makeUIView(context: Context) -> AnimationView {
        let view = AnimationView()
        view.contentMode = .scaleAspectFit
        view.loopMode = .loop
        if let url = Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "Animations"),
           let data = try? Data(contentsOf: url),
           let animation = try? JSONDecoder().decode(Lottie.Animation.self, from: data) {
            view.animation = animation
            view.play()
        } else {
            let label = UILabel()
            label.text = name
            label.sizeToFit()
            view.addSubview(label)
        }
        return view
    }
    func updateUIView(_ uiView: AnimationView, context: Context) {}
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
