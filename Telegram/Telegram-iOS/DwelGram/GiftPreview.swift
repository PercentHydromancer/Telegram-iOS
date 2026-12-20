#if targetEnvironment(simulator)
import SwiftUI
@available(iOS 16.0,*)
struct GiftPreview: View {
    static let samplePhoto:String? = {
        guard let url=Bundle.main.url(forResource:"gift5170521118301225164",withExtension:"png"),
              let image=UIImage(contentsOfFile:url.path) else{return nil}
        let picture=UIGraphicsImageRenderer(size:CGSize(width:220,height:220)).image { canvas in
            let colors=[UIColor(red:0.74,green:0.8,blue:0.29,alpha:1).cgColor,UIColor(red:0.27,green:0.75,blue:0.42,alpha:1).cgColor]
            if let gradient=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:colors as CFArray,locations:nil) {
                canvas.cgContext.drawLinearGradient(gradient,start:.zero,end:CGPoint(x:0,y:220),options:[])
            }
            image.draw(in:CGRect(x:44,y:44,width:132,height:132))
        }
        return picture.jpegData(compressionQuality:0.94)?.base64EncodedString()
    }()
    let mode:String
    let sample=String(repeating:"0",count:32)
    func data(_ path:String,_ fields:[String:String]?) async throws -> Data {
        if path=="stars/history" {return Data("[]".utf8)}
        if path=="bots/app" {return Data("{\"url\":\"https://dwelgram-mobile-api.onrender.com/mini\"}".utf8)}
        if path=="profile" {return Data("{\"number\":\"+88800000001\",\"canAdmin\":false,\"stars\":0}".utf8)}
        let items:[[String:Any]]=StoreGift.collections.prefix(12).enumerated().map { i,g in
            ["serial":586+i,"name":g.name,"seller":"Демо","mine":false,"price":360+i*5,"ref":sample,"code":String(i)+sample,"issued":12,"variant":["Strawberry","Deep Cyan","Emerald","Lavender"][i%4]]
        }
        if path=="gifts/info" {return try JSONSerialization.data(withJSONObject:items[0])}
        return try JSONSerialization.data(withJSONObject:items)
    }
    var body:some View {
        NavigationStack {
            switch mode {
            case "-DwelSamplestars":StarWallet(api:data)
            case "-DwelSampleshop":GiftShop(api:data,number:"+88800000001",name:"Саша",avatar:Self.samplePhoto)
            case "-DwelSamplegift":GiftDetail(route:GiftRoute(code:sample),api:data)
            case "-DwelSamplemini","-DwelSampleconfirm":
                MiniBrowser(url:URL(string:"https://dwelgram-mobile-api.onrender.com/mini")!,bot:"@examplebot",api:data,reload:{})
            case "-DwelSampletransfer":
                ThreadScreen(user:"Я",address:"+700000001",api:data,displayName:"Аня",lastSeen:Int(Date().timeIntervalSince1970)-2220,fetch:{_ in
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
