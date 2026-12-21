import SwiftUI


@available(iOS 16.0,*)
struct MiniSettings:View {
    let bot:ManagedBot
    let api:DwelAPI
    @Environment(\.dismiss) private var dismiss
    @State private var greeting=""
    @State private var link=""
    @State private var issue=""
    @State private var busy=false

    var body:some View {
        Form {
            Section {
                TextField("Приветствие",text:$greeting,axis:.vertical).lineLimit(2...8)
            } header:{Text("Команда /start")} footer:{Text("Если оставить поле пустым, бот покажет приветствие с ID пользователя.")}
            Section {
                TextField("https://",text:$link).textInputAutocapitalization(.never).keyboardType(.URL).autocorrectionDisabled()
                Button("Использовать пример"){link="https://dwelgram-mobile-api.onrender.com/mini"}
            } header:{Text("Мини-приложение")} footer:{Text("Кнопка появится после /start. Укажите HTTPS-страницу или очистите поле для отключения.")}
            Button("Сохранить") {
                busy=true
                Task { @MainActor in
                    defer {busy=false}
                    do {
                        _ = try await api("botfather/settings",["username":String(bot.username.dropFirst()),"welcome":greeting,"url":link])
                        dismiss()
                    } catch {issue=error.localizedDescription}
                }
            }.buttonStyle(DGPrimary()).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                .disabled(greeting.count>1000 || link.count>1024 || (!link.isEmpty && RichMessage.safe(link)==nil))
            if !issue.isEmpty {Text(issue).foregroundColor(.red)}
        }.disabled(busy).dgGrouped().navigationTitle(bot.username)
        .onAppear {greeting=bot.welcome ?? "";link=bot.url ?? ""}
    }
}

@available(iOS 16.0,*)
struct BotActions:View {
    let address:String
    let api:DwelAPI
    let reload:() async->Void
    @State private var link:URL?
    @State private var confirm=false
    @State private var show=false
    @State private var issue=""
    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            if link != nil {
                Button {confirm=true} label:{
                    HStack(spacing:8){
                        Text("Открыть мини-приложение").fontWeight(.medium)
                        Image(systemName:"arrow.up.right").font(.caption.bold())
                    }
                        .font(.subheadline).frame(maxWidth:270,minHeight:42)
                        .foregroundColor(.white).background(.black.opacity(0.27),in:RoundedRectangle(cornerRadius:12))
                }.buttonStyle(DGPressStyle())
            }
            if !issue.isEmpty {Text(issue).font(.footnote)}
        }
        .task(id:address) {
            do {
                let data=try await api("bots/app",["username":String(address.dropFirst())])
                let value=try JSONDecoder().decode([String:String].self,from:data)
                if let url=URL(string:value["url"] ?? ""),url.scheme=="https",url.host != nil,url.user==nil,url.password==nil {link=url}
                else {link=nil}
                issue=""
            } catch {if !Task.isCancelled {issue=error.localizedDescription}}
        }
        .confirmationDialog("Открыть сайт \(link?.host ?? "") внутри DwelGram?",isPresented:$confirm,titleVisibility:.visible) {
            Button("Открыть"){show=true}
            Button("Отмена",role:.cancel){}
        } message:{Text("Страницей управляет автор бота. Не вводите пароль или ключи DwelGram.")}
        .sheet(isPresented:$show){if let link {MiniBrowser(url:link,bot:address,api:api,reload:reload)}}
    }
}
