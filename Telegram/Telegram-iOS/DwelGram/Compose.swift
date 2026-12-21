import SwiftUI

@available(iOS 16.0,*)
struct DGCompose:View {
    let user:String
    let contacts:[String:String]
    let peers:[String:DwelProfile]
    let recent:[String]
    let admin:Bool
    let api:DwelAPI
    let open:(String)->Void
    @State private var query=""
    @State private var mode=0
    @State private var groupName=""
    @State private var members=Set<String>()
    @State private var busy=false
    @State private var error=""
    private var term:String {query.trimmingCharacters(in:.whitespacesAndNewlines)}
    private var target:String {term.hasPrefix("+") ? compactPhone(term):term}
    private func title(_ key:String)->String {
        if let n=contacts[key],!n.isEmpty {return n}
        if let n=peers[key]?.display,!n.isEmpty {return n}
        return key.hasPrefix("#") || key.hasPrefix("!") ? String(key.dropFirst()):displayPhone(key)
    }
    private var matches:[String] {
        let known=Set(recent).union(contacts.keys).union(peers.keys).subtracting([user])
        return known.filter{key in
            if mode != 0 && !validDwelPhone(key) {return false}
            return term.isEmpty || title(key).localizedCaseInsensitiveContains(term)
                || key.localizedCaseInsensitiveContains(target)
                || ("@"+(peers[key]?.handle ?? "")).localizedCaseInsensitiveContains(term)
        }.sorted{title($0).localizedCaseInsensitiveCompare(title($1)) == .orderedAscending}
    }
    private var validTitle:Bool {
        groupName.range(of:"^[a-zA-Zа-яА-ЯёЁ0-9_]{2,32}$",options:.regularExpression) != nil
    }
    private var titleText:String {mode==1 ? "Новая группа":mode==2 ? "Новый канал":"Новое сообщение"}
    private var canOpen:Bool {
        validDwelPhone(target) || target.range(of:"^[#!@][a-zA-Zа-яА-ЯёЁ0-9_]{2,32}$",options:.regularExpression) != nil
    }
    private func resolve(_ path:String,_ fields:[String:String]) {
        guard !busy else{return}
        busy=true
        Task { @MainActor in
            defer {busy=false}
            do {
                let response=try await api(path,fields)
                let object=try JSONDecoder().decode([String:String].self,from:response)
                guard let value=object["address"] else{throw URLError(.cannotParseResponse)}
                open(value)
            } catch {self.error=error.localizedDescription}
        }
    }
    private func action(_ text:String,_ icon:String,_ run:@escaping ()->Void)->some View {
        Button(action:run) {
            HStack(spacing:10){DGIcon(icon,27).frame(width:40);Text(text);Spacer()}
                .frame(minHeight:40).contentShape(Rectangle()).foregroundColor(DGLayout.blue)
        }.buttonStyle(.plain).alignmentGuide(.listRowSeparatorLeading){_ in 50}
    }
    private func row(_ n:String)->some View {
        Button {
            if mode==0 {open(n)}
            else if members.contains(n) {members.remove(n)}
            else if members.count<99 {members.insert(n)}
            else {error="Можно добавить до 99 участников."}
        } label:{
            HStack(spacing:10){
                Portrait(name:title(n),avatar:peers[n]?.avatar,side:40,identity:n)
                VStack(alignment:.leading,spacing:2) {
                    HStack(spacing:4) {
                        Text(title(n)).font(.system(size:17,weight:.medium)).lineLimit(1)
                        if let warning=peers[n]?.warning {WarningMark(flag:warning)}
                        else if peers[n]?.verified==true {BadgeMark()}
                    }
                    Text(peers[n]?.handle.flatMap{$0.isEmpty ? nil:"@"+$0} ?? displayPhone(n))
                        .font(.system(size:14)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if mode != 0 {
                    Image(systemName:members.contains(n) ? "checkmark.circle.fill":"circle")
                        .foregroundColor(members.contains(n) ? DGLayout.blue:.secondary).font(.title2)
                }
            }.frame(minHeight:43).contentShape(Rectangle())
        }.buttonStyle(.plain).alignmentGuide(.listRowSeparatorLeading){_ in 50}
    }
    private var header:some View {
        VStack(spacing:8) {
            if mode==0 {DGSheetHeader(title:titleText)}
            else {
                DGTopBar {
                    GlassControl(system:"chevron.left",label:"Назад"){mode=0;query="";members=[];groupName=""}
                } title:{Text(titleText)} trailing:{
                    if busy {ProgressView()}
                    else {
                        GlassControl(system:"checkmark",accent:true,label:"Создать"){
                            resolve("spaces",["name":groupName,"members":members.sorted().joined(separator:","),"channel":mode==2 ? "true":"false"])
                        }.disabled(!validTitle).opacity(validTitle ? 1:0.4)
                    }
                }
                TextField("Название",text:$groupName).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .padding(.horizontal,16).frame(height:50).background(DGLayout.gray,in:Capsule()).padding(.horizontal,16)
                Text("От 2 до 32 букв, цифр или знаков подчёркивания").font(.footnote).foregroundStyle(.secondary)
            }
            DGSearchField(query:$query).padding(.horizontal,16)
        }.padding(.top,10).padding(.bottom,8).background(Color(uiColor:.systemBackground))
    }
    var body:some View {
        let results=matches
        List {
            if mode==0 && term.isEmpty {
                if admin {
                    action("Новая группа","CreateGroupActionIcon"){mode=1}
                    action("Новый канал","CreateChannelActionIcon"){mode=2}
                }
                action("Избранное","SavedMessages"){open(user)}
            }
            if canOpen && !results.contains(target) {
                if mode==0 {
                    action("Открыть "+displayPhone(target),"NavSearch"){
                        if target.hasPrefix("@") {resolve("resolve",["handle":target])}
                        else {open(target)}
                    }
                } else if validDwelPhone(target) && target != user {row(target)}
            }
            Section(mode==0 ? "Чаты и контакты":"Участники (\(members.count))") {
                ForEach(results,id:\.self){key in row(key)}
                if !term.isEmpty && results.isEmpty && !canOpen {
                    Text("Ничего не найдено").foregroundStyle(.secondary).listRowSeparator(.hidden)
                }
            }
        }.listStyle(.plain).scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge:.top,spacing:0){header}.disabled(busy)
            .interactiveDismissDisabled(busy).overlay{if busy && mode==0 {ProgressView()}}
            .alert("DwelGram",isPresented:Binding(get:{!error.isEmpty},set:{if !$0 {error=""}})){
                Button("ОК",role:.cancel){}
            } message:{Text(error)}
    }
}
