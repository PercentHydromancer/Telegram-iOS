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
    var badge:DialogCounter?
    var online=false
    private var summary:String {
        if DwelSticker.decode(item.body) != nil {return "Стикер"}
        if GiftRoute.parse(item.body) != nil {return "🎁 Подарок"}
        if Calls.room(item.body) != nil {return "Звонок"}
        if item.voice==1 {return "Голосовое сообщение"}
        if item.photo==1 {return item.body.isEmpty ? "Фотография":"📷 "+item.body}
        return item.body
    }
    var body: some View {
        let address=item.address(for:user)
        let mine=item.sender==user
        let title=address==user ? "Избранное":(name?.isEmpty == false ? name! : displayPhone(String(address.dropFirst(address.hasPrefix("#") || address.hasPrefix("!") ? 1:0))))
        HStack(spacing:10) {
            Portrait(name:title,avatar:avatar,side:60,identity:address)
                .overlay(alignment:.bottomTrailing) {
                    if online && address != user && address.hasPrefix("+") {
                        Circle().fill(Color(dgRGB:0x34c759)).frame(width:12,height:12)
                            .overlay(Circle().stroke(Color(uiColor:.systemBackground),lineWidth:2))
                            .padding(3).accessibilityLabel("В сети")
                    }
                }
            VStack(alignment:.leading,spacing:2) {
                HStack(spacing:4) {
                    Text(title).font(.system(size:16.5,weight:.semibold)).lineLimit(1)
                    if let flag=item.warning {WarningMark(flag:flag)} else if item.verified==true {BadgeMark()}
                    Spacer(minLength:2)
                    if mine && address != user {Image(systemName:"checkmark").font(.system(size:12,weight:.semibold)).foregroundColor(Color(dgRGB:0x19c700))}
                    Text(chatListTimestamp(item.sent,now:Date())).font(.system(size:14)).foregroundStyle(.secondary).fixedSize()
                }
                HStack(spacing:6){
                    VStack(alignment:.leading,spacing:1) {
                        if let alias=item.alias {Text("@"+alias).font(.system(size:14)).lineLimit(1)}
                        if preview {
                            HStack(alignment:.firstTextBaseline,spacing:3){
                                if item.voice==1 {DGIcon("VoiceMessageIcon",16).foregroundColor(DGLayout.blue)}
                                (Text(mine && address != user ? "Вы: ":"").foregroundColor(.primary) + Text(verbatim:summary).foregroundColor(.secondary))
                                    .font(.system(size:15)).lineLimit(item.alias==nil ? 2:1)
                            }
                        }
                    }
                    Spacer(minLength:0)
                    if let badge {
                        Text(badge.label).font(.system(size:13,weight:.medium)).foregroundStyle(.white)
                            .padding(.horizontal,6).frame(minWidth:21,minHeight:21)
                            .background(DGLayout.blue,in:Capsule()).fixedSize()
                            .accessibilityLabel("Непрочитанные сообщения "+badge.label)
                    }
                }
            }.frame(maxWidth:.infinity,minHeight:60,alignment:.topLeading)
        }.padding(.vertical,4)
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
    var otherUnread=0
    @State private var wallpaperPhase=0
    @State private var focusMessage:Int?
    @State private var flash:Int?
    @State private var didPosition=false
    @State private var pendingText:String?
    @Environment(\.colorScheme) private var scheme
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
    @State private var conversationInfo=false
    private func viewInfo(){
        if isBot || isSpace {conversationInfo=true} else {showProfile()}
    }
    private var chatHeader:some View {
        let side:CGFloat=(isBot || address==user) ? 76:92
        return HStack(spacing:4) {
            Button {dismiss()} label:{
                HStack(spacing:4) {
                    DGIcon("NavBack",30)
                    if otherUnread>0 {
                        Text(otherUnread>999 ? "999+":String(otherUnread)).font(.system(size:13,weight:.medium))
                            .foregroundStyle(Color(uiColor:.systemBackground)).padding(.horizontal,6)
                            .frame(minHeight:19).background(Color.primary,in:Capsule())
                    }
                }.padding(.horizontal,otherUnread>0 ? 8:7).frame(minWidth:44,minHeight:44).foregroundColor(.primary).floatingCapsule()
            }.buttonStyle(.plain).frame(width:side,alignment:.leading).accessibilityLabel("Назад, непрочитанных чатов "+String(otherUnread))
            Button {viewInfo()} label:{
                VStack(spacing:0){
                    HStack(spacing:4){Text(peerName).font(.system(size:17,weight:.semibold));if let warning {WarningMark(flag:warning)} else if verified {BadgeMark()}}
                    if !subtitle.isEmpty {Text(subtitle).font(.system(size:12)).foregroundColor(subtitle=="в сети" ? DGLayout.blue:.secondary)}
                }.lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal,12).frame(maxWidth:.infinity,minHeight:44).floatingCapsule()
            }.buttonStyle(DGPressStyle()).frame(maxWidth:.infinity).accessibilityLabel("Профиль "+peerName)
            HStack(spacing:6) {
            if isSpace {
                Menu{
                    Button("Голосовой чат в Jitsi"){callPrompt=true}
                    Button("Поделиться прямым эфиром"){broadcasting=true}
                } label:{Image(systemName:"video").foregroundColor(.primary).frame(width:44,height:44).floatingCapsule()}
            } else if !isBot && address != user {
                GlassControl(system:"phone",label:"Позвонить"){callPrompt=true}
            }
            Button {viewInfo()} label:{
                Portrait(name:peerName,avatar:avatar,side:40,identity:address).overlay(Circle().stroke(.white,lineWidth:2))
            }
            .accessibilityLabel("Информация о чате")
            }.frame(width:side,alignment:.trailing)
        }.padding(.horizontal,16).frame(maxWidth:.infinity,minHeight:52)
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
    @State private var emojiShown=ProcessInfo.processInfo.arguments.contains("-DwelStickers") || ProcessInfo.processInfo.arguments.contains("-DwelEmoji")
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
            bubble(item,index:index)
                .modifier(ReplySwipe(mine:item.sender==user,animated:animated){beginReply(item)})
                .background(flash==item.id ? DGLayout.blue.opacity(0.23):Color.clear,in:RoundedRectangle(cornerRadius:12))
                .id(item.id)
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
        let text=draft
        let optimistic=remove==nil && editing==nil && recording.clip==nil && attachment==nil && !text.isEmpty
        if optimistic {
            withAnimation(animated ? .spring(response:0.26,dampingFraction:0.86):nil) {
                pendingText=text
                draft=""
            }
        }
        Task { @MainActor in
            defer { sending = false;pendingText=nil }
            do {
                if let remove {
                    try await post("change",["id":String(remove)])
                } else if let editing {
                    try await post("change",["id":String(editing),"body":draft])
                } else {
                    var fields = ["number":address,"body":text]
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
            } catch {
                if optimistic {draft=text}
                feedback=error.localizedDescription
            }
        }
    }

    @ViewBuilder private var pendingBubble:some View {
        if let text=pendingText {
            HStack(alignment:.bottom,spacing:6) {
                Text(verbatim:text).font(.system(size:size)).lineLimit(5)
                Image(systemName:"clock").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal,10).padding(.vertical,6)
            .background(ChatPreferences.tint(bubble),in:BubbleContour(mine:true,above:false,below:false,radius:radius))
            .padding(.leading,48).frame(maxWidth:.infinity,alignment:.trailing)
            .transition(.move(edge:.bottom).combined(with:.opacity))
            .accessibilityLabel("Отправка сообщения")
        }
    }

    private func beginReply(_ item:Letter) {
        guard !sending else{return}
        withAnimation(animated ? .spring(response:0.26,dampingFraction:0.87):nil) {
            if editing != nil {draft="";editing=nil}
            reply=item
            emojiShown=false
        }
        typing=true
    }
    private func excerpt(_ text:String)->String {
        if text.isEmpty {return "Вложение"}
        if DwelSticker.decode(text) != nil {return "Стикер"}
        if GiftRoute.parse(text) != nil {return "Подарок"}
        return text
    }
    private func senderName(_ sender:String)->String {
        sender==user ? "Вы":sender==address || (!isSpace && !isBot) ? peerName:displayPhone(sender)
    }
    private func timeLabel(_ item:Letter,transparent:Bool)->some View {
        let mine=item.sender==user
        let green=mine && scheme == .light && bubble==0
        return HStack(spacing:1) {
            Text(Date(timeIntervalSince1970:Double(item.sent)),style:.time)
            if mine {Image(systemName:"checkmark").font(.system(size:11,weight:.medium))
                .foregroundColor(transparent ? .white:green ? Color(dgRGB:0x19c700):.secondary)}
        }.font(.system(size:11)).foregroundColor(transparent ? .white:green ? Color(dgRGB:0x008c09).opacity(0.8):.secondary)
            .padding(.horizontal,transparent ? 6:0).padding(.vertical,transparent ? 3:0)
            .background(transparent ? Color.black.opacity(0.3):.clear,in:Capsule()).fixedSize().offset(y:2)
    }
    private func grouped(_ a:Letter,_ b:Letter)->Bool {
        a.sender==b.sender && b.sent-a.sent<600 && a.delivery==nil && b.delivery==nil
            && Calendar.current.isDate(Date(timeIntervalSince1970:Double(a.sent)),inSameDayAs:Date(timeIntervalSince1970:Double(b.sent)))
    }
    @ViewBuilder private func payload(_ item:Letter,transparent:Bool)->some View {
        let mine=item.sender==user
        if !transparent && DGChatText.canRender(item.body) && GiftRoute.parse(item.body)==nil &&
            DwelSticker.decode(item.body)==nil && !AnimatedLine.supported(item.body) && !(item.photo==1 && item.body=="Стикер") {
            DGChatText(source:item.body,seconds:item.sent,mine:mine,size:size,green:mine && scheme == .light && bubble==0)
        } else {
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
                timeLabel(item,transparent:transparent)
            }
        }
    }
    func bubble(_ item: Letter, index:Int) -> some View {
        let above=index>0 && grouped(messages[index-1],item)
        let below=index+1<messages.count && grouped(item,messages[index+1])
        let mine = item.sender == user
        let transparent=(DwelSticker.decode(item.body) != nil || (item.photo==1 && item.body=="Стикер") || AnimatedLine.supported(item.body)) && item.excerpt==nil
        return VStack(alignment: .leading, spacing: 4) {
            if !mine && !above && address.hasPrefix("#") { Text(item.giver ?? displayPhone(item.sender)).font(.caption.bold()).foregroundColor(.blue) }
            if item.voice==1 {
                VoicePlayer {try await voiceData(item.id)}
            }
            if item.photo == 1 {
                ThreadPhoto(sticker:item.body=="Стикер",load: { try await photoData(item.id) })
            }
            if let quotedText=item.excerpt {
                Button {focusMessage=item.quoted} label:{
                    QuotedSnippet(title:senderName(item.author ?? address),bodyText:excerpt(quotedText),accent:mine && scheme == .light && bubble==0 ? Color(dgRGB:0x008c09):DGLayout.blue)
                }.buttonStyle(.plain)
            }
            payload(item,transparent:transparent)
        }
        .padding(.horizontal,10).padding(.vertical,5.5)
        .background(transparent ? Color.clear : (mine ? ChatPreferences.tint(bubble) : Color(uiColor:.secondarySystemGroupedBackground)),
                    in:BubbleContour(mine:mine,above:above,below:below,radius:radius))
        .contextMenu {
            Button("Ответить") {beginReply(item)}
            if let route=GiftRoute.parse(item.body) {
                ShareLink(item:route.url){Label("Поделиться",systemImage:"square.and.arrow.up")}
                Button("Скопировать ссылку"){UIPasteboard.general.string=route.url.absoluteString}
            }
            if DwelSticker.decode(item.body)==nil && !item.body.isEmpty {Button("Скопировать") { UIPasteboard.general.string = item.body }}
            if mine {
                if DwelSticker.decode(item.body)==nil && item.voice != 1 && !transparent {Button("Изменить") { recording.discard(); reply=nil; attachment = nil; selection = nil; draft = item.body; editing = item.id; typing=true }}
                Button("Удалить у всех", role: .destructive) { submit(remove: item.id) }
            }
        }
        .padding(.top,above ? 0:2)
        .padding(mine ? .leading : .trailing, 48)
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
    }

    @ViewBuilder private var composer:some View {
            if let reply {
                HStack(spacing:8) {
                    bundledArt("DGReplyIcon").renderingMode(.template).resizable().scaledToFit().frame(width:25,height:25).foregroundColor(DGLayout.blue)
                    Button {focusMessage=reply.id} label:{
                        QuotedSnippet(title:senderName(reply.sender),bodyText:excerpt(reply.voice==1 ? "Голосовое сообщение":reply.body),accent:DGLayout.blue,compact:true)
                    }.buttonStyle(.plain)
                    Spacer(minLength:0)
                    Button {self.reply=nil} label:{Image(systemName:"xmark.circle").font(.title3).foregroundStyle(.secondary).frame(width:40,height:44)}.accessibilityLabel("Отменить ответ")
                }.padding(.leading,16).padding(.trailing,4).frame(minHeight:52).floatingCapsule().padding(.horizontal,16)
                    .transition(.move(edge:.bottom).combined(with:.opacity))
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
                        bundledArt("DGIconAttachment").renderingMode(.template).resizable().scaledToFit().frame(width:31,height:31).foregroundStyle(Color.primary).frame(width:40,height:40).floatingCapsule()
                    }
                }
                TextField("Сообщение",text:$draft,axis:.vertical)
                    .font(.system(size:17)).lineLimit(1...5).focused($typing)
                    .frame(maxWidth:.infinity,minHeight:24,alignment:.leading)
                    .onChange(of:typing){ value in if value {emojiShown=false} }
                    .padding(.leading,14).padding(.trailing,canGift || !draft.isEmpty ? 78:40).padding(.vertical,8)
                    .overlay(alignment:.trailing) {
                        HStack(spacing:0){
                            if canGift {
                                Button {shop=true} label:{DGIcon("AccessoryIconGift",23).frame(width:38,height:40)}.accessibilityLabel("Отправить подарок")
                            } else if !draft.isEmpty {FormatDraft(draft:$draft)}
                            Button {
                                let showing=emojiShown
                                withAnimation(animated ? .easeInOut(duration:0.2):nil){emojiShown = !showing}
                                typing=showing
                            } label:{
                                DGIcon(emojiShown ? "AccessoryIconKeyboard":"AccessoryIconStickers",22).frame(width:40,height:40)
                            }.accessibilityLabel(emojiShown ? "Клавиатура":"Эмодзи и стикеры")
                        }.foregroundStyle(.secondary)
                    }
                    .background(Color(uiColor:.systemBackground).opacity(0.92),in:RoundedRectangle(cornerRadius:20))
                    .overlay(RoundedRectangle(cornerRadius:20).strokeBorder(.white.opacity(scheme == .dark ? 0.12:0.55),lineWidth:0.8).allowsHitTesting(false))
                if pendingText==nil && editing==nil && attachment==nil && recording.clip==nil && draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
                    Button {
                        if recording.capturing {recording.finish()} else {recording.start()}
                    } label:{
                        Group { if recording.capturing {Image(systemName:"stop.fill")} else {bundledArt("DGIconMicrophone").renderingMode(.template).resizable().scaledToFit().frame(width:30,height:30)} }.font(.title2)
                            .foregroundColor(recording.capturing ? .red : .primary).frame(width:40,height:40).floatingCapsule()
                    }.disabled(recording.pending).accessibilityLabel(recording.capturing ? "Остановить запись":"Записать голосовое сообщение")
                } else {
                    Button {submit()} label:{
                        Group {
                            if sending {ProgressView().tint(.white)}
                            else if editing != nil {Image(systemName:"checkmark").font(.title3.bold())}
                            else {bundledArt("DGSendIcon").renderingMode(.template).resizable().scaledToFit().frame(width:21,height:21)}
                        }.foregroundStyle(.white).frame(width:40,height:40).background(DGLayout.blue,in:Circle())
                    }.accessibilityLabel(editing==nil ? "Отправить":"Сохранить").transition(.scale.combined(with:.opacity))
                    .disabled(recording.capturing || recording.pending || (recording.clip==nil && attachment==nil && draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty))
                }
            }.disabled(sending)
                .animation(animated ? .spring(response:0.24,dampingFraction:0.78):nil,value:draft.isEmpty)
                .padding(.horizontal,24).padding(.bottom,3)
            if emojiShown {EmojiPanel(draft:$draft,shown:$emojiShown,owner:user,custom:{data in publish("Стикер",photo:data)}) {name in
                guard editing==nil else {feedback="Завершите редактирование";return}
                publish(DwelSticker.message(name))
            }.disabled(sending)}
    }
    var body: some View {
        VStack(spacing:0) {
            GeometryReader { geometry in
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 3) {
                        if more { Button("Ранее") { Task { await load(older: true) } } }
                        ForEach(Array(messages.enumerated()),id: \.element.id) { index,item in
                            entry(item,index)
                        }
                        pendingBubble
                        Color.clear.frame(height:1).id("end").onAppear{nearEnd=true}.onDisappear{nearEnd=false}
                    }.padding(.horizontal,10).padding(.top,60).padding(.bottom,8).frame(minHeight:geometry.size.height,alignment:.bottom)
                }
                .mask {
                    VStack(spacing:0){
                        LinearGradient(stops:[.init(color:.black.opacity(0.05),location:0),.init(color:.black.opacity(0.12),location:0.74),.init(color:.black,location:1)],startPoint:.top,endPoint:.bottom).frame(height:58)
                        Color.black
                    }
                }
                .overlay(alignment:.top){chatHeader}
                .onChange(of:pendingText) { text in
                    if text != nil {withAnimation(animated ? .easeOut(duration:0.2):nil){reader.scrollTo("end",anchor:.bottom)}}
                }
                .onChange(of: messages.last?.id) { id in
                    guard id != nil else{return}
                    let first = !didPosition
                    didPosition=true
                    if first || nearEnd || messages.last?.sender==user {
                        DispatchQueue.main.async {
                            withAnimation(animated && !first ? .easeOut(duration:0.23):nil){reader.scrollTo("end",anchor:.bottom)}
                        }
                    }
                }
                .task(id:focusMessage) {
                    guard let target=focusMessage else {return}
                    var pages=0
                    while target<(messages.first?.id ?? 0) && more && pages<10 && !Task.isCancelled {
                        let old=messages.first?.id
                        await load(older:true)
                        if old==messages.first?.id {break}
                        pages+=1
                    }
                    guard !Task.isCancelled else{return}
                    guard messages.contains(where:{$0.id==target}) else {
                        feedback="Исходное сообщение недоступно"
                        focusMessage=nil
                        return
                    }
                    withAnimation(animated ? .easeInOut(duration:0.26):nil){reader.scrollTo(target,anchor:.center);flash=target}
                    try? await Task.sleep(nanoseconds:950_000_000)
                    if flash==target {withAnimation(animated ? .easeOut(duration:0.34):nil){flash=nil}}
                    if focusMessage==target {focusMessage=nil}
                }
                .onChange(of:geometry.size.height){ _ in
                    if nearEnd || typing || emojiShown {reader.scrollTo("end",anchor:.bottom)}
                }
                .scrollDismissesKeyboard(.interactively)
                .simultaneousGesture(TapGesture().onEnded {
                    if typing {typing=false}
                    if emojiShown {withAnimation(animated ? .easeOut(duration:0.2):nil){emojiShown=false}}
                })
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
                    Text("Запустить")
                }.buttonStyle(DGPrimary()).disabled(sending).padding(.horizontal,16).padding(.bottom,5)
            } else {
                composer
            }
        }
        .background(ChatWallpaper(phase:wallpaperPhase).ignoresSafeArea())
        .toolbar(.hidden,for:.navigationBar)
        .sheet(isPresented:$conversationInfo){
            DGConversationInfo(address:address,name:peerName,subtitle:subtitle,verified:verified,warning:warning){publish("/start")}
                .presentationDetents([.medium,.large])
        }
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
            #if targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("-DwelReplyPreview"){
                reply=messages.first
                draft="Встретимся у моста?"
            }
            #endif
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
