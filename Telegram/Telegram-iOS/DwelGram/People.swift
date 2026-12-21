import SwiftUI
import PhotosUI

struct Edition: Identifiable,Decodable {
    let serial: Int
    let name,variant:String
    let code:String?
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

    private func editText(_ label:String,_ icon:String,_ key:String,_ prompt:String,last:Bool=false)->some View {
        let raw=fields[key] ?? ""
        let value=key=="channel" && raw.hasPrefix("!") ? String(raw.dropFirst()):raw
        return NavigationLink {
            Form {TextField(prompt,text:bind(key)).textInputAutocapitalization(.never).autocorrectionDisabled()}.dgGrouped().navigationTitle(label)
        } label:{
            DGLine(label,icon,key=="handle" && !value.isEmpty ? "@"+value:value,divider:!last)
        }.buttonStyle(.plain)
    }
    private var links:some View {
        DGCard {
            NavigationLink {ProfileQR(number:person.number)} label:{DGLine("Номер","Phone",displayPhone(person.number))}.buttonStyle(.plain)
            editText("Имя пользователя","Link","handle","имя")
            NavigationLink {
                Form {
                    Picker("Персональные цвета",selection:bind("accent")) {
                        Label("Синий",systemImage:"circle.fill").foregroundColor(.blue).tag("blue")
                        Label("Зелёный",systemImage:"circle.fill").foregroundColor(.green).tag("green")
                        Label("Оранжевый",systemImage:"circle.fill").foregroundColor(.orange).tag("orange")
                        Label("Фиолетовый",systemImage:"circle.fill").foregroundColor(.purple).tag("purple")
                    }.pickerStyle(.inline)
                }.dgGrouped().navigationTitle("Персональные цвета")
            } label:{DGLine("Персональные цвета","Brush")}.buttonStyle(.plain)
            editText("Канал","Channel","channel","!имя")
            editText("Автоматизация чатов","Chatbot","automation","@бот",last:true)
        }
    }
    var body:some View {
        NavigationStack {
            DGPage {
                HStack{
                    GlassControl(system:"xmark",label:"Закрыть"){dismiss()}
                    Spacer()
                    GlassControl(system:"checkmark",accent:true,label:"Сохранить") {
                        working=true
                        Task { @MainActor in
                            defer {working=false}
                            do {try await save(fields);dismiss()} catch {problem=error.localizedDescription}
                        }
                    }.disabled(working || (fields["name"] ?? "").trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || (fields["bio"] ?? "").count>70)
                }
            } content:{
                PhotosPicker(selection:$photo,matching:.images) {
                    VStack(spacing:18) {
                        Portrait(name:fields["name"] ?? person.number,avatar:fields["avatar"],side:DGLayout.avatar,identity:person.number)
                        Text("Изменить фотографию")
                    }.frame(maxWidth:.infinity)
                }.padding(.bottom,14)
                DGCard {
                    TextField("Имя",text:bind("name")).frame(minHeight:52).padding(.horizontal,16)
                    Divider().padding(.horizontal,16)
                    TextField("Фамилия",text:bind("surname")).frame(minHeight:52).padding(.horizontal,16)
                }
                Text("Укажите имя и, если хотите, добавьте фотографию для Вашего профиля.").dgFooter()
                DGCard {
                    HStack(alignment:.bottom) {
                        ZStack(alignment:.topLeading) {
                            if (fields["bio"] ?? "").isEmpty {
                                Text("О себе").foregroundColor(Color(uiColor:.placeholderText)).allowsHitTesting(false)
                            }
                            BioEditor(text:bind("bio")).frame(minHeight:42)
                        }.frame(maxWidth:.infinity,alignment:.leading)
                        let left=70-(fields["bio"] ?? "").count
                        if left<20 {Text(String(left)).font(.footnote).foregroundColor(left<0 ? .red:.secondary)}
                    }.padding(.horizontal,16).padding(.vertical,14).frame(minHeight:70)
                }
                PrivacyCaption(title:"Раздел «О себе» виден",visibility:bind("bioVisibility")).dgFooter()
                BirthdaySection(date:bind("birthday"),visibility:bind("birthdayVisibility"))
                links
                Text("Подключите бота, который будет отвечать на сообщения от Вашего имени.").dgFooter()
                DGCard {
                    Picker("Время захода",selection:bind("onlineVisibility")) {
                        Text("Все").tag("all")
                        Text("Только я").tag("nobody")
                    }.frame(minHeight:52).padding(.horizontal,16)
                }
            }
            .safeAreaInset(edge:.bottom){if !problem.isEmpty {Text(problem).foregroundColor(.red).padding().background(.regularMaterial)}}
            .onAppear {
                if fields.isEmpty {
                    fields=["birthdayVisibility":person.birthdayVisibility ?? "nobody","bioVisibility":person.bioVisibility ?? "all","onlineVisibility":person.onlineVisibility ?? "nobody","name":person.name ?? "","surname":person.surname ?? "","bio":person.bio ?? "","avatar":person.avatar ?? "","birthday":person.birthday ?? "","handle":person.handle ?? "","accent":person.accent ?? "blue","channel":person.channel ?? "","automation":person.automation ?? ""]
                }
            }
            .task(id:photo) {
                guard let photo,let bytes=try? await photo.loadTransferable(type:Data.self),!Task.isCancelled else{return}
                guard let data=await Task.detached(priority:.userInitiated,operation:{avatarJPEG(bytes)}).value,!Task.isCancelled else{return}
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
    @State private var target:String?
    @State private var showChat=false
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
            Section(alphabetical ? "ПО ИМЕНИ" : "СОРТИРОВКА ПО ВРЕМЕНИ ЗАХОДА") {
                if query.isEmpty {
                    ShareLink(item:"Мой номер DwelGram "+displayPhone(user)){
                        HStack(spacing:10){DGIcon("AddMemberIcon",26).frame(width:40);Text("Пригласить");Spacer()}
                            .foregroundColor(DGLayout.blue).frame(minHeight:40).contentShape(Rectangle())
                    }.alignmentGuide(.listRowSeparatorLeading){_ in 50}
                }
                ForEach(sorted.filter{query.isEmpty || $0.contains(compactPhone(query)) || (saved[$0] ?? "").localizedCaseInsensitiveContains(query) || ("@"+(peers[$0]?.handle ?? "")).localizedCaseInsensitiveContains(query)},id:\.self) { n in
                    Button {target=n;showChat=true} label:{
                        HStack(spacing:10) {
                            Portrait(name:saved[n] ?? n,avatar:peers[n]?.avatar,side:40,identity:n).task(id:n){await load(n)}
                            VStack(alignment:.leading) {
                                HStack(spacing:4) {
                                    Text(saved[n] ?? displayPhone(n)).font(.system(size:17,weight:.medium))
                                    if let flag=peers[n]?.warning {WarningMark(flag:flag)} else if peers[n]?.verified==true {BadgeMark()}
                                    StatusMark(emoji:peers[n]?.emoji)
                                }
                                if let seen=peers[n]?.lastSeen {
                                    if Date().timeIntervalSince1970-Double(seen)<60 {Text("в сети").foregroundColor(.accentColor).font(.subheadline)}
                                    else {Text("был(а) \(Date(timeIntervalSince1970:Double(seen)),style:.relative) назад").foregroundStyle(.secondary).font(.subheadline)}
                                } else {Text(displayPhone(n)).foregroundStyle(.secondary).font(.subheadline)}
                            }
                            Spacer()
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).alignmentGuide(.listRowSeparatorLeading){_ in 50}.listRowInsets(EdgeInsets(top:6,leading:16,bottom:6,trailing:16))
                }
            }
        }.navigationDestination(isPresented:$showChat){if let target {chat(target)}}.listStyle(.plain)
        .safeAreaInset(edge:.top,spacing:0){
            VStack(spacing:6){
                DGTopBar {
                    GlassControl(system:"line.3.horizontal.decrease",label:"Сортировка"){alphabetical.toggle()}
                } title:{Text("Контакты")} trailing:{
                    GlassControl(system:"plus",label:"Добавить контакт"){adding=true}
                }
                DGSearchField(query:$query).padding(.horizontal,16)
            }.padding(.bottom,9).background(.regularMaterial)
        }.scrollDismissesKeyboard(.interactively)
        .alert("Новый контакт",isPresented:$adding) {
            TextField("Имя",text:$name)
            TextField("Номер DwelGram",text:Binding(get:{displayPhone(address)},set:{address=compactPhone($0)})).keyboardType(.phonePad)
            Button("Добавить") {
                var values=records
                values[user,default:[:]][address]=name.trimmingCharacters(in:.whitespacesAndNewlines)
                if let data=try? JSONEncoder().encode(values){book=data}
                name="";address=""
            }.disabled(name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || !validDwelPhone(address) || address==user)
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
                }.disabled(!validDwelPhone(address))
                Button("Отмена",role:.cancel){}
            } message: {Text("Подарок перейдёт получателю. Отменить передачу нельзя.")}
    }
}

@available(iOS 16.0,*)
extension View {
    func dgFooter()->some View {
        self.font(.footnote).foregroundStyle(.secondary).frame(maxWidth:.infinity,alignment:.leading)
            .padding(.horizontal,16).padding(.top,7).padding(.bottom,30)
    }
}

// UITextView measures the actual wrapped text, including pasted line breaks,
// when the saved profile becomes available after the initial SwiftUI layout.
@available(iOS 16.0,*)
private struct BioEditor:UIViewRepresentable {
    @Binding var text:String
    final class Coordinator:NSObject,UITextViewDelegate {
        var binding:Binding<String>
        init(_ value:Binding<String>) {binding=value}
        func textViewDidChange(_ view:UITextView) {binding.wrappedValue=view.text}
    }
    func makeCoordinator()->Coordinator {Coordinator($text)}
    func makeUIView(context:Context)->UITextView {
        let view=UITextView()
        view.delegate=context.coordinator
        view.isScrollEnabled=false
        view.backgroundColor = .clear
        view.textColor = .label
        view.font = .preferredFont(forTextStyle:.body)
        view.adjustsFontForContentSizeCategory=true
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding=0
        view.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        view.accessibilityLabel="О себе"
        return view
    }
    func updateUIView(_ view:UITextView,context:Context) {
        context.coordinator.binding=$text
        if view.text != text && view.markedTextRange==nil {
            view.text=text
            view.invalidateIntrinsicContentSize()
        }
    }
    func sizeThatFits(_ proposal:ProposedViewSize,uiView:UITextView,context:Context)->CGSize? {
        guard let width=proposal.width,width.isFinite,width>0 else{return nil}
        let height=uiView.sizeThatFits(CGSize(width:width,height:CGFloat.greatestFiniteMagnitude)).height
        return CGSize(width:width,height:max(42,ceil(height)))
    }
}
