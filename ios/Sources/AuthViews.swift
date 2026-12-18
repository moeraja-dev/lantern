import SwiftUI

struct AuthFlow: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        ZStack {
            switch app.route {
            case .welcome: WelcomeView().transition(.opacity)
            case .role: RoleView().transition(slide)
            case .signUp: SignUpView().transition(slide)
            case .login: LoginView().transition(slide)
            case .twoFactor: TwoFactorView().transition(slide)
            case .forgot: ForgotView().transition(slide)
            case .forgotSent: ForgotSentView().transition(slide)
            case .reset: ResetView().transition(slide)
            }
        }
    }

    private var slide: AnyTransition {
        .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal: .move(edge: .leading).combined(with: .opacity))
    }
}

struct AuthPage<Content: View>: View {
    let title: String
    var subtitle: String = ""
    var back: AuthRoute? = nil
    @ViewBuilder let content: () -> Content
    @EnvironmentObject var app: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    if let back {
                        Button { app.go(back) } label: {
                            Image(systemName: "chevron.left")
                                .font(.ln(18, .bold))
                                .foregroundColor(Brand.ink)
                                .frame(width: 44, height: 44)
                                .background(Brand.card, in: Circle())
                        }
                    }
                    Spacer()
                    LanternMark().frame(width: 34)
                }
                Text(title)
                    .font(.ln(34, .heavy, rounded: true))
                    .foregroundColor(Brand.ink)
                    .padding(.top, 8)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.ln(16)).foregroundColor(Brand.muted)
                }
                content()
            }
            .padding(24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Brand.paper.ignoresSafeArea())
    }
}

struct WelcomeView: View {
    @EnvironmentObject var app: AppState
    @State private var appear = false
    @State private var showHelp = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [Brand.spruceLight, Brand.spruce, Brand.spruceDeep],
                           startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            Circle().fill(Brand.ember.opacity(0.25)).frame(width: 420).blur(radius: 90).offset(y: -120)
            VStack(spacing: 22) {
                Spacer()
                LanternMark(light: true, flicker: true)
                    .frame(width: 150)
                    .scaleEffect(appear ? 1 : 0.6)
                    .opacity(appear ? 1 : 0)
                Text("Lantern")
                    .font(.ln(52, .heavy, rounded: true))
                    .foregroundColor(Brand.cream)
                Text("Pay when there's no signal.\nIt settles when you're back online.")
                    .font(.ln(18, .medium))
                    .multilineTextAlignment(.center)
                    .foregroundColor(Brand.fog)
                Spacer()
                VStack(spacing: 12) {
                    PrimaryButton(title: "Get started") { app.go(.role) }
                    Button("I already have an account") { app.go(.login) }
                        .font(.ln(16, .semibold))
                        .foregroundColor(Brand.cream)
                        .frame(height: 48)
                    Button { showHelp = true } label: {
                        Label("Need help? Ask the assistant", systemImage: "bubble.left.and.text.bubble.right.fill")
                            .font(.ln(15, .semibold))
                            .foregroundColor(Brand.fog)
                    }
                }
                .offset(y: appear ? 0 : 60)
                .opacity(appear ? 1 : 0)
            }
            .padding(24)
        }
        .onAppear { withAnimation(.spring(response: 0.9, dampingFraction: 0.7).delay(0.1)) { appear = true } }
        .sheet(isPresented: $showHelp) { ChatView() }
    }
}

struct RoleView: View {
    @EnvironmentObject var app: AppState
    @State private var picked: Role? = nil

    var body: some View {
        AuthPage(title: "How will you use Lantern?", subtitle: "You can change this later.", back: .welcome) {
            VStack(spacing: 12) {
                ForEach(Role.allCases, id: \.self) { role in
                    Button {
                        Haptics.tap()
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { picked = role }
                    } label: {
                        HStack(spacing: 16) {
                            Image(systemName: role.icon)
                                .font(.ln(22, .bold))
                                .foregroundColor(picked == role ? Brand.paper : Brand.spruce)
                                .frame(width: 54, height: 54)
                                .background(picked == role ? Brand.ember : Brand.mint,
                                            in: RoundedRectangle(cornerRadius: 16))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(role.title).font(.ln(18, .bold)).foregroundColor(Brand.ink)
                                Text(role.detail).font(.ln(14)).foregroundColor(Brand.muted)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer()
                            Image(systemName: picked == role ? "checkmark.circle.fill" : "circle")
                                .font(.ln(24))
                                .foregroundColor(picked == role ? Brand.ember : Brand.line)
                        }
                        .padding(16)
                        .background(Brand.card, in: RoundedRectangle(cornerRadius: 22))
                        .overlay(RoundedRectangle(cornerRadius: 22)
                            .stroke(picked == role ? Brand.ember : Color.clear, lineWidth: 2))
                        .scaleEffect(picked == role ? 1.02 : 1)
                    }
                    .buttonStyle(PressScale())
                }
            }
            PrimaryButton(title: "Continue") {
                app.pendingRole = picked ?? .both
                app.go(.signUp)
            }
            .opacity(picked == nil ? 0.4 : 1)
            .disabled(picked == nil)
            .padding(.top, 8)
        }
    }
}

struct SignUpView: View {
    @EnvironmentObject var app: AppState
    @State private var name = ""
    @State private var email = ""
    @State private var phone = ""
    @State private var shop = ""
    @State private var password = ""
    @State private var confirm = ""
    @State private var error = ""

    var body: some View {
        AuthPage(title: "Create your account", subtitle: "Takes 30 seconds.", back: .role) {
            Field(label: "Your name", text: $name)
            Field(label: "Email", text: $email, keyboard: .emailAddress)
            Field(label: "Phone", text: $phone, keyboard: .phonePad)
            if app.pendingRole.canSell {
                Field(label: "Shop or stall name", text: $shop)
            }
            Field(label: "Password (8+ characters)", text: $password, secure: true)
            Field(label: "Confirm password", text: $confirm, secure: true)
            if !error.isEmpty {
                Text(error).font(.ln(14, .semibold)).foregroundColor(Brand.ember)
            }
            PrimaryButton(title: "Create account") {
                if name.isEmpty || !email.contains("@") { error = "Add your name and a valid email."; Haptics.warn(); return }
                if password.count < 8 { error = "Password needs at least 8 characters."; Haptics.warn(); return }
                if password != confirm { error = "Passwords don't match."; Haptics.warn(); return }
                app.signUp(name: name, email: email, phone: phone, password: password, shop: shop)
            }
            DemoNote(text: "Test version: your account is saved on this phone only.")
        }
    }
}

struct LoginView: View {
    @EnvironmentObject var app: AppState
    @State private var email = ""
    @State private var password = ""
    @State private var error = ""
    @State private var shake: CGFloat = 0

    var body: some View {
        AuthPage(title: "Welcome back", back: .welcome) {
            Field(label: "Email", text: $email, keyboard: .emailAddress)
            Field(label: "Password", text: $password, secure: true)
            if !error.isEmpty {
                Text(error).font(.ln(14, .semibold)).foregroundColor(Brand.ember)
            }
            PrimaryButton(title: "Log in") {
                if app.checkLogin(email: email, password: password) {
                    app.sendTwoFactor()
                } else {
                    error = "Email or password is wrong."
                    Haptics.warn()
                    withAnimation(.default) { shake += 1 }
                }
            }
            .modifier(Shake(amount: shake))
            HStack {
                Button("Forgot password?") { app.go(.forgot) }
                Spacer()
                Button("Create account") { app.go(.role) }
            }
            .font(.ln(15, .semibold))
            .foregroundColor(Brand.strong)
        }
        .onAppear { email = app.account?.email ?? "" }
    }
}

struct Shake: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 10 * sin(amount * .pi * 4), y: 0))
    }
}

struct TwoFactorView: View {
    @EnvironmentObject var app: AppState
    @State private var code = ""
    @State private var error = ""
    @FocusState private var focused: Bool

    var body: some View {
        AuthPage(title: "Check your email",
                 subtitle: "We sent a 6-digit code to \(app.account?.email ?? "your email").",
                 back: .login) {
            ZStack {
                TextField("", text: $code)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .focused($focused)
                    .opacity(0.01)
                    .onChange(of: code) { v in
                        code = String(v.filter(\.isNumber).prefix(6))
                        if code.count == 6 { verify() }
                    }
                HStack(spacing: 10) {
                    ForEach(0..<6, id: \.self) { i in
                        let chars = Array(code)
                        Text(i < chars.count ? String(chars[i]) : "")
                            .font(.ln(28, .bold, rounded: true))
                            .frame(maxWidth: .infinity, minHeight: 64)
                            .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
                            .overlay(RoundedRectangle(cornerRadius: 16)
                                .stroke(i == chars.count ? Brand.ember : Brand.line, lineWidth: 2))
                            .scaleEffect(i < chars.count ? 1 : 0.96)
                            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: code)
                    }
                }
                .onTapGesture { focused = true }
            }
            if !error.isEmpty {
                Text(error).font(.ln(14, .semibold)).foregroundColor(Brand.ember)
            }
            DemoNote(text: "Test version code: \(app.twoFactorCode)")
            Button("Send a new code") { app.sendTwoFactor(); code = "" }
                .font(.ln(15, .semibold))
                .foregroundColor(Brand.strong)
        }
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { focused = true } }
    }

    private func verify() {
        if code == app.twoFactorCode {
            Haptics.success()
            app.finishAuth()
        } else {
            Haptics.warn()
            error = "That code isn't right."
            code = ""
        }
    }
}

struct ForgotView: View {
    @EnvironmentObject var app: AppState
    @State private var email = ""

    var body: some View {
        AuthPage(title: "Reset your password",
                 subtitle: "Enter your email and we'll send you a reset link.",
                 back: .login) {
            Field(label: "Email", text: $email, keyboard: .emailAddress)
            PrimaryButton(title: "Send reset link") {
                app.resetEmail = email
                app.go(.forgotSent)
            }
        }
    }
}

struct ForgotSentView: View {
    @EnvironmentObject var app: AppState
    @State private var pop = false

    var body: some View {
        AuthPage(title: "Check your inbox", back: .forgot) {
            Image(systemName: "envelope.open.fill")
                .font(.ln(64))
                .foregroundColor(Brand.ember)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .scaleEffect(pop ? 1 : 0.4)
                .onAppear { withAnimation(.spring(response: 0.5, dampingFraction: 0.5)) { pop = true } }
            Text("If an account exists for \(app.resetEmail), a reset link is on its way. It works for 30 minutes.")
                .font(.ln(16)).foregroundColor(Brand.muted)
            DemoNote(text: "Test version: no email is sent. Tap below.")
            PrimaryButton(title: "Open the reset link", color: Brand.spruce, textColor: Brand.cream) { app.go(.reset) }
        }
    }
}

struct ResetView: View {
    @EnvironmentObject var app: AppState
    @State private var password = ""
    @State private var confirm = ""
    @State private var error = ""

    var body: some View {
        AuthPage(title: "Choose a new password", back: .login) {
            Field(label: "New password (8+ characters)", text: $password, secure: true)
            Field(label: "Confirm new password", text: $confirm, secure: true)
            if !error.isEmpty {
                Text(error).font(.ln(14, .semibold)).foregroundColor(Brand.ember)
            }
            PrimaryButton(title: "Save new password") {
                if password.count < 8 { error = "Needs at least 8 characters."; return }
                if password != confirm { error = "Passwords don't match."; return }
                Haptics.success()
                app.resetPassword(password)
            }
        }
    }
}
