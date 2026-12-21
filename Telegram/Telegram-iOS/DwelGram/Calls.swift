import SwiftUI

@available(iOS 16.0,*)
struct Calls:View {
    let user:String
    let letters:[Letter]
    let peers:[String:DwelProfile]
    let contacts:[String:String]
    let accept:(Int) async throws -> Void
    @AppStorage("dwelHiddenCalls") private var hidden=""
    @State private var choosing=false
    @State private var details:Letter?
    @State private var editing=false
    @State private var search=""
    let invite:(String,String) async throws -> Void
    @Environment(\.openURL) private var openURL
    @State private var recipient=""
    @State private var show=false
    @State private var problem=""
    @State private var sending=false
    @State private var incoming=false
    static let base="https://meet.jit.si/DwelGram-"
    static func room(_ text:String)->URL? {
        guard text.hasPrefix(base),UUID(uuidString:String(text.dropFirst(base.count))) != nil else{return nil}
        return URL(string:text)
    }
    func missed(_ letter:Letter)->Bool {
        letter.recipient==user && letter.joined==nil && Date().timeIntervalSince1970-Double(letter.sent)>60
    }
    func name(_ n:String)->String {contacts[n] ?? peers[n]?.display ?? displayPhone(n)}
    var numbers:[String] {
        Set(Array(contacts.keys)+Array(peers.keys)+letters.map{$0.address(for:user)})
            .filter{$0.hasPrefix("+") && $0 != user}
            .sorted{name($0).localizedCaseInsensitiveCompare(name($1)) == .orderedAscending}
    }
    func key(_ l:Letter)->String {"|"+user+":"+l.body+"|"}
    var history:[Letter] {
        letters.filter{Self.room($0.body) != nil && !hidden.contains(key($0)) && (!incoming || missed($0))}
    }
    var body:some View {
        List {
            Button {choosing=true} label:{HStack(spacing:14){DGIcon("NewCallListIcon",26).frame(width:30);Text("Новый звонок");Spacer()}.foregroundColor(DGLayout.blue).frame(minHeight:41).contentShape(Rectangle())}.disabled(sending).alignmentGuide(.listRowSeparatorLeading){_ in 44}
            if !problem.isEmpty {Text(problem).foregroundColor(.red)}
            Section {
                ForEach(history) { letter in
                    let n=letter.address(for:user)
                    HStack(spacing:4) {
                    Button {
                        guard let url=Self.room(letter.body) else{return}
                        Task { @MainActor in
                            do {
                                if letter.recipient==user {try await accept(letter.id)}
                                openURL(url)
                            } catch {problem=error.localizedDescription}
                        }
                    } label:{
                        HStack(spacing:10) {
                            DGIcon(letter.sender==user ? "CallOutgoingIcon":"CallIncomingIcon",15).foregroundStyle(.tertiary)
                            Portrait(name:name(n),avatar:peers[n]?.avatar,side:40,identity:n)
                            VStack(alignment:.leading) {
                                Text(name(n)).font(.headline).foregroundColor(missed(letter) ? .red : .primary)
                                Text(letter.sender==user ? "Исходящий" : missed(letter) ? "Пропущенный" : "Входящий").foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(chatListTimestamp(letter.sent,now:Date())).foregroundStyle(.secondary).font(.subheadline)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    Button {recipient="";details=letter} label:{
                        DGIcon("InfoIcon",23).foregroundColor(DGLayout.blue).frame(width:44,height:44)
                    }.buttonStyle(.borderless).accessibilityLabel("О звонке")
                    }.alignmentGuide(.listRowSeparatorLeading){_ in 75}
                    .listRowInsets(EdgeInsets(top:6,leading:10,bottom:6,trailing:5))
                }.onDelete { offsets in
                    let rows=history
                    for i in offsets {hidden += key(rows[i])}
                }
            } header:{Text("НЕДАВНИЕ ЗВОНКИ").font(.footnote)} footer:{
                if incoming {Text("Здесь видны приглашения Jitsi, которые Вы не открыли за минуту.")}
                if editing {Text("Запись скроется только на этом устройстве.")}
            }
        }.listStyle(.plain)
        .environment(\.editMode,.constant(editing ? .active : .inactive))
        .sheet(isPresented:$choosing,onDismiss:{if !recipient.isEmpty {show=true}}) {
            NavigationStack {
                List {
                    Button("Ввести номер"){recipient="+";choosing=false}.frame(minHeight:38)
                    ForEach(numbers.filter{search.isEmpty || name($0).localizedCaseInsensitiveContains(search) || $0.contains(search)},id:\.self) {n in
                        Button {recipient=n;choosing=false} label:{
                            HStack {Portrait(name:name(n),avatar:peers[n]?.avatar,identity:n);Text(name(n)).foregroundStyle(.primary)}
                        }
                    }
                }.listStyle(.plain).scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge:.top,spacing:0){
                    VStack(spacing:8) {
                        DGSheetHeader(title:"Новый звонок")
                        DGSearchField(query:$search).padding(.horizontal,16)
                    }.padding(.vertical,10).background(.regularMaterial)
                }
            }
        }.onChange(of:choosing){if $0 {recipient="";search=""}}
        .sheet(item:$details,onDismiss:{if !recipient.isEmpty {show=true}}){call in
            let target=call.address(for:user)
            VStack(spacing:14){
                Portrait(name:name(target),avatar:peers[target]?.avatar,side:96,identity:target)
                Text(name(target)).font(.title2.bold())
                Text(displayPhone(target)).foregroundStyle(.secondary)
                Text(Date(timeIntervalSince1970:Double(call.sent)).formatted())
                Button("Новый звонок"){recipient=target;details=nil}.buttonStyle(DGPrimary()).padding(.horizontal,24)
                Button("Закрыть"){details=nil}
            }.presentationDetents([.medium,.large])
        }
        .safeAreaInset(edge:.top,spacing:0) {
            DGTopBar {
                GlassControl(text:editing ? "Готово":"Изм.",label:editing ? "Готово":"Изменить звонки"){editing.toggle()}
            } title:{
                DGChoice(titles:["Все","Пропущ."],index:Binding(get:{incoming ? 1:0},set:{incoming=$0==1}))
            } trailing:{
                GlassControl(icon:"CallIcon",label:"Новый звонок"){choosing=true}
            }.background(.regularMaterial)
        }
        .alert("Звонок через Jitsi Meet",isPresented:$show) {
            TextField("Номер DwelGram",text:Binding(get:{displayPhone(recipient)},set:{recipient=compactPhone($0)}))
            Button("Пригласить") {
                sending=true
                Task { @MainActor in
                    defer {sending=false}
                    let link=Self.base+UUID().uuidString
                    do {try await invite(recipient,link); if let url=URL(string:link){openURL(url)}}
                    catch {problem=error.localizedDescription}
                }
            }.disabled(!validDwelPhone(recipient) || recipient==user)
            Button("Отмена",role:.cancel){}
        } message:{Text("Ссылка на встречу отправится в чат. Для звонка откроется внешний сервис Jitsi Meet.")}
    }
}
