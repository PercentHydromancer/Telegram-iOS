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
                    VStack(alignment:.leading,spacing:10) {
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
    @Environment(\.dismiss) private var dismiss
    @State private var offerCounts=[String:Int]()
    @State private var sales:[Sale]?
    @State private var selected:GiftRoute?
    @State private var issue=""
    @State private var search=""
    @State var model=""
    @State private var trait=""
    @State private var purchase:StoreGift?
    @State private var showingBase=false
    @State private var pending:GiftRoute?
    @State private var gramCents:Int?
    @State private var receipt=UUID().uuidString
    @State private var userNumber=""
    @State private var background=""
    @State private var pattern=""
    @State private var ascending=true
    @State private var balance:Int?

    func refresh() async {
        do {
            let raw=try await api("market",nil)
            let rows=try JSONDecoder().decode([Sale].self,from:raw)
            offerCounts=rows.reduce(into:[String:Int]()){$0[$1.name,default:0]+=1}
            sales=rows
            issue=""
            if let data=try? await api("profile",nil),let me=try? JSONDecoder().decode(DwelProfile.self,from:data) {
                balance=me.stars;userNumber=me.number;gramCents=me.gramCents
            }
        } catch {issue=error.localizedDescription}
    }
    private var collectionSales:[Sale] {
        (sales ?? []).filter{model.isEmpty || $0.name==model}
    }
    var visibleSales:[Sale] {
        let serial=search.filter{$0.isNumber}
        let items=collectionSales.filter{item in
            if !trait.isEmpty && item.model != trait {return false}
            if !background.isEmpty && item.variant != background {return false}
            if !pattern.isEmpty && item.pattern != pattern {return false}
            return search.isEmpty || item.name.localizedCaseInsensitiveContains(search) || item.seller.localizedCaseInsensitiveContains(search)
                || item.model.localizedCaseInsensitiveContains(search) || String(item.serial)==serial
        }
        return items.sorted {left,right in
            if left.price==right.price {return left.serial<right.serial}
            return ascending ? left.price<right.price:left.price>right.price
        }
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
                DGIcon("NavDisclosure",13)
            }.foregroundColor(value.wrappedValue.isEmpty ? .primary:.accentColor).frame(height:36).padding(.horizontal,12).floatingCapsule()
        }
    }
    private var filters:some View {
        ScrollView(.horizontal,showsIndicators:false) {
            HStack(spacing:7) {
                Button {ascending.toggle()} label:{Label("Цена",systemImage:ascending ? "arrow.up":"arrow.down").frame(height:36).padding(.horizontal,12).floatingCapsule()}.foregroundStyle(.primary)
                filter("Модель",Array(Set(collectionSales.map{$0.model})).sorted(),$trait)
                filter("Фон",Array(Set(collectionSales.map{$0.variant})).sorted(),$background)
                filter("Узор",Array(Set(collectionSales.map{$0.pattern})).sorted(),$pattern)
            }.font(.system(size:15,weight:.medium)).buttonStyle(.plain).padding(.vertical,6)
                .frame(minWidth:max(0,UIScreen.main.bounds.width-32),alignment:.center)
        }
    }
    @ViewBuilder private func grid(_ rows:[Sale])->some View {
        let available=visibleSales
        if let gift=StoreGift.byName[model],gift.model != nil {
            NavigationLink {VariantGallery(gift:gift)} label:{Label("Все модели и узоры",systemImage:"square.grid.3x3").font(.subheadline)}
        }
        if showingBase {
            baseGrid
        } else {
        filters
        if available.isEmpty {
            Text("Пока нет предложений").foregroundStyle(.secondary).padding(.vertical,14)
            if !trait.isEmpty || !pattern.isEmpty || !background.isEmpty || !search.isEmpty {
                Button("Сбросить фильтры"){trait="";pattern="";background="";search=""}
            }
        } else {
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:10),count:3),spacing:10) {
                ForEach(available){gift in
                    Button {selected=gift.route} label:{GiftArtwork(sale:gift,large:false).clipShape(RoundedRectangle(cornerRadius:18))}
                    .buttonStyle(DGPressStyle()).accessibilityLabel(gift.name+" номер "+String(gift.serial))
                    .contextMenu {
                        Button {UIPasteboard.general.string=gift.route.url.absoluteString} label:{Label("Скопировать ссылку",systemImage:"link")}
                        ShareLink(item:gift.route.url){Label("Поделиться",systemImage:"square.and.arrow.up")}
                    } preview:{GiftArtwork(sale:gift,large:true).frame(width:314)}
                }
            }
        }
        if model.isEmpty {
        Text("Коллекции").font(.headline).frame(maxWidth:.infinity,alignment:.leading).padding(.top,12)
        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:10),count:3),spacing:10) {
            ForEach(StoreGift.collections.filter{search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)}) {gift in
                NavigationLink {Market(api:api,recipient:recipient,model:gift.name)} label:{
                    VStack(spacing:5) {
                        GiftIcon(name:gift.name,animate:false,side:78)
                        Text(gift.name).font(.caption).lineLimit(1)
                        Text(String(offerCounts[gift.name] ?? 0)).font(.caption.bold()).foregroundStyle(.secondary)
                    }.frame(maxWidth:.infinity,minHeight:154).background(Color(uiColor:.secondarySystemGroupedBackground))
                    .overlay(CornerRibbon(text:"Маркет",color:Color(dgRGB:0x50c144))).clipShape(RoundedRectangle(cornerRadius:16))
                    .overlay(RoundedRectangle(cornerRadius:16).stroke(model==gift.name ? Color.accentColor:Color.clear,lineWidth:2))
                }.buttonStyle(.plain)
            }
        }
        }
        }
    }

    private var regular:[StoreGift] {
        StoreGift.all.filter{gift in
            (model.isEmpty || gift.name==model) && (search.isEmpty || gift.name.localizedCaseInsensitiveContains(search))
        }.sorted {left,right in left.price==right.price ? left.name<right.name : left.price<right.price}
    }
    private var baseGrid:some View {
        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:10),count:3),spacing:10) {
            ForEach(regular){gift in
                Button {receipt=UUID().uuidString;purchase=gift} label:{
                    VStack(spacing:10){
                        GiftIcon(name:gift.name,animate:false,side:88)
                        HStack(spacing:4){
                            bundledArt("DGOriginalStarMedium").resizable().frame(width:17,height:17)
                            Text(String(gift.price)).font(.caption.bold())
                        }.foregroundColor(.orange).padding(.horizontal,12).frame(height:30).background(Color.orange.opacity(0.13),in:Capsule())
                    }.frame(maxWidth:.infinity,minHeight:154).background(DGLayout.surface,in:RoundedRectangle(cornerRadius:16))
                }.buttonStyle(DGPressStyle()).disabled(userNumber.isEmpty && recipient==nil).accessibilityLabel(gift.name)
            }
        }
        .overlay {if regular.isEmpty {Text("Ничего не найдено").padding().foregroundStyle(.secondary)}}
    }
    static func offers(_ count:Int)->String {
        let suffix=(11...14).contains(count%100) ? "предложений":count%10==1 ? "предложение":(2...4).contains(count%10) ? "предложения":"предложений"
        return count.formatted()+" "+suffix
    }
    private var marketTitle:some View {
        let title: String = model.isEmpty ? "Все NFT":model
        return VStack(spacing:1) {
            Text(title).font(.headline)
            if showingBase {Text("Подарков "+String(regular.count)).font(.footnote).foregroundStyle(.secondary)} else if sales != nil {
                Text(Self.offers(visibleSales.count))
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private var walletLabel:some View {
        let label: String = balance?.formatted() ?? "…"
        return VStack(alignment:.trailing,spacing:1) {
            HStack(spacing:3) {
                bundledArt("DGOriginalBalanceStar").resizable().frame(width:14,height:14)
                Text(label)
            }
            HStack(spacing:3) {Gram.icon(14);Text(Gram.label(gramCents))}
        }.font(.caption.bold()).foregroundStyle(.primary).padding(.horizontal,12).frame(height:44).floatingCapsule()
    }

    private var walletMenu:some View {
        Menu {
            NavigationLink {GramWallet(api:api)} label:{Text("Деньги")}
            NavigationLink {Offers(api:api)} label:{Text("Офферы")}
            NavigationLink {StarWallet(api:api)} label:{Text("Мои звёзды")}
        } label:{walletLabel}
    }

    private var content:some View {
        ScrollView {
            VStack(spacing:10) {
                DGChoice(titles:["Неулучшенные","Улучшенные"],index:Binding(get:{showingBase ? 0:1},set:{showingBase=$0==0}),filled:false)
                if !issue.isEmpty {Text(issue).foregroundColor(.red);Button("Повторить"){Task{await refresh()}}}
                if let sales {grid(sales)} else if issue.isEmpty {ProgressView()}
            }.padding(.horizontal,16)
        }.background(DGLayout.gray)
    }

    private var navigation:some View {
        content.navigationTitle("").navigationBarTitleDisplayMode(.inline)
            .searchable(text:$search,prompt:"Подарок, номер или продавец")
            .navigationBarBackButtonHidden(true)
            .toolbar(.visible,for:.navigationBar)
            .toolbar {
                ToolbarItem(placement:.navigationBarLeading){GlassControl(system:"chevron.left",label:"Назад"){dismiss()}}
                ToolbarItem(placement:.principal){marketTitle}
                ToolbarItem(placement:.navigationBarTrailing){walletMenu}
            }
    }

    var body:some View {
        navigation
            .task {await refresh()}
            .refreshable {await refresh()}
            .sheet(item:$purchase,onDismiss:{
                if let pending {selected=pending;self.pending=nil}
                Task{await refresh()}
            }) {gift in
                GiftCheckout(gift:gift,recipient:recipient ?? userNumber,api:api,receipt:receipt){pending=$0}
            }
            #if targetEnvironment(simulator)
            .onAppear{if ProcessInfo.processInfo.arguments.contains("-DwelSamplebase") {showingBase=true}}
            #endif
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
    @State private var grams=false
    @State private var show=false
    @State private var result=""
    var body:some View {
        Toggle("Принимать также GRAM",isOn:$grams).font(.subheadline).padding(.horizontal,22)
        Button("Выставить на продажу"){show=true}.buttonStyle(.borderless)
            .alert("Цена в звёздах",isPresented:$show){
                TextField("От 1 до 1 000 000",text:$price).keyboardType(.numberPad)
                Button("Опубликовать"){
                    Task { @MainActor in
                        do {
                            _ = try await api("market/list",["serial":String(serial),"price":price,"acceptGram":grams ? "true":"false"])
                            result="Выставлено за "+price+" ⭐"
                            await onListed?()
                        } catch {result=error.localizedDescription}
                    }
                }.disabled(!(1...1000000).contains(Int(price) ?? 0))
                Button("Отмена",role:.cancel){}
            } message:{Text(grams ? "Можно заплатить в GRAM по цене 7 GRAM за 360 звёзд. Вы получите валюту, которой заплатит покупатель.":"Вы получите звёзды. Имя продавца будет видно всем.")}
        if !result.isEmpty {Text(result).font(.caption)}
    }
}
