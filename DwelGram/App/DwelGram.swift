import Foundation
import SwiftUI

@main
struct DwelGram: App {
    var body: some Scene { WindowGroup { Messenger() } }
}

struct Letter: Identifiable, Decodable {
    let id, sent: Int
    let sender, recipient, body: String
}

struct Messenger: View {
    // Loopback for the iOS simulator on the server's Mac.
    let base = URL(string: "http://127.0.0.1:8765")!
    @State private var number = ""
    @State private var code = ""
    @State private var token = ""
    @State private var peer = ""
    @State private var draft = ""
    @State private var letters: [Letter] = []
    @State private var requested = false
    @State private var busy = false
    @State private var error = ""

    func request(_ path: String, _ fields: [String:String]? = nil) async throws -> Data {
        var req = URLRequest(url: base.appendingPathComponent(path))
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
            let reasons = [401:"Код неверен или истёк срок входа.", 404:"Номер не найден.",
                           422:"Проверь номер и введённые данные.", 429:"Слишком много запросов. Попробуй позже.",
                           503:"Не удалось доставить код через бота."]
            throw NSError(domain: "DwelGram", code: status, userInfo: [
                NSLocalizedDescriptionKey: reasons[status] ?? "Сервер недоступен."
            ])
        }
        return data
    }

    func reset() {
        token = ""; letters = []; draft = ""; peer = ""; number = ""
        requested = false; code = ""; error = ""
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
                    Section("Вход в DwelGram") {
                        Text("Отправь /start боту и скопируй номер из раздела «Номера».")
                        TextField("+888-DG-12345678", text: $number)
                            .autocorrectionDisabled().textInputAutocapitalization(.characters)
                            .onChange(of: number) { _ in requested = false; code = "" }
                        Button(requested ? "Запросить код повторно" : "Получить код в боте") {
                            run {
                                _ = try await request("code", ["number":number])
                                requested = true
                            }
                        }.disabled(number.isEmpty)
                        if requested {
                            TextField("6 цифр из бота", text: $code).keyboardType(.numberPad)
                            Button("Войти") {
                                run {
                                    let data = try await request("login", ["number":number,"code":code])
                                    let result = try JSONDecoder().decode([String:String].self, from: data)
                                    token = result["token"] ?? ""
                                    code = ""
                                    try await refresh()
                                }
                            }.disabled(code.count != 6)
                        }
                    }
                } else {
                    Section(number) {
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
            .safeAreaInset(edge: .bottom) {
                if busy { ProgressView().padding() }
                if !error.isEmpty { Text(error).foregroundColor(.red).padding().background(.regularMaterial) }
            }
        }
    }
}
