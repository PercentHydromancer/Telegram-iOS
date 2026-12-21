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
            guard validDwelPhone(n),seen.insert(n).inserted else{return false}
            return query.isEmpty || n.contains(compactPhone(query)) || (contacts[n] ?? peers[n]?.display ?? "").localizedCaseInsensitiveContains(query)
                || ("@"+(peers[n]?.handle ?? "")).localizedCaseInsensitiveContains(query)
        }
    }
    func row(_ number:String,_ person:DwelProfile?,_ own:Bool)->some View {
        let name=contacts[number] ?? person?.display ?? displayPhone(number)
        return NavigationLink {
            GiftShop(api:api,number:number,name:name,avatar:person?.avatar)
        } label:{
            HStack(spacing:10) {
                Portrait(name:name,avatar:person?.avatar,side:40,identity:number)
                VStack(alignment:.leading,spacing:2) {
                    HStack(spacing:4) {
                        Text(name).font(.system(size:17,weight:.medium)).lineLimit(1)
                        if let flag=person?.warning {WarningMark(flag:flag)}
                        else if person?.verified==true {BadgeMark()}
                        StatusMark(emoji:person?.emoji)
                    }
                    if !own,let seen=person?.lastSeen {
                        if Date().timeIntervalSince1970-Double(seen)<60 {Text("в сети").foregroundColor(DGLayout.blue).font(.subheadline)}
                        else {Text("был(а) "+chatListTimestamp(seen,now:Date())).font(.subheadline).foregroundStyle(.secondary)}
                    } else {Text(own ? "купить подарок себе":displayPhone(number)).font(.subheadline).foregroundStyle(.secondary)}
                }
            }
        }
    }
    var body:some View {
        List {
            if query.isEmpty || me.display.localizedCaseInsensitiveContains(query) {Section("Это вы"){row(me.number,me,true)}}
            Section("Частые контакты"){ForEach(numbers,id:\.self){n in row(n,peers[n],false)}}
        }.listStyle(.plain).toolbar(.hidden,for:.navigationBar)
        .safeAreaInset(edge:.top,spacing:0) {
            VStack(spacing:8) {
                DGSheetHeader(title:"Отправить подарок")
                DGSearchField(query:$query).padding(.horizontal,16)
            }.padding(.bottom,10).background(.regularMaterial)
        }.scrollDismissesKeyboard(.interactively)
    }
}

struct PurchasedGift:Decodable {let serial:Int;let code:String}

@available(iOS 16.0,*)
struct GiftShop:View {
    let api:DwelAPI
    let number,name:String
    let avatar:String?
    @Environment(\.dismiss) private var dismiss
    @State private var collectibles=false
    @State private var listings:[Sale]?
    @State private var selected:StoreGift?
    @State private var minimumPrices=[String:Int]()
    @State private var balance:Int?
    @State private var receipt=""
    @State private var pending:GiftRoute?
    @State private var issue=""
    @State private var route:GiftRoute?
    func refresh() async {
        do {
            balance=try JSONDecoder().decode(DwelProfile.self,from:try await api("profile",nil)).stars
            let rows=try JSONDecoder().decode([Sale].self,from:try await api("market",nil))
            minimumPrices=Dictionary(rows.map{($0.name,$0.price)},uniquingKeysWith:min)
            listings=rows
            issue=""
        }
        catch {issue=error.localizedDescription}
    }
    private func tile(_ gift:StoreGift)->some View {
        Button {
            receipt=UUID().uuidString
            selected=gift
        } label:{
            VStack(spacing:10) {
                GiftIcon(name:gift.name,animate:gift.model==nil,side:88)
                HStack(spacing:3) {
                    bundledArt("DGOriginalStarMedium").resizable().frame(width:18,height:18)
                    Text(String(gift.price)).font(.subheadline.bold()) .foregroundColor(Color(dgRGB:0xd97100))
                }.padding(.horizontal,10).padding(.vertical,5).background(Color.orange.opacity(0.13),in:Capsule())
            }.frame(maxWidth:.infinity,minHeight:154).background(Color(uiColor:.secondarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:17))
        }.buttonStyle(DGPressStyle()).accessibilityLabel(gift.name+" за "+String(gift.price)+" звёзд")
    }
    private func collection(_ gift:StoreGift)->some View {
        let minimum=minimumPrices[gift.name]
        return NavigationLink {Market(api:api,recipient:number,model:gift.name)} label:{
            VStack(spacing:10) {
                GiftIcon(name:gift.name,animate:gift.model==nil,side:88)
                HStack(spacing:3) {
                    if minimum != nil {bundledArt("DGOriginalStarMedium").resizable().frame(width:17,height:17)}
                    Text(minimum.map{String($0)+"+"} ?? (listings==nil ? "…" : "0 в продаже")).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.7)
                }.foregroundColor(.orange).padding(.horizontal,8).padding(.vertical,6).background(Color.orange.opacity(0.13),in:Capsule())
            }.frame(maxWidth:.infinity,minHeight:154)
             .background(Color(uiColor:.secondarySystemGroupedBackground))
             .overlay(CornerRibbon(text:"Маркет",color:Color(dgRGB:0x50c144)))
             .clipShape(RoundedRectangle(cornerRadius:17))
        }.buttonStyle(DGPressStyle())
    }
    private var header:some View {
        VStack(spacing:0){
            Portrait(name:name,avatar:avatar,side:100,identity:number)
                .background{StarScene(avatarOnly:true).frame(width:414,height:220).allowsHitTesting(false)}
            Text("Купить подарок").font(.system(size:28,weight:.bold)).padding(.bottom,21)
            Text("Подарок появится в вашем профиле и останется в чате.").font(.system(size:15))
            Text("Подарок можно улучшить и затем передать другому пользователю.").font(.system(size:15)).padding(.top,18)
            DGChoice(titles:["Все","Коллекционные"],index:Binding(get:{collectibles ? 1:0},set:{collectibles=$0==1}),filled:false)
                .padding(.top,18)
        }.multilineTextAlignment(.center)
    }
    var body:some View {
        ScrollView {
            VStack(spacing:15) {
                header

                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:10),count:3),spacing:10) {
                    if !collectibles {ForEach(StoreGift.all.filter{$0.model==nil}){gift in tile(gift)}}
                    ForEach(StoreGift.collections){gift in collection(gift)}
                }
            }.padding()
        }.background(DGLayout.gray)
        .toolbar(.hidden,for:.navigationBar)
        .safeAreaInset(edge:.top,spacing:0) {
            DGTopBar {
                GlassControl(system:"chevron.left",label:"Назад"){dismiss()}
            } title:{EmptyView()} trailing:{
                VStack(alignment:.trailing,spacing:1) {
                    Text("Баланс")
                    HStack(spacing:4) {
                        bundledArt("DGOriginalBalanceStar").resizable().frame(width:16,height:16)
                        Text(balance.map{$0.formatted()} ?? "—").bold()
                    }
                }.font(.system(size:13))
            }
        }
        .task{await refresh()}
        .sheet(item:$route,onDismiss:{Task{await refresh()}}){r in GiftDetail(route:r,api:api)}
        .sheet(item:$selected,onDismiss:{
            if let pending {route=pending;self.pending=nil}
            Task{await refresh()}
        }) {gift in
            GiftCheckout(gift:gift,recipient:number,api:api,receipt:receipt){pending=$0}
        }
        .alert(issue,isPresented:Binding(get:{!issue.isEmpty},set:{if !$0 {issue=""}})){Button("ОК",role:.cancel){}}
    }
}
