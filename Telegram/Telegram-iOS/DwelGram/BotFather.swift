import SwiftUI
import UniformTypeIdentifiers

struct ManagedBot:Decodable {
    let username,name:String
    let welcome,url:String?
}

@available(iOS 16.0,*)
struct BotFather:View {
    let request:(String,[String:String]?) async throws -> Data
    let chat:(String)->AnyView
    @State private var bots:[ManagedBot]=[]
    var owner:String=""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("dwelMotion") private var motion=true
    @State private var started=false
    @State private var input=""
    @State private var history=[String]()
    @State private var timestamps=[Int]()
    @Environment(\.colorScheme) private var scheme
    @AppStorage("dwelBubble") private var bubbleIndex=0
    @AppStorage("dwelRadius") private var radius=16.0
    @AppStorage("dwelSize") private var size=17.0
    private func append(_ text:String) {
        timestamps.append(Int(Date().timeIntervalSince1970))
        history.append(text)
    }
    @State private var manage=false
    @State private var phaseIndex=0
    @FocusState private var keyboard:Bool
    private var startKey:String {"dwelBotFatherStarted-"+owner}
    private func send(_ text:String){
        let command=text.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !command.isEmpty,!working else{return}
        input="";errorText="";key=""
        withAnimation(motion && !reduce ? .spring(response:0.31,dampingFraction:0.84):nil){
            if motion && !reduce {phaseIndex+=1}
            if !started {UserDefaults.standard.set(true,forKey:startKey);started=true}
            append(">"+command)
            switch command.lowercased() {
            case "/start","/help":
                creating=false;manage=false;label=""
                append("Добро пожаловать! Я помогу создать бота для DwelGram и настроить его команды.\n\n/newbot — создать бота\n/mybots — управлять ботами\n/cancel — отменить действие")
            case "/newbot":
                creating=true;label="";manage=false
                append("Как назовём нового бота?")
                keyboard=true
            case "/mybots":
                creating=false;manage=true
                append(bots.isEmpty ? "У вас пока нет ботов. Создать первого можно командой /newbot.":"Выберите бота для настройки.")
            case "/cancel":
                creating=false;manage=false;label="";append("Действие отменено.")
            default:
                if !creating { append("Список команд доступен по /help.");return }
                if label.isEmpty {
                    guard command.count<=48 else {append("Введите название до 48 символов.");return}
                    label=command
                    append("Теперь выберите имя пользователя. Оно должно заканчиваться на bot, например WeatherBot.")
                } else {
                    let handle=command.hasPrefix("@") ? String(command.dropFirst()):command
                    guard handle.lowercased().hasSuffix("bot"),handle.range(of:"^[A-Za-z][A-Za-z0-9_]{4,31}$",options:.regularExpression) != nil else {
                        append("Начните с латинской буквы. Допускаются буквы, цифры и подчёркивания. Длина от 5 до 32 символов, окончание bot.")
                        return
                    }
                    keyboard=false
                    perform("create",["name":label,"username":handle])
                }
            }
        }
    }
    @State private var creating=false
    @State private var working=false
    @State private var label=""
    @State private var username=""
    @State private var key=""
    @State private var issued=""
    @State private var errorText=""
    @State private var rotate=""
    @State private var copied=false
    @Environment(\.scenePhase) private var phase

    func reload() async throws {
        let data=try await request("botfather/list",nil)
        bots=try JSONDecoder().decode([ManagedBot].self,from:data)
    }
    func perform(_ action:String,_ params:[String:String]) {
        guard !working else{return}
        working=true
        errorText=""
        Task { @MainActor in
            defer { working=false }
            do {
                let data=try await request("botfather/"+action,params)
                let result=try JSONDecoder().decode([String:String].self,from:data)
                key=result["token"] ?? ""
                issued=result["username"] ?? ""
                append("Готово! Ключ для "+issued+" создан.")
                manage=true
                copied=false
                label="";username="";creating=false
                try await reload()
            } catch {errorText=error.localizedDescription}
        }
    }

    private func bubble<Content:View>(_ mine:Bool=false,@ViewBuilder content:()->Content)->some View {
        VStack(alignment:.leading,spacing:9){content()}
            .padding(.horizontal,10).padding(.vertical,6)
            .background(mine ? ChatPreferences.tint(bubbleIndex):DGLayout.surface,in:BubbleContour(mine:mine,above:false,below:false,radius:radius))
            .padding(mine ? .leading:.trailing,36)
            .frame(maxWidth:.infinity,alignment:mine ? .trailing:.leading)
    }
    private var secret:some View {
        bubble {
            Text("Ключ DwelGram Bot API").bold()
            if phase == .active {Text(key).font(.system(.footnote,design:.monospaced)).textSelection(.enabled).privacySensitive()}
            Button(copied ? "Скопировано на 2 минуты" : "Скопировать токен") {
                UIPasteboard.general.setItems([[UTType.plainText.identifier:key]],options:[.localOnly:true,.expirationDate:Date().addingTimeInterval(120)])
                copied=true
            }
            Text("Сохраните ключ. После закрытия его можно только перевыпустить.").font(.footnote)
            Button("Скрыть токен"){key=""}
        }
    }
    private var commands:some View {
        HStack(spacing:16) {
            Button("/newbot"){send("/newbot")}
            Button("/mybots"){send("/mybots")}
            Link("Bot API",destination:URL(string:"https://github.com/PercentHydromancer/Telegram-iOS/blob/dwelgram/DwelGram/BotAPI.md")!)
        }.font(.subheadline.weight(.medium)).padding(.horizontal,14).frame(height:44).floatingCapsule()
    }
    private var dialog:some View {
        ScrollViewReader{proxy in
            GeometryReader{geo in
                ScrollView {
                    VStack(alignment:.leading,spacing:5){
                        if !started {
                            bubble {Text("Что умеет этот бот?").font(.headline);Text("Создаёт ботов DwelGram и выдаёт ключи для Bot API.")}
                        }
                        ForEach(history.indices,id:\.self){i in
                            let line=history[i]
                            let mine=line.hasPrefix(">")
                            bubble(mine){
                                DGChatText(source:mine ? String(line.dropFirst()):line,seconds:timestamps[i],
                                           mine:mine,size:size,green:mine && scheme == .light && bubbleIndex==0)
                                    .textSelection(.enabled)
                            }
                        }
                        if !key.isEmpty {secret}
                        if !errorText.isEmpty {bubble {Text(errorText).foregroundColor(.red)}}
                        if working {ProgressView().padding(10)}
                        if manage {
                            ForEach(bots,id:\.username){bot in
                                bubble {
                                    NavigationLink {chat(bot.username)} label:{Label(bot.name+" · "+bot.username,systemImage:"message")}
                                    NavigationLink {MiniSettings(bot:bot,api:request)} label:{Label("Приветствие и мини-приложение",systemImage:"app.badge")}
                                    Button("Перевыпустить токен",role:.destructive){rotate=bot.username}
                                }
                            }
                        }
                        if started && !creating {commands}
                        Color.clear.frame(height:2).id("end")
                    }.padding(.horizontal,12).frame(minHeight:geo.size.height,alignment:.bottom)
                }.scrollDismissesKeyboard(.interactively)
                .onChange(of:history.count){_ in withAnimation{proxy.scrollTo("end",anchor:.bottom)}}
                .onChange(of:key){_ in proxy.scrollTo("end",anchor:.bottom)}
            }
        }
    }
    var body:some View {
        VStack(spacing:6){
            HStack{
                GlassControl(system:"chevron.left",label:"Назад"){dismiss()}
                Spacer()
                VStack(spacing:0){
                    HStack(spacing:4){Text("BotFather").font(.headline);BadgeMark()}
                    Text("бот").font(.caption).foregroundStyle(.secondary)
                }.padding(.horizontal,25).frame(height:44).floatingCapsule()
                Spacer()
                Portrait(name:"B",side:40,identity:"BotFather").overlay(Circle().stroke(.white,lineWidth:2))
            }.padding(.horizontal,16).frame(height:52)
            dialog
            if started {
                HStack(spacing:6){
                    Menu {
                        ForEach(["/start","/newbot","/mybots","/cancel"],id:\.self){c in Button(c){send(c)}}
                    } label:{Image(systemName:"line.3.horizontal").frame(width:42,height:42).floatingCapsule()}
                    TextField("Сообщение",text:$input).autocorrectionDisabled().textInputAutocapitalization(.never).focused($keyboard).submitLabel(.send).onSubmit{send(input)}
                        .padding(.horizontal,14).frame(height:42).background(DGLayout.surface,in:Capsule())
                    Button {send(input)} label:{
                        DGIcon("SendIcon",21).foregroundColor(.white).frame(width:40,height:40).background(DGLayout.blue,in:Circle())
                    }.disabled(working || input.isEmpty).opacity(input.isEmpty ? 0.5:1).accessibilityLabel("Отправить")
                }.padding(.horizontal,16)
            } else {
                Button("Запустить"){send("/start")}.buttonStyle(DGPrimary()).padding(.horizontal,16)
            }
        }.background(ChatWallpaper(phase:phaseIndex).ignoresSafeArea()).toolbar(.hidden,for:.navigationBar)
        .task {
            #if targetEnvironment(simulator)
            if owner=="preview" && history.isEmpty {send("/start")}
            #endif
            if history.isEmpty && UserDefaults.standard.bool(forKey:startKey){
                started=true
                append("Создайте нового бота с помощью /newbot или откройте список своих ботов командой /mybots.")
            }
            do {try await reload()} catch {errorText=error.localizedDescription}
        }
        .onDisappear {key=""}
        .confirmationDialog("Старый ключ сразу перестанет работать",isPresented:Binding(get:{!rotate.isEmpty},set:{if !$0 {rotate=""}}),titleVisibility:.visible) {
            Button("Перевыпустить",role:.destructive){perform("rotate",["username":String(rotate.dropFirst())])}
        }
    }
}

@available(iOS 16.0,*)
struct ChannelAdmin:View {
    let act:(String,[String:String])->Void
    @State private var channel=""
    @State private var target=""
    @State private var handle=""
    @State private var revoke=false
    @State private var marked=""
    @State private var kind="SCAM"
    @State private var impersonated=""
    @State private var confirmMark=false
    var body:some View {
        Section("Верификация") {
            TextField("Номер или !канал",text:$channel).autocorrectionDisabled().textInputAutocapitalization(.never)
            Button("Выдать галочку"){act("admin/verify",["channel":compactPhone(channel),"enabled":"true"])}.disabled(channel.isEmpty)
            Button("Снять галочку",role:.destructive){act("admin/verify",["channel":compactPhone(channel),"enabled":"false"])}.disabled(channel.isEmpty)
        }
        Section("Предупреждение в профиле и чатах") {
            TextField("Номер пользователя",text:$marked).keyboardType(.phonePad)
            Picker("Метка",selection:$kind){
                Text("SCAM").tag("SCAM")
                Text("FAKE").tag("FAKE")
                Text("Снять").tag("")
            }.pickerStyle(.segmented)
            if kind=="FAKE" {TextField("За кого выдаёт себя",text:$impersonated)}
            Button(kind.isEmpty ? "Снять метку":"Установить метку",role:.destructive){confirmMark=true}
                .disabled(!validDwelPhone(compactPhone(marked)) || (kind=="FAKE" && impersonated.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty))
                .confirmationDialog((kind.isEmpty ? "Снять предупреждение":"Показать всем "+kind)+" для "+marked+"?",isPresented:$confirmMark,titleVisibility:.visible){
                    Button("Подтвердить",role:.destructive){
                        act("admin/warning",["target":compactPhone(marked),"kind":kind,"subject":kind=="FAKE" ? impersonated:""])
                    }
                }
        }
        Section("Уникальные имена") {
            TextField("Номер или !канал",text:$target).textInputAutocapitalization(.never).autocorrectionDisabled()
            TextField("Имя без @",text:$handle).textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("Назначить имя"){act("admin/username",["target":compactPhone(target),"handle":handle.trimmingCharacters(in:CharacterSet(charactersIn:" @"))])}.disabled(target.isEmpty || handle.isEmpty)
            Button("Освободить имя",role:.destructive){revoke=true}.disabled(target.isEmpty)
                .confirmationDialog("Освободить имя для "+target+"?",isPresented:$revoke,titleVisibility:.visible) {
                    Button("Освободить",role:.destructive){act("admin/username",["target":compactPhone(target),"handle":""])}
                }
        }
    }
}
