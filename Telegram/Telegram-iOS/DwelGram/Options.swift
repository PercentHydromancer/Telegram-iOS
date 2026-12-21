import SwiftUI
import AudioToolbox

@available(iOS 16.0,*)
struct Sessions:View {
    struct Session:Decodable {let current:Bool;let expires:Int}
    let api:DwelAPI
    @State private var sessions=[Session]()
    @State private var issue=""
    @State private var confirm=false
    func reload() async {
        do {sessions=try JSONDecoder().decode([Session].self,from:try await api("devices",nil));issue=""}
        catch {issue=error.localizedDescription}
    }
    var body:some View {
        List {
            ForEach(sessions.indices,id:\.self){i in
                HStack(spacing:14) {
                    MenuGlyph(name:"Devices")
                    VStack(alignment:.leading,spacing:4) {
                        Text(sessions[i].current ? "Это устройство":"Другой сеанс").font(.headline)
                        Text("Вход действует до "+Date(timeIntervalSince1970:Double(sessions[i].expires)).formatted()).font(.footnote).foregroundStyle(.secondary)
                    }
                }.frame(minHeight:49)
            }
            if sessions.count>1 {Button("Завершить другие сеансы",role:.destructive){confirm=true}}
            if !issue.isEmpty {Text(issue)}
        }.task{await reload()}.refreshable{await reload()}.dgGrouped().navigationTitle("Устройства")
        .confirmationDialog("Завершить другие сеансы?",isPresented:$confirm,titleVisibility:.visible) {
            Button("Завершить",role:.destructive){
                Task { @MainActor in
                    do {_ = try await api("devices/end",[:]);await reload()} catch {issue=error.localizedDescription}
                }
            }
        }
    }
}

@available(iOS 16.0,*)
struct AppOptions:View {
    let title:String
    @AppStorage("dwelPreview") var preview=true
    @AppStorage("dwelPhotos") var photos=true
    @AppStorage("dwelMotion") var motion=true
    @AppStorage("dwelRefresh") var auto=true
    @AppStorage("dwelSound") var sound=false
    @AppStorage("dwelFolders") var folders=false
    private func option(_ title:String,_ icon:String,_ value:Binding<Bool>)->some View {
        Toggle(isOn:value) {MenuTitle(title,icon)}.tint(.green)
    }
    var body:some View {
        Form {
            switch title {
            case "Уведомления и звуки":
                option("Звук в приложении","Notifications",$sound).onChange(of:sound){if $0 {AudioServicesPlaySystemSound(1007)}}
                option("Текст сообщений","Messages",$preview)
            case "Данные и память":
                option("Автозагрузка фото","Data",$photos)
                option("Обновлять каждые 10 секунд","Messages",$auto)
            case "Папки с чатами":
                option("Папки по типу чатов","Folder",$folders)
            default:
                option("Анимации","Sticker",$motion)
                option("Автообновление чатов","Messages",$auto)
            }
        }.dgGrouped().navigationTitle(title)
    }
}

@available(iOS 16.0,*)
struct PrivacyOptions:View {
    let person:DwelProfile?
    let api:DwelAPI
    let refresh:() async throws -> Void
    @State private var choices:[String:String]=[:]
    @State private var busy=false
    @State private var issue=""
    @Environment(\.dismiss) private var dismiss
    func row(_ title:String,_ key:String)->some View {
        Picker(title,selection:Binding(get:{choices[key] ?? "nobody"},set:{choices[key]=$0})) {
            Text("Все").tag("all")
            Text("Только я").tag("nobody")
        }
    }
    var body:some View {
        Form {
            Section("Кто видит информацию") {
                row("День рождения","birthdayVisibility")
                row("О себе","bioVisibility")
                row("Время захода","onlineVisibility")
            }
            Button("Сохранить") {
                busy=true
                Task { @MainActor in
                    defer {busy=false}
                    do {
                        let p=try JSONDecoder().decode(DwelProfile.self,from:try await api("profile",nil))
                        var data=choices
                        data["name"]=p.name ?? p.number
                        data["surname"]=p.surname
                        data["avatar"]=p.avatar
                        data["handle"]=p.handle
                        data["channel"]=p.channel
                        data["automation"]=p.automation
                        data["accent"]=p.accent
                        data["bio"]=p.bio
                        data["birthday"]=p.birthday
                        _ = try await api("profile/edit",data)
                        try await refresh()
                        dismiss()
                    } catch {issue=error.localizedDescription}
                }
            }.buttonStyle(DGPrimary()).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            if !issue.isEmpty {Text(issue).foregroundColor(.red)}
        }.disabled(busy || person==nil).dgGrouped().navigationTitle("Конфиденциальность")
        .onAppear {
            choices=["birthdayVisibility":person?.birthdayVisibility ?? "nobody","bioVisibility":person?.bioVisibility ?? "all","onlineVisibility":person?.onlineVisibility ?? "nobody"]
        }
    }
}
