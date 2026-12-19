import SwiftUI
import UIKit

extension Letter {
    func address(for user: String) -> String {
        sender == user || recipient.hasPrefix("#") || recipient.hasPrefix("!") ? recipient : sender
    }
}

@available(iOS 16.0, *)
struct DialogLine: View {
    let item: Letter
    let user: String
    var body: some View {
        let address = item.address(for: user)
        HStack(spacing: 12) {
            Circle().fill(Color.blue.gradient).frame(width: 50, height: 50)
                .overlay(Text(String(address.suffix(2))).font(.headline).foregroundColor(.white))
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(address).font(.headline).lineLimit(1)
                    Spacer()
                    Text(chatListTimestamp(item.sent, now: Date())).font(.caption).foregroundColor(.secondary)
                }
                Text(item.body).lineLimit(2).foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

@available(iOS 16.0, *)
struct ThreadScreen: View {
    let user: String
    let address: String
    let fetch: (Int?) async throws -> [Letter]
    let post: (String,[String:String]) async throws -> Void
    let showProfile: () -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("dwelSize") private var size = 17.0
    @AppStorage("dwelRefresh") private var automatic = true
    @State private var messages: [Letter] = []
    @State private var draft = ""
    @State private var editing: Int?
    @State private var feedback = ""
    @State private var sending = false
    @State private var more = false
    @State private var generation = 0

    func load(older: Bool = false) async {
        generation += 1
        let current = generation
        do {
            let page = try await fetch(older ? messages.first?.id : nil)
            guard current == generation, !Task.isCancelled else { return }
            if older {
                messages.insert(contentsOf: page, at: 0)
            } else {
                if page.count == 100, let start = page.first?.id {
                    messages = messages.filter { $0.id < start } + page
                } else {
                    messages = page
                }
            }
            if older || messages.count <= 100 { more = page.count == 100 }
            feedback = ""
        } catch { if !Task.isCancelled { feedback = error.localizedDescription } }
    }

    func submit(remove: Int? = nil) {
        guard !sending else { return }
        sending = true
        Task { @MainActor in
            defer { sending = false }
            do {
                if let remove {
                    try await post("change",["id":String(remove)])
                } else if let editing {
                    try await post("change",["id":String(editing),"body":draft])
                } else {
                    try await post("messages",["number":address,"body":draft])
                }
                if remove == nil || remove == editing { draft = ""; editing = nil }
                if let remove { messages.removeAll { $0.id == remove } }
                await load()
            } catch { feedback = error.localizedDescription }
        }
    }

    func bubble(_ item: Letter) -> some View {
        let mine = item.sender == user
        return VStack(alignment: .leading, spacing: 4) {
            if !mine && address.hasPrefix("#") { Text(item.sender).font(.caption.bold()).foregroundColor(.blue) }
            Text(item.body).font(.system(size: size))
            Text(Date(timeIntervalSince1970: Double(item.sent)), style: .time)
                .font(.caption2).foregroundColor(.secondary)
        }
        .padding(11)
        .background(mine ? Color.green.opacity(0.22) : Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16))
        .contextMenu {
            Button("Скопировать") { UIPasteboard.general.string = item.body }
            if mine {
                Button("Изменить") { draft = item.body; editing = item.id }
                Button("Удалить у всех", role: .destructive) { submit(remove: item.id) }
            }
        }
        .padding(mine ? .leading : .trailing, 48)
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
    }

    var body: some View {
        VStack(spacing: 6) {
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 6) {
                        if more { Button("Ранее") { Task { await load(older: true) } } }
                        ForEach(messages) { item in bubble(item).id(item.id) }
                    }.padding()
                }
                .onChange(of: messages.last?.id) { id in
                    if let id { reader.scrollTo(id, anchor: .bottom) }
                }
                .refreshable { await load() }
            }
            if !feedback.isEmpty { Text(feedback).font(.caption).foregroundColor(.red) }
            if editing != nil {
                Button("Отменить редактирование") { draft = ""; editing = nil }
            }
            HStack {
                TextField("Сообщение", text: $draft, axis: .vertical)
                    .lineLimit(1...5).textFieldStyle(.roundedBorder)
                Button { submit() } label: {
                    Image(systemName: editing == nil ? "arrow.up.circle.fill" : "checkmark.circle.fill").font(.title)
                }.disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }.disabled(sending).padding(.horizontal).padding(.bottom, 8)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(address).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if address.hasPrefix("+") { Button("Профиль", action: showProfile) }
        }
        .task(id: automatic) {
            await load()
            while automatic && !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 10_000_000_000) } catch { break }
                if !sending { await load() }
            }
        }
        .onChange(of: user) { if $0.isEmpty { dismiss() } }
    }
}
