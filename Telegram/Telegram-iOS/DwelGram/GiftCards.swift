import SwiftUI

struct GiftRoute:Identifiable,Decodable {
    let code:String
    var id:String {code}
    static let base="https://dwelgram-mobile-api.onrender.com/g/"
    var url:URL {URL(string:Self.base+code)!}
    static func parse(_ body:String)->GiftRoute? {
        let line=String(body.split(separator:"\n").last ?? "")
        guard line.hasPrefix(base) else{return nil}
        let value=String(line.dropFirst(base.count))
        guard value.range(of:"^[0-9a-f]{32}$",options:.regularExpression) != nil else{return nil}
        return GiftRoute(code:value)
    }
}

final class IncomingGift:ObservableObject {
    static let shared=IncomingGift()
    @Published var route:GiftRoute?
    func receive(_ url:URL)->Bool {
        guard url.scheme=="dwelgram",url.host=="gift",url.pathComponents.count==2,
              let value=GiftRoute.parse(GiftRoute.base+url.lastPathComponent) else{return false}
        route=value
        return true
    }
}

@available(iOS 16.0,*)
struct CornerRibbon:View {
    let text:String
    let color:Color
    var body:some View {
        Color.clear.overlay(alignment:.topTrailing) {
            Text(text).font(.system(size:10,weight:.semibold)).foregroundColor(.white)
                .lineLimit(1).minimumScaleFactor(0.62).frame(width:48,height:16).padding(.horizontal,18)
                .background(color).rotationEffect(.degrees(45)).offset(x:22,y:12)
        }.clipped().allowsHitTesting(false)
    }
}

struct StoreGift:Identifiable {
    let name,glyph:String
    let price:Int
    var id:String {name}
    init(_ name:String,_ glyph:String,_ price:Int){self.name=name;self.glyph=glyph;self.price=price}
    static let all=[StoreGift("Сердце","💝",15),StoreGift("Мишка","🧸",15),StoreGift("Подарок","🎁",25),
                    StoreGift("Роза","🌹",25),StoreGift("Торт","🎂",50),StoreGift("Букет","💐",50),
                    StoreGift("Ракета","🚀",50),StoreGift("Кубок","🏆",100),StoreGift("Кольцо","💍",100),
                    StoreGift("Бриллиант","💎",100),StoreGift("Шампанское","🍾",50),StoreGift("Звезда","⭐",50)]
    static func glyph(_ name:String)->String {all.first{$0.name==name}?.glyph ?? "🎁"}
}

struct Sale:Decodable,Identifiable {
    let serial,price:Int
    let name,variant,seller,ref,code:String
    let mine:Bool
    let issued:Int?
    var id:String {code}
    var route:GiftRoute {GiftRoute(code:code)}
    var color:Color {
        switch variant {
        case "Янтарь":return Color(dgRGB:0xb97826)
        case "Лазурь":return Color(dgRGB:0x348598)
        case "Изумруд":return Color(dgRGB:0x138876)
        case "Аметист":return Color(dgRGB:0x8651b2)
        default:return Color(dgRGB:0x3389dc)
        }
    }
    var motif:String {["sparkles","heart.fill","star.fill","diamond.fill"][serial%4]}
    var pattern:String {["Искры","Сердца","Звёзды","Ромбы"][serial%4]}
    var displayID:String {String(serial).reversed().enumerated().reduce("") {result,item in String(item.element)+(item.offset>0 && item.offset%3==0 ? " " : "")+result}}
}

@available(iOS 16.0,*)
struct GiftArtwork:View {
    let sale:Sale
    let large:Bool
    var body:some View {
        ZStack {
            RadialGradient(colors:[sale.color.opacity(0.65),sale.color],center:.center,startRadius:0,endRadius:large ? 210:80)
            Canvas {context,size in
                guard let image=context.resolveSymbol(id:0) else{return}
                let step:CGFloat=large ? 42:26
                for row in 0...Int(size.height/step) {
                    for col in 0...Int(size.width/step) {
                        context.draw(image,at:CGPoint(x:CGFloat(col)*step+(row%2==0 ? step/2:0),y:CGFloat(row)*step+8))
                    }
                }
            } symbols:{
                Image(systemName:sale.motif).font(.system(size:large ? 16:10)).rotationEffect(.degrees(-22)).foregroundColor(.black.opacity(0.09)).tag(0)
            }
            VStack(spacing:4) {
                Text(StoreGift.glyph(sale.name)).font(.system(size:large ? 100:56)).shadow(color:.black.opacity(0.16),radius:3,y:4)
                if large {
                    Text(sale.name+" #"+sale.displayID).font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.7)
                    Text(sale.variant).foregroundStyle(.white.opacity(0.8))
                } else {
                    Text("★ "+String(sale.price)).font(.subheadline.bold()).padding(.horizontal,10).padding(.vertical,5).background(.black.opacity(0.2),in:Capsule())
                }
            }.foregroundColor(.white)
            if !large {
                CornerRibbon(text:"#"+String(sale.serial),color:sale.color.opacity(0.96))

            }
        }.frame(height:large ? 235:143).clipped()
    }
}

@available(iOS 16.0,*)
struct GiftDetail:View {
    let route:GiftRoute
    let api:DwelAPI
    var recipient:String?=nil
    @Environment(\.dismiss) private var dismiss
    @State private var sale:Sale?
    @State private var busy=false
    @State private var notice=""
    @State private var upgrading=false
    @State private var buying=false
    @State private var bidding=false
    @State private var amount=""
    @State private var sharing=false
    @State private var peer=""
    @State private var copied=false
    private func load() async {
        do {
            let data=try await api("gifts/info",["ref":route.code])
            sale=try JSONDecoder().decode(Sale.self,from:data)
        } catch {notice=error.localizedDescription}
    }
    private func act(_ path:String,_ fields:[String:String],_ success:String) {
        guard !busy else{return}
        busy=true
        Task { @MainActor in
            defer {busy=false}
            do {
                _ = try await api(path,fields)
                notice=success
                await load()
            } catch {notice=error.localizedDescription}
        }
    }
    private func cell(_ key:String,_ value:String)->some View {
        HStack(spacing:0) {
            Text(key).frame(width:105,alignment:.leading).padding(11).background(Color(uiColor:.secondarySystemBackground))
            Divider()
            Text(value).lineLimit(2).padding(.horizontal,12)
            Spacer()
        }.font(.subheadline).fixedSize(horizontal:false,vertical:true)
    }
    private func attributes(_ gift:Sale)->some View {
            VStack(spacing:0) {
                cell("Владелец",gift.mine ? "Вы" : gift.seller)
                Divider();cell("Модель",gift.name)
                if gift.variant != "Обычный" {
                    Divider();cell("Узор",gift.pattern)
                    Divider();cell("Фон",gift.variant)
                }
                if let count=gift.issued {Divider();cell("Выпущено",String(count))}
                Divider();cell("Цена",gift.price==0 ? "Не продаётся" : String(gift.price)+" ⭐")
            }.clipShape(RoundedRectangle(cornerRadius:16)).overlay(RoundedRectangle(cornerRadius:16).stroke(Color.secondary.opacity(0.3))).padding(.horizontal)
    }
    private func confirmation(_ gift:Sale)->String {
        let target=recipient.map{"\nПолучатель — "+displayPhone($0)} ?? ""
        return "\(gift.name) #\(gift.displayID) · \(gift.price) ⭐\(target)"
    }
    private func actions(_ gift:Sale)->some View {
        VStack(spacing:12) {
            if gift.price>0 {
                Button {buying=true} label:{
                    Text(gift.mine ? "Снять с продажи":"Купить за "+String(gift.price)+" ⭐").font(.headline).frame(maxWidth:.infinity,minHeight:44)
                }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule).padding(.horizontal)
                if !gift.mine {Button("Предложить свою цену"){bidding=true}}
            } else if gift.mine && gift.variant != "Обычный" {
                SellEdition(serial:gift.serial,api:api,onListed:{await load()})
            } else if gift.mine {
                Button("Улучшить бесплатно"){upgrading=true}.buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                    .alert("Улучшить подарок #"+gift.displayID+"?",isPresented:$upgrading){
                        Button("Улучшить"){act("gifts/upgrade",["serial":String(gift.serial),"gift":gift.name],"Подарок улучшен")}
                        Button("Отмена",role:.cancel){}
                    } message:{Text("Номер сохранится. Подарок получит случайный фон и станет коллекционным.")}
            }
        }
        .alert("Подтвердите действие",isPresented:$buying){
            Button(gift.mine ? "Снять с продажи":"Купить") {
                if gift.mine {act("market/list",["serial":String(gift.serial),"price":"0"],"Снято с продажи")}
                else {
                    var fields=["ref":gift.ref]
                    fields["number"]=recipient
                    act("market/buy",fields,"Покупка завершена. Подарок #"+gift.displayID+" отправлен в чат.")
                }
            }
            Button("Отмена",role:.cancel){}
        } message:{Text(confirmation(gift))}
        .alert("Предложить цену",isPresented:$bidding) {
            TextField("Звёзды",text:$amount).keyboardType(.numberPad)
            Button("Отправить"){act("market/offer",["ref":gift.ref,"amount":amount],"Предложение отправлено")}.disabled(!(1...1000000).contains(Int(amount) ?? 0))
            Button("Отмена",role:.cancel){}
        } message:{Text("При согласии продавца звёзды спишутся с вашего баланса. Подарок поступит вам. Отозвать предложение можно в разделе «Офферы».")}
    }
    private var shareBar:some View {
            HStack(spacing:18) {
                Button(copied ? "Скопировано":"Скопировать ссылку"){UIPasteboard.general.string=route.url.absoluteString;copied=true}
                ShareLink(item:route.url){Image(systemName:"square.and.arrow.up")}
                Button("В чат"){sharing=true}
            }.font(.subheadline)
        .alert("Отправить ссылку в чат",isPresented:$sharing){
            TextField("Номер, #группа или !канал",text:$peer)
            Button("Отправить"){act("messages",["number":peer.hasPrefix("+") ? compactPhone(peer):peer,"body":route.url.absoluteString],"Ссылка отправлена")}.disabled(peer.isEmpty)
            Button("Отмена",role:.cancel){}
        }
    }
    private func content(_ gift:Sale)->some View {
        VStack(spacing:16) {
            GiftArtwork(sale:gift,large:true)
            attributes(gift)
            actions(gift)
            shareBar
            Text("Коллекция DwelGram • без блокчейна").font(.footnote).foregroundStyle(.secondary)
        }.padding(.bottom)
    }
    var body:some View {
        ScrollView {
            if let sale {content(sale)}
            else if !notice.isEmpty {Text(notice).padding(.top,80)}
            else {ProgressView().padding(.top,90)}
        }.overlay(alignment:.topLeading){
            Button {dismiss()} label:{Image(systemName:"xmark").font(.title3).frame(width:44,height:44).background(.regularMaterial,in:Circle())}.foregroundStyle(.primary).padding()
        }.disabled(busy).task{await load()}.refreshable{await load()}
        .alert(notice,isPresented:Binding(get:{!notice.isEmpty},set:{if !$0 {if sale==nil {dismiss()};notice=""}})){Button("ОК",role:.cancel){}}
        .presentationDetents([.fraction(0.78),.large])
    }
}

@available(iOS 16.0,*)
struct GiftMessage:View {
    let route:GiftRoute
    let api:DwelAPI
    @State private var showing=false
    @State private var gift:Sale?
    @State private var failed=false
    var body:some View {
        Button {showing=true} label:{
            VStack(spacing:6) {
                if let gift {
                    Text(StoreGift.glyph(gift.name)).font(.system(size:72))
                    Text(gift.name+" #"+gift.displayID).font(.headline)
                    Text(gift.variant).font(.caption).foregroundStyle(.secondary)
                } else {Text(failed ? "Подарок недоступен":"🎁 Подарок DwelGram")}
                Text("Открыть").font(.subheadline.bold()).padding(.horizontal,22).padding(.vertical,7).background(.blue,in:Capsule()).foregroundStyle(.white)
            }.frame(width:176).padding(.vertical,8)
        }.buttonStyle(.plain)
        .task(id:route.code) {
            do {
                let info=try await api("gifts/info",["ref":route.code])
                gift=try JSONDecoder().decode(Sale.self,from:info)
            } catch {failed=true}
        }.sheet(isPresented:$showing){GiftDetail(route:route,api:api)}
    }
}
