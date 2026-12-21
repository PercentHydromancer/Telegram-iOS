import SwiftUI

struct GiftCatalog:Decodable {
    let gifts:[StoreGift]
    let colors:[String:[Int]]
    static let shared:GiftCatalog = {
        guard let url=Bundle.main.url(forResource:"Gifts",withExtension:"json",subdirectory:"Animations"),
              let data=try? Data(contentsOf:url),let info=try? JSONDecoder().decode(GiftCatalog.self,from:data) else{return GiftCatalog(gifts:[],colors:[:])}
        return info
    }()
}

struct StoreGift:Identifiable,Decodable {
    let name,key:String
    let price:Int
    let model,symbol:String?
    let mRate,pRate:Int?
    var id:String {key}
    static let all=GiftCatalog.shared.gifts
    static let collections=all.filter{$0.model != nil}
    static let byName=Dictionary(uniqueKeysWithValues:all.map{($0.name,$0)})
    static func rate(_ name:String,_ rate:Int?)->String {
        guard let rate else{return name}
        return name+String(format:"  %.1f%%",Double(rate)/10)
    }
}

@available(iOS 16.0,*)
struct GiftIcon:View {
    let name:String
    var upgraded=false
    var animate=true
    var side:CGFloat
    var body:some View {
        Group {
            if let item=StoreGift.byName[name] {
                if animate {DwelMotion(name:((upgraded && item.model != nil) ? "model":"gift")+item.key)}
                else {bundledArt("gift"+item.key).resizable().scaledToFit()}
            } else {bundledArt("DGOriginalStarMedium").resizable().scaledToFit()}
        }.frame(width:side,height:side).allowsHitTesting(false)
    }
}

extension Sale {
    var item:StoreGift? {StoreGift.byName[name]}
    var palette:[Int] {GiftCatalog.shared.colors[variant] ?? [0x51b2ef,0x2084cf,0x045593,0xd4efff]}
    var pattern:String {selectedSymbol?.first ?? item?.symbol ?? "—"}
    var model:String {selectedModel?.first ?? item?.model ?? name}
}

@available(iOS 16.0,*)
struct GiftSurface:View {
    let sale:Sale
    var compact=false
    @State private var downloaded:UIImage?
    @ViewBuilder private func pattern(_ item:StoreGift,_ colors:[Int])->some View {
        let image=downloaded.map{Image(uiImage:$0)} ?? bundledArt("symbol"+item.key)
        image.renderingMode(.template).resizable().scaledToFit().frame(width:compact ? 14:25,height:compact ? 14:25).foregroundColor(Color(dgRGB:colors[2]))
    }
    var body:some View {
        let c=sale.palette
        return ZStack {
            RadialGradient(colors:[Color(dgRGB:c[0]),Color(dgRGB:c[1])],center:UnitPoint(x:0.5,y:0.29),startRadius:0,endRadius:compact ? 92:210)
            if let item=sale.item,item.symbol != nil,sale.variant != "Обычный" {
                Canvas {ctx,size in
                    guard let icon=ctx.resolveSymbol(id:0) else{return}
                    let step:CGFloat=compact ? 32:64
                    for y in 0...Int(size.height/step) {
                        for x in 0...Int(size.width/step) {
                            let p=CGPoint(x:CGFloat(x)*step+(y%2==0 ? 8:step*0.6),y:CGFloat(y)*step+10)
                            let intensity=0.48-Double(p.y/max(1,size.height))*0.52
                            ctx.opacity=max(0,intensity)
                            ctx.draw(icon,at:p)
                        }
                    }
                } symbols:{
                    pattern(item,c).tag(0)
                }
            }
        }.clipped().task(id:sale.pattern) {
            downloaded=nil
            if let gift=sale.item,gift.symbol != nil,sale.pattern != gift.symbol,let url=GiftVariantIndex.media(gift.name,sale.pattern,symbol:true) {
                let image=try? await VariantDownloads.image(url)
                if !Task.isCancelled {downloaded=image}
            }
        }
    }
}

// Layout constants from ChatMessageGiftBubbleContentNode in TelegramUI.
@available(iOS 16.0,*)
struct TransferCard:View {
    let letter:Letter
    let mine:Bool
    let route:GiftRoute
    let api:DwelAPI
    @State private var sale:Sale?
    @State private var open=false
    @State private var failed=false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("dwelMotion") private var motion=true
    private var caption:String {
        switch letter.delivery {
        case "transfer":return mine ? "Вы передали коллекционный подарок":"Вам передали коллекционный подарок"
        case "purchase":return "Покупка подарка"
        case "sale":return String(letter.body.prefix(while:{$0 != "\n"}))
        default:return ""
        }
    }
    private func fields(_ gift:Sale)->some View {
        Grid(horizontalSpacing:7,verticalSpacing:6) {
            GridRow {Text("Модель").gridColumnAlignment(.trailing);Text(gift.model).bold().gridColumnAlignment(.leading)}
            GridRow {Text("Фон");Text(gift.variant).bold()}
            GridRow {Text("Узор");Text(gift.pattern).bold()}
        }.font(.system(size:13)).lineSpacing(5).lineLimit(1).minimumScaleFactor(0.7).frame(height:62).padding(.horizontal,6)
    }
    private func card(_ gift:Sale)->some View {
        let unique=gift.variant != "Обычный"
        let sender=letter.giver.flatMap{$0.isEmpty ? nil:$0} ?? displayPhone(letter.sender)
        return VStack(spacing:4) {
            EditionArt(sale:gift,side:125)
            Text(mine ? "Вы отправили подарок":sender+" дарит подарок").font(.system(size:15,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.65)
            Text(gift.name+" #"+gift.displayID).font(.system(size:13,weight:.medium)).foregroundColor(Color(dgRGB:gift.palette[3]))
            if unique {fields(gift)}
            Text("Посмотреть").font(.system(size:15,weight:.semibold)).padding(.horizontal,19).frame(height:34).background(.black.opacity(0.14),in:Capsule()).padding(.top,5)
        }.padding(.horizontal,8).padding(.top,5).padding(.bottom,14).frame(width:216)
        .foregroundStyle(.white).background(GiftSurface(sale:gift)).clipShape(RoundedRectangle(cornerRadius:20))
        .overlay(alignment:.topTrailing){
            if mine && unique {
                ZStack {
                    bundledArt("DGTransferRibbon").renderingMode(.template).resizable().foregroundColor(Color(dgRGB:gift.palette[2]))
                    Text("подарок").font(.system(size:10,weight:.semibold)).foregroundColor(.white).rotationEffect(.degrees(45)).offset(x:7,y:-6)
                }.frame(width:55,height:55).offset(x:2,y:-2)
            }
        }.padding(4).background(Color(dgRGB:0x419442).opacity(0.72),in:RoundedRectangle(cornerRadius:24))
    }
    var body:some View {
        VStack(spacing:6) {
            if !caption.isEmpty {Text(caption).font(.system(size:13)).foregroundColor(.white).padding(.horizontal,8).padding(.vertical,4).background(.black.opacity(0.25),in:Capsule())}
            Button {open=true} label:{
                if let sale {card(sale)}
                else if failed {Text("Открыть подарок").padding().background(.regularMaterial,in:Capsule())}
                else {
                    let isTransfer=letter.delivery=="transfer"
                    RoundedRectangle(cornerRadius:24).fill(.ultraThinMaterial).frame(width:224,height:isTransfer ? 311:245)
                        .overlay{ProgressView()}
                }
            }.buttonStyle(DGPressStyle())
        }.frame(maxWidth:.infinity).padding(.vertical,4)
        .task(id:route.code) {
            do {
                let info=try await api("gifts/info",["ref":route.code])
                let loaded=try JSONDecoder().decode(Sale.self,from:info)
                if !Task.isCancelled {
                    withAnimation(reduce || !motion ? nil:.easeOut(duration:0.2)){sale=loaded}
                }
            } catch {failed=true}
        }.sheet(isPresented:$open){GiftDetail(route:route,api:api)}
        .contextMenu {
            ShareLink(item:route.url){Label("Поделиться",systemImage:"square.and.arrow.up")}
            Button("Скопировать ссылку"){UIPasteboard.general.string=route.url.absoluteString}
        }
    }
}
