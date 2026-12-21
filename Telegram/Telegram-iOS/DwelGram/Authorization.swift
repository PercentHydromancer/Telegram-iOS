import PhotosUI
import SwiftUI
import UIKit
#if !DWEL_IPA
import RMIntro
#endif

@available(iOS 16.0, *)
struct WelcomeTour: UIViewControllerRepresentable {
    let next: () -> Void

    func makeUIViewController(context: Context) -> RMIntroViewController {
        let controller = RMIntroViewController(dwelGram: true)!
        controller.defaultFrame = UIScreen.main.bounds
        controller.pageAccessibilityLabel = "Страницы знакомства с DwelGram"
        let button = UIButton(type: .system)
        button.backgroundColor = .systemBlue
        button.setTitleColor(.white, for: .normal)
        button.setTitle("Начать общение", for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        button.layer.cornerRadius = 25
        button.addAction(UIAction { _ in next() }, for: .touchUpInside)
        controller.createStartButton = { _ in button }
        controller.startMessaging = next
        return controller
    }

    func updateUIViewController(_ controller: RMIntroViewController, context: Context) {}
    static func dismantleUIViewController(_ controller: RMIntroViewController, coordinator: ()) {
        controller.stopTimer()
    }
}

@available(iOS 16.0, *)
struct AuthorizationFlow: View {
    @Binding var prefix:String
    @Binding var number:String
    @Binding var error:String
    let api:DwelAPI
    let submit:(String,String,String)->Void
    @State private var username="DwelGarmAuthBot"
    @State private var botHint=""
    @State private var requestBegan=Date.distantPast
    @State private var ticket=""
    @State private var code=""
    @State private var legacy=false
    @State private var resendAt=Date.distantPast
    @FocusState private var focused:Bool
    @State private var registering=false
    @State private var checking = false
    @State private var name = ""
    @State private var photo: PhotosPickerItem?
    @State private var avatar: Data?
    @State private var page = ProcessInfo.processInfo.arguments.contains("-DwelCodePreview") ? 2 : (ProcessInfo.processInfo.arguments.contains("-DwelPhonePreview") ? 1 : 0)
    @State private var digits = ""
    @State private var choosing = false
    private let prefixes = ["+7", "+380", "+888"]
    private func title(_ code: String) -> String {
        switch code {
        case "+888": return "Анонимный номер"
        case "+380": return "🇺🇦  Украина"
        default: return "🇷🇺  Россия"
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("dwelMotion") private var motion=true
    private func go(_ step: Int) {

        error = ""
        withAnimation(reduce || !motion ? nil:.easeInOut(duration: 0.23)) { page = step }
    }

    private var phone: some View {
        VStack(spacing: 0) {
            Button { choosing = true } label: {
                HStack {
                    Text(title(prefix))
                    Spacer()
                    Image(systemName: "chevron.right").font(.body)
                }.padding(.horizontal, 16).frame(height: 56)
            }
            .confirmationDialog("Префикс DwelGram", isPresented: $choosing, titleVisibility: .visible) {
                ForEach(prefixes, id: \.self) { code in
                    Button(title(code) + "  " + code) { prefix = code; digits="" }
                }
            }
            Divider()
            HStack(spacing: 15) {
                Text(prefix).frame(width: 56).monospacedDigit()
                Divider().frame(height: 28)
                    TextField("Номер",text:Binding(get:{groupedDigits(digits)},set:{raw in
                            var value = raw.filter { $0.isASCII && $0.isNumber }
                            if raw.hasPrefix("+") && value.hasPrefix("888") {prefix="+888";value=String(value.dropFirst(3))}
                            else if let code = prefixes.first(where: { value.count == $0.count + 7 && value.hasPrefix($0.dropFirst()) }) {
                                prefix = code
                                value = String(value.suffix(8))
                            }
                            digits = String(value.prefix(8))
                        })).keyboardType(.numberPad).monospacedDigit().accessibilityLabel("Номер DwelGram")
            }.padding(.horizontal, 16).frame(height: 56)
        }
        .font(.system(size: 20))
        .background(DGLayout.gray,in:RoundedRectangle(cornerRadius:26,style:.continuous))
    }

    @ViewBuilder private var telegram:some View {
        if let url=URL(string:"https://t.me/"+username+"?start=dwelgram") {
            Link("@"+username,destination:url).accessibilityLabel("Открыть бота DwelGram в Telegram")
        }
        if !botHint.isEmpty {Text(botHint).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)}
    }

    private func readBot() async {
        for attempt in 0..<3 {
            if Task.isCancelled {return}
            do {
                let data=try await api("telegram/status",nil)
                let info=try JSONDecoder().decode([String:String].self,from:data)
                if let name=info["username"],name.range(of:"^[A-Za-z0-9_]{5,32}$",options:.regularExpression) != nil {
                    username=name
                    botHint=""
                    return
                }
                botHint="Сервер пока не подтвердил подключение бота."
            } catch {
                if Task.isCancelled {return}
                botHint="Сервер запускается или недоступен. Проверяем ещё раз…"
            }
            if attempt<2 {try? await Task.sleep(nanoseconds:4_000_000_000)}
        }
        if !Task.isCancelled {botHint="Не удалось проверить подключение. Попробуйте позже."}
    }
    private var instructions:String {
        if page==1 {return "Введите номер, полученный в боте DwelGram."}
        if page==2 {return "Введите шестизначный код из сообщения бота DwelGram в Telegram."}
        if legacy {return "Подтвердите вход в боте DwelGram для "+displayPhone(number)}
        return "Укажите имя и, если хотите, добавьте фотографию."
    }

    private func requestCode() {
        guard !checking else {return}
        number=prefix+digits
        requestBegan=Date()
        checking=true
        error=""
        Task { @MainActor in
            defer {checking=false}
            do {
                let data=try await api("approve",["number":number])
                let result=try JSONDecoder().decode([String:String].self,from:data)
                guard let value=result["ticket"] else {throw URLError(.cannotParseResponse)}
                ticket=value
                registering=result["fresh"]=="1"
                legacy=result["mode"] != "code"
                code=""
                resendAt=Date().addingTimeInterval(60)
                go(legacy ? 3:2)
                focused = !legacy
            } catch {self.error=error.localizedDescription}
        }
    }

    private func checkCode(_ value:String) {
        guard value.count==6,!checking,page==2 else{return}
        requestBegan=Date()
        checking=true
        error=""
        Task { @MainActor in
            do {
                let data=try await api("code",["number":number,"ticket":ticket,"code":value])
                let result=try JSONDecoder().decode([String:String].self,from:data)
                guard let verified=result["ticket"] else {throw URLError(.cannotParseResponse)}
                ticket=verified
                checking=false
                focused=false
                code=""
                if result["fresh"]=="1" {registering=true;go(3)}
                else {submit("","",verified)}
            } catch {
                checking=false
                self.error=error.localizedDescription
                code=""
                focused=true
            }
        }
    }

    private var codeInput:some View {
        VStack(spacing:18) {
            ZStack {
                HStack(spacing:7) {
                    ForEach(0..<6,id:\.self) { i in
                        Text(i<code.count ? String(code.dropFirst(i).prefix(1)):"")
                            .font(.system(size:25,weight:.medium).monospacedDigit())
                            .frame(maxWidth:44,minHeight:54)
                            .background(DGLayout.gray,in:RoundedRectangle(cornerRadius:13))
                            .overlay(RoundedRectangle(cornerRadius:13).stroke(code.count==i ? DGLayout.blue:Color.clear,lineWidth:2))
                            .animation(reduce || !motion ? nil:.easeOut(duration:0.12),value:code.count)
                    }
                }.accessibilityHidden(true)
                TextField("",text:Binding(get:{code},set:{raw in
                    let value=String(raw.filter{$0.isASCII && $0.isNumber}.prefix(6))
                    code=value
                    checkCode(value)
                })).accessibilityLabel("Код входа DwelGram").textContentType(.oneTimeCode)
                    .keyboardType(.numberPad).focused($focused)
                    .foregroundColor(.clear).tint(.clear).frame(height:54)
            }.frame(maxWidth:300).contentShape(Rectangle()).onTapGesture{focused=true}
            TimelineView(.periodic(from:.now,by:1)) { context in
                let seconds=Int(ceil(resendAt.timeIntervalSince(context.date)))
                if seconds>0 {
                    Text("Повторная отправка через "+String(seconds)+" с").monospacedDigit().font(.footnote).foregroundStyle(.secondary)
                } else {Button("Отправить код ещё раз"){requestCode()}}
            }
        }.onAppear{focused=true}
    }

    private var canContinue:Bool {
        if page==1 {return validDwelPhone(prefix+digits)}
        return !registering || (name.count<=64 && !name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
    }

    var body:some View {
        if page==0 {WelcomeTour {go(1)}.ignoresSafeArea()}
        else {
            VStack {
                HStack {
                    GlassControl(system:"chevron.left",label:"Назад"){
                        focused=false
                        code=""
                        ticket=""
                        go(page==1 ? 0:1)
                    }
                    Spacer()
                }.padding(.horizontal,16).frame(height:52)
                ScrollView {
                    VStack(spacing:18){
                        DwelMotion(name:page==1 ? "IntroPhone":"IntroPassword")
                            .id(page).frame(width:96,height:96).clipped().transition(.scale(scale:0.89).combined(with:.opacity))
                        Text(page==1 ? "Ваш номер":page==2 ? displayPhone(number):registering ? "Ваше имя":"Вход")
                            .font(.system(size:28,weight:.bold))
                        Text(instructions).multilineTextAlignment(.center).frame(maxWidth:300)
                        if page==1 {
                            phone.padding(.top,12)
                            telegram
                        } else if page==2 {codeInput}
                        else {
                            if registering {
                                PhotosPicker(selection: $photo, matching: .images) {
                                    if let avatar, let image = UIImage(data: avatar) {
                                        Image(uiImage: image).resizable().scaledToFill().frame(width: 84,height: 84).clipShape(Circle())
                                    } else {
                                        VStack(spacing:8) {
                                            DGIcon("SetAvatar",40).frame(width:84,height:84).background(DGLayout.blue.opacity(0.10),in:Circle())
                                            Text("Добавить фото")
                                        }
                                    }
                                }.task(id: photo) {
                                    guard let photo else { return }
                                    guard let bytes = try? await photo.loadTransferable(type: Data.self),
                                          !Task.isCancelled else {return}
                                    let photoData=await Task.detached(priority:.userInitiated,operation:{avatarJPEG(bytes)}).value
                                    if !Task.isCancelled {avatar=photoData}
                                }
                                TextField("Имя",text:$name).padding(.horizontal,16).frame(height:52).background(DGLayout.gray,in:RoundedRectangle(cornerRadius:24))
                            }
                            if legacy {telegram}
                        }
                    }.frame(maxWidth: 382).padding(.horizontal,24).padding(.top,34).frame(maxWidth: .infinity)
                }.scrollDismissesKeyboard(.interactively)
                if page != 2 {
                    Button {
                        if page==1 {requestCode()}
                        else {submit(name.trimmingCharacters(in:.whitespacesAndNewlines),avatar?.base64EncodedString() ?? "",ticket)}
                    } label:{
                        Text(page==1 ? "Продолжить":registering ? "Готово":"Войти")
                    }.buttonStyle(DGPrimary()).frame(maxWidth:382)
                        .disabled(!canContinue).padding(.horizontal,24).padding(.bottom,14)
                }
            }.task {
                #if targetEnvironment(simulator)
                if ProcessInfo.processInfo.arguments.contains("-DwelCodePreview") {
                    number="+700000001";page=2;resendAt=Date().addingTimeInterval(60);return
                }
                #endif
                await readBot()
            }.disabled(checking).overlay {
                if checking {
                    TimelineView(.periodic(from:.now,by:1)) { context in
                        VStack(spacing:12){
                            ProgressView()
                            if context.date.timeIntervalSince(requestBegan)>5 {
                                Text("Ждём ответ DwelGram. После простоя серверу нужно время для запуска.")
                                    .font(.subheadline).multilineTextAlignment(.center).frame(maxWidth:245)
                            }
                        }.padding(20).background(.regularMaterial,in:RoundedRectangle(cornerRadius:20))
                    }
                }
            }
        }
    }
}
