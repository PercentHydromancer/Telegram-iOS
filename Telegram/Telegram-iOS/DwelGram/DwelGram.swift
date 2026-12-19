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
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-DwelThreadPreview") {
            window.rootViewController = UIHostingController(rootView: NavigationStack {
                ThreadScreen(user:"Я",address:"Аня",fetch:{ _ in
                    ["Привет! Как насчёт прогулки?", "Давай! Встретимся у парка?", "В шесть у главного входа 🌿", "До встречи!"].enumerated().map { index, text in
                        Letter(id:index,sent:1700000000 + index*65,photo:nil,sender:index % 2 == 0 ? "Аня" : "Я",recipient:index % 2 == 0 ? "Я" : "Аня",body:text,quoted:index==1 ? 0:nil,excerpt:index==1 ? "Привет! Как насчёт прогулки?":nil,author:index==1 ? "Аня":nil)
                    }
                },photoData:{ _ in Data() },voiceData:{ _ in Data() },post:{ _,_ in },showProfile:{})
            })
        }
        #endif
        window.makeKeyAndVisible()
        return true
    }
}

struct PlainGift: Decodable {
    let name: String
    let count: Int
}

struct DwelProfile: Identifiable, Decodable {
    let number: String
    let name: String?
    let avatar: String?
    let title: String?
    let canAdmin: Bool
    let stars: Int?
    let gifts: [PlainGift]?
    let serial: Int?
    let animation: String?
    var surname:String? = nil
    var handle:String? = nil
    var bio:String? = nil
    var birthday:String? = nil
    var birthdayVisibility:String? = nil
    var bioVisibility:String? = nil
    var onlineVisibility:String? = nil
    var lastSeen:Int? = nil
    var channel:String? = nil
    var automation:String? = nil
    var accent:String? = nil
    var collection:[Edition]? = nil
    var display:String { [name,surname].compactMap{$0}.filter{!$0.isEmpty}.joined(separator:" ") }
    var color:Color { accent=="orange" ? .orange : accent=="green" ? .green : accent=="purple" ? .purple : .blue }
    var id: String { number }
}

struct DwelStats: Decodable {
    let accounts, messages: Int
}

@available(iOS 16.0, *)
struct ProfileCard: View {
    let profile: DwelProfile
    let stats: DwelStats?
    let submit: (String, [String:String]) async throws -> String
    @State private var target = ""
    @State private var amount = ""
    @State private var gift = ""
    @State private var name = ""
    @State private var channel = false
    @State private var members = ""
    @State private var reply = ""
    @State private var status = ""
    @State private var working = false

    func perform(_ path: String, _ values: [String:String]) {
        guard !working else { return }
        working = true
        Task { @MainActor in
            defer { working = false }
            do { status = try await submit(path, values) }
            catch { status = error.localizedDescription }
        }
    }
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 12) {
                        let index = profile.number.utf8.reduce(0) { $0 + Int($1) } % avatarPlaceholderGradientColors.count
                        let colors = avatarPlaceholderGradientColors[index].map { Color(uiColor: $0) }
                        if let raw = profile.avatar, let bytes = Data(base64Encoded: raw), let image = UIImage(data: bytes) {
                            Image(uiImage:image).resizable().frame(width:96,height:96).clipShape(Circle())
                        } else {
                        Circle()
                            .fill(LinearGradient(colors: colors, startPoint: .bottom, endPoint: .top))
                            .frame(width: 96, height: 96)
                            .overlay(Text(String(profile.number.suffix(2))).font(.largeTitle.bold()).foregroundColor(.white))
                        }
                        if !profile.display.isEmpty { Text(profile.display).font(.title2.bold()).foregroundColor(profile.color) }
                        if let handle=profile.handle { Text("@"+handle) }
                        if let date=profile.birthday,!date.isEmpty {Label(BirthValue(date).display,systemImage:"birthday.cake")}
                        if let bio=profile.bio,!bio.isEmpty {Text(bio)}
                        if let channel=profile.channel,!channel.isEmpty {Text(channel)}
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
                if let stars = profile.stars {
                    LabeledContent("⭐ Звёзды DwelGram", value: String(stars))
                }
                if let gifts = profile.gifts, !gifts.isEmpty {
                    Section("Обычные подарки") {
                        ForEach(gifts, id: \.name) { gift in
                            NavigationLink {
                                VStack(spacing: 20) {
                                    DwelMotion(name: "GiftUnpack").frame(width: 180,height: 180)
                                    Text(gift.name).font(.title.bold())
                                    Text("В коллекции: "+String(gift.count))
                                    if profile.stars != nil {
                                        GiftSend(gift:gift.name,serial:nil) { perform("gifts/send",$0) }.disabled(working)
                                        Button("Улучшить бесплатно") { perform("gifts/upgrade",["gift":gift.name]) }.disabled(working)
                                        Text("Один обычный подарок станет коллекционным. Отменить улучшение нельзя.").font(.footnote).multilineTextAlignment(.center)
                                        Text(status)
                                    }
                                }.navigationTitle("Обычный подарок")
                            } label: {
                                Label(gift.name + " × " + String(gift.count), systemImage: "gift.fill")
                            }
                        }
                    }
                }
                if let editions=profile.collection {
                    Section("Коллекционные подарки") {
                        ForEach(editions) { edition in
                            HStack {
                                DwelMotion(name:"GiftUpgraded").frame(width:68,height:68).background(edition.color.opacity(0.18),in:RoundedRectangle(cornerRadius:14))
                                VStack(alignment:.leading) {
                                    Text(edition.name+" №"+String(edition.serial)).font(.headline)
                                    Text(edition.variant).foregroundColor(edition.color)
                                    if profile.stars != nil {
                                        GiftSend(gift:edition.name,serial:edition.serial) { perform("gifts/send",$0) }.disabled(working)
                                    }
                                }
                            }
                        }
                    }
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
                    ChannelAdmin { path,fields in perform(path,fields) }.disabled(working)
                    Section("Выдача звёзд и подарков") {
                        TextField("Номер • пусто для себя", text: $target)
                        TextField("Количество звёзд", text: $amount).keyboardType(.numberPad)
                        Picker("Обычный подарок", selection: $gift) {
                            Text("Без подарка").tag("")
                            ForEach(["Роза","Мишка","Сердце","Букет","Кольцо","Бриллиант","Кубок","Ракета","Торт","Подарок","Шампанское","Звезда"], id: \.self) { Text($0) }
                        }
                        Button("Выдать") {
                            var fields = ["number":target.isEmpty ? profile.number : target,
                                          "stars":amount.isEmpty ? "0" : amount]
                            if !gift.isEmpty { fields["gift"] = gift }
                            perform("admin/award", fields)
                        }.disabled(working || (amount.isEmpty && gift.isEmpty))
                    }
                    Section("Новая группа или канал") {
                        Toggle("Канал • пишет только владелец", isOn: $channel)
                        TextField("Название без пробелов", text: $name)
                        TextField("Номера через запятую", text: $members)
                        Button(channel ? "Создать канал" : "Создать чат") {
                            perform("spaces", ["name":name,"members":members,"channel":channel ? "true" : "false"])
                        }.disabled(working || name.isEmpty)
                    }
                    Section("Бот с автоматическим ответом") {
                        TextField("Имя без @", text: $name)
                        TextField("Ответ на каждое сообщение", text: $reply)
                        Button("Создать бота") {
                            perform("spaces", ["name":name,"reply":reply])
                        }.disabled(working || name.isEmpty || reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !status.isEmpty { Text(status).padding().background(.regularMaterial) }
            }
            .navigationTitle("Профиль")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Готово") { dismiss() } }
        }
    }
}

struct Letter: Identifiable, Decodable {
    let id, sent: Int
    let photo: Int?
    let sender, recipient, body: String
    var verified:Bool? = nil
    var alias:String? = nil
    var voice:Int? = nil
    var quoted:Int? = nil
    var excerpt:String? = nil
    var author:String? = nil
    var joined:Int? = nil
}

@available(iOS 16.0, *)
struct Messenger: View {
    @AppStorage("dwelTheme") private var theme = 0
    @AppStorage("dwelRefresh") private var automatic = true
    @AppStorage("dwelSize") private var fontSize = 17.0
    @State private var profile: DwelProfile?
    @State private var peers:[String:DwelProfile]=[:]
    @AppStorage("dwelBook") private var localBook=Data()
    private var contacts:[String:String] {
        (try? JSONDecoder().decode([String:[String:String]].self,from:localBook))?[number] ?? [:]
    }
    private func loadPeer(_ address:String,force:Bool=false) async {
        guard address.hasPrefix("+"),(force || peers[address]==nil),!token.isEmpty else{return}
        #if targetEnvironment(simulator)
        if token=="simulator-preview" {return}
        #endif
        guard let data=try? await request("profile",target:address),
              let peer=try? JSONDecoder().decode(DwelProfile.self,from:data),!Task.isCancelled else{return}
        peers[address]=peer
    }
    @State private var me: DwelProfile?
    @State private var editor=false
    @State private var invitations:[Letter]=[]
    @State private var stats: DwelStats?
    private let server = "https://dwelgram-mobile-api.onrender.com"
    @State private var number = ""
    @State private var registering = true
    @State private var prefix = "+7"
    @State private var password = ""
    @State private var confirmPassword = ""
    @State private var issued = false
    @State private var restored = false
    @State private var token = ""
    @State private var peer = ""
    @State private var search = ""
    @State private var letters: [Letter] = []

    @State private var busy = false
    @State private var error = ""

    func request(_ path: String, _ fields: [String:String]? = nil, target: String? = nil, before: Int? = nil) async throws -> Data {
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
            if let before { url.append(queryItems: [URLQueryItem(name:"before",value:String(before))]) }
        }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        req.timeoutInterval = 110
        if let fields {
            req.httpMethod = "POST"
            req.httpBody = try JSONEncoder().encode(fields)
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let session = token
        if !session.isEmpty {
            req.setValue("Bearer " + session, forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await URLSession.shared.data(for: req, delegate: NoRedirect.shared)
        guard session == token, server == base.absoluteString else { throw CancellationError() }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            if status == 401 && !token.isEmpty { reset() }
            let reasons = [403:path == "register" ? "Получите номер у бота ещё раз." : "Нет прав.", 409:"Номер или имя уже заняты.", 401:"Проверь номер и пароль или войди заново.", 404:"Номер не найден.",
                           422:"Проверь номер и введённые данные.", 429:"Слишком много запросов. Попробуй позже.",
                           503:"Повтори попытку немного позже."]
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
        me=nil; peers=[:]; invitations=[]; editor=false
        DeviceSession.clear()
        profile = nil
        resolved=nil;showResolved=false
        tab = 0; composing = false; archive = false
        stats = nil
        token = ""; letters = []; search = ""; peer = ""; number = ""
        password = ""; confirmPassword = ""; issued = false; registering = false; error = ""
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
        let data = try await request("dialogs")
        letters = try JSONDecoder().decode([Letter].self, from: data)
    }

    func thread(_ address: String) -> some View {
        ThreadScreen(user: number, address: address, displayName: contacts[address] ?? peers[address]?.display, avatar:peers[address]?.avatar, verified:letters.contains{$0.recipient==address && $0.verified==true}, fetch: { before in
            let data = try await request("messages", target: address, before: before)
            return try JSONDecoder().decode([Letter].self, from: data)
        }, photoData: { id in
            try await request("photos/" + String(id))
        }, voiceData: { id in
            try await request("voices/"+String(id))
        }, post: { path, fields in
            _ = try await request(path, fields)
        }, showProfile: { openProfile(address) })
        .onDisappear {
            if !token.isEmpty { run { try await refresh() } }
        }
    }

    var matching: [Letter] {
        letters.filter { search.isEmpty || (peers[$0.address(for:number)]?.display.localizedCaseInsensitiveContains(search) ?? false) || (contacts[$0.address(for:number)]?.localizedCaseInsensitiveContains(search) ?? false) || $0.address(for: number).localizedCaseInsensitiveContains(search)
            || $0.body.localizedCaseInsensitiveContains(search) }
    }

    @State private var tab = 0
    @State private var composing = false
    @State private var resolved:String?
    @State private var showResolved=false
    @State private var archive = false
    @AppStorage("dwelPinned") private var pins = Data()
    @AppStorage("dwelArchive") private var archived = Data()

    private func addresses(_ data: Data) -> Set<String> {
        (try? JSONDecoder().decode([String:Set<String>].self,from:data))?[number] ?? []
    }

    private func toggle(_ address: String, _ store: Binding<Data>) {
        var map = (try? JSONDecoder().decode([String:Set<String>].self,from:store.wrappedValue)) ?? [:]
        var values = map[number] ?? []
        if !values.insert(address).inserted { values.remove(address) }
        map[number] = values
        if let updated = try? JSONEncoder().encode(map) { store.wrappedValue = updated }
    }

    @State private var showQR=false
    @State private var settingsSearch=false
    @State private var settingText=""
    @State private var editingList=false
    private func showSetting(_ name:String)->Bool {
        !settingsSearch || settingText.isEmpty || name.localizedCaseInsensitiveContains(settingText)
    }

    private var appearance:some View {
        Form {
            Picker("Оформление", selection: $theme) {
                Text("Системное").tag(0)
                Text("Светлое").tag(1)
                Text("Тёмное").tag(2)
            }
            Text("Размер текста").font(.system(size:fontSize))
            Slider(value:$fontSize,in:14...28,step:1)
            Toggle("Обновлять чаты каждые 10 секунд",isOn:$automatic)
            ChatPreferences()
            NavigationLink("Анимации") {MotionGallery()}
        }.navigationTitle("Оформление и чаты")
    }

    private var settings:some View {
        List {
            Section {
                VStack(spacing:8) {
                    Portrait(name:me?.name ?? number,avatar:me?.avatar,side:100)
                    Text(me?.display ?? "DwelGram").font(.system(size:27,weight:.semibold))
                    Text(number + (me?.handle.map{" · @"+$0} ?? "")).foregroundStyle(.secondary)
                }.frame(maxWidth:.infinity).listRowBackground(Color.clear)
                if settingsSearch {TextField("Поиск по настройкам",text:$settingText)}
                if showSetting("Изменить фотографию") {
                    Button {editor=true} label:{
                        HStack(spacing:14) {
                            bundledArt("DGSetAvatar").renderingMode(.template).resizable().scaledToFit().frame(width:30,height:30)
                            Text("Изменить фотографию")
                        }
                    }.disabled(me==nil)
                }
            }
            if showSetting("Мой профиль") {
                Section {
                    Button {openProfile()} label:{MenuTitle("Мой профиль","Profile")}.tint(.primary)
                }
            }
            if showSetting("Звёзды и подарки") {
                Section {
                    Button {openProfile()} label:{
                        HStack { MenuTitle("Звёзды и подарки","Stars");Spacer();Text(me?.stars.map{String($0)} ?? "—").foregroundStyle(.secondary) }
                    }.tint(.primary)
                }
            }
            Section {
                if showSetting("Избранное") {NavigationLink {thread(number)} label:{MenuTitle("Избранное","SavedMessages")}}
                if showSetting("Недавние звонки") {Button {tab=3} label:{MenuTitle("Недавние звонки","Phone")}.tint(.primary)}
                if showSetting("Оформление и чаты") {NavigationLink {appearance} label:{MenuTitle("Оформление и чаты","Appearance")}}
                if showSetting("Эмодзи и анимации") {NavigationLink {MotionGallery()} label:{MenuTitle("Эмодзи и анимации","Sticker")}}
                if showSetting("Скопировать мой номер") {Button {UIPasteboard.general.string=number} label:{MenuTitle("Скопировать мой номер","ChangePhone")}.tint(.primary)}
            }
            Section {
                Button("Выйти",role:.destructive){run {_ = try await request("logout",[:]);reset()}}
            }
        }.environment(\.defaultMinListRowHeight,52)
        .sheet(isPresented:$showQR){ProfileQR(number:number)}
    }

    private func readMe() async throws {
        let data=try await request("profile")
        me=try JSONDecoder().decode(DwelProfile.self,from:data)
    }

    private var home:some View {
        Group {
            switch tab {
            case 2:
                People(user:number,peers:peers,load:{await loadPeer($0,force:true)},recent:letters.map{$0.address(for:number)},chat:{AnyView(thread($0))})
            case 3:
                Calls(user:number,letters:invitations,peers:peers,contacts:contacts,accept:{id in
                    _ = try await request("calls/join",["id":String(id)])
                    try await readInvites()
                }) { target,link in
                    _ = try await request("messages",["number":target,"body":link])
                    try await refresh()
                    try await readInvites()
                }
            case 1: settings
            default: dialogs
            }
        }
        .safeAreaInset(edge:.bottom,spacing:0) {
            TabStrip(selected:$tab,person:me)
        }
        .task(id:tab) {
            #if targetEnvironment(simulator)
            if token=="simulator-preview" { return }
            #endif
            do {
                if tab==1 || me==nil {try await readMe()}
                if tab==3 {try await readInvites()}
            } catch { if !Task.isCancelled { self.error=error.localizedDescription } }
        }
        .fullScreenCover(isPresented:$editor) {
            if let me {
                ProfileEditor(person:me) { fields in
                    _ = try await request("profile/edit",fields)
                    try await readMe()
                }
            }
        }
    }

    private func readInvites() async throws {
        let data=try await request("calls")
        invitations=try JSONDecoder().decode([Letter].self,from:data)
    }

    private var dialogs: some View {
        let pinned = addresses(pins)
        let hidden = addresses(archived)
        let filtered = matching.filter { hidden.contains($0.address(for:number)) == archive }
        let sorted = filtered.filter { pinned.contains($0.address(for:number)) } + filtered.filter { !pinned.contains($0.address(for:number)) }
        return List {
            if !hidden.isEmpty || archive {
                Button { archive.toggle() } label: {
                    Label(archive ? "Все чаты" : "Архив",systemImage:archive ? "arrow.left" : "archivebox.fill")
                }
            }
            if composing {
                TextField("Номер, #чат, !канал или @бот", text: $peer)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                if peer.hasPrefix("@") {
                    Button("Найти по имени") {
                        run {
                            let data=try await request("resolve",["handle":peer])
                            let value=try JSONDecoder().decode([String:String].self,from:data)
                            if let address=value["address"] {resolved=address;showResolved=true}
                        }
                    }
                } else if !peer.isEmpty { NavigationLink("Открыть") { thread(peer) } }
            }
            if search.isEmpty || "botfather".contains(search.lowercased()) {
                if !archive {
                    NavigationLink {
                        BotFather(request:{ try await request($0,$1) },chat:{AnyView(thread($0))})
                    } label: {
                        HStack(spacing:12) {
                            MenuGlyph(name:"Chatbot").scaleEffect(1.6).frame(width:60,height:60)
                            VStack(alignment:.leading,spacing:4) {
                                HStack {Text("BotFather").font(.headline);Image(systemName:"checkmark.seal.fill").foregroundColor(.blue)}
                                Text("Создание ботов DwelGram и API").foregroundColor(.secondary).lineLimit(2)
                            }
                        }
                    }
                }
            }
            if sorted.isEmpty && !composing && (archive || !search.isEmpty) && !"botfather".contains(search.lowercased()) {
                VStack(spacing: 14) {
                    DwelMotion(name: "IntroPhone").frame(width: 92,height: 92)
                    Text(search.isEmpty ? (archive ? "Архив пуст" : "Пока нет сообщений") : "Ничего не найдено").font(.headline)
                    Button("Начать переписку") { composing = true }
                }.frame(maxWidth:.infinity).padding(.vertical,64).listRowSeparator(.hidden)
            }
            ForEach(sorted) { item in
                let address = item.address(for:number)
                NavigationLink { thread(address) } label: {
                    DialogLine(item:item,user:number,name:contacts[address] ?? peers[address]?.display,avatar:peers[address]?.avatar)
                    if editingList {
                        Button {toggle(address,$pins)} label:{Image(systemName:pinned.contains(address) ? "pin.slash":"pin")}.buttonStyle(.borderless)
                        Button {toggle(address,$archived)} label:{Image(systemName:archive ? "tray.and.arrow.up":"archivebox")}.buttonStyle(.borderless)
                    } else if pinned.contains(address) { Image(systemName:"pin.fill").foregroundColor(.secondary) }
                }
                .task(id:address){await loadPeer(address)}
                .listRowInsets(EdgeInsets(top:5,leading:16,bottom:5,trailing:14))
                .listRowBackground(pinned.contains(address) ? Color(uiColor:.secondarySystemBackground) : Color(uiColor:.systemBackground))
                .swipeActions(edge:.leading) {
                    Button { toggle(address,$pins) } label: {
                        Label(pinned.contains(address) ? "Открепить" : "Закрепить",systemImage:"pin")
                    }.tint(.orange)
                }
                .swipeActions {
                    Button { toggle(address,$archived) } label: {
                        Label(archive ? "Вернуть" : "В архив",systemImage:"archivebox")
                    }.tint(.blue)
                }
            }
        }
        .listStyle(.plain)
        .navigationDestination(isPresented:$showResolved) {
            if let resolved {thread(resolved)}
        }
        .searchable(text:$search,placement:.navigationBarDrawer(displayMode:.always),prompt:"Поиск по чатам")
        .refreshable { do { try await refresh() } catch { self.error = error.localizedDescription } }
    }

    private var signInForm: some View {
        AuthorizationFlow(registering: $registering, prefix: $prefix, number: $number,
                          password: $password, confirmation: $confirmPassword, error: $error, lookup: { value in
            let data = try await request("lookup",["number":value])
            guard let exists = try JSONDecoder().decode([String:Bool].self,from:data)["exists"] else { throw URLError(.cannotParseResponse) }
            return exists
        }, issue: { code in
            let data = try await request("bot/number", ["prefix":code])
            return try JSONDecoder().decode([String:String].self,from:data)
        }) { name, avatar, proof in
                    run {
                        let fields = registering ? ["prefix":prefix,"password":password,"number":number,"name":name,"avatar":avatar,"proof":proof] :
                            ["number":number,"password":password]
                        let data = try await request(registering ? "register" : "signin", fields)
                        let result = try JSONDecoder().decode([String:String].self, from: data)
                        guard let account = result["number"], let session = result["token"] else {
                            throw URLError(.cannotParseResponse)
                        }
                        number = account
                        token = session
                        password = ""
                        confirmPassword = ""
                        issued = false
                        if !DeviceSession(server: server, number: number, token: token).save() {
                            error = "Не удалось сохранить вход на устройстве."
                        }
                        try await refresh()
                    }
                }
    }

    var body: some View {
        NavigationStack {
            Group {
                if token.isEmpty {
                    signInForm
                } else {
                    home
                }
            }
            .disabled(busy)
            .onAppear {
                guard !restored else { return }
                restored = true
                #if targetEnvironment(simulator)
                if let mode=ProcessInfo.processInfo.arguments.first(where:{$0.hasPrefix("-DwelSample")}) {
                    tab=["-DwelSamplecontacts":2,"-DwelSamplecalls":3,"-DwelSamplesettings":1,"-DwelSamplebirthday":1,"-DwelSampleedit":1][mode] ?? 0
                    number="+88800000001"
                    me=DwelProfile(number:number,name:"Саша",avatar:nil,title:nil,canAdmin:false,stars:0,gifts:[],serial:nil,animation:nil,handle:"sasha",bio:"Фотографирую город",birthday:"2000-02-29",birthdayVisibility:"all")
                    letters=["Встречаемся в шесть?","Фотографии с прогулки","На выходных будет солнце","Как дела?"].enumerated().map { index,text in
                        Letter(id:index,sent:Int(Date().timeIntervalSince1970)-index*800,photo:nil,sender:["+700000001","#Фотография","!Погода","+38000000002"][index],recipient:index==1 ? "#Фотография" : index==2 ? "!Погода":number,body:text,verified:index==2)
                    }
                    peers["+700000001"]=DwelProfile(number:"+700000001",name:"Аня",avatar:nil,title:nil,canAdmin:false,stars:nil,gifts:nil,serial:nil,animation:nil)
                    peers["+38000000002"]=DwelProfile(number:"+38000000002",name:"Максим",avatar:nil,title:nil,canAdmin:false,stars:nil,gifts:nil,serial:nil,animation:nil)
                    token="simulator-preview"
                    editor=mode=="-DwelSampleedit" || mode=="-DwelSamplebirthday"
                    return
                }
                #endif
                if let saved = DeviceSession.restore(), saved.server == server {
                    number = saved.number
                    token = saved.token
                    run { try await refresh() }
                }
            }
            .preferredColorScheme(theme == 1 ? .light : theme == 2 ? .dark : nil)
            .task(id: automatic && !token.isEmpty) {
                #if targetEnvironment(simulator)
                if token=="simulator-preview" {return}
                #endif
                while automatic && !token.isEmpty && !Task.isCancelled {
                    do { try await Task.sleep(nanoseconds: 10_000_000_000) } catch { break }
                    if !busy && profile == nil {
                        let session = token
                        if let data = try? await request("dialogs"), session == token, !busy,
                           let items = try? JSONDecoder().decode([Letter].self, from: data) {
                            letters = items
                        }
                    }
                }
            }
            .navigationTitle(token.isEmpty ? "" : (tab == 2 ? "Контакты" : tab == 3 ? "" : tab == 1 ? "" : (archive ? "Архив" : "Чаты")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.navigationBarLeading) {
                    if !token.isEmpty && tab==1 {
                        GlassControl(icon:"QrButtonIcon",label:"Мой QR-код"){showQR=true}
                    } else if !token.isEmpty && tab==0 {
                        GlassControl(text:editingList ? "Готово":"Изм.",label:"Изменить список"){editingList.toggle()}
                    }
                }
                ToolbarItem(placement:.navigationBarTrailing) {
                    if !token.isEmpty && tab==1 {
                        HStack(spacing:10) {
                            GlassControl(icon:"SearchIcon",label:"Поиск"){settingsSearch.toggle();settingText=""}
                            GlassControl(text:"Изм.",label:"Редактировать профиль"){editor=true}.disabled(me==nil)
                        }
                    } else if !token.isEmpty && tab==0 {
                        GlassControl(icon:"ComposeIcon",accent:true,label:"Новый диалог"){composing.toggle()}
                    }
                }
            }
            .toolbar(token.isEmpty ? .hidden : .visible, for: .navigationBar)
            .alert("Твой номер DwelGram", isPresented: $issued) {
                Button("Скопировать") { UIPasteboard.general.string = number }
                Button("Готово", role: .cancel) {}
            } message: { Text(number + "\nСохрани номер для следующего входа.") }
            .sheet(item: $profile) { selected in
                ProfileCard(profile: selected, stats: stats) { path, values in
                    let response = try await request(path, values)
                    if path == "spaces" {
                        let space = try JSONDecoder().decode([String:String].self, from: response)
                        peer = space["address"] ?? ""
                        tab = 0; composing = true
                        return "Создано " + peer
                    }
                    if path=="admin/verify" || path=="admin/username" {
                        peers=[:]
                        try await refresh()
                        try await readMe()
                        return "Изменения сохранены"
                    }
                    if path=="gifts/upgrade" || path=="gifts/send" {
                        try await readMe()
                        profile=nil
                        return path=="gifts/send" ? "Подарок отправлен" : "Подарок улучшен"
                    }
                    openProfile()
                    return "Начислено"
                }
            }
            .safeAreaInset(edge: .bottom) {
                if busy { ProgressView().padding() }
                if !error.isEmpty { Text(error).foregroundColor(.red).padding().background(.regularMaterial) }
            }
        }
    }
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    static let shared = NoRedirect()

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
