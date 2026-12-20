import SwiftUI

struct GiftBid:Decodable,Identifiable {
    let name,ticket,person:String
    let serial,amount:Int
    let incoming:Bool
    var id:String {ticket}
}

@available(iOS 16.0,*)
struct Offers:View {
    let api:DwelAPI
    @State private var bids:[GiftBid]?
    @State private var confirm:GiftBid?
    @State private var issue=""
    @State private var busy=false
    func reload() async {
        do {bids=try JSONDecoder().decode([GiftBid].self,from:try await api("market/offers",nil))}
        catch {issue=error.localizedDescription}
    }
    func decide(_ bid:GiftBid,_ agree:Bool) {
        guard !busy else{return}
        busy=true
        Task { @MainActor in
            defer {busy=false}
            do {
                _ = try await api("market/decide",["ticket":bid.ticket,"accept":agree ? "true":"false"])
                issue=agree ? "Подарок продан":"Предложение закрыто"
            } catch {issue=error.localizedDescription}
            await reload()
        }
    }
    var body:some View {
        List {
            if !issue.isEmpty {Text(issue)}
            if let bids {
                if bids.isEmpty {Text("Предложений пока нет").foregroundStyle(.secondary)}
                ForEach(bids) {bid in
                    VStack(alignment:.leading,spacing:9) {
                        Text("\(bid.name) #\(bid.serial) · \(bid.amount) ⭐").bold()
                        Text(bid.incoming ? "От "+bid.person:"Ваше предложение").foregroundStyle(.secondary)
                        HStack {
                            if bid.incoming {Button("Принять"){confirm=bid}}
                            Button(bid.incoming ? "Отклонить":"Отозвать",role:.destructive){decide(bid,false)}
                        }.buttonStyle(.borderless)
                    }
                }
            } else if issue.isEmpty {ProgressView()}
        }.disabled(busy).task{await reload()}.refreshable{await reload()}.navigationTitle("Офферы")
        .alert(item:$confirm){bid in
            Alert(title:Text("Продать \(bid.name) #\(bid.serial) за \(bid.amount) ⭐?"),primaryButton:.default(Text("Продать")){decide(bid,true)},secondaryButton:.cancel(Text("Отмена")))
        }
    }
}

@available(iOS 16.0,*)
struct Market:View {
    let api:DwelAPI
    var recipient:String?=nil
    @State private var sales:[Sale]?
    @State private var selected:GiftRoute?
    @State private var issue=""
    @State private var search=""
    @State var model=""
    @State private var trait=""
    @State private var purchase:StoreGift?
    @State private var buying=false
    @State private var receipt=UUID().uuidString
    @State private var userNumber=""
    private func purchaseBase(_ gift:StoreGift) {
        guard !buying else{return}
        buying=true
        Task { @MainActor in
            defer {buying=false}
            do {
                let data=try await api("gifts/buy",["gift":gift.name,"number":recipient ?? userNumber,"receipt":receipt])
                let result=try JSONDecoder().decode(PurchasedGift.self,from:data)
                receipt=UUID().uuidString
                selected=GiftRoute(code:result.code)
                await refresh()
            } catch {issue=error.localizedDescription}
        }
    }
    @State private var background=""
    @State private var pattern=""
    @State private var ascending=true
    @State private var balance:Int?

    func refresh() async {
        do {
            let raw=try await api("market",nil)
            sales=try JSONDecoder().decode([Sale].self,from:raw)
            issue=""
            if let data=try? await api("profile",nil),let me=try? JSONDecoder().decode(DwelProfile.self,from:data) {
                balance=me.stars;userNumber=me.number
            }
        } catch {issue=error.localizedDescription}
    }
    var visibleSales:[Sale] {
        let items=(sales ?? []).filter{item in
            if !model.isEmpty && item.name != model && item.model != model {return false}
            if !trait.isEmpty && item.model != trait {return false}
            if !background.isEmpty && item.variant != background {return false}
            if !pattern.isEmpty && item.pattern != pattern {return false}
            return search.isEmpty || item.name.localizedCaseInsensitiveContains(search) || item.seller.localizedCaseInsensitiveContains(search) || String(item.serial)==search
        }
        return ascending ? items:Array(items.reversed())
    }
    private func filter(_ title:String,_ options:[String],_ value:Binding<String>)->some View {
        Menu {
            Picker(title,selection:value){
                Text("Все").tag("")
                ForEach(options,id:\.self) {Text($0).tag($0)}
            }
        } label:{
            HStack(spacing:4) {
                Text(value.wrappedValue.isEmpty ? title:value.wrappedValue)
                Image(systemName:"chevron.up.chevron.down").font(.caption2)
            }.foregroundColor(value.wrappedValue.isEmpty ? .primary:.accentColor).frame(height:36).padding(.horizontal,12).floatingCapsule()
        }
    }
    private var filters:some View {
        ScrollView(.horizontal,showsIndicators:false) {
            HStack(spacing:7) {
                Button {ascending.toggle()} label:{Label("Цена",systemImage:ascending ? "arrow.up":"arrow.down").frame(height:36).padding(.horizontal,12).floatingCapsule()}.foregroundStyle(.primary)
                filter("Модель",Array(Set((sales ?? []).map{$0.model})).sorted(),$trait)
                filter("Фон",GiftCatalog.shared.colors.keys.sorted(),$background)
                filter("Узор",Array(Set((sales ?? []).map{$0.pattern})).sorted(),$pattern)
            }.font(.subheadline.weight(.medium)).buttonStyle(.plain).padding(.vertical,5)
        }
    }
    @ViewBuilder private func grid(_ rows:[Sale])->some View {
        let available=visibleSales
        if let gift=StoreGift.byName[model],gift.model != nil {
            NavigationLink {VariantGallery(gift:gift)} label:{Label("Все модели и узоры",systemImage:"square.grid.3x3").font(.subheadline)}
        }
        filters
        if available.isEmpty {
            Text("Пока нет предложений").foregroundStyle(.secondary).padding(.vertical,14)
            if !trait.isEmpty || !pattern.isEmpty || !background.isEmpty || !search.isEmpty {
                Button("Сбросить фильтры"){trait="";pattern="";background="";search=""}
            }
        } else {
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:9),count:3),spacing:9) {
                ForEach(available){gift in
                    Button {selected=gift.route} label:{GiftArtwork(sale:gift,large:false).clipShape(RoundedRectangle(cornerRadius:18))}
                    .buttonStyle(.plain).accessibilityLabel(gift.name+" номер "+String(gift.serial))
                }
            }
        }
        if let gift=StoreGift.byName[model],gift.model != nil {
            Button {purchase=gift} label:{
                Label("Купить обычный подарок за "+gift.price.formatted()+" ★",systemImage:"gift").frame(maxWidth:.infinity,minHeight:44)
            }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule).disabled(buying || userNumber.isEmpty)
        }
        if model.isEmpty {
        Text("Коллекции").font(.headline).frame(maxWidth:.infinity,alignment:.leading).padding(.top,12)
        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:9),count:3),spacing:10) {
            ForEach(StoreGift.collections.filter{search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)}) {gift in
                NavigationLink {Market(api:api,recipient:recipient,model:gift.name)} label:{
                    VStack(spacing:5) {
                        GiftIcon(name:gift.name,animate:false,side:78)
                        Text(gift.name).font(.caption).lineLimit(1)
                        Text(String(rows.filter{$0.name==gift.name}.count)).font(.caption.bold()).foregroundStyle(.secondary)
                    }.frame(maxWidth:.infinity,minHeight:140).background(Color(uiColor:.secondarySystemGroupedBackground))
                    .overlay(CornerRibbon(text:"Маркет",color:Color(dgRGB:0x50c144))).clipShape(RoundedRectangle(cornerRadius:16))
                    .overlay(RoundedRectangle(cornerRadius:16).stroke(model==gift.name ? Color.accentColor:Color.clear,lineWidth:2))
                }.buttonStyle(.plain)
            }
        }
        }
    }
    private var marketTitle:some View {
        let title: String = model.isEmpty ? "Все NFT":model
        return VStack(spacing:1) {
            Text(title).font(.headline)
            if sales != nil {
                Text("Предложений " + String(visibleSales.count))
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private var walletLabel:some View {
        let label: String = balance?.formatted() ?? "…"
        return HStack(spacing:4) {
            bundledArt("DGOriginalBalanceStar").resizable().frame(width:16,height:16)
            Text(label).font(.footnote.bold()).foregroundStyle(.primary)
            Image(systemName:"chevron.down").font(.caption2)
        }.padding(.horizontal,10).frame(height:36).floatingCapsule()
    }

    private var walletMenu:some View {
        Menu {
            NavigationLink {Offers(api:api)} label:{Text("Офферы")}
            NavigationLink {StarWallet(api:api)} label:{Text("Мои звёзды")}
        } label:{walletLabel}
    }

    private var content:some View {
        ScrollView {
            VStack(spacing:10) {
                if !issue.isEmpty {Text(issue).foregroundColor(.red)}
                if let sales {grid(sales)} else if issue.isEmpty {ProgressView()}
            }.padding(.horizontal,15)
        }.background(DGLayout.gray)
    }

    private var navigation:some View {
        content.navigationTitle("").navigationBarTitleDisplayMode(.inline)
            .searchable(text:$search,prompt:"Подарок, номер или продавец")
            .toolbar {
                ToolbarItem(placement:.principal){marketTitle}
                ToolbarItem(placement:.navigationBarTrailing){walletMenu}
            }
    }

    private func confirmation(_ gift:StoreGift)->Alert {
        let price=gift.price.formatted()
        let title="Купить «"+gift.name+"» за "+price+" ⭐?"
        let number=displayPhone(recipient ?? userNumber)
        let message="Получатель — "+number+". Для получения модели улучшите подарок в профиле."
        return Alert(title:Text(title),message:Text(message),
                     primaryButton:.default(Text("Купить")){purchaseBase(gift)},
                     secondaryButton:.cancel(Text("Отмена")))
    }

    var body:some View {
        navigation
            .task {await refresh()}
            .refreshable {await refresh()}
            .alert(item:$purchase,content:confirmation)
            .sheet(item:$selected,onDismiss:{Task{await refresh()}}){route in
                GiftDetail(route:route,api:api,recipient:recipient)
            }
    }
}

@available(iOS 16.0,*)
struct SellEdition:View {
    let serial:Int
    let api:DwelAPI
    var onListed:(() async->Void)?=nil
    @State private var price=""
    @State private var show=false
    @State private var result=""
    var body:some View {
        Button("Выставить на продажу"){show=true}.buttonStyle(.borderless)
            .alert("Цена в звёздах",isPresented:$show){
                TextField("От 1 до 1 000 000",text:$price).keyboardType(.numberPad)
                Button("Опубликовать"){
                    Task { @MainActor in
                        do {
                            _ = try await api("market/list",["serial":String(serial),"price":price])
                            result="Выставлено за "+price+" ⭐"
                            await onListed?()
                        } catch {result=error.localizedDescription}
                    }
                }.disabled(!(1...1000000).contains(Int(price) ?? 0))
                Button("Отмена",role:.cancel){}
            } message:{Text("Имя продавца будет видно всем. Покупатель получит подарок сразу после оплаты.")}
        if !result.isEmpty {Text(result).font(.caption)}
    }
}
