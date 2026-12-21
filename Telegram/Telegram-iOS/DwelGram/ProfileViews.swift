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
    @GestureState private var magnification:CGFloat=1
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("dwelMotion") private var motion=true
    @GestureState private var drag:CGFloat=0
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
            .scaleEffect(reduce || !motion ? 1:1+min(profilePullResistance(max(0,stretch))/diameter,0.6))
            .onTapGesture{showing=true}
            .simultaneousGesture(DragGesture(minimumDistance:12).updating($stretch){v,s,_ in s=v.translation.height}
                .onEnded{v in if v.translation.height>ProfilePull.expandDistance || v.predictedEndTranslation.height>320 {showing=true}})
            .animation(stretch==0 && !reduce && motion ? .spring(response:0.28,dampingFraction:0.84):nil,value:stretch)
            .accessibilityLabel("Открыть фотографию")
            .fullScreenCover(isPresented:$showing) {
                ZStack {
                    Color.black.opacity(reduce ? 1:max(0.3,1-Double(drag)/450)).ignoresSafeArea()
                    if let image=portraitImage(person.avatar) {
                        Image(uiImage:image).resizable().scaledToFit()
                            .scaleEffect(magnification)
                            .offset(y:drag)
                            .gesture(MagnificationGesture().updating($magnification){value,state,_ in state=max(1,min(4,value))})
                            .animation(!reduce && motion && magnification==1 ? .spring(response:0.26,dampingFraction:0.86):nil,value:magnification)
                            .animation(!reduce && motion && drag==0 ? .spring(response:0.26,dampingFraction:0.86):nil,value:drag)
                    } else {Portrait(name:person.display,side:280,identity:person.number)}
                    VStack {
                        HStack {
                            Button {showing=false} label:{DGIcon("NavClose",30).frame(width:48,height:48)}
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
                .simultaneousGesture(DragGesture().updating($drag){v,s,_ in
                    if magnification==1 && v.translation.height>abs(v.translation.width){s=v.translation.height}
                }.onEnded{v in if magnification==1 && v.translation.height>70 && v.translation.height>abs(v.translation.width) {showing=false}})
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
            Text(label).font(.system(size:15)).foregroundColor(Color(uiColor:.secondaryLabel))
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
                    .font(.system(size:DGLayout.largeName,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.7)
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
    private func postDate(_ sent:Int)->String {
        let c=Calendar.current.dateComponents([.day,.month],from:Date(timeIntervalSince1970:Double(sent)))
        return String(format:"%02d.%02d",c.day ?? 0,c.month ?? 0)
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
                                    if let post=messages?.last {Text(postDate(post.sent)).font(.footnote).foregroundStyle(.secondary)}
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
    private var phoneField:some View {
        Button {info=true} label:{field("мобильный",displayPhone(person.number)).allowsHitTesting(false)}.buttonStyle(.plain)
            .sheet(isPresented:$info){IdentityDetails(person:person)}
    }
    private var usernameField:some View {
        HStack {
            if let handle=person.handle,!handle.isEmpty {
                Button {handleInfo=true} label:{
                    field(person.uniqueHandle==true ? "уникальное имя пользователя":"имя пользователя","@"+handle)
                        .foregroundColor(DGLayout.blue).allowsHitTesting(false)
                }.buttonStyle(.plain)
                .sheet(isPresented:$handleInfo){IdentityDetails(person:person,username:handle)}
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
                        Text("о себе").font(.system(size:15)).foregroundStyle(.secondary)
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
            #if targetEnvironment(simulator)
            .onAppear{
                if ProcessInfo.processInfo.arguments.contains("-DwelSamplenumber"){info=true}
            }
            #endif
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
        }.tint(DGLayout.blue).disabled(busy).navigationTitle("DwelGram Premium").navigationBarTitleDisplayMode(.inline)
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

@available(iOS 16.0,*)
struct IdentityDetails:View {
    let person:DwelProfile
    var username:String?=nil
    @Environment(\.dismiss) private var dismiss
    @State private var copied=""
    private var unique:Bool {username==nil ? person.number.hasPrefix("+888"):person.uniqueHandle==true}
    private var value:String {username.map{"@"+$0} ?? person.number}
    private var title:String {
        if username != nil {return unique ? "Уникальное имя пользователя":"Имя пользователя"}
        return unique ? "Уникальный номер":"Номер DwelGram"
    }
    private func copy(_ text:String){
        UIPasteboard.general.string=text
        copied=text
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    var body:some View {
        ScrollView {
            VStack(spacing:12){
                if unique {
                    Gram.icon(85).frame(width:105,height:105)
                        .background {StarScene(avatarOnly:true).frame(width:368,height:175).allowsHitTesting(false)}
                        .accessibilityHidden(true)
                } else {
                    DwelMotion(name:username==nil ? "IntroPhone":"anim_collectible_username")
                        .frame(width:105,height:105).accessibilityHidden(true)
                }
                Text(username==nil ? displayPhone(value):value).font(.system(size:28,weight:.bold)).lineLimit(1).minimumScaleFactor(0.7)
                Text(title).font(.headline)
                if username==nil && unique {
                    Text("Этот номер выпущен в DwelGram и используется только здесь.")
                        .font(.subheadline).foregroundStyle(.secondary)
                } else if unique {
                    Text("Имя назначено разработчиком DwelGram.").font(.subheadline).foregroundStyle(.secondary)
                }
                DGCard {
                    if username==nil && person.number=="+888888" {
                        HStack{
                            Text("Оценка в DwelGram")
                            Spacer()
                            Gram.icon(18)
                            Text("8 493").fontWeight(.medium)
                        }.padding(.horizontal,16).frame(minHeight:52)
                        Divider().padding(.horizontal,16)
                    }
                    if let id=person.uid {
                        Button {copy(String(id))} label:{
                            HStack {
                                Text("ID")
                                Spacer()
                                Text(String(id)).foregroundStyle(.secondary)
                                Image(systemName:copied==String(id) ? "checkmark":"doc.on.doc").foregroundColor(DGLayout.blue)
                            }.padding(.horizontal,16).frame(minHeight:52).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
                HStack {
                    Button {copy(value)} label:{
                        Label(copied==value ? "Скопировано":"Скопировать",systemImage:copied==value ? "checkmark":"doc.on.doc")
                            .font(.headline).frame(maxWidth:.infinity,minHeight:50).foregroundStyle(.white).background(DGLayout.blue,in:Capsule())
                    }.buttonStyle(DGPressStyle())
                    ShareLink(item:value){DGIcon("NavShare",26).frame(width:50,height:50).floatingCapsule()}
                }
            }.multilineTextAlignment(.center).padding(20)
        }.background(DGLayout.gray)
            .overlay(alignment:.topLeading){GlassControl(system:"xmark",label:"Закрыть"){dismiss()}.padding(16)}
            .presentationDetents([.height(username==nil && person.number=="+888888" ? 465:415),.large])
            .dgSheet()
    }
}
