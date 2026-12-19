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
    @State private var username=""
    @State private var ticket=""
    @State private var registering=false
    @State private var checking = false
    @State private var name = ""
    @State private var photo: PhotosPickerItem?
    @State private var avatar: Data?
    @State private var page = ProcessInfo.processInfo.arguments.contains("-DwelPhonePreview") ? 1 : 0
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

    private func go(_ step: Int) {

        error = ""
        withAnimation(.easeInOut(duration: 0.23)) { page = step }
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
                    Button(title(code) + "  " + code) { prefix = code }
                }
            }
            Divider()
            HStack(spacing: 15) {
                Text(prefix).frame(width: 56)
                Divider().frame(height: 28)
                    TextField("Номер",text:Binding(get:{groupedDigits(digits)},set:{raw in
                            var value = raw.filter { $0.isASCII && $0.isNumber }
                            if raw.hasPrefix("+") && value=="888888" {prefix="+888";value="888"}
                            else if let code = prefixes.first(where: { value.count == $0.count + 7 && value.hasPrefix($0.dropFirst()) }) {
                                prefix = code
                                value = String(value.suffix(8))
                            }
                            digits = String(value.prefix(8))
                        })).keyboardType(.numberPad)
            }.padding(.horizontal, 12).frame(height: 56)
        }
        .font(.system(size: 20))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(uiColor: .separator), lineWidth: 0.6))
    }

    @ViewBuilder private var telegram:some View {
        if let url=URL(string:"https://t.me/"+username),!username.isEmpty {
            Link("Открыть бота в Telegram",destination:url)
        } else {Text("Бот пока не подключён").foregroundStyle(.secondary)}
    }
    var body: some View {
        if page == 0 {
            WelcomeTour { go(1) }.ignoresSafeArea()
        } else {
            VStack {
                HStack {
                    Button { go(page - 1) } label: { Label("Назад", systemImage: "chevron.left") }
                    Spacer()
                    Text("DwelGram").font(.subheadline.bold()).foregroundStyle(.secondary)
                }.padding(.horizontal)
                ScrollView {
                    VStack(spacing: 18) {
                        DwelMotion(name: page == 1 ? "IntroPhone" : "IntroPassword")
                            .id(page).frame(width: 100, height: 100).clipped()
                        Text(page == 1 ? "Ваш номер" : (registering ? "Регистрация" : "Подтвердите вход"))
                            .font(.system(size: 28, weight: .bold))
                        Text(page == 1 ? "Введите номер, который выдал бот DwelGram." : (registering ? "Укажите имя, при желании добавьте фото и подтвердите вход в боте Telegram." : "Подтвердите вход в боте Telegram для " + displayPhone(number)))
                            .multilineTextAlignment(.center).frame(maxWidth: 290)
                        if page == 1 {
                            phone.padding(.top, 12)
                            telegram
                        } else {
                            if registering {
                                PhotosPicker(selection: $photo, matching: .images) {
                                    if let avatar, let image = UIImage(data: avatar) {
                                        Image(uiImage: image).resizable().scaledToFill().frame(width: 84,height: 84).clipShape(Circle())
                                    } else {
                                        Label("Добавить фото", systemImage: "camera.fill")
                                    }
                                }.task(id: photo) {
                                    guard let photo else { return }
                                    guard let bytes = try? await photo.loadTransferable(type: Data.self),
                                          !Task.isCancelled else {return}
                                    let photoData=await Task.detached(priority:.userInitiated,operation:{avatarJPEG(bytes)}).value
                                    if !Task.isCancelled {avatar=photoData}
                                }
                                TextField("Имя",text: $name).textFieldStyle(.roundedBorder)
                            }
                            telegram
                            Text("Тестовый сервер. При перезапуске данные могут исчезнуть.").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        }
                    }.frame(maxWidth: 382).padding(.horizontal,24).padding(.top,34).frame(maxWidth: .infinity)
                }.scrollDismissesKeyboard(.interactively)
                Button {
                    if page == 1 {
                        number = prefix + digits
                        checking = true
                        Task { @MainActor in
                            defer { checking = false }
                            do {
                                let data=try await api("approve",["number":number])
                                let result=try JSONDecoder().decode([String:String].self,from:data)
                                ticket=result["ticket"] ?? ""
                                registering=result["fresh"]=="1"
                                go(2)
                            } catch { self.error = error.localizedDescription }
                        }
                    } else { submit(name.trimmingCharacters(in: .whitespacesAndNewlines),avatar?.base64EncodedString() ?? "",ticket) }
                } label: {
                    Text(page == 1 ? "Продолжить" : (registering ? "Зарегистрироваться" : "Войти"))
                        .font(.headline).frame(maxWidth: 382).frame(height: 50)
                }
                .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                .disabled(page==1 ? (digits.count != 8 && !(prefix=="+888" && digits=="888")) : (registering && (name.count>64 || name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)))
                .padding(.horizontal,24).padding(.bottom,14)
            }.task {
                if let data=try? await api("telegram/status",nil),let info=try? JSONDecoder().decode([String:String].self,from:data){username=info["username"] ?? ""}
            }.disabled(checking).overlay { if checking { ProgressView() } }
        }
    }
}
