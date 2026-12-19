import Photos
import SwiftUI

typealias DwelAPI = (String,[String:String]?) async throws -> Data

@available(iOS 16.0,*)
struct ZoomPortrait:View {
    var diameter:CGFloat=120
    let person:DwelProfile
    @State private var showing=false
    @State private var result=""
    private func download(_ image:UIImage) {
        Task { @MainActor in
            let permission=await PHPhotoLibrary.requestAuthorization(for:.addOnly)
            guard permission == .authorized || permission == .limited else {
                result="Разрешите добавлять фотографии в настройках iPhone."
                return
            }
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.creationRequestForAsset(from:image)
                }
                result="Фотография сохранена"
            } catch {result=error.localizedDescription}
        }
    }
    @GestureState private var stretch:CGFloat=0
    var body:some View {
        Portrait(name:person.display,avatar:person.avatar,side:diameter,identity:person.number)
            .scaleEffect(1+min(abs(stretch)/350,0.28))
            .onTapGesture{showing=true}
            .simultaneousGesture(DragGesture(minimumDistance:12).updating($stretch){v,s,_ in s=v.translation.height}
                .onEnded{v in if v.translation.height>55 {showing=true}})
            .animation(.spring(response:0.28,dampingFraction:0.84),value:stretch)
            .accessibilityLabel("Открыть фотографию")
            .fullScreenCover(isPresented:$showing) {
                ZStack {
                    Color.black.ignoresSafeArea()
                    if let image=portraitImage(person.avatar) {
                        Image(uiImage:image).resizable().scaledToFit()
                    } else {Portrait(name:person.display,side:280,identity:person.number)}
                    VStack {
                        HStack {
                            Button {showing=false} label:{Image(systemName:"xmark").frame(width:48,height:48)}
                            Spacer()
                            if let photo=portraitImage(person.avatar) {
                                Button {download(photo)} label:{Image(systemName:"arrow.down.to.line").frame(width:44,height:44)}.accessibilityLabel("Скачать фотографию")
                                let item=Image(uiImage:photo)
                                ShareLink(item:item,preview:SharePreview(person.display,image:item)) {
                                    Image(systemName:"square.and.arrow.up").frame(width:44,height:44).accessibilityLabel("Поделиться")
                                }
                            }
                        }
                        Spacer()
                    }.foregroundColor(.white)
                }.alert(result,isPresented:Binding(get:{!result.isEmpty},set:{if !$0 {result=""}})){Button("ОК"){result=""}}
                .gesture(DragGesture().onEnded{if $0.translation.height>70 {showing=false}})
            }
    }
}

private let portraits=NSCache<NSString,UIImage>()
func portraitImage(_ raw:String?)->UIImage? {
    guard let raw,!raw.isEmpty else{return nil}
    if let image=portraits.object(forKey:raw as NSString){return image}
    guard let bytes=Data(base64Encoded:raw),let image=UIImage(data:bytes) else{return nil}
    portraits.countLimit=45
    portraits.setObject(image,forKey:raw as NSString)
    return image
}

@available(iOS 16.0,*)
struct ProfileDetails:View {
    @State private var info=false
    let person:DwelProfile
    @Binding var gifts:Bool
    let api:DwelAPI
    @State private var qr=false
    private func field(_ label:String,_ value:String)->some View {
        VStack(alignment:.leading,spacing:4) {
            Text(label).font(.subheadline).foregroundColor(Color(uiColor:.secondaryLabel))
            Text(value).textSelection(.enabled)
        }.padding(.vertical,3)
    }
    private func birthday(_ raw:String)->String {
        let v=BirthValue(raw)
        let cal=Calendar(identifier:.gregorian)
        guard let year=v.year,let date=cal.date(from:DateComponents(year:Int(year),month:Int(v.month),day:Int(v.day))),
              let age=cal.dateComponents([.year],from:date,to:Date()).year else{return v.display}
        let unit=(11...14).contains(age%100) ? "лет" : age%10==1 ? "год" : (2...4).contains(age%10) ? "года":"лет"
        return v.display+" ("+String(age)+" "+unit+")"
    }
    var body:some View {
        Section {
            VStack(spacing:10) {
                ZoomPortrait(person:person)
                HStack {
                    Text(person.display).font(.system(size:27,weight:.semibold))
                    if person.verified==true {BadgeMark()}
                    StatusMark(emoji:person.emoji)
                }
                if person.stars != nil || (person.lastSeen.map{Date().timeIntervalSince1970-Double($0)<60} ?? false) {
                    Text("в сети").foregroundStyle(.secondary)
                }
                if let title=person.title {Label(title,systemImage:"checkmark.seal.fill").foregroundColor(.blue)}
                if let stars=person.stars {
                    NavigationLink {StarWallet(api:api)} label:{
                        HStack(spacing:6) {
                            Text("Баланс")
                            bundledArt("DGOriginalBalanceStar").resizable().frame(width:16,height:16)
                            Text(String(stars)).bold()
                            Image(systemName:"chevron.right")
                        }.font(.subheadline).padding(.horizontal,14).padding(.vertical,6).background(.regularMaterial,in:Capsule()).overlay(Capsule().stroke(Color.white.opacity(0.65)))
                    }.buttonStyle(.plain)
                }
            }.frame(maxWidth:.infinity).padding(.top,18)
        }.listRowBackground(Color.clear)
        if let channel=person.channel,!channel.isEmpty {
            Section("Канал"){Label(String(channel.dropFirst()),systemImage:"megaphone.fill").textSelection(.enabled)}
        }
        Section {
            Button {info=true} label:{field("мобильный",displayPhone(person.number))}.buttonStyle(.plain)
                .alert(displayPhone(person.number),isPresented:$info){Button("Готово",role:.cancel){}} message:{
                    Text(person.number=="+888888" ? "Уникальный номер разработчика DwelGram. Выдан внутри DwelGram без покупки на Fragment." : "Внутренний номер DwelGram. Для звонков по мобильной сети не используется.")
                }
            if let uid=person.uid {
                HStack {
                    field("ID DwelGram",String(uid))
                    Spacer()
                    Button {UIPasteboard.general.string=String(uid)} label:{Image(systemName:"doc.on.doc").padding(8)}.buttonStyle(.borderless).accessibilityLabel("Скопировать ID")
                }
            }
            HStack {
                if let handle=person.handle,!handle.isEmpty {field("имя пользователя","@"+handle).foregroundColor(.accentColor)}
                else {Text("QR-код профиля")}
                Spacer()
                Button {qr=true} label:{bundledArt("DGQrButtonIcon").renderingMode(.template).resizable().frame(width:23,height:23).padding(8)}
                    .buttonStyle(.borderless)
            }.sheet(isPresented:$qr){ProfileQR(number:person.number)}
            if let raw=person.birthday,!raw.isEmpty {field("день рождения",birthday(raw))}
            if let bio=person.bio,!bio.isEmpty {field("о себе",bio)}
        }
        Picker("Раздел",selection:$gifts) {
            Text(person.channel?.isEmpty == false ? "Публикации":"Профиль").tag(false)
            Text("Подарки 🎁").tag(true)
        }.pickerStyle(.segmented).listRowBackground(Color.clear)
    }
}

struct StatusMark:View {
    let emoji:String?
    var body:some View {
        if let emoji,let name=DwelEmoji.animated[emoji] {
            DwelMotion(name:name).id(name).frame(width:26,height:26).allowsHitTesting(false)
        }
    }
}

@available(iOS 16.0,*)
struct StatusPicker:View {
    let save:(String) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var issue=""
    @State private var busy=false
    func set(_ value:String) {
        busy=true
        Task { @MainActor in
            defer {busy=false}
            do {try await save(value);dismiss()} catch {issue=error.localizedDescription}
        }
    }
    var body:some View {
        ScrollView {
            bundledArt("DGOriginalStarMedium").resizable().scaledToFit().frame(width:84,height:84).padding(.vertical,12)
            Text("Эмодзи-статус").font(.title2.bold())
            Text("Выберите анимацию рядом с именем").foregroundStyle(.secondary)
            LazyVGrid(columns:[GridItem(.adaptive(minimum:56))]) {
                ForEach(DwelEmoji.animated.keys.sorted(),id:\.self) { emoji in
                    Button {set(emoji)} label:{
                        DwelMotion(name:DwelEmoji.animated[emoji]!).frame(width:52,height:52).allowsHitTesting(false)
                    }.accessibilityLabel(emoji)
                }
            }.padding()
            Button("Убрать статус",role:.destructive){set("")}
            Text(issue).foregroundColor(.red)
        }.disabled(busy).navigationTitle("DwelGram Premium").navigationBarTitleDisplayMode(.inline)
    }
}

func avatarJPEG(_ raw:Data)->Data? {
    guard let source=CGImageSourceCreateWithData(raw as CFData,nil) else{return nil}
    for size in [800,600,400] {
        let options=[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:size] as CFDictionary
        guard let thumb=CGImageSourceCreateThumbnailAtIndex(source,0,options) else{continue}
        if let result=UIImage(cgImage:thumb).jpegData(compressionQuality:0.84),result.count<=300000 {return result}
    }
    return nil
}

@available(iOS 16.0,*)
struct ChannelPosts:View {
    let channel:String
    let load:(String) async throws -> [Letter]
    @State private var items:[Letter]?
    @State private var problem=""
    var body:some View {
        Section("Публикации") {
            if let items {
                if items.isEmpty {Text("Нет доступных публикаций").foregroundStyle(.secondary)}
                ForEach(items.reversed()) {post in
                    VStack(alignment:.leading,spacing:4) {
                        Text(Date(timeIntervalSince1970:Double(post.sent)),style:.date).font(.caption).foregroundStyle(.secondary)
                        if let name=DwelSticker.decode(post.body) {DwelSticker(name:name).frame(width:90,height:90)}
                        else {Text(post.body.isEmpty ? (post.voice==1 ? "Голосовое сообщение":"Фотография") : post.body).textSelection(.enabled)}
                    }
                }
            } else if problem.isEmpty {ProgressView()} else {Text(problem)}
        }.task(id:channel) {
            do {items=try await load(channel)} catch {problem=error.localizedDescription}
        }
    }
}
