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
    var body: some View {
        Group {
            if let avatar,let data = Data(base64Encoded:avatar),let image = UIImage(data:data) {
                Image(uiImage:image).resizable().scaledToFill()
            } else {
                Circle().fill(peerGradient(name))
                    .overlay(Text(name.hasPrefix("+") ? String(name.suffix(2)) : String(name.prefix(1)).uppercased()).font(.system(size:side*0.39,weight:.medium)).foregroundStyle(.white))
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
                            Portrait(name:fields["name"] ?? person.number,avatar:fields["avatar"],side:100)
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
                } footer:{ Text("Раздел «О себе» виден всем.") }
                Section {
                    HStack {MenuTitle("День рождения","Cake").fixedSize(horizontal:true,vertical:false);TextField("ГГГГ-ММ-ДД",text:bind("birthday")).multilineTextAlignment(.trailing).foregroundStyle(.secondary)}
                } footer:{Text("Дату видите только вы.")}
                Section {
                    HStack {MenuTitle("Номер","Phone");Spacer();Text(person.number).foregroundStyle(.secondary)}
                    HStack {MenuTitle("Имя пользователя","Link").fixedSize(horizontal:true,vertical:false);TextField("имя",text:bind("handle")).multilineTextAlignment(.trailing).foregroundStyle(.secondary)}
                    Picker(selection:bind("accent")) {
                        Text("Синий").tag("blue")
                        Text("Зелёный").tag("green")
                        Text("Оранжевый").tag("orange")
                        Text("Фиолетовый").tag("purple")
                    } label:{MenuTitle("Персональные цвета","Brush")}
                    HStack {MenuTitle("Канал","Channel");TextField("!имя",text:bind("channel")).multilineTextAlignment(.trailing)}
                    HStack {MenuTitle("Автоматизация чатов","Chatbot").layoutPriority(1);TextField("@бот",text:bind("automation")).multilineTextAlignment(.trailing)}
                } footer:{Text("Ваш бот будет отвечать на входящие личные сообщения. Для отключения очистите поле.")}
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                if !problem.isEmpty { Text(problem).foregroundColor(.red) }
            }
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
                    fields=["name":person.name ?? "","surname":person.surname ?? "","bio":person.bio ?? "","avatar":person.avatar ?? "","birthday":person.birthday ?? "","handle":person.handle ?? "","accent":person.accent ?? "blue","channel":person.channel ?? "","automation":person.automation ?? ""]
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
    let recent:[String]
    let chat:(String)->AnyView
    @AppStorage("dwelBook") private var book=Data()
    @State private var query=""
    @State private var adding=false
    @State private var alphabetical=true
    @State private var address=""
    @State private var name=""
    var records:[String:[String:String]] { (try? JSONDecoder().decode([String:[String:String]].self,from:book)) ?? [:] }
    var body:some View {
        let saved=(records[user] ?? [:]).merging(peers.mapValues{$0.display}.filter{!$0.value.isEmpty}) {personal,_ in personal}
        let all=Array(Set(recent+Array(saved.keys))).filter { $0 != user && $0.hasPrefix("+") }
        let sorted=all.sorted { a,b in
            if alphabetical { return (saved[a] ?? a).localizedCaseInsensitiveCompare(saved[b] ?? b) == .orderedAscending }
            return (recent.firstIndex(of:a) ?? Int.max) < (recent.firstIndex(of:b) ?? Int.max)
        }
        List {
            ShareLink(item:"Мой номер DwelGram "+user){Label("Пригласить",systemImage:"person.badge.plus")}
            Section(alphabetical ? "По имени" : "По последней переписке") {
                ForEach(sorted.filter{query.isEmpty || $0.contains(query) || (saved[$0] ?? "").localizedCaseInsensitiveContains(query)},id:\.self) { n in
                    NavigationLink {chat(n)} label:{
                        HStack(spacing:12) {
                            Portrait(name:saved[n] ?? n,avatar:peers[n]?.avatar)
                            VStack(alignment:.leading) {
                                Text(saved[n] ?? n).font(.headline)
                                if saved[n] != nil { Text(n).font(.subheadline).foregroundStyle(.secondary) }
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
            TextField("Номер DwelGram",text:$address).keyboardType(.phonePad)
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
                TextField("Номер DwelGram",text:$address)
                Button("Передать",role:.destructive) {
                    var fields=["number":address,"gift":gift]
                    if let serial {fields["serial"]=String(serial)}
                    send(fields)
                }.disabled(address.range(of:"^\\+(7|380|888)[0-9]{8}$",options:.regularExpression)==nil)
                Button("Отмена",role:.cancel){}
            } message: {Text("Подарок перейдёт получателю. Отменить передачу нельзя.")}
    }
}
