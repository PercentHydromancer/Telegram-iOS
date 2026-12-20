import SwiftUI

@available(iOS 16.0,*)
extension View {
    @ViewBuilder func dgSheet()->some View {
        if #available(iOS 16.4,*) {
            self.presentationCornerRadius(40).presentationDragIndicator(.hidden)
        } else {
            self.presentationDragIndicator(.hidden)
        }
    }
}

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

struct Sale:Decodable,Identifiable {
    let serial,price:Int
    let name,variant,seller,ref,code:String
    let mine:Bool
    let issued:Int?
    var gramPrice:Int? = nil
    var id:String {code}
    var route:GiftRoute {GiftRoute(code:code)}
    var displayID:String {String(serial).reversed().enumerated().reduce("") {result,item in String(item.element)+(item.offset>0 && item.offset%3==0 ? " " : "")+result}}
}

@available(iOS 16.0,*)
struct GiftArtwork:View {
    let sale:Sale
    let large:Bool
    var body:some View {
        ZStack {
            GiftSurface(sale:sale,compact:!large)
            VStack(spacing:4) {
                EditionArt(sale:sale,side:large ? 144:88,moving:large)
                if large {
                    (Text(sale.name).font(.system(size:20,weight:.bold)) + Text(" #"+sale.displayID).font(.system(size:15,weight:.semibold)).foregroundColor(Color(dgRGB:sale.palette[3])))
                        .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal,16)
                    Text(sale.variant=="Обычный" ? "Неулучшенный подарок":sale.model).font(.subheadline).foregroundStyle(.white.opacity(0.8))
                } else {
                    HStack(spacing:4){
                        bundledArt("DGOriginalBalanceStar").renderingMode(.template).resizable().frame(width:16,height:16)
                        Text(sale.price.formatted()).font(.system(size:12,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.68)
                    }.padding(.horizontal,11).frame(height:30).background(Color(dgRGB:sale.palette[2]).opacity(0.85),in:Capsule())
                }
            }.foregroundColor(.white)
            if !large {
                if sale.gramPrice != nil {
                    VStack{HStack{
                        bundledArt("DGGram").renderingMode(.template).resizable().scaledToFit().frame(width:17,height:17).foregroundColor(.white)
                            .frame(width:24,height:24).background(Color(dgRGB:sale.palette[2]),in:Circle())
                        Spacer()
                    };Spacer()}.padding(5)
                }
                CornerRibbon(text:"#"+String(sale.serial),color:Color(dgRGB:sale.palette[2]))

            }
        }.frame(height:large ? 240:154).clipped()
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
    @State private var currency=false
    @State private var useGram=false
    @State private var reveal=false
    @State private var pulse=false
    @State private var upgraded=false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @AppStorage("dwelMotion") private var motion=true
    @State private var bidding=false
    @State private var amount=""
    @State private var sharing=false
    @State private var peer=""
    @State private var copied=false
    @State private var catalog=false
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
                if path=="gifts/upgrade" {
                    if !reduced && motion {
                        withAnimation(.easeInOut(duration:0.18)){reveal=true}
                        try? await Task.sleep(nanoseconds:1_000_000_000)
                    }
                    await load()
                    withAnimation(reduced || !motion ? nil:.spring(response:0.42,dampingFraction:0.67)) {
                        reveal=false
                        upgraded=sale?.variant != "Обычный"
                    }
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                } else {
                    await load()
                    if path.hasPrefix("market/buy") {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        withAnimation(reduced || !motion ? nil:.spring()){pulse=true}
                    }
                    if !path.hasPrefix("market/buy") {notice=success}
                }
            } catch {notice=error.localizedDescription}
        }
    }
    private func cell(_ key:String,_ value:String,_ rate:Int?=nil)->some View {
        HStack(spacing:0) {
            Text(key).lineLimit(1).minimumScaleFactor(0.82).frame(width:84,alignment:.leading).padding(10).background(Color(uiColor:.secondarySystemBackground))
            Divider()
            Text(value).lineLimit(2).minimumScaleFactor(0.8).padding(.leading,12).padding(.trailing,5)
            if let rate {
                Text(String(format:"%.1f%%",Double(rate)/10)).font(.system(size:11)).foregroundColor(DGLayout.blue).padding(.horizontal,6).padding(.vertical,2).background(DGLayout.blue.opacity(0.11),in:Capsule())
            }
            Spacer()
        }.font(.subheadline).fixedSize(horizontal:false,vertical:true)
    }
    private func attributes(_ gift:Sale)->some View {
            VStack(spacing:0) {
                cell("Владелец",gift.mine ? "Вы" : gift.seller)
                if gift.variant=="Обычный" {Divider();cell("Тип","Неулучшенный")}
                if gift.variant != "Обычный" {
                    Divider();cell("Модель",gift.model,gift.modelRate)
                    if gift.pattern != "—" {Divider();cell("Узор",gift.pattern,gift.symbolRate)}
                    Divider();cell("Фон",gift.variant)
                }
                if let count=gift.issued {Divider();cell("Наличие",count.formatted()+" выпущено")}
                Divider();cell("Цена",priceLabel(gift))
            }.clipShape(RoundedRectangle(cornerRadius:16)).overlay(RoundedRectangle(cornerRadius:16).stroke(Color.secondary.opacity(0.3))).padding(.horizontal)
    }
    private func priceLabel(_ gift:Sale)->String {
        if gift.price==0 {return "Не продаётся"}
        if let cents=gift.gramPrice {return Gram.label(cents)+" GRAM или "+String(gift.price)+" ⭐"}
        return String(gift.price)+" ⭐"
    }
    private func confirmation(_ gift:Sale)->String {
        let target=recipient.map{"\nПолучатель — "+displayPhone($0)} ?? ""
        let cost=useGram ? Gram.label(gift.gramPrice)+" GRAM":String(gift.price)+" ⭐"
        return gift.name+" #"+gift.displayID+" · "+cost+target
    }
    private func actionButtons(_ gift:Sale)->some View {
        VStack(spacing:5) {
            if gift.price>0 {
                if let cents=gift.gramPrice,!gift.mine {
                    Button {currency=true} label:{
                        VStack(spacing:1) {
                            HStack(spacing:4){
                                Text("Купить за")
                                bundledArt("DGGram").renderingMode(.template).resizable().scaledToFit().frame(width:20,height:20)
                                Text(Gram.label(cents))
                            }.font(.headline)
                            HStack(spacing:3) {
                                Text("Или за")
                                bundledArt("DGOriginalBalanceStar").renderingMode(.template).resizable().frame(width:13,height:13)
                                Text(gift.price.formatted())
                            }.font(.caption.weight(.medium)).opacity(0.84)
                        }.frame(maxWidth:.infinity,minHeight:52).foregroundColor(.white).background(DGLayout.blue,in:Capsule())
                    }.buttonStyle(DGPressStyle()).padding(.horizontal,30)
                        .confirmationDialog("Способ оплаты",isPresented:$currency,titleVisibility:.visible) {
                            Button(Gram.label(cents)+" GRAM"){useGram=true;buying=true}
                            Button(gift.price.formatted()+" ⭐"){useGram=false;buying=true}
                            Button("Отмена",role:.cancel){}
                        }
                } else {
                    Button {useGram=false;buying=true} label:{
                        Text(gift.mine ? "Снять с продажи":"Купить за "+gift.price.formatted()+" ⭐")
                            .font(.headline).frame(maxWidth:.infinity,minHeight:52)
                            .foregroundStyle(.white).background(DGLayout.blue,in:Capsule())
                    }.buttonStyle(DGPressStyle()).padding(.horizontal,30)
                }
                if !gift.mine {Button("Предложить свою цену"){bidding=true}.frame(minHeight:32)}
            } else if gift.mine && gift.variant != "Обычный" {
                SellEdition(serial:gift.serial,api:api,onListed:{await load()})
            } else if gift.mine {
                Button {upgrading=true} label:{
                    HStack(spacing:8) {
                        DwelMotion(name:"GiftUpgrade").frame(width:26,height:26)
                        Text("Улучшить бесплатно").font(.headline)
                    }.frame(maxWidth:.infinity,minHeight:52).background(DGLayout.blue,in:Capsule()).foregroundColor(.white)
                }.buttonStyle(.plain).padding(.horizontal)
                    .alert("Улучшить подарок #"+gift.displayID+"?",isPresented:$upgrading){
                        Button("Улучшить"){act("gifts/upgrade",["serial":String(gift.serial),"gift":gift.name],"Подарок улучшен")}
                        Button("Отмена",role:.cancel){}
                    } message:{Text("Номер сохранится. Подарок получит случайный фон и станет коллекционным.")}
            }
        }
    }
    private func actions(_ gift:Sale)->some View {
        actionButtons(gift)
        .alert("Подтвердите действие",isPresented:$buying){
            Button(gift.mine ? "Снять с продажи":"Купить") {
                if gift.mine {act("market/list",["serial":String(gift.serial),"price":"0"],"Снято с продажи")}
                else {
                    var fields=["ref":gift.ref]
                    fields["number"]=recipient
                    act(useGram ? "market/buy-gram":"market/buy",fields,"Покупка завершена. Подарок #"+gift.displayID+" отправлен в чат.")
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
            Menu {
                if sale?.item?.model != nil {Button("Все модели и узоры"){catalog=true}}
                Button(copied ? "Скопировано":"Скопировать ссылку"){UIPasteboard.general.string=route.url.absoluteString;copied=true}
                ShareLink(item:route.url){Label("Поделиться",systemImage:"square.and.arrow.up")}
                Button("В чат"){sharing=true}
            } label:{
                Image(systemName:"ellipsis").font(.title2).foregroundColor(.white).frame(width:44,height:44).background(.white.opacity(0.16),in:Circle()).overlay(Circle().stroke(.white.opacity(0.34)))
            }.accessibilityLabel("Действия с подарком")
        .alert("Отправить ссылку в чат",isPresented:$sharing){
            TextField("Номер, #группа или !канал",text:$peer)
            Button("Отправить"){act("messages",["number":peer.hasPrefix("+") ? compactPhone(peer):peer,"body":route.url.absoluteString],"Ссылка отправлена")}.disabled(peer.isEmpty)
            Button("Отмена",role:.cancel){}
        }
    }
    private func content(_ gift:Sale)->some View {
        VStack(spacing:16) {
            GiftArtwork(sale:gift,large:true)
                .id(gift.variant)
                .transition(.asymmetric(insertion:.scale(scale:0.87).combined(with:.opacity),removal:.opacity))
                .overlay {
                    if upgraded || pulse {StarScene(avatarOnly:true).frame(height:232).allowsHitTesting(false)}
                }
                .overlay {
                    if reveal {
                        VStack(spacing:6) {
                            DwelMotion(name:"GiftUpgrade").frame(width:75,height:75).background(DGLayout.blue,in:Circle())
                                .shadow(color:DGLayout.blue.opacity(0.35),radius:18)
                            Text("Улучшаем подарок…").font(.headline)
                        }.frame(maxWidth:.infinity,maxHeight:.infinity).background(.ultraThinMaterial)
                            .transition(.scale(scale:0.92).combined(with:.opacity))
                    }
                }
            if upgraded || pulse {
                Label(upgraded ? "Подарок улучшен":"Покупка завершена",systemImage:"checkmark.circle.fill")
                    .foregroundColor(.green).font(.headline).transition(.scale.combined(with:.opacity))
            }
            attributes(gift)
            if gift.price==0 {actions(gift)}
            if gift.mine && gift.variant=="Обычный" {
                GiftSend(gift:gift.name,serial:nil){ fields in
                    var copy=fields
                    copy["ordinarySerial"]=String(gift.serial)
                    act("gifts/send",copy,"Подарок передан")
                }
            }
            if gift.mine && gift.variant != "Обычный" && gift.price==0 {
                GiftSend(gift:gift.name,serial:gift.serial){act("gifts/send",$0,"Подарок передан")}
            }
            if copied {Text("Ссылка скопирована").font(.footnote).foregroundStyle(.secondary)}
        }.padding(.bottom)
    }
    var body:some View {
        ScrollView {
            if let sale {content(sale)}
            else if !notice.isEmpty {Text(notice).padding(.top,80)}
            else {ProgressView().padding(.top,90)}
        }.overlay(alignment:.topLeading){
            HStack{
                Button {dismiss()} label:{Image(systemName:"xmark").font(.title3).frame(width:44,height:44).background(.white.opacity(0.16),in:Circle()).overlay(Circle().stroke(.white.opacity(0.34)))}
                    .foregroundColor(sale==nil ? .primary:.white)
                Spacer()
                if sale != nil {shareBar}
            }.padding()
        }
        .safeAreaInset(edge:.bottom,spacing:0) {
            if let sale,sale.price>0 {
                actions(sale).padding(.vertical,5).frame(maxWidth:.infinity).background(.regularMaterial)
            }
        }
        .disabled(busy).interactiveDismissDisabled(busy).task{await load()}.refreshable{if !busy{await load()}}
        .alert(notice,isPresented:Binding(get:{!notice.isEmpty},set:{if !$0 {if sale==nil {dismiss()};notice=""}})){Button("ОК",role:.cancel){}}
        .presentationDetents([.height(sale?.variant=="Обычный" ? 525:622),.large]).dgSheet()
        .sheet(isPresented:$catalog){if let gift=sale?.item {NavigationStack{
            VariantGallery(gift:gift).toolbar{ToolbarItem(placement:.cancellationAction){Button("Закрыть"){catalog=false}}}
        }}}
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
                    EditionArt(sale:gift,side:100)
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
