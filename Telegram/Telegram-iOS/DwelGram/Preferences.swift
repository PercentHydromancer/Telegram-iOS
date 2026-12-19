import SwiftUI

@available(iOS 16.0, *)
struct ChatPreferences: View {
    @AppStorage("dwelWallpaper") private var wallpaper = 0
    @AppStorage("dwelIntensity") private var intensity = 0.16
    @AppStorage("dwelPreview") private var preview = true
    @AppStorage("dwelPhotos") private var photos = true
    @AppStorage("dwelMotion") private var motion = true
    @AppStorage("dwelRadius") private var radius = 16.0
    @AppStorage("dwelBubble") private var color = 0

    var body: some View {
        Section("Чаты") {
            Picker("Фон чата", selection: $wallpaper) {
                Text("Дневной").tag(0)
                Text("Классический").tag(1)
                Text("Без узора").tag(2)
            }
            if wallpaper != 2 {
                Text("Интенсивность узора")
                Slider(value: $intensity, in: 0...0.5)
            }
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
            }.padding().background(ChatWallpaper()).clipShape(RoundedRectangle(cornerRadius:12))
        }
    }

    static func tint(_ index: Int) -> Color {
        let color: Color = index == 1 ? .blue : index == 2 ? .purple : .green
        return Color(uiColor: UIColor { traits in UIColor(color).withAlphaComponent(traits.userInterfaceStyle == .dark ? 0.42 : 0.32) })
    }
}
