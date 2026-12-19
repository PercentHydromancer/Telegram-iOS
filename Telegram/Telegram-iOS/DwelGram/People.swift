import SwiftUI
import PhotosUI

struct Edition: Identifiable,Decodable {
    let serial: Int
    let name,variant:String
    var id:Int { serial }
    var color:Color {
        switch variant {
        case "Янтарь":return .orange
        case "Изумруд":return .green
        case "Лазурь":return .blue
        default:return .purple
        }
    }
}

struct Portrait: View {
    let name:String
    var avatar:String? = nil
    var side:CGFloat = 42
    var identity:String? = nil
    private var initials:String {
        let words=name.drop(while:{"!#@".contains($0)}).split(whereSeparator:{$0.isWhitespace})
        guard let first=words.first?.first else{return ""}
        let second=words.count>1 ? words.last?.first : nil
        if let second,first.isLetter,second.isLetter {return String([first,second]).uppercased()}
        return String(first).uppercased()
    }
    var body: some View {
        Group {
            if let image=portraitImage(avatar) {
                Image(uiImage:image).resizable().scaledToFill()
            } else {
                Circle().fill(peerGradient(identity ?? name))
                    .overlay(Group {if name.hasPrefix("+") || initials.isEmpty {Image(systemName:"person.fill")} else {Text(initials)}}.font(.system(size:side*0.39,weight:.medium)).foregroundStyle(.white))
            }
        }.frame(width:side,height:side).clipShape(Circle())
    }
}

@available(iOS 16.0,*)
struct ProfileEditor:View {
    let person:DwelProfile
    let save:([String:String]) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var fields:[String:String] = [:]
    @State private var photo:PhotosPickerItem?
    @State private var problem = ""
    @State private var working = false

    func bind(_ key:String)->Binding<String> {
        Binding(get:{fields[key] ?? ""},set:{fields[key]=$0})
    }

    var body:some View {
        NavigationStack {
            Form {
                Section {
                    PhotosPicker(selection:$photo,matching:.images) {
                        VStack(spacing:10) {
                            Portrait(name:fields["name"] ?? person.number,avatar:fields["avatar"],side:120,identity:person.number)
                            Text("Изменить фотографию")
                        }.frame(maxWidth:.infinity)
                    }
                }.listRowBackground(Color.clear)
                Section {
                    TextField("Имя",text:bind("name"))
                    TextField("Фамилия",text:bind("surname"))
                } footer: { Text("Укажите имя и, если хотите, добавьте фотографию для Вашего профиля.") }
                Section {
                    HStack {
                        TextField("О себе",text:bind("bio"),axis:.vertical).lineLimit(1...4)
                        Text(String(70 - (fields["bio"] ?? "").count)).foregroundColor(.secondary)
                    }
                 } footer:{PrivacyCaption(title:"Раздел «О себе» виден",visibility:bind("bioVisibility"))}
                BirthdaySection(date:bind("birthday"),visibility:bind("birthdayVisibility"))
                Section {
                    NavigationLink {ProfileQR(number:person.number)} label:{HStack {MenuTitle("Номер","Phone");Spacer();Text(displayPhone(person.number)).foregroundStyle(.secondary)}}
                    NavigationLink {
                        Form {TextField("имя",text:bind("handle")).textInputAutocapitalization(.never).autocorrectionDisabled()}.navigationTitle("Имя пользователя")
                    } label:{HStack {MenuTitle("Имя пользователя","Link").layoutPriority(1);Spacer();Text((fields["handle"] ?? "").isEmpty ? "" : "@"+(fields["handle"] ?? "")).lineLimit(1).foregroundStyle(.secondary)}}
                    Picker(selection:bind("accent")) {
                        Text("Синий").tag("blue")
                        Text("Зелёный").tag("green")
                        Text("Оранжевый").tag("orange")
                        Text("Фиолетовый").tag("purple")
                    } label:{MenuTitle("Персональные цвета","Brush")}
                    NavigationLink {
                        Form {TextField("!имя",text:bind("channel")).textInputAutocapitalization(.never).autocorrectionDisabled()}.navigationTitle("Канал")
                    } label:{HStack {MenuTitle("Канал","Channel").layoutPriority(1);Spacer();Text(fields["channel"] ?? "").lineLimit(1).foregroundStyle(.secondary)}}
                    NavigationLink {
                        Form {TextField("@бот",text:bind("automation")).textInputAutocapitalization(.never).autocorrectionDisabled()}.navigationTitle("Автоматизация чатов")
                    } label:{HStack {MenuTitle("Автоматизация чатов","Chatbot").layoutPriority(1);Spacer();Text(fields["automation"] ?? "").lineLimit(1).foregroundStyle(.secondary)}}
                } footer:{Text("Ваш бот будет отвечать на входящие личные сообщения. Для отключения очистите поле.")}
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                Section {
                    Picker("Время захода",selection:bind("onlineVisibility")) {
                        Text("Все").tag("all")
                        Text("Только я").tag("nobody")
                    }
                }
                if !problem.isEmpty { Text(problem).foregroundColor(.red) }
            }
            .environment(\.defaultMinListRowHeight,52)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) {GlassControl(system:"xmark",label:"Закрыть"){dismiss()}}
                ToolbarItem(placement:.confirmationAction) {
                    Button {
                        working=true
                        Task { @MainActor in
                            defer {working=false}
                            do {try await save(fields);dismiss()} catch {problem=error.localizedDescription}
                        }
                    } label:{Image(systemName:"checkmark").font(.title2).foregroundColor(.white).frame(width:42,height:42).background(Color(dgRGB:0x008cff),in:Circle())}
                    .disabled(working || (fields["name"] ?? "").isEmpty || (fields["bio"] ?? "").count > 70)
                }
            }
            .onAppear {
                if fields.isEmpty {
                    fields=["birthdayVisibility":person.birthdayVisibility ?? "nobody","bioVisibility":person.bioVisibility ?? "all","onlineVisibility":person.onlineVisibility ?? "nobody","name":person.name ?? "","surname":person.surname ?? "","bio":person.bio ?? "","avatar":person.avatar ?? "","birthday":person.birthday ?? "","handle":person.handle ?? "","accent":person.accent ?? "blue","channel":person.channel ?? "","automation":person.automation ?? ""]
                }
            }
            .task(id:photo) {
                guard let photo,let bytes=try? await photo.loadTransferable(type:Data.self),let image=UIImage(data:bytes), !Task.isCancelled else{return}
                let f=UIGraphicsImageRendererFormat()
                f.scale=1
                let scale=320/min(image.size.width,image.size.height)
                let w=image.size.width*scale,h=image.size.height*scale
                let data=UIGraphicsImageRenderer(size:CGSize(width:320,height:320),format:f).jpegData(withCompressionQuality:0.8){ _ in image.draw(in:CGRect(x:(320-w)/2,y:(320-h)/2,width:w,height:h)) }
                fields["avatar"]=data.base64EncodedString()
            }
        }
    }
}

@available(iOS 16.0,*)
struct People:View {
    let user:String
    let peers:[String:DwelProfile]
    let load:(String) async -> Void
    let recent:[String]
    let chat:(String)->AnyView
    @AppStorage("dwelBook") private var book=Data()
    @State private var query=""
    @State private var adding=false
    @AppStorage("dwelAlphabetical") private var alphabetical=false
    @State private var address=""
    @State private var name=""
    var records:[String:[String:String]] { (try? JSONDecoder().decode([String:[String:String]].self,from:book)) ?? [:] }
    var body:some View {
        let saved=(records[user] ?? [:]).merging(peers.mapValues{$0.display}.filter{!$0.value.isEmpty}) {personal,_ in personal}
        let all=Array(Set(recent+Array(saved.keys))).filter { $0 != user && $0.hasPrefix("+") }
        let sorted=all.sorted { a,b in
            if alphabetical { return (saved[a] ?? a).localizedCaseInsensitiveCompare(saved[b] ?? b) == .orderedAscending }
            let first=peers[a]?.lastSeen ?? 0, second=peers[b]?.lastSeen ?? 0
            return first==second ? (saved[a] ?? a).localizedCaseInsensitiveCompare(saved[b] ?? b) == .orderedAscending : first>second
        }
        List {
            ShareLink(item:"Мой номер DwelGram "+user){Label("Пригласить",systemImage:"person.badge.plus")}
            Section(alphabetical ? "По имени" : "Сортировка по времени захода") {
                ForEach(sorted.filter{query.isEmpty || $0.contains(query) || (saved[$0] ?? "").localizedCaseInsensitiveContains(query)},id:\.self) { n in
                    NavigationLink {chat(n)} label:{
                        HStack(spacing:12) {
                            Portrait(name:saved[n] ?? n,avatar:peers[n]?.avatar,identity:n).task(id:n){await load(n)}
                            VStack(alignment:.leading) {
                                Text(saved[n] ?? displayPhone(n)).font(.headline)
                                if let seen=peers[n]?.lastSeen {
                                    if Date().timeIntervalSince1970-Double(seen)<60 {Text("в сети").foregroundColor(.accentColor).font(.subheadline)}
                                    else {Text("был(а) \(Date(timeIntervalSince1970:Double(seen)),style:.relative) назад").foregroundStyle(.secondary).font(.subheadline)}
                                } else {Text(displayPhone(n)).foregroundStyle(.secondary).font(.subheadline)}
                            }
                        }
                    }
                }
            }
        }.listStyle(.plain).searchable(text:$query,placement:.navigationBarDrawer(displayMode:.always),prompt:"Поиск")
        .toolbar {
            ToolbarItem(placement:.navigationBarLeading){GlassControl(system:"line.3.horizontal.decrease",label:"Сортировка"){alphabetical.toggle()}}
            ToolbarItem(placement:.navigationBarTrailing){GlassControl(system:"plus",label:"Добавить контакт"){adding=true}}
        }
        .alert("Новый контакт",isPresented:$adding) {
            TextField("Имя",text:$name)
            TextField("Номер DwelGram",text:Binding(get:{displayPhone(address)},set:{address=compactPhone($0)})).keyboardType(.phonePad)
            Button("Добавить") {
                var values=records
                values[user,default:[:]][address]=name
                if let data=try? JSONEncoder().encode(values){book=data}
                name="";address=""
            }.disabled(name.isEmpty || address.range(of:"^\\+(7|380|888)[0-9]{8}$",options:.regularExpression)==nil)
            Button("Отмена",role:.cancel){}
        }
    }
}

@available(iOS 16.0,*)
struct GiftSend:View {
    let gift:String
    let serial:Int?
    let send:([String:String])->Void
    @State private var address=""
    @State private var shown=false
    var body:some View {
        Button("Передать подарок") {shown=true}
            .buttonStyle(.borderless)
            .alert("Передать «"+gift+"»?",isPresented:$shown) {
                TextField("Номер DwelGram",text:Binding(get:{displayPhone(address)},set:{address=compactPhone($0)}))
                Button("Передать",role:.destructive) {
                    var fields=["number":address,"gift":gift]
                    if let serial {fields["serial"]=String(serial)}
                    send(fields)
                }.disabled(address.range(of:"^\\+(7|380|888)[0-9]{8}$",options:.regularExpression)==nil)
                Button("Отмена",role:.cancel){}
            } message: {Text("Подарок перейдёт получателю. Отменить передачу нельзя.")}
    }
}
