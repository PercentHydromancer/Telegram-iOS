import SwiftUI

@available(iOS 16.0,*)
struct GiftRecipients:View {
    let me:DwelProfile
    let peers:[String:DwelProfile]
    let contacts:[String:String]
    let recent:[String]
    let api:DwelAPI
    @State private var query=""
    var numbers:[String] {
        var seen=Set([me.number])
        let all=recent+contacts.keys.sorted()+peers.keys.sorted()+[compactPhone(query)]
        return all.filter{n in
            guard n.range(of:"^\\+(7|380|888)[0-9]{8}$",options:.regularExpression) != nil,seen.insert(n).inserted else{return false}
            return query.isEmpty || n.contains(compactPhone(query)) || (contacts[n] ?? peers[n]?.display ?? "").localizedCaseInsensitiveContains(query)
        }
    }
    func row(_ number:String,_ person:DwelProfile?,_ own:Bool)->some View {
        let name=contacts[number] ?? person?.display ?? displayPhone(number)
        return NavigationLink {
            GiftShop(api:api,number:number,name:name,avatar:person?.avatar)
        } label:{
            HStack(spacing:12) {
                Portrait(name:name,avatar:person?.avatar,side:42,identity:number)
                VStack(alignment:.leading,spacing:2) {
                    Text(name).font(.headline)
                    Text(own ? "купить подарок себе":displayPhone(number)).font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
    }
    var body:some View {
        List {
            if query.isEmpty || me.display.localizedCaseInsensitiveContains(query) {Section("Это вы"){row(me.number,me,true)}}
            Section("Частые контакты"){ForEach(numbers,id:\.self){n in row(n,peers[n],false)}}
        }.listStyle(.plain).navigationTitle("Отправить подарок").navigationBarTitleDisplayMode(.inline)
        .searchable(text:$query,placement:.navigationBarDrawer(displayMode:.always),prompt:"Имя или номер DwelGram")
    }
}

struct PurchasedGift:Decodable {let serial:Int;let code:String}

@available(iOS 16.0,*)
struct GiftShop:View {
    let api:DwelAPI
    let number,name:String
    let avatar:String?
    @State private var selected:StoreGift?
    @State private var balance:Int?
    @State private var receipt=""
    @State private var result:PurchasedGift?
    @State private var issue=""
    @State private var working=false
    @State private var retry:String?
    @State private var route:GiftRoute?
    func refresh() async {
        do {balance=try JSONDecoder().decode(DwelProfile.self,from:try await api("profile",nil)).stars}
        catch {issue=error.localizedDescription}
    }
    func buy(_ gift:StoreGift) {
        guard !working else{return}
        working=true
        Task { @MainActor in
            defer{working=false}
            do {
                let data=try await api("gifts/buy",["number":number,"gift":gift.name,"receipt":receipt])
                result=try JSONDecoder().decode(PurchasedGift.self,from:data)
                retry=nil
                issue=""
                await refresh()
            } catch {issue=error.localizedDescription;retry=gift.name}
        }
    }
    private func tile(_ gift:StoreGift)->some View {
        Button {
            if retry != gift.name {receipt=UUID().uuidString;retry=nil}
            selected=gift
        } label:{
            VStack(spacing:10) {
                Text(gift.glyph).font(.system(size:59))
                HStack(spacing:3) {
                    bundledArt("DGOriginalStarMedium").resizable().frame(width:18,height:18)
                    Text(String(gift.price)).font(.subheadline.bold()).foregroundColor(.orange)
                }.padding(.horizontal,10).padding(.vertical,5).background(Color.orange.opacity(0.13),in:Capsule())
            }.frame(maxWidth:.infinity,minHeight:144).background(Color(uiColor:.secondarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:20))
        }.buttonStyle(.plain).accessibilityLabel(gift.name+" за "+String(gift.price)+" звёзд")
    }
    var body:some View {
        ScrollView {
            VStack(spacing:15) {
                Portrait(name:name,avatar:avatar,side:100,identity:number)
                Text("Купить подарок").font(.title.bold())
                Text(name+" · "+displayPhone(number)).foregroundStyle(.secondary)
                Text("Подарок появится в чате и профиле. Его можно улучшить до коллекционного.").font(.subheadline).multilineTextAlignment(.center)
                NavigationLink {Market(api:api,recipient:number)} label:{Label("Коллекционные",systemImage:"sparkles")}.buttonStyle(.bordered).buttonBorderShape(.capsule)
                if working {ProgressView()}
                if let result {
                    Button("Открыть подарок #"+String(result.serial)){route=GiftRoute(code:result.code)}
                }
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:9),count:3),spacing:10) {
                    ForEach(StoreGift.all){gift in tile(gift)}
                }
            }.padding()
        }.background(Color(uiColor:.systemGroupedBackground))
        .disabled(working).navigationBarTitleDisplayMode(.inline)
        .toolbar {ToolbarItem(placement:.navigationBarTrailing){Text("⭐ "+(balance.map{String($0)} ?? "—")).bold()}}
        .task{await refresh()}
        .sheet(item:$route){r in GiftDetail(route:r,api:api)}
        .alert(item:$selected){gift in
            Alert(title:Text("Купить «"+gift.name+"» за "+String(gift.price)+" ⭐?"),message:Text("Получатель — "+name+" "+displayPhone(number)),primaryButton:.default(Text("Купить")){buy(gift)},secondaryButton:.cancel(Text("Отмена")))
        }
        .alert(issue,isPresented:Binding(get:{!issue.isEmpty},set:{if !$0 {issue=""}})){Button("ОК",role:.cancel){}}
    }
}
