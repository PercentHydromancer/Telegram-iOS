import SwiftUI
import Lottie

// The edition's stable, public gift reference travels with the gift. Keep the order and weights
// of this catalog snapshot fixed so the same reference renders identically on every device.
struct GiftVariantIndex:Decodable {
    let models,symbols:[[String]]
    static let groups:[String:GiftVariantIndex] = {
        guard let url=Bundle.main.url(forResource:"Variants",withExtension:"json",subdirectory:"Animations"),
              let data=try? Data(contentsOf:url) else{return [:]}
        return (try? JSONDecoder().decode([String:GiftVariantIndex].self,from:data)) ?? [:]
    }()
    static func select(_ items:[[String]],seed:String)->[String]? {
        guard let number=UInt64(seed,radix:16),number != 0 else{return nil}
        let weights=items.map{max(0,Int($0[1]) ?? 0)}
        let total=weights.reduce(0,+)
        guard total>0 else{return nil}
        var index=Int(number % UInt64(total))
        for i in items.indices {
            if index<weights[i] {return items[i]}
            index -= weights[i]
        }
        return nil
    }
    static func media(_ gift:String,_ name:String,symbol:Bool=false,animation:Bool=false)->URL? {
        let path=[symbol ? "patterns":"models",gift,animation ? "lottie":"png",name]
        let parts=path.compactMap{$0.addingPercentEncoding(withAllowedCharacters:.alphanumerics.union(CharacterSet(charactersIn:"-._~")))}
        guard parts.count==4 else{return nil}
        return URL(string:"https://cdn.changes.tg/gifts/"+parts.joined(separator:"/")+(animation ? ".json":".png"))
    }
}
extension Sale {
    private var catalog:GiftVariantIndex? {
        guard variant != "Обычный",let key=item?.key else{return nil}
        return GiftVariantIndex.groups[key]
    }
    var selectedModel:[String]? { catalog.flatMap{GiftVariantIndex.select($0.models,seed:String(code.prefix(12)))} }
    var selectedSymbol:[String]? { catalog.flatMap{GiftVariantIndex.select($0.symbols,seed:String(code.suffix(12)))} }
    var modelRate:Int? {selectedModel.flatMap{Int($0[1])} ?? item?.mRate}
    var symbolRate:Int? {selectedSymbol.flatMap{Int($0[1])} ?? item?.pRate}
}

enum VariantDownloads {
    static let images:NSCache<NSURL,UIImage> = {
        let cache=NSCache<NSURL,UIImage>()
        cache.totalCostLimit=24*1024*1024
        cache.countLimit=100
        return cache
    }()
    static let session:URLSession = {
        let configuration=URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage=nil
        configuration.urlCredentialStorage=nil
        configuration.httpMaximumConnectionsPerHost=4
        configuration.timeoutIntervalForRequest=16
        configuration.urlCache=URLCache(memoryCapacity:8_000_000,diskCapacity:65_000_000,diskPath:"DwelGiftArt")
        configuration.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration:configuration)
    }()
    static func get(_ url:URL) async throws->Data {
        let (bytes,response)=try await session.data(from:url)
        guard let http=response as? HTTPURLResponse,http.statusCode==200,http.url?.scheme=="https",
              bytes.count<6_000_000 else{throw URLError(.badServerResponse)}
        try Task.checkCancellation()
        return bytes
    }
    static func loadMotion(_ url:URL) async throws->Lottie.Animation {
        let bytes=try await get(url)
        return try JSONDecoder().decode(Lottie.Animation.self,from:bytes)
    }
    static func image(_ url:URL) async throws->UIImage {
        if let cached=images.object(forKey:url as NSURL){return cached}
        let bytes=try await get(url)
        let options=[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:400] as CFDictionary
        guard let source=CGImageSourceCreateWithData(bytes as CFData,nil),
              let thumb=CGImageSourceCreateThumbnailAtIndex(source,0,options) else{throw URLError(.cannotDecodeContentData)}
        let result=UIImage(cgImage:thumb)
        images.setObject(result,forKey:url as NSURL,cost:thumb.bytesPerRow * thumb.height)
        return result
    }
}

private struct VariantMotion:UIViewRepresentable {
    let animation:Lottie.Animation
    func makeUIView(context:Context)->AnimationView {
        let view=AnimationView()
        view.animation=animation
        view.contentMode = .scaleAspectFit
        view.loopMode = .loop
        view.backgroundBehavior = .pauseAndRestore
        view.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        view.setContentCompressionResistancePriority(.defaultLow,for:.vertical)
        view.play()
        return view
    }
    func updateUIView(_ uiView:AnimationView,context:Context){}
    static func dismantleUIView(_ uiView:AnimationView,coordinator:()){uiView.stop()}
}

@available(iOS 16.0,*)
struct VariantImage:View {
    let gift:StoreGift
    let name:String
    var pattern=false
    var animate=false
    @AppStorage("dwelMotion") private var motion=true
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var bitmap:UIImage?
    @State private var movie:Lottie.Animation?
    @State private var failed=false
    var body:some View {
        let moving=animate && motion && !reduce && !pattern
        Group {
            if moving,let movie {VariantMotion(animation:movie).id(name)}
            else if let bitmap {Image(uiImage:bitmap).resizable().scaledToFit()}
            else if failed {Image(systemName:"icloud.slash").foregroundStyle(.secondary).accessibilityLabel("Изображение недоступно")}
            else {ProgressView()}
        }.task(id:name+String(moving)+String(pattern)+gift.key){
            movie=nil;bitmap=nil;failed=false
            if moving,let still=GiftVariantIndex.media(gift.name,name) {
                bitmap=VariantDownloads.images.object(forKey:still as NSURL)
            }
            if moving,let url=GiftVariantIndex.media(gift.name,name,animation:true),
               let value=try? await VariantDownloads.loadMotion(url),!Task.isCancelled {
                movie=value;return
            }
            if Task.isCancelled {return}
            if let url=GiftVariantIndex.media(gift.name,name,symbol:pattern),
               let value=try? await VariantDownloads.image(url),!Task.isCancelled {bitmap=value}
            else if !Task.isCancelled {failed=true}
        }
    }
}

@available(iOS 16.0,*)
struct EditionArt:View {
    let sale:Sale
    let side:CGFloat
    var moving=true
    var body:some View{
        Group {
            if let gift=sale.item,sale.variant != "Обычный",gift.model != nil,sale.model != gift.model {
                VariantImage(gift:gift,name:sale.model,animate:moving)
            } else {
                GiftIcon(name:sale.name,upgraded:sale.variant != "Обычный",animate:moving || sale.variant != "Обычный",side:side)
            }
        }.frame(width:side,height:side).allowsHitTesting(false)
    }
}

@available(iOS 16.0,*)
struct VariantGallery:View {
    let gift:StoreGift
    @State private var section=0
    @State private var query=""
    @State private var selection=""
    @State private var preview=false
    private var items:[[String]] {
        guard let index=GiftVariantIndex.groups[gift.key] else{return []}
        if section==2 {return GiftCatalog.shared.colors.keys.sorted().map{[$0,""]}}
        return section==0 ? index.models:index.symbols
    }
    @ViewBuilder private func image(_ name:String,_ side:CGFloat,_ play:Bool)->some View {
        if section==2,let c=GiftCatalog.shared.colors[name] {
            LinearGradient(colors:[Color(dgRGB:c[0]),Color(dgRGB:c[1])],startPoint:.topLeading,endPoint:.bottomTrailing)
                .frame(width:side,height:side).clipShape(RoundedRectangle(cornerRadius:16))
        } else if name==gift.model && section==0 && play {
            GiftIcon(name:gift.name,upgraded:true,side:side)
        } else {
            VariantImage(gift:gift,name:name,pattern:section==1,animate:play).frame(width:side,height:side)
        }
    }
    var body:some View {
        let matches=items.filter{query.isEmpty || $0[0].localizedCaseInsensitiveContains(query)}
        ScrollView{
            DGChoice(titles:["Модели","Узоры","Фоны"],index:$section).padding(.top,8)
            Text("Найдено "+String(matches.count)).font(.footnote).foregroundStyle(.secondary)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:9),count:3),spacing:9){
                ForEach(matches,id:\.self){row in
                    Button {selection=row[0];preview=true} label:{
                        VStack(spacing:4){
                            image(row[0],76,false)
                            Text(row[0]).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.65)
                            if let rate=Int(row[1]) {Text(String(format:"%.1f%%",Double(rate)/10)).font(.caption).foregroundColor(DGLayout.blue)}
                        }.padding(.horizontal,4).frame(maxWidth:.infinity,minHeight:154).background(DGLayout.surface,in:RoundedRectangle(cornerRadius:17))
                    }.buttonStyle(.plain)
                }
            }.id(section).padding(16)
        }.background(DGLayout.gray).scrollDismissesKeyboard(.interactively).navigationTitle(gift.name).navigationBarTitleDisplayMode(.inline)
        .searchable(text:$query,prompt:"Поиск").onChange(of:section){_ in query=""}
        .sheet(isPresented:$preview){
            VStack(spacing:16){
                image(selection,210,true)
                Text(selection).font(.title2.bold())
                Text(gift.name+" · Предпросмотр").foregroundStyle(.secondary)
                Button("Закрыть"){preview=false}
            }.presentationDetents([.medium,.large])
        }
    }
}
