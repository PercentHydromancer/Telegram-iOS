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

    @AppStorage("dwelSize") private var textSize=17.0
    private var sample:some View {
        VStack(spacing:8) {
            Text("Привет! Как дела?").padding(.horizontal,10).padding(.vertical,6)
                .background(DGLayout.surface,in:BubbleContour(mine:false,above:false,below:false,radius:radius))
                .frame(maxWidth:.infinity,alignment:.leading)
            Text("Всё отлично!").padding(.horizontal,10).padding(.vertical,6)
                .background(Self.tint(color),in:BubbleContour(mine:true,above:false,below:false,radius:radius))
                .frame(maxWidth:.infinity,alignment:.trailing)
        }.font(.system(size:textSize)).padding(18).background(ChatWallpaper()).clipShape(RoundedRectangle(cornerRadius:20))
    }
    var body: some View {
        Section("Чаты") {
            sample.listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            HStack {Text("Размер текста");Spacer();Text(String(Int(textSize))).foregroundStyle(.secondary)}
            Slider(value:$textSize,in:14...28,step:1).accessibilityLabel("Размер текста")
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
            Toggle("Воспроизводить анимации", isOn: $motion)
            Picker("Цвет моих сообщений", selection: $color) {
                Text("Зелёный").tag(0)
                Text("Голубой").tag(1)
                Text("Сиреневый").tag(2)
            }
            Text("Скругление сообщений")
            Slider(value: $radius, in: 0...24, step: 1)
        }
    }

    static func tint(_ index: Int) -> Color {
        let color: Color = index == 1 ? .blue : index == 2 ? .purple : .green
        return Color(uiColor: UIColor { traits in
            if index == 0 && traits.userInterfaceStyle != .dark {return UIColor(red:225/255,green:1,blue:199/255,alpha:1)}
            let base = traits.userInterfaceStyle == .dark ? UIColor.black : UIColor.white
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            UIColor(color).resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a)
            let offset: CGFloat = base == UIColor.black ? 0.08 : 0.78
            return UIColor(red: offset + r * 0.22, green: offset + g * 0.22, blue: offset + b * 0.22, alpha: 1)
        })
    }
}
