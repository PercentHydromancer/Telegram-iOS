#if !DWEL_IPA
import AvatarPlaceholderColors
#endif
import Foundation
import SwiftUI
import UIKit

@available(iOS 16.0, *)
@objc(DwelGramDelegate)
final class DwelGramDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = UIHostingController(rootView: Messenger())
        self.window = window
        window.makeKeyAndVisible()
        return true
    }
}

struct DwelProfile: Identifiable, Decodable {
    let number: String
    let title: String?
    let canAdmin: Bool
    let serial: Int?
    let animation: String?
    var id: String { number }
}

struct DwelStats: Decodable {
    let accounts, messages: Int
}

@available(iOS 16.0, *)
struct ProfileCard: View {
    let profile: DwelProfile
    let stats: DwelStats?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 12) {
                        let index = profile.number.utf8.reduce(0) { $0 + Int($1) } % avatarPlaceholderGradientColors.count
                        let colors = avatarPlaceholderGradientColors[index].map { Color(uiColor: $0) }
                        Circle()
                            .fill(LinearGradient(colors: colors, startPoint: .bottom, endPoint: .top))
                            .frame(width: 96, height: 96)
                            .overlay(Text(String(profile.number.suffix(2))).font(.largeTitle.bold()).foregroundColor(.white))
                        Text(profile.number).font(.headline).textSelection(.enabled)
                        if let title = profile.title {
                            Label(title, systemImage: "checkmark.seal.fill")
                                .font(.subheadline.bold()).foregroundColor(.blue)
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(Color.blue.opacity(0.1), in: Capsule())
                        }
                    }
                    .frame(maxWidth: .infinity).padding(.vertical)
                }
                if let serial = profile.serial, let animation = profile.animation {
                    Section("Коллекция DwelGram") {
                        DwelMotion(name: animation).frame(height: 140)
                        Text("Подарок №\(serial)")
                    }
                }
                if profile.canAdmin, let stats {
                    Section("Администратор DwelGram") {
                        LabeledContent("Аккаунты", value: String(stats.accounts))
                        LabeledContent("Сообщения", value: String(stats.messages))
                    }
                }
            }
            .navigationTitle("Профиль")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Готово") { dismiss() } }
        }
    }
}

struct Letter: Identifiable, Decodable {
    let id, sent: Int
    let sender, recipient, body: String
}

@available(iOS 16.0, *)
struct Messenger: View {
    @State private var profile: DwelProfile?
    @State private var stats: DwelStats?
    @AppStorage("dwelServer") private var server = ""
    @State private var number = ""
    @State private var ticket = ""
    @State private var token = ""
    @State private var peer = ""
    @State private var draft = ""
    @State private var letters: [Letter] = []
    @State private var requested = false
    @State private var busy = false
    @State private var error = ""

    func request(_ path: String, _ fields: [String:String]? = nil, target: String? = nil) async throws -> Data {
        guard let base = URL(string: server), base.scheme == "https",
              base.host != nil, base.user == nil, base.password == nil,
              base.query == nil, base.fragment == nil else {
            throw NSError(domain: "DwelGram", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Укажи HTTPS-адрес сервера DwelGram."
            ])
        }
        var url = base.appendingPathComponent(path)
        if let target {
            let encoded = target.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
            guard let full = URL(string: url.absoluteString + "?number=" + encoded) else {
                throw URLError(.badURL)
            }
            url = full
        }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        if let fields {
            req.httpMethod = "POST"
            req.httpBody = try JSONEncoder().encode(fields)
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if !token.isEmpty {
            req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            if status == 401 && !token.isEmpty { reset() }
            let reasons = [401:"Подтверди вход в боте. Запрос действует пять минут.", 404:"Номер не найден.",
                           422:"Проверь номер и введённые данные.", 429:"Слишком много запросов. Попробуй позже.",
                           503:"Не удалось отправить запрос через бота."]
            throw NSError(domain: "DwelGram", code: status, userInfo: [
                NSLocalizedDescriptionKey: reasons[status] ?? "Сервер недоступен."
            ])
        }
        return data
    }

    func openProfile(_ target: String? = nil) {
        run {
            let data = try await request("profile", target: target)
            let result = try JSONDecoder().decode(DwelProfile.self, from: data)
            stats = nil
            if result.canAdmin {
                let metrics = try await request("admin/stats")
                stats = try JSONDecoder().decode(DwelStats.self, from: metrics)
            }
            profile = result
        }
    }

    func reset() {
        profile = nil
        stats = nil
        token = ""; letters = []; draft = ""; peer = ""; number = ""
        requested = false; ticket = ""; error = ""
    }

    func run(_ action: @escaping @MainActor () async throws -> Void) {
        busy = true
        error = ""
        Task { @MainActor in
            defer { busy = false }
            do { try await action() }
            catch { self.error = error.localizedDescription }
        }
    }

    func refresh() async throws {
        let data = try await request("messages")
        letters = try JSONDecoder().decode([Letter].self, from: data)
    }

    var conversations: [String] {
        var seen = Set<String>()
        return letters.reversed().compactMap { item in
            let other = item.sender == number ? item.recipient : item.sender
            return seen.insert(other).inserted ? other : nil
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if token.isEmpty {
                    DwelMotion(name: "IntroPhone").frame(height: 130)
                    NavigationLink("Анимации") { MotionGallery() }
                    Section("Сервер DwelGram") {
                        TextField("https://…", text: $server)
                            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                            .onChange(of: server) { _ in requested = false; ticket = "" }
                        Text("Используй только доверенный сервер.").font(.caption)
                    }
                    Section("Вход в DwelGram") {
                        Text("Отправь /start боту и скопируй номер из раздела «Номера».")
                        TextField("+788394939", text: $number)
                            .autocorrectionDisabled().textInputAutocapitalization(.characters)
                            .onChange(of: number) { _ in requested = false; ticket = "" }
                        Button(requested ? "Повторить запрос" : "Подтвердить через бота") {
                            run {
                                let data = try await request("approve", ["number":number])
                                ticket = try JSONDecoder().decode([String:String].self, from: data)["ticket"] ?? ""
                                requested = true
                            }
                        }.disabled(number.isEmpty)
                        if requested {
                            Text("В боте нажми «Подтвердить вход», затем вернись сюда.")
                            Button("Войти") {
                                run {
                                    let data = try await request("login", ["number":number,"ticket":ticket])
                                    token = try JSONDecoder().decode([String:String].self, from: data)["token"] ?? ""
                                    ticket = ""
                                    try await refresh()
                                }
                            }
                        }
                    }
                } else {
                    Section(number) {
                        Button { openProfile() } label: {
                            Label("Мой профиль", systemImage: "person.crop.circle")
                        }
                        Button("Обновить сообщения") { run { try await refresh() } }
                        Button("Выйти", role: .destructive) { reset() }
                    }
                    Section("Диалоги") {
                        TextField("Номер собеседника", text: $peer)
                            .autocorrectionDisabled().textInputAutocapitalization(.characters)
                            .onChange(of: peer) { _ in draft = "" }
                        ForEach(conversations, id: \.self) { other in
                            Button(other) { peer = other }
                        }
                    }
                    if !peer.isEmpty {
                        Section(peer) {
                            Button("Профиль собеседника") { openProfile(peer) }
                            TextField("Сообщение", text: $draft, axis: .vertical)
                            Button("Отправить") {
                                run {
                                    _ = try await request("messages", ["number":peer,"body":draft])
                                    draft = ""
                                    try await refresh()
                                }
                            }.disabled(draft.isEmpty)
                        }
                        Section("Переписка") {
                            ForEach(letters.reversed()) { item in
                                let mine = item.sender == number
                                if (mine ? item.recipient : item.sender) == peer {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text((mine ? "Вы" : peer) + " · " + chatListTimestamp(item.sent, now: Date()))
                                            .font(.caption.bold()).foregroundColor(.secondary)
                                        Text(item.body).textSelection(.enabled)
                                    }
                                    .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
                                }
                            }
                        }
                    }
                }
            }
            .disabled(busy)
            .navigationTitle("DwelGram")
            .sheet(item: $profile) { selected in
                ProfileCard(profile: selected, stats: stats)
            }
            .safeAreaInset(edge: .bottom) {
                if busy { ProgressView().padding() }
                if !error.isEmpty { Text(error).foregroundColor(.red).padding().background(.regularMaterial) }
            }
        }
    }
}
