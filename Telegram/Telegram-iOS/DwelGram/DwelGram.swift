import AudioToolbox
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
    func application(_ application:UIApplication,open url:URL,options:[UIApplication.OpenURLOptionsKey:Any]=[:])->Bool {
        IncomingGift.shared.receive(url)
    }

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = UIHostingController(rootView: Messenger())
        self.window = window
        if let url=options?[.url] as? URL {_ = IncomingGift.shared.receive(url)}
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-DwelSamplestatus") {
            window.rootViewController=UIHostingController(rootView:NavigationStack{StatusPicker(save:{_ in})})
        }
        if let mode=ProcessInfo.processInfo.arguments.first(where:{["-DwelSamplegram","-DwelSamplebase","-DwelSampleupgrade","-DwelSamplecheckout","-DwelSamplefather","-DwelSamplevariants","-DwelSamplestars","-DwelSampletransfer","-DwelSamplemarket","-DwelSampleshop","-DwelSamplegift","-DwelSamplebot","-DwelSamplemini","-DwelSampleconfirm"].contains($0)}) {
            window.rootViewController=UIHostingController(rootView:GiftPreview(mode:mode))
        }
        if ProcessInfo.processInfo.arguments.contains("-DwelThreadPreview") {
            window.rootViewController = UIHostingController(rootView: NavigationStack {
                ThreadScreen(user:"Я",address:"+700000001",displayName:"Аня",avatar:GiftPreview.avatar("gift5168103777563050263",pink:true),lastSeen:Int(Date().timeIntervalSince1970)-2220,otherUnread:4,fetch:{ _ in
                    ["Привет! Как насчёт прогулки?", "Давай! Встретимся у парка?", "Давай у главного входа в шесть. Оттуда как раз видно фонтан 🌿", "До встречи!", "Уже на месте", "Я у фонтана", "Слева от моста", "Вижу тебя!"].enumerated().map { index, text in
                        Letter(id:index,sent:1700000000 + index*65,photo:nil,sender:[0,2,4,5,6].contains(index) ? "Аня" : "Я",recipient:[0,2,4,5,6].contains(index) ? "Я" : "Аня",body:text,quoted:index==1 ? 0:nil,excerpt:index==1 ? "Привет! Как насчёт прогулки?":nil,author:index==1 ? "Аня":nil)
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
    var warning:String? = nil
    var verified:Bool? = nil
    var uid:Int? = nil
    var emoji:String? = nil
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
    var ordinary:[OrdinaryGift]? = nil
    var gramCents:Int? = nil
    var uniqueHandle:Bool? = nil
    var warningText:String? = nil
    var display:String { [name,surname].compactMap{$0}.filter{!$0.isEmpty}.joined(separator:" ") }
    var color:Color { accent=="orange" ? .orange : accent=="green" ? .green : accent=="purple" ? .purple : .blue }
    var id: String { number }
}

struct DwelStats: Decodable {
    let accounts, messages: Int
}

@available(iOS 16.0, *)
struct ProfileCard: View {
    let initial: DwelProfile
    @State private var refreshed:DwelProfile?
    private var profile:DwelProfile {refreshed ?? initial}
    let api:DwelAPI
    let posts:(String) async throws -> [Letter]
    let edit:()->Void
    @State var giftsVisible:Bool
    let stats: DwelStats?
    let submit: (String, [String:String]) async throws -> String
    @State private var card:GiftRoute?
    @State private var transfer:Edition?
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

    @ViewBuilder private var giftGrid:some View {
                if giftsVisible {
                    DGCard {
                        NavigationLink {Market(api:api)} label:{DGLine("Все NFT","Gift",divider:false)}.buttonStyle(.plain)
                    }
                    VStack(spacing:14){
                    if (profile.gifts ?? []).isEmpty && (profile.ordinary ?? []).isEmpty && (profile.collection ?? []).isEmpty && profile.serial==nil {
                        Text("Подарков пока нет").foregroundStyle(.secondary)
                    }
                if let stars=profile.stars {
                    DGCard {
                        NavigationLink {StarWallet(api:api)} label:{DGLine("Мои звёзды","Stars",stars.formatted(),divider:false)}.buttonStyle(.plain)
                    }
                }
                if let owned=profile.ordinary, !owned.isEmpty {
                    Text("Неулучшенные").font(.headline).frame(maxWidth:.infinity,alignment:.leading)
                    LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:10),count:3),spacing:10) {
                        ForEach(owned) { gift in
                            Button {card=GiftRoute(code:gift.code)} label:{
                                VStack(spacing:6){
                                    GiftIcon(name:gift.name,animate:false,side:80)
                                    Text("#"+String(gift.serial)).font(.caption.bold()).foregroundStyle(.secondary)
                                }.frame(maxWidth:.infinity,minHeight:124).background(DGLayout.surface,in:RoundedRectangle(cornerRadius:16))
                            }.buttonStyle(.plain)
                        }
                    }
                } else if let gifts = profile.gifts, !gifts.isEmpty {
                    LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:3)) {
                        ForEach(gifts, id: \.name) { gift in
                            NavigationLink {
                                VStack(spacing: 20) {
                                    GiftIcon(name:gift.name,side:180)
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
                                VStack{
                                    GiftIcon(name:gift.name,side:76)
                                    Text("× "+String(gift.count)).font(.caption.bold())
                                }.padding(.vertical,10).frame(maxWidth:.infinity).background(DGLayout.surface,in:RoundedRectangle(cornerRadius:16))
                            }
                        }
                    }
                }
                if let editions=profile.collection,!editions.isEmpty {
                    Text("Улучшенные").font(.headline).frame(maxWidth:.infinity,alignment:.leading)
                    LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:3)) {
                        ForEach(editions) { edition in
                            let item=Sale(serial:edition.serial,price:0,name:edition.name,variant:edition.variant,seller:profile.display,ref:"",code:edition.code ?? "",mine:profile.stars != nil,issued:nil)
                            Button {
                                if let code=edition.code {card=GiftRoute(code:code)}
                            } label:{
                                VStack(spacing:4){
                                    EditionArt(sale:item,side:84,moving:false)
                                    Text("#"+item.displayID).font(.caption.bold()).foregroundColor(.white)
                                }.padding(.vertical,10).frame(maxWidth:.infinity).background(GiftSurface(sale:item,compact:true)).clipShape(RoundedRectangle(cornerRadius:16))
                            }.buttonStyle(.plain).disabled(edition.code==nil)
                            .contextMenu {
                                if let code=edition.code {Button("Скопировать ссылку"){UIPasteboard.general.string=GiftRoute(code:code).url.absoluteString}}
                                if profile.stars != nil {Button("Передать подарок"){transfer=edition}}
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
                    }.padding(.vertical,14)
                }
    }
    var body: some View {
        NavigationStack {
            DGPage(title:profile.display) {
                HStack {
                    GlassControl(system:"chevron.left",label:"Назад"){dismiss()}
                    Spacer()
                    if profile.stars != nil {
                        GlassControl(text:"Изм.",label:"Изменить профиль"){edit();dismiss()}
                    }
                }
            } content:{
                ProfileDetails(person:profile,gifts:$giftsVisible,api:api,posts:posts)
                if !giftsVisible {
                    if let channel=profile.channel,!channel.isEmpty {
                        DGCard { VStack(alignment:.leading,spacing:14){ChannelPosts(channel:channel,load:posts)}.padding(16) }
                    } else {Text("Нет публикаций").foregroundStyle(.secondary).padding()}
                }
                giftGrid
                if profile.canAdmin, let stats {
                    NavigationLink {
                        Form {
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
                            ForEach(StoreGift.all) { item in Text(item.name).tag(item.name) }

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
                        TextField("Приветствие по /start", text: $reply)
                        Button("Создать бота") {
                            perform("spaces", ["name":name,"reply":reply])
                        }.disabled(working || name.isEmpty || reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                        }.dgGrouped().navigationTitle("Разработчик")
                        .safeAreaInset(edge:.bottom){if !status.isEmpty {Text(status).padding().background(.regularMaterial)}}
                    } label:{ DGCard {DGLine("Разработчик","Settings",divider:false)} }.buttonStyle(.plain).padding(.top,20)
                }
            }
            .safeAreaInset(edge:.bottom){if !status.isEmpty {Text(status).padding().background(.regularMaterial)}}
            .sheet(item:$card,onDismiss:{
                if initial.stars != nil {Task {
                    if let data=try? await api("profile",nil),let update=try? JSONDecoder().decode(DwelProfile.self,from:data) {refreshed=update}
                }}
            }){route in GiftDetail(route:route,api:api)}
            .sheet(item:$transfer){item in
                VStack(spacing:16){
                    EditionArt(sale:Sale(serial:item.serial,price:0,name:item.name,variant:item.variant,seller:profile.display,ref:"",code:item.code ?? "",mine:true,issued:nil),side:120)
                    Text(item.name+" #"+String(item.serial)).font(.headline)
                    GiftSend(gift:item.name,serial:item.serial){perform("gifts/send",$0)}.disabled(working)
                    Text(status)
                }.padding().presentationDetents([.medium,.large])
            }
        }
    }
}

struct Letter: Identifiable, Decodable, Equatable {
    let id, sent: Int
    let photo: Int?
    let sender, recipient, body: String
    var warning:String? = nil
    var verified:Bool? = nil
    var alias:String? = nil
    var voice:Int? = nil
    var quoted:Int? = nil
    var excerpt:String? = nil
    var author:String? = nil
    var joined:Int? = nil
    var delivery:String? = nil
    var giver:String? = nil
}

@available(iOS 16.0, *)
struct Messenger: View {
    @AppStorage("dwelTheme") private var theme = 0
    @AppStorage("dwelRefresh") private var automatic = true
    @State private var profile: DwelProfile?
    @State private var peers:[String:DwelProfile]=[:]
    @AppStorage("dwelBook") private var localBook=Data()
    private var contacts:[String:String] {
        (try? JSONDecoder().decode([String:[String:String]].self,from:localBook))?[number] ?? [:]
    }
    private func loadPeer(_ address:String,force:Bool=false) async {
        let session=token
        guard address.hasPrefix("+"),(force || peers[address]==nil),!token.isEmpty else{return}
        #if targetEnvironment(simulator)
        if token=="simulator-preview" {return}
        #endif
        guard let data=try? await request("profile",target:address),
              let peer=try? JSONDecoder().decode(DwelProfile.self,from:data),session==token,!Task.isCancelled else{return}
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
    @State private var inbox=[Letter]()
    private var counters:[String:DialogCounter] {
        DialogCounter.snapshot(letters,inbox:inbox,seen:seen,user:number)
    }
    private func updateCounters(_ items:[Letter]) async {
        let session=token
        guard items.contains(where:{$0.sender != number}),
              let data=try? await request("messages"),session==token,!Task.isCancelled,
              items==letters,let page=try? JSONDecoder().decode([Letter].self,from:data)
        else {return}
        if inbox != page {inbox=page}
    }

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
        req.timeoutInterval = ["telegram/status","approve","code"].contains(path) ? 160:110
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
            if path=="code" && [401,410,429].contains(status) {
                let hint=status==401 ? "Неверный код DwelGram. Попробуйте ещё раз.":"Код больше не действует. Запросите новый."
                throw NSError(domain:"DwelGram",code:status,userInfo:[NSLocalizedDescriptionKey:hint])
            }
            if status==404 && path=="resolve" {throw NSError(domain:"DwelGram",code:404,userInfo:[NSLocalizedDescriptionKey:"Имя пользователя не найдено."])}
            if status==409 && path.hasPrefix("market") {throw NSError(domain:"Market",code:409,userInfo:[NSLocalizedDescriptionKey:"Предложение изменилось. Обновите список."])}
            if status==402 && path.hasSuffix("-gram") {throw NSError(domain:"Gram",code:402,userInfo:[NSLocalizedDescriptionKey:"Недостаточно GRAM. Обновите баланс."])}
            if status==409 && path.hasPrefix("gifts/") {throw NSError(domain:"Gift",code:409,userInfo:[NSLocalizedDescriptionKey:"Подарок уже изменился. Откройте карточку заново."])}
            if status==404 && path=="gifts/info" {throw NSError(domain:"Gift",code:404,userInfo:[NSLocalizedDescriptionKey:"Подарок не найден."])}
            let reasons = [402:"Не хватает звёзд.",403:path == "register" ? "Получите номер у бота ещё раз." : "Нет прав.", 409:"Номер или имя уже заняты.", 401:"Сеанс истёк. Запросите новый код входа DwelGram.", 404:"Номер не найден.",
                           422:"Проверь номер и введённые данные.", 429:"Слишком много запросов. Попробуй позже.",
                           503:"Повтори попытку немного позже."]
            throw NSError(domain: "DwelGram", code: status, userInfo: [
                NSLocalizedDescriptionKey: reasons[status] ?? "Сервер недоступен."
            ])
        }
        return data
    }

    func openProfile(_ target: String? = nil,gifts:Bool=false) {
        giftsFirst=gifts
        if target==nil,let me,!me.canAdmin,!gifts {profile=me;return}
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

    func reset(keep:Bool=false) {
        me=nil; peers=[:]; invitations=[]; editor=false; folder=0; settingsSearch=false; settingText=""; editAfterProfile=false
        managingBots=false
        if !keep {
            DeviceSession.remove(token:token)
            choices=DeviceSession.accounts()
        }
        prefix="+7";showQR=false;editingList=false;showResolved=false
        profile = nil
        resolved=nil;showResolved=false
        tab = 0; composing = false; compositionTarget=nil; archive = false; search="";settingsSearch=false;settingText=""
        stats = nil
        token = ""; letters = []; inbox = []; search = ""; peer = ""; number = ""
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
        let session=token
        let data = try await request("dialogs")
        guard session==token,!Task.isCancelled else{return}
        let items=try JSONDecoder().decode([Letter].self, from: data)
        if items != letters || inbox.isEmpty {
            letters=items
            Task { await updateCounters(items) }
        }
    }

    func thread(_ address: String) -> some View {
        ThreadScreen(user: number, address: address, api:api, displayName: contacts[address] ?? peers[address]?.display, avatar:peers[address]?.avatar, verified:letters.contains{$0.address(for:number)==address && $0.verified==true}, warning:letters.first{$0.address(for:number)==address}?.warning ?? peers[address]?.warning, lastSeen:peers[address]?.lastSeen, otherUnread:counters.keys.filter{$0 != address}.count, fetch: { before in
            let data = try await request("messages", target: address, before: before)
            let page=try JSONDecoder().decode([Letter].self,from:data)
            if let last=page.last,before==nil,!Task.isCancelled {markRead(address,last.id)}
            return page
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
        guard !search.isEmpty else {return letters}
        let names=contacts
        return letters.filter { (peers[$0.address(for:number)]?.display.localizedCaseInsensitiveContains(search) ?? false) || (names[$0.address(for:number)]?.localizedCaseInsensitiveContains(search) ?? false) || $0.address(for: number).localizedCaseInsensitiveContains(search)
            || $0.body.localizedCaseInsensitiveContains(search)
            || ("@"+($0.alias ?? peers[$0.address(for:number)]?.handle ?? "")).localizedCaseInsensitiveContains(search) }
    }

    @State private var tab = 0
    @State private var composing = false
    @State private var compositionTarget:String?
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

    @State private var confirmLogout=false
    @ObservedObject private var incoming=IncomingGift.shared
    @State private var giftsFirst=false
    @State private var editAfterProfile=false
    @AppStorage("dwelFolders") private var folders=false
    @AppStorage("dwelSound") private var sound=false
    @State private var folder=0
    @FocusState private var searching:Bool
    private var api:DwelAPI {{path,fields in try await request(path,fields)}}
    @State private var showQR=false
    @State private var settingsSearch=false
    @State private var settingText=""
    @State private var editingList=false
    @State private var managingBots=false
    @AppStorage("dwelReadThrough") private var seenData=Data()
    private var seen:[String:Int]{(try? JSONDecoder().decode([String:Int].self,from:seenData)) ?? [:]}
    private func markRead(_ address:String,_ id:Int){
        var map=seen
        guard id>(map[number+"|"+address] ?? -1) else{return}
        map[number+"|"+address]=max(id,map[number+"|"+address] ?? -1)
        if let data=try? JSONEncoder().encode(map){seenData=data}
    }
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
            ChatPreferences()
            NavigationLink("Анимации") {MotionGallery()}
        }.dgGrouped().navigationTitle("Оформление и чаты")
    }

    @State private var choices=[DeviceSession]()
    @AppStorage("dwelMotion") private var motionEnabled=true
    private func switchAccount(_ item:DeviceSession) {
        guard item.server==server,item.save() else {error="Не удалось переключить аккаунт.";return}
        reset(keep:true)
        number=item.number
        token=item.token
        run {try await refresh()}
    }
    @ViewBuilder private func setting<Destination:View>(_ title:String,_ icon:String,_ value:String="",last:Bool=false,@ViewBuilder destination:@escaping ()->Destination)->some View {
        if showSetting(title) {
            NavigationLink(destination:destination){DGLine(title,icon,value,divider:!last)}.buttonStyle(.plain)
        }
    }

    private var accountsCard:some View {
        DGCard {
            ForEach(choices.filter{$0.number != number && $0.server==server},id:\.number){account in
                Button {switchAccount(account)} label:{
                    HStack(spacing:16) {
                        Portrait(name:account.display ?? account.number,side:32,identity:account.number)
                        Text(account.display ?? displayPhone(account.number)).fontWeight(.medium)
                        Spacer()
                    }.padding(.horizontal,16).frame(minHeight:52).contentShape(Rectangle())
                }.buttonStyle(.plain)
                Divider().padding(.leading,64).padding(.trailing,16)
            }
            Button {
                let current=DeviceSession(server:server,number:number,token:token,display:me?.display)
                guard current.save() else{error="Не удалось сохранить текущий аккаунт.";return}
                choices=DeviceSession.accounts()
                reset(keep:true)
            } label:{
                HStack(spacing:16){DGIcon("NavAdd").frame(width:32);Text("Добавить аккаунт");Spacer()}
                    .padding(.horizontal,16).frame(minHeight:52).contentShape(Rectangle())
            }
        }
    }

    private var settingGroups:some View {
        VStack(spacing:DGLayout.groupGap){
            if showSetting("Изменить фотографию") {
                DGCard {
                    Button {editor=true} label:{
                        HStack(spacing:15){
                            bundledArt("DGSetAvatar").renderingMode(.template).resizable().scaledToFit().frame(width:30,height:30)
                            Text("Изменить фотографию")
                            Spacer()
                        }.padding(.horizontal,16).frame(minHeight:52).contentShape(Rectangle())
                    }.disabled(me==nil)
                }
            }
            if showSetting("Добавить аккаунт"){accountsCard}
            if showSetting("Мой профиль") {
                DGCard {Button {openProfile()} label:{DGLine("Мой профиль","Profile",divider:false)}.buttonStyle(.plain)}
            }
            if showSetting("Деньги"){
                DGCard {setting("Деньги","Gram",Gram.label(me?.gramCents),last:true){GramWallet(api:api)}}
            }
            DGCard {
                setting("Избранное","SavedMessages"){thread(number)}.id("favorites")
                if showSetting("Недавние звонки"){Button {tab=3} label:{DGLine("Недавние звонки","Phone")}.buttonStyle(.plain)}
                setting("Устройства","Devices"){Sessions(api:api)}
                setting("Папки с чатами","Folder",last:true){AppOptions(title:"Папки с чатами")}
            }
            DGCard {
                setting("Уведомления и звуки","Notifications"){AppOptions(title:"Уведомления и звуки")}
                setting("Конфиденциальность","Privacy"){PrivacyOptions(person:me,api:api){try await readMe()}}
                setting("Данные и память","Data"){AppOptions(title:"Данные и память")}
                setting("Оформление","Appearance"){appearance}
                setting("Энергосбережение","PowerSaving",motionEnabled ? "Выкл.":"Вкл."){AppOptions(title:"Энергосбережение")}
                setting("Язык","Language","Русский",last:true){Form{Label("Русский",systemImage:"checkmark")}.dgGrouped().navigationTitle("Язык")}
            }
            DGCard {
                setting("DwelGram Premium","Premium"){
                    StatusPicker {value in
                        _ = try await request("profile/status",["emoji":value])
                        try await readMe()
                    }
                }
                setting("Мои звёзды","Stars"){StarWallet(api:api)}
                setting("DwelGram для бизнеса","Business"){BotFather(request:api,chat:{AnyView(thread($0))},owner:number)}
                if let me {
                    setting("Отправить подарок","Gift",last:true){
                        GiftRecipients(me:me,peers:peers,contacts:contacts,recent:letters.map{$0.address(for:number)},api:api)
                    }
                }
            }
            DGCard {setting("Все NFT","OriginalGift",last:true){Market(api:api)}}
            if showSetting("Выйти"){
                DGCard {
                    Button("Выйти",role:.destructive){confirmLogout=true}.frame(minHeight:52)
                    .confirmationDialog("Выйти из DwelGram?",isPresented:$confirmLogout,titleVisibility:.visible){
                        Button("Выйти",role:.destructive){run {_ = try await request("logout",[:]);reset()}}
                    }
                }
            }
        }
    }

    private var settings:some View {
        ScrollViewReader { reader in
            DGPage(title:settingsSearch ? "":me?.display ?? "") {
                HStack(spacing:DGLayout.keyGap){
                    if settingsSearch {
                        HStack {
                            DGIcon("NavSearch",23).foregroundStyle(.secondary)
                            TextField("Поиск по настройкам",text:$settingText).focused($searching).autocorrectionDisabled().onAppear{searching=true}
                        }.padding(.horizontal,14).frame(height:44).floatingCapsule()
                        GlassControl(system:"xmark",label:"Закрыть поиск"){withAnimation{settingsSearch=false;settingText=""}}
                    } else {
                        GlassControl(icon:"QrButtonIcon",label:"Мой QR-код"){showQR=true}
                        Spacer()
                        GlassControl(icon:"NavSearch",label:"Поиск"){withAnimation(.easeInOut(duration:0.22)){settingsSearch=true}}
                        GlassControl(text:"Изм.",label:"Редактировать профиль"){editor=true}.disabled(me==nil)
                    }
                }
            } content:{
                if !settingsSearch {
                    if let me {ZoomPortrait(diameter:100,person:me)}
                    HStack {
                        Text(me?.display ?? "DwelGram").font(.system(size:DGLayout.largeName,weight:.semibold)).lineLimit(2)
                        if let flag=me?.warning {WarningMark(flag:flag)}
                        else if me?.verified==true {BadgeMark()}
                        StatusMark(emoji:me?.emoji)
                    }.padding(.top,10)
                    Text(displayPhone(number)+(me?.handle.flatMap{$0.isEmpty ? nil:" • @"+$0} ?? ""))
                        .foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7).padding(.top,3).padding(.bottom,46)
                }
                settingGroups.padding(.top,settingsSearch ? 52:0)
            }
            .sheet(isPresented:$showQR){ProfileQR(number:number)}
            .task {
                #if targetEnvironment(simulator)
                if ProcessInfo.processInfo.arguments.contains("-DwelSampleoptions") {
                    try? await Task.sleep(nanoseconds:500_000_000)
                    reader.scrollTo("favorites",anchor:UnitPoint(x:0.5,y:0.08))
                }
                #endif
                choices=DeviceSession.accounts()
            }
        }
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
            TabStrip(selected:$tab,person:me,unread:counters.count)
        }
        #if targetEnvironment(simulator)
        .task {
            guard ProcessInfo.processInfo.arguments.contains("-DwelSamplemotion") else{return}
            let marker=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("start-tabs")
            do {
                for _ in 0..<240 {
                    if FileManager.default.fileExists(atPath:marker.path){break}
                    try await Task.sleep(nanoseconds:125_000_000)
                }
                for destination in [2,3,1,0] {
                    try await Task.sleep(nanoseconds:1_100_000_000)
                    tab=destination
                }
            } catch {}
        }
        #endif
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

    private var dialogsBar:some View {
        DGTopBar {
            GlassControl(text:editingList ? "Готово":"Изм.",label:editingList ? "Готово":"Изменить список"){editingList.toggle()}
        } title:{Text(archive ? "Архив":"Чаты")} trailing:{
            GlassControl(icon:"ComposeIcon",accent:true,label:"Новое сообщение"){composing=true}
        }.background(.regularMaterial)
    }

    private var newMessage:some View {
        DGCompose(user:number,contacts:contacts,peers:peers,recent:letters.map{$0.address(for:number)},
                  admin:me?.canAdmin==true,api:api){address in
            compositionTarget=address
            composing=false
        }
    }

    private func openComposition(){
        guard let address=compositionTarget,!token.isEmpty else{return}
        compositionTarget=nil
        resolved=address
        showResolved=true
    }

    private var dialogs: some View {
        let pinned = addresses(pins)
        let hidden = addresses(archived)
        let counts=counters
        let names=contacts
        let filtered = matching.filter { item in
            let key=item.address(for:number)
            return hidden.contains(key)==archive && (!folders || folder==0 || key.hasPrefix(["","+","#","!","@"][folder]))
        }
        let sorted = filtered.filter { pinned.contains($0.address(for:number)) } + filtered.filter { !pinned.contains($0.address(for:number)) }
        return List {
            DGSearchField(query:$search).listRowInsets(EdgeInsets(top:6,leading:16,bottom:9,trailing:16)).listRowSeparator(.hidden)
            if search.hasPrefix("@") && search.count>1 && filtered.isEmpty && !archive {
                Button {
                    run {
                        let data=try await request("resolve",["handle":search])
                        let value=try JSONDecoder().decode([String:String].self,from:data)
                        if let address=value["address"] {resolved=address;showResolved=true}
                    }
                } label:{Label("Найти "+search,systemImage:"magnifyingglass").frame(minHeight:44)}
            }
            if folders {
                Picker("Папка",selection:$folder) {
                    Text("Все").tag(0);Text("Личные").tag(1);Text("Группы").tag(2);Text("Каналы").tag(3);Text("Боты").tag(4)
                }.pickerStyle(.segmented).listRowSeparator(.hidden)
            }
            if !hidden.isEmpty || archive {
                Button { archive.toggle() } label: {
                    HStack(spacing:12){DGIcon(archive ? "NavBack":"ArchiveIcon",24);Text(archive ? "Все чаты":"Архив")}.frame(minHeight:40)
                }
            }
            if (!folders || folder==0 || folder==4) && (search.isEmpty || "botfather".contains(search.lowercased())) {
                if !archive {
                    Button {managingBots=true} label: {
                        HStack(spacing:12) {
                            Portrait(name:"B",side:60,identity:"BotFather")
                            VStack(alignment:.leading,spacing:4) {
                                HStack {Text("BotFather").font(.headline);BadgeMark()}
                                Text("Создание ботов DwelGram и API").font(.system(size:15)).foregroundColor(.secondary).lineLimit(2)
                            }.frame(minHeight:60,alignment:.topLeading)
                            Spacer()
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).alignmentGuide(.listRowSeparatorLeading){_ in 70}.listRowInsets(EdgeInsets(top:8,leading:16,bottom:8,trailing:16))
                }
            }
            if sorted.isEmpty && !composing && (archive || (!search.isEmpty && !search.hasPrefix("@"))) && !"botfather".contains(search.lowercased()) {
                VStack(spacing: 14) {
                    DwelMotion(name: "IntroPhone").frame(width: 92,height: 92)
                    Text(search.isEmpty ? (archive ? "Архив пуст" : "Пока нет сообщений") : "Ничего не найдено").font(.headline)
                    Button("Начать переписку") { composing = true }
                }.frame(maxWidth:.infinity).padding(.vertical,64).listRowSeparator(.hidden)
            }
            ForEach(sorted) { item in
                let address = item.address(for:number)
                HStack(spacing:6){
                    Button {resolved=address;showResolved=true} label:{
                        DialogLine(item:item,user:number,name:names[address] ?? peers[address]?.display,avatar:peers[address]?.avatar,badge:counts[address],online:peers[address]?.lastSeen.map{Int(Date().timeIntervalSince1970)-$0<60} ?? false)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if editingList {
                        Button {toggle(address,$pins)} label:{Image(systemName:pinned.contains(address) ? "pin.slash":"pin")}.buttonStyle(.borderless)
                        Button {toggle(address,$archived)} label:{Image(systemName:archive ? "tray.and.arrow.up":"archivebox")}.buttonStyle(.borderless)
                    } else if pinned.contains(address) && counts[address]==nil {
                        bundledArt("DGPeerPinnedIcon").renderingMode(.template).resizable().scaledToFit().frame(width:17,height:17).foregroundStyle(.tertiary).padding(.top,30)
                    }
                }
                .alignmentGuide(.listRowSeparatorLeading){_ in 70}
                .task(id:address){await loadPeer(address,force:true)}
                .listRowInsets(EdgeInsets(top:4,leading:16,bottom:4,trailing:16))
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
        .navigationDestination(isPresented:$managingBots){
            BotFather(request:api,chat:{AnyView(thread($0))},owner:number)
        }
        .navigationDestination(isPresented:$showResolved) {
            if let resolved {thread(resolved)}
        }
        .safeAreaInset(edge:.top,spacing:0){dialogsBar}
        .scrollDismissesKeyboard(.interactively)
        .sheet(isPresented:$composing,onDismiss:openComposition){newMessage}
        .refreshable { do { try await refresh() } catch { self.error = error.localizedDescription } }
    }

    private var signInForm: some View {
        AuthorizationFlow(prefix:$prefix,number:$number,error:$error,api:api) { name,avatar,ticket in
                    run {
                        let data = try await request("login",["number":number,"ticket":ticket])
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
                        if !name.isEmpty {_ = try await request("profile/edit",["name":name,"avatar":avatar])}
                        try await refresh()
                    }
                }
    }

    var body: some View {
        NavigationStack {
            Group {
                if token.isEmpty {
                    ZStack(alignment:.topTrailing){
                        signInForm
                        if let previous=choices.first(where:{$0.server==server}){
                            Button("Вернуться"){switchAccount(previous)}.padding(12).background(.regularMaterial,in:Capsule()).padding(.trailing)
                        }
                    }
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
                    tab=["-DwelSamplecontacts":2,"-DwelSamplecalls":3,"-DwelSampleoptions":1,"-DwelSampleprofile":1,"-DwelSamplesettings":1,"-DwelSamplebirthday":1,"-DwelSampleedit":1][mode] ?? 0
                    number=["-DwelSampleprofile","-DwelSamplenumber"].contains(mode) ? "+888888":"+700000003"
                    me=DwelProfile(number:number,name:"Саша",avatar:GiftPreview.samplePhoto,title:mode=="-DwelSampleprofile" ? "Разработчик DwelGram":nil,canAdmin:mode=="-DwelSamplecompose",stars:0,gifts:[],serial:nil,animation:nil,uid:281906035,handle:"sasha",bio:"Фотографирую город и собираю истории о его жителях.",birthday:"2000-02-29",birthdayVisibility:"all",channel:"!Фотография",gramCents:1000)
                    letters=["Встречаемся в шесть?","Фотографии с прогулки","На выходных будет солнце","Как дела?"].enumerated().map { index,text in
                        Letter(id:index,sent:Int(Date().timeIntervalSince1970)-index*800,photo:nil,sender:["+700000001","#Фотография","!Погода","+38000000002"][index],recipient:index==1 ? "#Фотография" : index==2 ? "!Погода":number,body:text,verified:index==2)
                    }
                    inbox=letters.sorted{$0.id<$1.id}
                    peers["+700000001"]=DwelProfile(number:"+700000001",name:"Анна",avatar:GiftPreview.avatar("gift5168103777563050263",pink:true),title:nil,canAdmin:false,stars:nil,gifts:nil,serial:nil,animation:nil,surname:"Соколова",lastSeen:Int(Date().timeIntervalSince1970))
                    peers["+38000000002"]=DwelProfile(number:"+38000000002",name:"Максим",avatar:GiftPreview.avatar("gift5170564780938756245",pink:false),title:nil,canAdmin:false,stars:nil,gifts:nil,serial:nil,animation:nil)
                    invitations=[Letter(id:10,sent:Int(Date().timeIntervalSince1970)-200,photo:nil,sender:number,recipient:"+700000001",body:Calls.base+UUID().uuidString)]
                    token="simulator-preview"
                    if mode=="-DwelSampleprofile" || mode=="-DwelSamplenumber" {profile=me}
                    if mode=="-DwelSamplewarning" {
                        let sample=DwelProfile(number:"+700000001",name:"Демо",avatar:nil,title:nil,canAdmin:false,stars:nil,gifts:nil,serial:nil,animation:nil,warning:"FAKE",warningText:"Этот аккаунт выдаёт себя за службу поддержки. Метка установлена администрацией DwelGram.")
                        profile=sample
                    }
                    composing=mode=="-DwelSamplecompose"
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
                            if sound,let old=letters.map({$0.id}).max(),items.contains(where:{$0.id>old && $0.sender != number}) {AudioServicesPlaySystemSound(1007)}
                            if items != letters {letters=items;await updateCounters(items)}
                        }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden,for:.navigationBar)
            .alert("Твой номер DwelGram", isPresented: $issued) {
                Button("Скопировать") { UIPasteboard.general.string = number }
                Button("Готово", role: .cancel) {}
            } message: { Text(displayPhone(number) + "\nСохрани номер для следующего входа.") }
            .sheet(item:Binding<GiftRoute?>(get:{token.isEmpty ? nil : incoming.route},set:{incoming.route=$0})) {route in
                GiftDetail(route:route,api:api)
            }
            .fullScreenCover(item:$profile,onDismiss:{
                if editAfterProfile {editAfterProfile=false;editor=true}
                if !token.isEmpty {Task {try? await readMe()}}
            }) { selected in
                ProfileCard(initial:selected,api:api,posts:{channel in
                    #if targetEnvironment(simulator)
                    if token=="simulator-preview" {return letters.filter{$0.recipient=="#Фотография"}}
                    #endif
                    let data=try await request("messages",target:channel)
                    return try JSONDecoder().decode([Letter].self,from:data)
                },edit:{editAfterProfile=true},giftsVisible:giftsFirst,stats:stats) { path, values in
                    let response = try await request(path, values)
                    if path == "spaces" {
                        let space = try JSONDecoder().decode([String:String].self, from: response)
                        peer = space["address"] ?? ""
                        tab = 0; resolved=peer; showResolved=true; profile=nil
                        return "Создано " + peer
                    }
                    if path=="admin/verify" || path=="admin/username" || path=="admin/warning" {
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
