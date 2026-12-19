import SwiftUI

struct ChatWallpaper: View {
    @Environment(\.colorScheme) private var scheme
    @AppStorage("dwelWallpaper") private var wallpaper = 0
    @AppStorage("dwelIntensity") private var intensity = 0.16

    private static let patterns: [UIImage?] = ["Day","Classic"].map { name in
        guard let path = Bundle.main.path(forResource:name,ofType:"png") else { return nil }
        return UIImage(contentsOfFile:path)
    }

    var body: some View {
        let dark = scheme == .dark
        let colors = dark ? [0x142433,0x1c3443,0x1c2438] : [0xdbddbb,0x6ba587,0xd5d88d,0x88b884]
        LinearGradient(colors: colors.map { rgb in
            Color(red: Double(rgb >> 16)/255, green: Double((rgb >> 8) & 255)/255, blue: Double(rgb & 255)/255)
        }, startPoint: .topLeading, endPoint: .bottomTrailing)
        .overlay {
            if Self.patterns.indices.contains(wallpaper), let pattern = Self.patterns[wallpaper] {
                GeometryReader { geo in
                    (dark ? Color.white : Color.black)
                        .mask(Image(uiImage:pattern).resizable().scaledToFill()
                            .frame(width:geo.size.width,height:geo.size.height))
                        .opacity(intensity)
                }.clipped()
            }
        }
    }
}

@available(iOS 16.0, *)
struct NumberBot: View {
    let issue: (String) async throws -> [String:String]
    let accept: (String,[String:String]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var section = ""
    @State private var code = ""
    @State private var result = [String:String]()
    @State private var busy = false
    @State private var started=false
    @State private var message = ""

    func request(_ prefix: String) {
        guard !busy else { return }
        busy = true
        message = ""
        Task { @MainActor in
            defer { busy = false }
            do {
                let response = try await issue(prefix)
                guard response["number"]?.hasPrefix(prefix) == true, response["proof"] != nil else {
                    throw URLError(.cannotParseResponse)
                }
                code = prefix
                result = response
            } catch { message = error.localizedDescription }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading,spacing: 12) {
                    if !started {Button("/start · Запустить"){withAnimation{started=true}}.buttonStyle(.borderedProminent)} else {
                    Text("Привет! Я бот DwelGram. Выберите раздел.")
                        .padding().background(.background,in:RoundedRectangle(cornerRadius:16))
                    HStack {
                        ForEach(["Номера","Донат","Звёзды"],id: \.self) { item in
                            Button(item) { section = item }.buttonStyle(.borderedProminent)
                        }
                    }
                    if section == "Номера" {
                        if let number = result["number"] {
                            Text("Ваш номер DwelGram\n" + displayPhone(number) + "\nЗавершите регистрацию в течение 30 минут на этом устройстве.")
                                .textSelection(.enabled).padding().background(.background,in:RoundedRectangle(cornerRadius:16))
                            Button("Использовать номер") { accept(code,result) }.buttonStyle(.borderedProminent)
                        } else {
                            ForEach(["+7","+380","+888"],id: \.self) { prefix in
                                Button(prefix + (prefix == "+7" ? "  Россия" : prefix == "+380" ? "  Украина" : "  Анонимный")) {
                                    request(prefix)
                                }.buttonStyle(.borderedProminent)
                            }
                        }
                    } else if !section.isEmpty {
                        Text(section == "Донат" ? "Приём донатов пока отключён." : "Начальный баланс — 0 ⭐. После входа баланс доступен в профиле.")
                            .padding().background(.background,in:RoundedRectangle(cornerRadius:16))
                    }
                    }
                    if busy { ProgressView() }
                    if !message.isEmpty { Text(message).padding().background(.background) }
                }.frame(maxWidth:.infinity,alignment:.leading).padding().disabled(busy)
            }.background(ChatWallpaper())
            .navigationTitle("Бот DwelGram").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Закрыть") { dismiss() }.disabled(busy) }
        }.interactiveDismissDisabled(busy)
    }
}
