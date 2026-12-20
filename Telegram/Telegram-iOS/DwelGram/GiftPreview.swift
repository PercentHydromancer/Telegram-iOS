#if targetEnvironment(simulator)
import SwiftUI
@available(iOS 16.0,*)
struct GiftPreview: View {
    static let samplePhoto=avatar("gift5170521118301225164",pink:false)
    static func avatar(_ resource:String,pink:Bool)->String? {
        guard let url=Bundle.main.url(forResource:resource,withExtension:"png"),
              let image=UIImage(contentsOfFile:url.path) else{return nil}
        let picture=UIGraphicsImageRenderer(size:CGSize(width:220,height:220)).image { canvas in
            let colors=pink ? [UIColor.systemOrange.cgColor,UIColor.systemPink.cgColor] : [UIColor(red:0.74,green:0.8,blue:0.29,alpha:1).cgColor,UIColor(red:0.27,green:0.75,blue:0.42,alpha:1).cgColor]
            if let gradient=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:colors as CFArray,locations:nil) {
                canvas.cgContext.drawLinearGradient(gradient,start:.zero,end:CGPoint(x:0,y:220),options:[])
            }
            image.draw(in:CGRect(x:44,y:44,width:132,height:132))
        }
        return picture.jpegData(compressionQuality:0.94)?.base64EncodedString()
    }
    let mode:String
    let sample=String(repeating:"0",count:32)
    @State private var presenting=false
    func data(_ path:String,_ fields:[String:String]?) async throws -> Data {
        if path=="gram" {return Data(#"{"opening":1000,"cents":1000,"entries":[]}"#.utf8)}
        if path=="botfather/list" {return Data("[]".utf8)}
        if path=="stars/history" {return Data("[]".utf8)}
        if path=="bots/app" {return Data("{\"url\":\"https://dwelgram-mobile-api.onrender.com/mini\"}".utf8)}
        if path=="profile" {return Data("{\"number\":\"+88800000001\",\"canAdmin\":false,\"stars\":0,\"gramCents\":1000}".utf8)}
        let colors = ["Strawberry","Deep Cyan","Emerald","Lavender"]
        var items = [[String:Any]]()
        for (i, gift) in StoreGift.collections.prefix(12).enumerated() {
            let code = String(sample.prefix(29)) + String(format:"%03x",i)
            let fields: [String:Any] = [
                "serial":586+i, "name":gift.name, "seller":"Демо", "mine":false,
                "price":360+i*5, "ref":sample, "code":code, "issued":12,
                "variant":colors[i % colors.count]
            ]
            var row=fields
            if i%2==0 {row["gramPrice"]=Gram.quote(360+i*5)}
            items.append(row)
        }
        if mode=="-DwelSampleupgrade" && path=="gifts/info" {
            items[0]["mine"]=true
            items[0]["price"]=0
            items[0]["gramPrice"]=nil
            items[0]["variant"]="Обычный"
        }
        if path=="gifts/info" {return try JSONSerialization.data(withJSONObject:items[0])}
        return try JSONSerialization.data(withJSONObject:items)
    }
    var body:some View {
        NavigationStack {
            switch mode {
            case "-DwelSamplegram":GramWallet(api:data)
            case "-DwelSamplecheckout","-DwelSampleupgrade","-DwelSamplegift":
                Market(api:data)
                    .onAppear{presenting=true}
                    .sheet(isPresented:$presenting) {
                        if mode=="-DwelSamplecheckout",let gift=StoreGift.byName["Ginger Cookie"] {
                            GiftCheckout(gift:gift,recipient:"+88800000001",api:data,receipt:UUID().uuidString,purchased:{_ in})
                        } else {
                            GiftDetail(route:GiftRoute(code:sample),api:data)
                        }
                    }
            case "-DwelSamplefather":
                BotFather(request:data,chat:{_ in AnyView(EmptyView())},owner:"preview")
            case "-DwelSamplevariants":
                if let gift=StoreGift.byName["Happy Brownie"] {VariantGallery(gift:gift)}
            case "-DwelSamplestars":StarWallet(api:data)
            case "-DwelSampleshop":GiftShop(api:data,number:"+88800000001",name:"Саша",avatar:Self.samplePhoto)
            case "-DwelSamplemini","-DwelSampleconfirm":
                MiniBrowser(url:URL(string:"https://dwelgram-mobile-api.onrender.com/mini")!,bot:"@examplebot",api:data,reload:{})
            case "-DwelSampletransfer":
                ThreadScreen(user:"Я",address:"+700000001",api:data,displayName:"Аня",avatar:Self.avatar("gift5168103777563050263",pink:true),lastSeen:Int(Date().timeIntervalSince1970)-2220,fetch:{_ in
                    [Letter(id:1,sent:1700000000,photo:nil,sender:"Аня",recipient:"Я",body:GiftRoute.base+sample,delivery:"transfer",giver:"Аня"),
                     Letter(id:2,sent:1700000200,photo:nil,sender:"Я",recipient:"Аня",body:GiftRoute.base+sample,delivery:"transfer",giver:"Саша")]
                },photoData:{_ in Data()},voiceData:{_ in Data()},post:{_,_ in},showProfile:{})
            case "-DwelSamplebot":
                ThreadScreen(user:"Я",address:"@examplebot",api:data,fetch:{_ in
                    [Letter(id:1,sent:1700000000,photo:nil,sender:"Я",recipient:"@examplebot",body:"/start"),
                     Letter(id:2,sent:1700000001,photo:nil,sender:"@examplebot",recipient:"Я",body:"Привет! Ваш ID в DwelGram — 281906035.")]
                },photoData:{_ in Data()},voiceData:{_ in Data()},post:{_,_ in},showProfile:{})
            default:Market(api:data)
            }
        }
    }
}
#endif
