import SwiftUI

@available(iOS 16.0,*)
struct Calls:View {
    let user:String
    let letters:[Letter]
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
    var body:some View {
        List {
            Button {show=true} label:{HStack(spacing:14){bundledArt("DGNewCallListIcon").renderingMode(.template).resizable().scaledToFit().frame(width:30,height:30);Text("Новый звонок")}}.disabled(sending)
            if !problem.isEmpty {Text(problem).foregroundColor(.red)}
            Section("Последние приглашения") {
                ForEach(letters.filter{Self.room($0.body) != nil && (!incoming || $0.sender != user)}) { letter in
                    if let url=Self.room(letter.body) {
                        Link(destination:url) {
                            HStack {
                                Portrait(name:letter.address(for:user))
                                VStack(alignment:.leading) {
                                    Text(letter.address(for:user)).foregroundColor(.primary)
                                    Text(letter.sender==user ? "Исходящий" : "Входящий").foregroundColor(.secondary)
                                }
                                Spacer()
                                Image(systemName:"phone.circle")
                            }
                        }
                    }
                }
            }
        }.listStyle(.plain)
        .toolbar {
            ToolbarItem(placement:.navigationBarTrailing) {GlassControl(icon:"CallIcon",label:"Новый звонок"){show=true}}
            ToolbarItem(placement:.principal) {
                Picker("Приглашения",selection:$incoming) {
                    Text("Все").tag(false)
                    Text("Входящие").tag(true)
                }.pickerStyle(.segmented).frame(width:190)
            }
        }
        .alert("Звонок через Jitsi Meet",isPresented:$show) {
            TextField("Номер DwelGram",text:$recipient)
            Button("Пригласить") {
                sending=true
                Task { @MainActor in
                    defer {sending=false}
                    let link=Self.base+UUID().uuidString
                    do {try await invite(recipient,link); if let url=URL(string:link){openURL(url)}}
                    catch {problem=error.localizedDescription}
                }
            }.disabled(recipient.range(of:"^\\+(7|380|888)[0-9]{8}$",options:.regularExpression)==nil || recipient==user)
            Button("Отмена",role:.cancel){}
        } message:{Text("Ссылка на встречу отправится в чат. Для звонка откроется внешний сервис Jitsi Meet.")}
    }
}
