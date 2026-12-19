import SwiftUI

@available(iOS 16.0, *)
struct ChatPreferences: View {
    @AppStorage("dwelPreview") private var preview = true
    @AppStorage("dwelPhotos") private var photos = true
    @AppStorage("dwelMotion") private var motion = true
    @AppStorage("dwelRadius") private var radius = 16.0
    @AppStorage("dwelBubble") private var color = 0

    var body: some View {
        Section("Чаты") {
            Toggle("Текст сообщений в списке чатов", isOn: $preview)
            Toggle("Загружать фото автоматически", isOn: $photos)
            Toggle("Воспроизводить анимации Lottie", isOn: $motion)
            Picker("Цвет моих сообщений", selection: $color) {
                Text("Зелёный").tag(0)
                Text("Голубой").tag(1)
                Text("Сиреневый").tag(2)
            }
            Text("Скругление сообщений")
            Slider(value: $radius, in: 0...24, step: 1)
            HStack {
                Spacer()
                Text("Пример сообщения").padding(11)
                    .background(Self.tint(color), in: RoundedRectangle(cornerRadius: radius))
            }
        }
    }

    static func tint(_ index: Int) -> Color {
        let color: Color = index == 1 ? .blue : index == 2 ? .purple : .green
        return color.opacity(0.22)
    }
}
