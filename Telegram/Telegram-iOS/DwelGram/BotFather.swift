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
    @AppStorage("dwelBotFatherStarted") private var started=false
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
                copied=false
                label="";username="";creating=false
                try await reload()
            } catch {errorText=error.localizedDescription}
        }
    }

    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:14) {
                if !started {
                    Button("/start · Запустить"){withAnimation{started=true}}.buttonStyle(.borderedProminent)
                } else {
                Text("Я управляю ботами DwelGram. Нажмите /newbot, чтобы создать бота и получить ключ API.")
                if !key.isEmpty {
                    Text(issued).font(.headline)
                    if phase == .active {
                        Text(key).font(.system(.footnote,design:.monospaced)).textSelection(.enabled).privacySensitive()
                    }
                    Button(copied ? "Скопировано на 2 минуты" : "Скопировать токен") {
                        UIPasteboard.general.setItems([[UTType.plainText.identifier:key]],options:[.localOnly:true,.expirationDate:Date().addingTimeInterval(120)])
                        copied=true
                    }
                    Text("Сохраните ключ. После закрытия его можно только перевыпустить.").font(.footnote)
                    Button("Скрыть токен"){key=""}
                } else if creating {
                    TextField("Название",text:$label).textFieldStyle(.roundedBorder)
                    TextField("Имя без @, например weatherbot",text:$username).textFieldStyle(.roundedBorder).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Создать бота"){perform("create",["name":label,"username":username])}
                        .disabled(label.isEmpty || !username.lowercased().hasSuffix("bot") || username.range(of:"^[A-Za-z][A-Za-z0-9_]{4,31}$",options:.regularExpression)==nil)
                    Button("Отмена"){creating=false}
                } else {
                    Button("/newbot · Создать бота"){creating=true}
                }
                Link("Документация DwelGram Bot API",destination:URL(string:"https://github.com/PercentHydromancer/Telegram-iOS/blob/dwelgram/DwelGram/BotAPI.md")!)
                if !errorText.isEmpty {Text(errorText).foregroundColor(.red)}
                if working {ProgressView()}
                ForEach(bots,id:\.username){bot in
                    Divider()
                    NavigationLink {chat(bot.username)} label:{Label(bot.name+" · "+bot.username,systemImage:"message")}
                    NavigationLink {MiniSettings(bot:bot,api:request)} label:{Label("Приветствие и мини-приложение",systemImage:"app.badge")}
                    Button("Перевыпустить токен",role:.destructive){rotate=bot.username}
                }
                }
            }.disabled(working).padding().frame(maxWidth:.infinity,alignment:.leading).background(.background,in:RoundedRectangle(cornerRadius:18)).padding()
        }.background(ChatWallpaper().ignoresSafeArea()).navigationTitle("BotFather · DwelGram")
        .task {do {try await reload()} catch {errorText=error.localizedDescription}}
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
    var body:some View {
        Section("Верификация") {
            TextField("Номер или !канал",text:$channel).autocorrectionDisabled().textInputAutocapitalization(.never)
            Button("Выдать галочку"){act("admin/verify",["channel":compactPhone(channel),"enabled":"true"])}.disabled(channel.isEmpty)
            Button("Снять галочку",role:.destructive){act("admin/verify",["channel":compactPhone(channel),"enabled":"false"])}.disabled(channel.isEmpty)
        }
        Section("Уникальные имена") {
            TextField("Номер или !канал",text:$target).textInputAutocapitalization(.never).autocorrectionDisabled()
            TextField("Имя без @",text:$handle).textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("Назначить имя"){act("admin/username",["target":compactPhone(target),"handle":handle])}.disabled(target.isEmpty || handle.isEmpty)
            Button("Освободить имя",role:.destructive){revoke=true}.disabled(target.isEmpty)
                .confirmationDialog("Освободить имя для "+target+"?",isPresented:$revoke,titleVisibility:.visible) {
                    Button("Освободить",role:.destructive){act("admin/username",["target":compactPhone(target),"handle":""])}
                }
        }
    }
}
