import SwiftUI
import UIKit
import PhotosUI

extension Letter {
    func address(for user: String) -> String {
        sender == user || recipient.hasPrefix("#") || recipient.hasPrefix("!") ? recipient : sender
    }
}

@available(iOS 16.0, *)
struct DialogLine: View {
    @AppStorage("dwelPreview") private var preview = true
    let item: Letter
    let user: String
    let name:String?
    let avatar:String?
    var isUnread=false
    var body: some View {
        let address = item.address(for: user)
        HStack(spacing: 10) {
            Portrait(name:name?.isEmpty == false ? name! : address,avatar:avatar,side:60,identity:address)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(name?.isEmpty == false ? name! : displayPhone(String(address.dropFirst(address.hasPrefix("#") || address.hasPrefix("!") ? 1 : 0)))).font(.system(size:16,weight:.semibold)).lineLimit(1)
                    if let flag=item.warning {WarningMark(flag:flag)} else if item.verified==true {BadgeMark()}
                    Spacer()
                    Text(chatListTimestamp(item.sent, now: Date())).font(.system(size:14)).foregroundColor(.secondary)
                }
                if let alias=item.alias {Text("@"+alias).font(.caption).foregroundColor(.secondary)}
                HStack(alignment:.center,spacing:6){
                if preview && GiftRoute.parse(item.body) != nil {Text("🎁 Подарок").foregroundStyle(.secondary)}
                else if preview { Text(DwelSticker.decode(item.body) != nil ? "Стикер" : (item.voice==1 ? "🎙 Голосовое сообщение " : item.photo == 1 ? "📷 " : "") + item.body).font(.system(size:15)).lineLimit(2).foregroundColor(.secondary) }
                Spacer(minLength:0)
                if isUnread {Circle().fill(DGLayout.blue).frame(width:11,height:11).accessibilityLabel("Не прочитано")}
                }
            }
        }
        .padding(.vertical, 4)
    }
}

@available(iOS 16.0, *)
struct ThreadScreen: View {
    @AppStorage("dwelRadius") private var radius = 16.0
    @AppStorage("dwelBubble") private var bubble = 0
    let user: String
    let address: String
    var api:DwelAPI = {_,_ in throw URLError(.unsupportedURL)}
    var displayName:String? = nil
    var avatar:String? = nil
    var verified:Bool = false
    var warning:String? = nil
    var lastSeen:Int?=nil
    @State private var wallpaperPhase=0
    @AppStorage("dwelMotion") private var motionEnabled=true
    private var animated:Bool {motionEnabled && !reduce}
    private var isBot:Bool {address.hasPrefix("@")}
    private var peerName:String {
        if user==address {return "Избранное"}
        if let displayName,!displayName.isEmpty {return displayName}
        return isSpace || isBot ? String(address.dropFirst()):displayPhone(address)
    }
    private var subtitle:String {
        if isBot {return "бот"}
        if isSpace {return address.hasPrefix("!") ? "канал":"группа"}
        guard let lastSeen else{return ""}
        let seconds=max(0,Int(Date().timeIntervalSince1970)-lastSeen)
        if seconds<60 {return "в сети"}
        let f=RelativeDateTimeFormatter()
        f.locale=Locale(identifier:"ru_RU")
        return "был(а) "+f.localizedString(for:Date(timeIntervalSince1970:Double(lastSeen)),relativeTo:Date())
    }
    private var chatHeader:some View {
        HStack(spacing:8) {
            GlassControl(system:"chevron.left",label:"Назад"){dismiss()}
            Spacer(minLength:0)
            Button {showProfile()} label:{
                VStack(spacing:0){
                    HStack(spacing:4){Text(peerName).font(.system(size:16,weight:.semibold));if let warning {WarningMark(flag:warning)} else if verified {BadgeMark()}}
                    if !subtitle.isEmpty {Text(subtitle).font(.system(size:12)).foregroundStyle(.secondary)}
                }.lineLimit(1).minimumScaleFactor(0.75).padding(.horizontal,15).frame(minWidth:110,minHeight:44).floatingCapsule()
            }.buttonStyle(.plain).allowsHitTesting(address.hasPrefix("+"))
            Spacer(minLength:0)
            if isSpace {
                Menu{
                    Button("Голосовой чат в Jitsi"){callPrompt=true}
                    Button("Поделиться прямым эфиром"){broadcasting=true}
                } label:{Image(systemName:"video").foregroundColor(.primary).frame(width:44,height:44).floatingCapsule()}
            } else if !isBot && address != user {
                GlassControl(system:"phone",label:"Позвонить"){callPrompt=true}
            }
            Button {showProfile()} label:{
                Portrait(name:peerName,avatar:avatar,side:40,identity:address).overlay(Circle().stroke(.white,lineWidth:2))
            }.allowsHitTesting(address.hasPrefix("+"))
        }.padding(.horizontal,16).frame(height:52)
    }
    let fetch: (Int?) async throws -> [Letter]
    @StateObject private var recording=ClipRecorder()
    @State private var callPrompt=false
    @State private var broadcasting=false
    @State private var stream=""
    private var isSpace:Bool {address.hasPrefix("!") || address.hasPrefix("#")}
    private func publish(_ body:String,photo:Data?=nil) {
        guard !sending else{return}
        sending=true
        Task { @MainActor in
            defer {sending=false}
            do {
                var fields=["number":address,"body":body]
                if let photo {fields["photo"]=photo.base64EncodedString()}
                if let reply {fields["replyTo"]=String(reply.id)}
                try await post("messages",fields)
                reply=nil
                stream=""
                await load()
            } catch {feedback=error.localizedDescription}
        }
    }
    @Environment(\.openURL) private var openURL
    let photoData: (Int) async throws -> Data
    let voiceData: (Int) async throws -> Data
    let post: (String,[String:String]) async throws -> Void
    let showProfile: () -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("dwelSize") private var size = 17.0
    @AppStorage("dwelRefresh") private var automatic = true
    @State private var messages: [Letter] = []
    @State private var selection: PhotosPickerItem?
    @State private var attachment: Data?
    @State private var reply:Letter?
    @State private var draft = ""
    #if targetEnvironment(simulator)
    @State private var emojiShown=ProcessInfo.processInfo.arguments.contains("-DwelStickers")
    #else
    @State private var emojiShown=false
    #endif
    @FocusState private var typing:Bool
    @State private var editing: Int?
    @State private var feedback = ""
    @State private var sending = false
    @State private var loaded = false
    @State private var more = false
    @State private var generation = 0
    @State private var nearEnd=true
    @State private var shop=false
    @Environment(\.accessibilityReduceMotion) private var reduce
    private var canGift:Bool {address.hasPrefix("+") && draft.isEmpty && editing==nil}
    @ViewBuilder private func entry(_ item:Letter,_ index:Int)->some View {
        if index==0 || !Calendar.current.isDate(Date(timeIntervalSince1970:Double(item.sent)),inSameDayAs:Date(timeIntervalSince1970:Double(messages[index-1].sent))) {
            DayMarker(seconds:item.sent)
        }
        if item.delivery != nil,let route=GiftRoute.parse(item.body) {
            TransferCard(letter:item,mine:item.sender==user,route:route,api:api).id(item.id)
        } else {
            bubble(item,index:index).id(item.id)
                .transition(animated ? .asymmetric(insertion:.scale(scale:0.87,anchor:item.sender==user ? .bottomTrailing:.bottomLeading).combined(with:.opacity),removal:.opacity):.identity)
            if isBot && index>0 && item.sender==address && messages[index-1].sender==user &&
                messages[index-1].body.split(whereSeparator:{$0.isWhitespace}).first=="/start" {
                BotActions(address:address,api:api,reload:{await load()})
                    .frame(maxWidth:.infinity,alignment:.leading)
            }
        }
    }


    func load(older: Bool = false) async {
        generation += 1
        let current = generation
        do {
            let page = try await fetch(older ? messages.first?.id : nil)
            guard current == generation, !Task.isCancelled else { return }
            loaded=true
            let inserting = !older && !messages.isEmpty && (page.last?.id ?? 0) > (messages.last?.id ?? 0)
            if inserting && animated && page.contains(where:{$0.sender==user && $0.id>(messages.last?.id ?? 0)}) {
                withAnimation(.easeInOut(duration:0.52)){wallpaperPhase += 1}
            }
            if older {
                messages.insert(contentsOf: page, at: 0)
            } else {
                if page.count == 100, let start = page.first?.id {
                    let updated=messages.filter { $0.id < start } + page
                    if messages != updated {withAnimation(inserting && animated ? .spring(response:0.31,dampingFraction:0.86):nil){messages=updated}}
                } else {
                    if messages != page {withAnimation(inserting && animated ? .spring(response:0.31,dampingFraction:0.86):nil){messages=page}}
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
                    var fields = ["number":address,"body":draft]
                    if let reply {fields["replyTo"]=String(reply.id)}
                    if let audio=recording.clip {fields["voice"]=audio.base64EncodedString()}
                    if let attachment { fields["photo"] = attachment.base64EncodedString() }
                    try await post("messages",fields)
                    recording.discard()
                    reply=nil
                    attachment = nil
                    selection = nil
                }
                if remove == nil || remove == editing { draft = ""; editing = nil }
                if let remove { messages.removeAll { $0.id == remove } }
                await load()
            } catch { feedback = error.localizedDescription }
        }
    }

    func bubble(_ item: Letter, index:Int) -> some View {
        let above=index>0 && messages[index-1].sender==item.sender && item.sent-messages[index-1].sent<600
        let below=index+1<messages.count && messages[index+1].sender==item.sender && messages[index+1].sent-item.sent<600
        let mine = item.sender == user
        return VStack(alignment: .leading, spacing: 4) {
            if !mine && address.hasPrefix("#") { Text(displayPhone(item.sender)).font(.caption.bold()).foregroundColor(.blue) }
            if item.voice==1 {
                VoicePlayer {try await voiceData(item.id)}
            }
            if item.photo == 1 {
                ThreadPhoto(sticker:item.body=="Стикер",load: { try await photoData(item.id) })
            }
            if let excerpt=item.excerpt {
                VStack(alignment:.leading,spacing:2) {
                    Text(item.author==user ? "Вы" : item.author==address ? peerName : displayPhone(item.author ?? address)).font(.subheadline.bold()).foregroundColor(mine ? .green : .orange)
                    Text(excerpt.isEmpty ? "Фотография" : excerpt).lineLimit(2).font(.subheadline)
                }.padding(6).background((mine ? Color.green : .orange).opacity(0.13))
                .overlay(alignment:.leading){Rectangle().fill(mine ? Color.green : .orange).frame(width:3)}.clipShape(RoundedRectangle(cornerRadius:5))
            }
            HStack(alignment:.bottom,spacing:5) {
                if let route=GiftRoute.parse(item.body) {
                    GiftMessage(route:route,api:api)
                } else if let sticker=DwelSticker.decode(item.body) {
                    DwelSticker(name:sticker).frame(width:148,height:148)
                } else if isSpace,let url=Broadcast.parse(item.body) {
                    BroadcastLink(url:url)
                } else if let url=Calls.room(item.body) {
                    Button("Открыть звонок в Jitsi") {
                        Task { @MainActor in
                            do {
                                if item.recipient==user && item.sender.hasPrefix("+") {try await post("calls/join",["id":String(item.id)])}
                                openURL(url)
                            } catch {feedback=error.localizedDescription}
                        }
                    }
                } else if AnimatedLine.supported(item.body) {
                    AnimatedLine(text:item.body)
                } else if !item.body.isEmpty && !(item.photo==1 && item.body=="Стикер") { RichMessage(source:item.body).font(.system(size:size)).fixedSize(horizontal:false,vertical:true) }
                HStack(spacing:1) {
                    Text(Date(timeIntervalSince1970:Double(item.sent)),style:.time)
                    if mine {Image(systemName:"checkmark").font(.system(size:11,weight:.medium))}
                }.font(.system(size:11)).foregroundColor(mine ? .green : .secondary).fixedSize()
            }
        }
        .padding(.horizontal,10).padding(.vertical,6)
        .background((DwelSticker.decode(item.body) != nil || (item.photo==1 && item.body=="Стикер")) ? Color.clear : (mine ? ChatPreferences.tint(bubble) : Color(uiColor:.secondarySystemGroupedBackground)),
                    in:BubbleContour(mine:mine,above:above,below:below,radius:radius))
        .contextMenu {
            Button("Ответить") { editing=nil; reply=item }
            if let route=GiftRoute.parse(item.body) {
                Button("Скопировать ссылку"){UIPasteboard.general.string=route.url.absoluteString}
            }
            if DwelSticker.decode(item.body)==nil {Button("Скопировать") { UIPasteboard.general.string = item.body }}
            if mine {
                if DwelSticker.decode(item.body)==nil {Button("Изменить") { recording.discard(); reply=nil; attachment = nil; selection = nil; draft = item.body; editing = item.id }}
                Button("Удалить у всех", role: .destructive) { submit(remove: item.id) }
            }
        }
        .padding(mine ? .leading : .trailing, 48)
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
    }

    @ViewBuilder private var composer:some View {
            if let reply {
                HStack {
                    Label(reply.body.isEmpty ? "Фотография" : reply.body,systemImage:"arrowshape.turn.up.left.fill").lineLimit(1)
                    Spacer()
                    Button {self.reply=nil} label:{Image(systemName:"xmark.circle")}
                }.padding(10).background(.regularMaterial,in:Capsule()).padding(.horizontal)
            }
            if !recording.problem.isEmpty {Text(recording.problem).foregroundColor(.red).padding().background(.regularMaterial)}
            if recording.capturing || recording.clip != nil {
                HStack {
                    Button(role:.destructive) { recording.discard() } label:{Image(systemName:"trash")}
                    Spacer()
                    if recording.capturing {
                        Button("Остановить запись") {recording.finish()}.foregroundColor(.red)
                    } else if let clip=recording.clip {
                        VoicePlayer {clip}
                    }
                }.disabled(sending).padding(10).background(.regularMaterial,in:Capsule()).padding(.horizontal)
            }
            if !feedback.isEmpty { Text(feedback).font(.caption).foregroundColor(.red) }
            if editing != nil {
                Button("Отменить редактирование") { draft = ""; editing = nil }
            }
            if attachment != nil {
                Button("Убрать фотографию") { selection = nil; attachment = nil }
            }
            HStack(spacing:6) {
                if editing == nil && recording.clip==nil && !recording.capturing && !recording.pending {
                    PhotosPicker(selection: $selection, matching: .images) {
                        bundledArt("DGIconAttachment").renderingMode(.template).resizable().scaledToFit().frame(width:27,height:27).foregroundStyle(Color.primary).frame(width:40,height:40).floatingCapsule()
                    }
                }
                Text(draft + " ")
                    .font(.body).lineLimit(5).fixedSize(horizontal:false,vertical:true)
                    .frame(maxWidth:.infinity,minHeight:24,alignment:.leading)
                    .hidden()
                    .overlay {
                        TextField("Сообщение", text: $draft, axis: .vertical)
                            .font(.body).lineLimit(1...5).focused($typing)
                            .onChange(of:typing){ value in if value {emojiShown=false} }
                    }
                    .padding(.leading,14).padding(.trailing,canGift || !draft.isEmpty ? 78:40).padding(.vertical,8)
                    .overlay(alignment:.trailing) {
                        HStack(spacing:0){
                            if canGift {
                                Button {shop=true} label:{Image(systemName:"gift").font(.title3).frame(width:38,height:40)}.accessibilityLabel("Отправить подарок")
                            } else if !draft.isEmpty {FormatDraft(draft:$draft)}
                            Button {typing=false;withAnimation(reduce ? nil:.easeInOut(duration:0.2)){emojiShown.toggle()}} label:{
                                bundledArt("DGAccessoryIconStickers").renderingMode(.template).resizable().scaledToFit().frame(width:22,height:22).frame(width:40,height:40)
                            }.accessibilityLabel("Эмодзи")
                        }.foregroundStyle(.secondary)
                    }
                    .background(Color(uiColor:.systemBackground),in:RoundedRectangle(cornerRadius:20))
                if editing==nil && attachment==nil && recording.clip==nil && draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
                    Button {
                        if recording.capturing {recording.finish()} else {recording.start()}
                    } label:{
                        Group { if recording.capturing {Image(systemName:"stop.fill")} else {bundledArt("DGIconMicrophone").renderingMode(.template).resizable().scaledToFit().frame(width:25,height:25)} }.font(.title2)
                            .foregroundColor(recording.capturing ? .red : .primary).frame(width:40,height:40).floatingCapsule()
                    }.disabled(recording.pending)
                } else {
                    Button {submit()} label:{
                        Image(systemName:editing==nil ? "arrow.up.circle.fill":"checkmark.circle.fill").font(.title)
                    }.disabled(recording.capturing || recording.pending || (recording.clip==nil && attachment==nil && draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty))
                }
            }.disabled(sending).padding(.horizontal,24).padding(.bottom,3)
            if emojiShown {EmojiPanel(draft:$draft,shown:$emojiShown,owner:user,custom:{data in publish("Стикер",photo:data)}) {name in
                guard editing==nil else {feedback="Завершите редактирование";return}
                publish(DwelSticker.message(name))
            }.disabled(sending)}
    }
    var body: some View {
        VStack(spacing: 4) {
            chatHeader
            GeometryReader { geometry in
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 3) {
                        if more { Button("Ранее") { Task { await load(older: true) } } }
                        ForEach(Array(messages.enumerated()),id: \.element.id) { index,item in
                            entry(item,index)
                        }
                        Color.clear.frame(height:1).id("end").onAppear{nearEnd=true}.onDisappear{nearEnd=false}
                    }.padding(.horizontal,10).padding(.vertical,8).frame(minHeight:geometry.size.height,alignment:.bottom)
                }
                .onChange(of: messages.last?.id) { id in
                    if id != nil && (nearEnd || messages.last?.sender==user) {
                        reader.scrollTo("end", anchor: .bottom)
                    }
                }
                .onChange(of:geometry.size.height){ _ in
                    if nearEnd || typing || emojiShown {reader.scrollTo("end",anchor:.bottom)}
                }
                .scrollDismissesKeyboard(.interactively)
                .overlay(alignment:.bottomTrailing) {
                    if !nearEnd && !messages.isEmpty {
                        Button {withAnimation(reduce ? nil:.easeOut(duration:0.23)){reader.scrollTo("end",anchor:.bottom)}} label:{
                            Image(systemName:"chevron.down").font(.title3).foregroundStyle(.primary).frame(width:44,height:44).floatingCapsule()
                        }.padding(.trailing,14).accessibilityLabel("К последнему сообщению")
                    }
                }
                .refreshable { await load() }
                .frame(maxWidth:.infinity,maxHeight:.infinity)

            }
            }
            if isBot && messages.isEmpty && !loaded {
                if feedback.isEmpty {ProgressView().padding()}
                else {
                    Text(feedback).font(.footnote).padding(10).background(.regularMaterial,in:Capsule())
                    Button("Повторить"){feedback="";Task {await load()}}.padding(10).floatingCapsule()
                }
            } else if isBot && messages.isEmpty {
                if !feedback.isEmpty {Text(feedback).font(.footnote).padding(10).background(.regularMaterial,in:Capsule())}
                Button {publish("/start")} label:{
                    Text("Запустить").font(.headline).frame(maxWidth:.infinity,minHeight:48).foregroundColor(.white).background(DGLayout.blue,in:Capsule())
                }.disabled(sending).padding(.horizontal,16).padding(.bottom,5)
            } else {
                composer
            }
        }
        .background(ChatWallpaper(phase:wallpaperPhase).ignoresSafeArea())
        .toolbar(.hidden,for:.navigationBar)
        .task(id: selection) {
            attachment = nil
            guard let selected = selection else { return }
            guard let raw = try? await selected.loadTransferable(type: Data.self),
                  let image = UIImage(data: raw), !Task.isCancelled else { return }
            let scale = min(1, 1500 / max(image.size.width, image.size.height))
            let rect = CGRect(origin: .zero, size: CGSize(width: image.size.width * scale, height: image.size.height * scale))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let jpeg = UIGraphicsImageRenderer(size: rect.size, format: format)
                .jpegData(withCompressionQuality: 0.75) { _ in image.draw(in: rect) }
            if jpeg.count <= 2100000 { attachment = jpeg }
            else { feedback = "Фотография слишком большая." }
        }.navigationBarTitleDisplayMode(.inline)

        .sheet(isPresented:$shop,onDismiss:{Task{await load()}}){
            NavigationStack {
                GiftShop(api:api,number:address,name:displayName ?? displayPhone(address),avatar:avatar)
                    .toolbar{ToolbarItem(placement:.cancellationAction){Button("Закрыть"){shop=false}}}
            }
        }
        .onDisappear {recording.discard()}
        .alert("Прямой эфир",isPresented:$broadcasting) {
            TextField("https://…/live.m3u8",text:$stream).textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("Опубликовать"){publish(Broadcast.prefix+stream)}
                .disabled(Broadcast.parse(Broadcast.prefix+stream)==nil || sending)
            Button("Отмена",role:.cancel){}
        } message:{Text("Укажите общедоступную ссылку HLS. Участники увидят адрес и смогут смотреть эфир в приложении.")}
        .confirmationDialog("Отправить в этот чат ссылку на голосовую встречу в Jitsi Meet?",isPresented:$callPrompt,titleVisibility:.visible) {
            Button("Отправить и открыть Jitsi Meet") {
                Task { @MainActor in
                    let link=Calls.base+UUID().uuidString
                    do {
                        try await post("messages",["number":address,"body":link])
                        if let url=URL(string:link){openURL(url)}
                        await load()
                    } catch {feedback=error.localizedDescription}
                }
            }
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

private struct ThreadPhoto: View {
    let sticker:Bool
    @AppStorage("dwelPhotos") private var automatic = true
    @State private var requested = false
    let load: () async throws -> Data
    @State private var picture: UIImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let picture {
                Image(uiImage: picture).resizable().scaledToFit()
                    .frame(maxWidth:sticker ? 155:250,maxHeight:sticker ? 155:300).clipShape(RoundedRectangle(cornerRadius: 10))
            } else if !automatic && !requested {
                Button("Загрузить фото") { requested = true }
            } else if failed {
                Text("Фото недоступно")
            } else {
                ProgressView()
            }
        }.task(id: automatic || requested) {
            if picture == nil && (automatic || requested) {
                if let data = try? await load() { picture = UIImage(data: data) }
                failed = picture == nil
            }
        }
    }
}
