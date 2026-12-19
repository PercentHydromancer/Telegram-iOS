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
    @Binding var registering: Bool
    @Binding var prefix: String
    @Binding var number: String
    @Binding var password: String
    @Binding var confirmation: String
    @Binding var error: String
    let lookup: (String) async throws -> Bool
    let issue: (String) async throws -> [String:String]
    let submit: (String,String,String) -> Void
    @State private var showBot = false
    @State private var reservation = [String:String]()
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
        password = ""
        confirmation = ""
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
                    TextField("Номер", text: $digits)
                        .keyboardType(.numberPad)
                        .onChange(of: digits) { raw in
                            var value = raw.filter { $0.isASCII && $0.isNumber }
                            if let code = prefixes.first(where: { value.count == $0.count + 7 && value.hasPrefix($0.dropFirst()) }) {
                                prefix = code
                                value = String(value.suffix(8))
                            }
                            digits = String(value.prefix(8))
                        }
            }.padding(.horizontal, 12).frame(height: 56)
        }
        .font(.system(size: 20))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(uiColor: .separator), lineWidth: 0.6))
    }

    private var credentials: some View {
        VStack(spacing: 0) {
            SecureField("Пароль DwelGram", text: $password)
                .textContentType(registering ? .newPassword : .password)
                .padding(.horizontal).frame(height: 56)
            if registering {
                Divider()
                SecureField("Повтори пароль", text: $confirmation).textContentType(.newPassword)
                    .padding(.horizontal).frame(height: 56)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(uiColor: .separator), lineWidth: 0.6))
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
                        Text(page == 1 ? "Ваш номер" : (registering ? "Регистрация" : "Введите пароль"))
                            .font(.system(size: 28, weight: .bold))
                        Text(page == 1 ? "Введите номер, который выдал бот DwelGram." : (registering ? "Укажите имя и придумайте пароль от 12 до 128 символов." : "Пароль DwelGram для " + number))
                            .multilineTextAlignment(.center).frame(maxWidth: 290)
                        if page == 1 {
                            phone.padding(.top, 12)
                            Button("Открыть бота DwelGram") { showBot = true }
                                .sheet(isPresented: $showBot) {
                                    NumberBot(issue: issue) { code, result in
                                        reservation = result
                                        prefix = code
                                        digits = String((result["number"] ?? "").suffix(8))
                                        error = ""
                                        showBot = false
                                    }
                                }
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
                                          let image = UIImage(data: bytes), !Task.isCancelled else { return }
                                    let format = UIGraphicsImageRendererFormat()
                                    format.scale = 1
                                    let size = CGSize(width: 320,height: 320)
                                    let scale = 320 / min(image.size.width,image.size.height)
                                    let w = image.size.width * scale
                                    let h = image.size.height * scale
                                    avatar = UIGraphicsImageRenderer(size: size,format: format).image { _ in
                                        image.draw(in: CGRect(x:(320-w)/2,y:(320-h)/2,width:w,height:h))
                                    }.jpegData(compressionQuality: 0.8)
                                }
                                TextField("Имя",text: $name).textFieldStyle(.roundedBorder)
                            }
                            credentials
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
                                let exists = try await lookup(number)
                                guard exists || reservation["number"] == number else {
                                    error = "Получите номер у бота на этом устройстве."
                                    return
                                }
                                registering = !exists
                                go(2)
                            } catch { self.error = error.localizedDescription }
                        }
                    } else { submit(name.trimmingCharacters(in: .whitespacesAndNewlines),avatar?.base64EncodedString() ?? "",reservation["proof"] ?? "") }
                } label: {
                    Text(page == 1 ? "Продолжить" : (registering ? "Зарегистрироваться" : "Войти"))
                        .font(.headline).frame(maxWidth: 382).frame(height: 50)
                }
                .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                .disabled(page == 1 ? digits.count != 8 :
                    (password.count < 12 || password.count > 128 || (registering && (password != confirmation || name.count > 64 || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))))
                .padding(.horizontal,24).padding(.bottom,14)
            }.disabled(checking).overlay { if checking { ProgressView() } }
        }
    }
}
