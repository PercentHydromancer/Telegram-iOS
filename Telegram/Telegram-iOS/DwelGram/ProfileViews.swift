import Photos
#if !DWEL_IPA
import ProfileModel
#endif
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
            .scaleEffect(1+min(profilePullResistance(abs(stretch))/diameter,0.6))
            .onTapGesture{showing=true}
            .simultaneousGesture(DragGesture(minimumDistance:12).updating($stretch){v,s,_ in s=v.translation.height}
                .onEnded{v in if v.translation.height>ProfilePull.expandDistance || v.predictedEndTranslation.height>320 {showing=true}})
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
    @State private var handleInfo=false
    let person:DwelProfile
    @Binding var gifts:Bool
    let api:DwelAPI
    @State private var qr=false
    private func field(_ label:String,_ value:String)->some View {
        VStack(alignment:.leading,spacing:3) {
            Text(label).font(.system(size:14)).foregroundColor(Color(uiColor:.secondaryLabel))
            Text(value).font(.body).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
        }.padding(.vertical,10).frame(maxWidth:.infinity,minHeight:64,alignment:.leading).contentShape(Rectangle())
    }
    private func bioText(_ value:String)->AttributedString {
        var result=AttributedString(value)
        let detector=try? NSDataDetector(types:NSTextCheckingResult.CheckingType.link.rawValue)
        for match in detector?.matches(in:value,range:NSRange(value.startIndex...,in:value)) ?? [] {
            if let url=match.url,url.scheme=="https",let range=Range(match.range,in:value),let link=result.range(of:String(value[range])) {
                result[link].link=url
            }
        }
        return result
    }
    private func birthday(_ raw:String)->String {
        let v=BirthValue(raw)
        let cal=Calendar(identifier:.gregorian)
        guard let year=v.year,let date=cal.date(from:DateComponents(year:Int(year),month:Int(v.month),day:Int(v.day))),
              let age=cal.dateComponents([.year],from:date,to:Date()).year else{return v.display}
        let unit=(11...14).contains(age%100) ? "лет" : age%10==1 ? "год" : (2...4).contains(age%10) ? "года":"лет"
        return v.display+" ("+String(age)+" "+unit+")"
    }
    let posts:(String) async throws -> [Letter]
    @State private var messages:[Letter]?
    private var header:some View {
        let own=person.stars != nil
        return GeometryReader{proxy in
            let layout=DGLayout.profile(proxy.size.width,balance:own)
            let mid=layout.avatarFrame.midX
            ZoomPortrait(diameter:layout.avatarFrame.width,person:person)
                .position(x:mid,y:layout.avatarFrame.midY-16)
            HStack(spacing:4) {
                Text(person.display.isEmpty ? displayPhone(person.number):person.display)
                    .font(.system(size:27,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                if let flag=person.warning {WarningMark(flag:flag)} else if person.verified==true {BadgeMark()}
                StatusMark(emoji:person.emoji)
            }.frame(maxWidth:layout.nameMaxWidth).position(x:mid,y:layout.nameCenterY-16)
            HStack(spacing:6){
                if let title=person.title {Label(title,systemImage:"checkmark.seal.fill").foregroundColor(DGLayout.blue).font(.subheadline)}
                else if own || (person.lastSeen.map{Date().timeIntervalSince1970-Double($0)<60} ?? false) {
                    Text("в сети")
                } else if let last=person.lastSeen {
                    Text("был(а) ")+Text(Date(timeIntervalSince1970:Double(last)),style:.relative)+Text(" назад")
                }
            }.foregroundStyle(.secondary).position(x:mid,y:layout.statusCenterY-16)
            if own,let frame=layout.balancePillFrame {
                NavigationLink {GramWallet(api:api)} label:{
                    HStack(spacing:5) {
                        Text("Баланс:")
                        Gram.icon(14)
                        Text(Gram.label(person.gramCents)).fontWeight(.semibold)
                        Image(systemName:"chevron.right").font(.caption2)
                    }.font(.system(size:12)).padding(.horizontal,13).frame(height:frame.height).floatingCapsule()
                    .overlay(Capsule().stroke(.white.opacity(0.8),lineWidth:0.8))
                    .shadow(color:.black.opacity(0.08),radius:14,y:4)
                }.buttonStyle(.plain).position(x:mid,y:frame.midY-16)
            }
        }.frame(height:own ? 262:208)
    }
    @ViewBuilder private var channelCard:some View {
        if let channel=person.channel,!channel.isEmpty {
            VStack(alignment:.leading,spacing:8){
                Text("КАНАЛ").font(.footnote).foregroundStyle(.secondary).padding(.leading,16)
                DGCard {
                    NavigationLink {List{ChannelPosts(channel:channel,load:posts)}.navigationTitle(String(channel.dropFirst()))} label:{
                        HStack(spacing:10){
                            Portrait(name:String(channel.dropFirst()),side:60,identity:channel)
                            VStack(alignment:.leading,spacing:4) {
                                HStack{
                                    Text(String(channel.dropFirst())).font(.headline)
                                    Spacer()
                                    if let post=messages?.last {Text(Date(timeIntervalSince1970:Double(post.sent)),style:.date).font(.footnote).foregroundStyle(.secondary)}
                                }
                                if let post=messages?.last {
                                    Text(post.body.isEmpty ? "Публикация":post.body).lineLimit(1).font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                        }.padding(.horizontal,16).frame(minHeight:84).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }.padding(.bottom,DGLayout.cardGap).task(id:channel){messages=try? await posts(channel)}
        }
    }
    private var numberDetails:String {
        var lines=[String]()
        if person.number.hasPrefix("+888") {
            lines.append("Уникальный номер DwelGram")
            if person.number=="+888888" {lines.append("Оценка в DwelGram — 8 493 GRAM")}
            lines.append("Внутренний номер без регистрации на Fragment.")
        } else {lines.append("Внутренний номер DwelGram")}
        if let uid=person.uid {lines.append("ID "+String(uid))}
        return lines.joined(separator:"\n")
    }

    private var phoneField:some View {
        Button {info=true} label:{field("мобильный",displayPhone(person.number)).allowsHitTesting(false)}.buttonStyle(.plain)
            .alert(displayPhone(person.number),isPresented:$info){
                Button("Скопировать номер"){UIPasteboard.general.string=person.number}
                if let uid=person.uid{Button("Скопировать ID"){UIPasteboard.general.string=String(uid)}}
                Button("Готово",role:.cancel){}
            } message:{Text(numberDetails)}
    }
    private var usernameField:some View {
        HStack {
            if let handle=person.handle,!handle.isEmpty {
                Button {handleInfo=true} label:{
                    field(person.uniqueHandle==true ? "уникальное имя пользователя":"имя пользователя","@"+handle)
                        .foregroundColor(DGLayout.blue).allowsHitTesting(false)
                }.buttonStyle(.plain)
                .alert("@"+handle,isPresented:$handleInfo){
                    Button("Скопировать"){UIPasteboard.general.string="@"+handle}
                    Button("Готово",role:.cancel){}
                } message:{Text(person.uniqueHandle==true ? "Уникальное имя назначено разработчиком DwelGram.":"Имя пользователя DwelGram.")}
            }
            else {Text("QR-код профиля");Spacer()}
            Button {qr=true} label:{bundledArt("DGQrButtonIcon").renderingMode(.template).resizable().frame(width:21,height:21).frame(width:44,height:44)}
                .accessibilityLabel("Показать QR-код")
        }.frame(minHeight:52).sheet(isPresented:$qr){ProfileQR(number:person.number)}
    }
    private var information:some View {
        DGCard {
            VStack(spacing:0){
                phoneField
                Divider()
                usernameField
                if let raw=person.birthday,!raw.isEmpty {Divider();field("день рождения",birthday(raw))}
                if let warning=person.warningText {
                    Divider()
                    Text(warning).font(.subheadline).foregroundColor(.red)
                        .fixedSize(horizontal:false,vertical:true)
                        .frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,12)
                }
                if let bio=person.bio,!bio.isEmpty {
                    Divider()
                    VStack(alignment:.leading,spacing:3){
                        Text("о себе").font(.system(size:14)).foregroundStyle(.secondary)
                        Text(bioText(bio)).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                    }.frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,12)
                }
            }.padding(.horizontal,16)
        }
    }
    var body:some View {
        header
        channelCard
        information
        DGChoice(titles:["Публикации","Подарки 💝"],index:Binding(get:{gifts ? 1:0},set:{gifts=$0==1}))
            .padding(.top,32).padding(.bottom,18)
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

struct WarningMark:View {
    let flag:String
    var body:some View {
        Text(flag).font(.system(size:11,weight:.semibold)).foregroundColor(.red)
            .padding(.horizontal,4).padding(.vertical,1)
            .overlay(RoundedRectangle(cornerRadius:3).stroke(Color.red,lineWidth:1)).fixedSize()
    }
}
