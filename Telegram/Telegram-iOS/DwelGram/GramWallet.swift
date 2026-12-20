import SwiftUI

struct OrdinaryGift:Decodable,Identifiable {
    let code,name:String
    let serial:Int
    var id:String {code}
}

struct GramEntry:Decodable,Identifiable {
    let id,amount,serial,created:Int
    let gift:String
}
struct GramStatement:Decodable {
    let opening,cents:Int
    let entries:[GramEntry]
}

enum Gram {
    static func label(_ cents:Int?)->String {
        guard let cents else{return "—"}
        let sign=cents<0 ? "−":""
        let value=abs(cents)
        return sign+String(value/100)+(value%100==0 ? "":String(format:",%02d",value%100))
    }
    static func quote(_ stars:Int)->Int {(stars*700+359)/360}
    static func icon(_ side:CGFloat)->some View {
        bundledArt("DGGram").resizable().scaledToFit().frame(width:side,height:side)
    }
}

@available(iOS 16.0,*)
struct GramWallet:View {
    let api:DwelAPI
    @State private var statement:GramStatement?
    @State private var error=""
    private func load() async {
        do {
            let bytes=try await api("gram",nil)
            statement=try JSONDecoder().decode(GramStatement.self,from:bytes)
            error=""
        } catch {if !Task.isCancelled {self.error=error.localizedDescription}}
    }
    private func item(_ title:String,_ amount:Int,_ subtitle:String)->some View {
        HStack(spacing:12){
            Gram.icon(32)
            VStack(alignment:.leading,spacing:4){
                Text(title).font(.headline)
                Text(subtitle).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            Text((amount>0 ? "+":"")+Gram.label(amount)).bold().foregroundColor(amount<0 ? .red:.green)
        }.padding(16)
    }
    var body:some View {
        ScrollView {
            VStack(spacing:20) {
                Gram.icon(92)
                Text(Gram.label(statement?.cents)+" GRAM").font(.system(size:36,weight:.bold))
                Text("Внутренний баланс DwelGram для покупки подарков. Вывод и обмен на реальные деньги недоступны.")
                    .multilineTextAlignment(.center).font(.subheadline).foregroundStyle(.secondary)
                NavigationLink {Market(api:api)} label:{
                    Label("Купить подарок",systemImage:"gift").font(.headline).frame(maxWidth:.infinity,minHeight:50)
                        .background(DGLayout.blue,in:Capsule()).foregroundColor(.white)
                }
                if let statement {
                    DGCard {
                        ForEach(statement.entries){row in
                            item(row.gift+" #"+String(row.serial),row.amount,Date(timeIntervalSince1970:Double(row.created)).formatted())
                            Divider().padding(.leading,60)
                        }
                        item("Начальный баланс",statement.opening,"При создании аккаунта")
                    }
                }
                if !error.isEmpty {Text(error).foregroundColor(.red);Button("Повторить"){Task{await load()}}}
            }.padding()
        }.background(DGLayout.gray).navigationTitle("Деньги").navigationBarTitleDisplayMode(.inline)
        .task{await load()}.refreshable{await load()}
    }
}

@available(iOS 16.0,*)
struct GiftCheckout:View {
    let gift:StoreGift
    let recipient:String
    let api:DwelAPI
    let receipt:String
    let purchased:(GiftRoute)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var me:DwelProfile?
    @State private var method=0
    @State private var paying=false
    @State private var confirming=false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("dwelMotion") private var motion=true
    @State private var notice=""
    @State private var result:PurchasedGift?
    private var price:Int {method==0 ? Gram.quote(gift.price):gift.price}
    private var available:Int {method==0 ? me?.gramCents ?? 0 : me?.stars ?? 0}
    private var displayPrice:String {method==0 ? Gram.label(price)+" GRAM":String(price)+" ⭐"}
    private func fetch() async {
        do {me=try JSONDecoder().decode(DwelProfile.self,from:try await api("profile",nil))}
        catch {if !Task.isCancelled {notice=error.localizedDescription}}
    }
    private func confirm(){
        guard !paying,me != nil else{return}
        if available<price {
            notice=method==0 ? "Недостаточно GRAM. Не хватает "+Gram.label(price-available)+" GRAM.":"Не хватает "+String(price-available)+" звёзд."
            return
        }
        paying=true
        Task { @MainActor in
            defer {paying=false}
            do {
                let body=["number":recipient,"gift":gift.name,"receipt":receipt]
                let data=try await api(method==0 ? "gifts/buy-gram":"gifts/buy",body)
                let value=try JSONDecoder().decode(PurchasedGift.self,from:data)
                withAnimation(reduce || !motion ? nil:.spring(response:0.36,dampingFraction:0.8)){result=value}
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } catch {notice=error.localizedDescription;await fetch()}
        }
    }
    private var controls:some View {
        VStack(spacing:14) {
            DGChoice(titles:["GRAM","Звёзды"],index:$method)
            HStack {
                Text("Ваш баланс").foregroundStyle(.secondary)
                Spacer()
                if method==0 {Gram.icon(20)} else {bundledArt("DGOriginalBalanceStar").resizable().frame(width:20,height:20)}
                Text(method==0 ? Gram.label(me?.gramCents):me?.stars?.formatted() ?? "—").bold()
            }.padding(.horizontal,16).frame(height:52).background(DGLayout.surface,in:Capsule())
            if me==nil {Button("Обновить баланс"){Task{await fetch()}}}
            Button {
                if available<price {confirm()} else {confirming=true}
            } label:{
                HStack(spacing:5){
                    Text("Купить за")
                    bundledArt(method==0 ? "DGGram":"DGOriginalBalanceStar").renderingMode(.template).resizable().scaledToFit().frame(width:20,height:20)
                    Text(method==0 ? Gram.label(price):price.formatted())
                }.font(.headline).frame(maxWidth:.infinity,minHeight:52)
                    .background(DGLayout.blue,in:Capsule()).foregroundColor(.white)
            }.disabled(me==nil).buttonStyle(DGPressStyle())
                .alert("Купить подарок?",isPresented:$confirming){
                    Button("Купить за "+displayPrice){confirm()}
                    Button("Отмена",role:.cancel){}
                } message:{
                    Text(gift.name+" · "+(recipient==me?.number ? "Для себя":displayPhone(recipient)))
                }
        }.padding(.horizontal,16)
    }
    var body:some View {
        ScrollView {
            VStack(spacing:12){
                GiftIcon(name:gift.name,side:148)
                    .background{StarScene(avatarOnly:true).frame(width:390,height:220).allowsHitTesting(false)}
                if let result {
                    Text(gift.name+" #"+String(result.serial)).font(.title2.bold())
                    Text(recipient==me?.number ? "Подарок в «Избранном»":"Подарок отправлен в чат").foregroundStyle(.secondary)
                    Button("Посмотреть"){purchased(GiftRoute(code:result.code));dismiss()}.buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                } else {
                    Text(gift.name).font(.title.bold())
                    Text(recipient==me?.number ? "Купить себе":"Получатель — "+displayPhone(recipient))
                    Text("Обычный подарок. После покупки владелец сможет его улучшить.").font(.subheadline)
                        .multilineTextAlignment(.center).foregroundStyle(.secondary).padding(.horizontal,26)
                    controls
                }
            }.padding(.vertical,24).frame(maxWidth:.infinity)
        }.background(DGLayout.gray)
        .overlay(alignment:.topLeading){GlassControl(system:"xmark",label:"Закрыть"){dismiss()}.padding(14)}
        .disabled(paying).interactiveDismissDisabled(paying).overlay{if paying {ProgressView().padding().background(.regularMaterial,in:Capsule())}}
        .task{await fetch()}
        .alert(notice,isPresented:Binding(get:{!notice.isEmpty},set:{if !$0 {notice=""}})){Button("ОК",role:.cancel){}}
        .presentationDetents([.height(498),.large]).dgSheet()
    }
}

