import SwiftUI

struct AuthHead: View {
    var body: some View {
        HStack(spacing: 12) {
            Image("Logo").resizable().frame(width: 60, height: 60).clipShape(.rect(cornerRadius: 16)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) { Text("عروض متتفوتش").font(.cairo(24, .black)).foregroundStyle(Color.ink); Text("كل عروض مصر في مكان واحد").font(.cairo(13.5)).foregroundStyle(Color(hex: 0xc2410c)) }
            Spacer(minLength: 0)
        }.padding(.horizontal, 22).padding(.top, 18).padding(.bottom, 22).background { HeaderBG().padding(.top, -160) }.accessibilityElement(children: .combine)
    }
}
/// خانة أرقام من الشمال لليمين. UITextField مباشرة، لأن TextField جوه شاشة عربي كان بيخفي الرقم وقت الكتابة على iOS 27
struct LTRField: UIViewRepresentable {
    @Binding var text: String; @Binding var editing: Bool
    let label: String, hint: String; var keyboard = UIKeyboardType.numberPad, content: UITextContentType? = nil, size: CGFloat = 17, clean: (String) -> String = { $0 }
    func makeCoordinator() -> C { C(self) }
    func makeUIView(context c: Context) -> UITextField {
        let f = UITextField(); f.delegate = c.coordinator; f.addTarget(c.coordinator, action: #selector(C.changed), for: .editingChanged)
        f.font = UIFont(name: "OroodCairo-Bold", size: size) ?? .boldSystemFont(ofSize: size); f.textColor = UIColor(Color.ink); f.tintColor = UIColor(Color(hex: 0xe8501a))
        f.semanticContentAttribute = .forceLeftToRight; f.textAlignment = .left; f.keyboardType = keyboard; f.textContentType = content; f.autocorrectionType = .no; f.spellCheckingType = .no
        f.attributedPlaceholder = NSAttributedString(string: hint, attributes: [.foregroundColor: UIColor(Color.mute)]); f.accessibilityLabel = label
        f.setContentHuggingPriority(.defaultLow, for: .horizontal); f.setContentCompressionResistancePriority(.defaultLow, for: .horizontal); return f
    }
    func updateUIView(_ f: UITextField, context c: Context) {
        c.coordinator.p = self; if f.text != text { f.text = text }
        if editing, !f.isFirstResponder { DispatchQueue.main.async { f.becomeFirstResponder() } }
    }
    func sizeThatFits(_ z: ProposedViewSize, uiView: UITextField, context: Context) -> CGSize? { CGSize(width: z.width ?? 200, height: z.height ?? 44) }
    final class C: NSObject, UITextFieldDelegate {
        var p: LTRField; init(_ p: LTRField) { self.p = p }
        @objc func changed(_ f: UITextField) { let v = p.clean(f.text ?? ""); if f.text != v { f.text = v }; p.text = v }
        func textFieldDidBeginEditing(_ f: UITextField) { DispatchQueue.main.async { self.p.editing = true } }
        func textFieldDidEndEditing(_ f: UITextField) { DispatchQueue.main.async { self.p.editing = false } }
        func textFieldShouldReturn(_ f: UITextField) -> Bool { f.resignFirstResponder(); return true }
    }
}
struct Field: View {
    let label: String, hint: String; @Binding var text: String; var phone = false
    @FocusState private var focus: Bool
    @State private var editing = false
    var body: some View {
        let on = phone ? editing : focus
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.cairo(15, .extra)).accessibilityHidden(true)
            Group {
                if phone { LTRField(text: $text, editing: $editing, label: label, hint: hint, content: .telephoneNumber, clean: Acc.phone) }
                else {
                    TextField("", text: $text, prompt: Text(hint).foregroundStyle(Color.mute)).font(.cairo(17, .bold)).focused($focus).accessibilityLabel(label).textContentType(.name).autocorrectionDisabled().multilineTextAlignment(.leading)
                        .onChange(of: text) { _, n in if n.count > 60 { text = String(n.prefix(60)) } }
                }
            }.padding(.horizontal, 16).frame(height: 54).background(.white, in: .rect(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(on ? Color.brand : Color(hex: 0xe3e6ec), lineWidth: 1.5))
                .contentShape(.rect).onTapGesture { if phone { editing = true } else { focus = true } }
        }
    }
}
struct PinField: View {
    let label: String; @Binding var pin: String; var eye = false; var next: () -> Void = {}
    @State private var show = false
    @FocusState private var focus: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label).font(.cairo(15, .extra)).accessibilityHidden(true); Spacer()
                if eye { Button { show.toggle() } label: { Image(systemName: show ? "eye.slash" : "eye").font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.mute).frame(width: 44, height: 32).contentShape(.rect) }.accessibilityLabel(show ? "إخفاء الرمز" : "إظهار الرمز") }
            }.frame(minHeight: 32)
            ZStack {
                TextField("", text: $pin).keyboardType(.numberPad).focused($focus).foregroundStyle(.clear).tint(.clear).accessibilityLabel(label).accessibilityValue("تم إدخال \(pin.count) من 6")
                    .onChange(of: pin) { _, n in let d = String(Acc.digits(n).prefix(6)); if d != n { pin = d }; if d.count == 6, n.count <= 6 { next() } }
                HStack(spacing: 8) {
                    ForEach(0..<6, id: \.self) { i in
                        let c = Array(pin), on = focus && i == min(c.count, 5)
                        ZStack { RoundedRectangle(cornerRadius: 14).fill(.white); RoundedRectangle(cornerRadius: 14).stroke(on ? Color(hex: 0xe8501a) : Color(hex: 0xe3e6ec), lineWidth: on ? 2 : 1.5); if i < c.count { if show { Text(String(c[i])).font(.cairo(22, .black)) } else { Circle().fill(Color.ink).frame(width: 12, height: 12) } } }
                            .frame(maxWidth: .infinity).frame(height: 54).padding(.trailing, i == 2 ? 6 : 0)
                    }
                }.contentShape(.rect).onTapGesture { focus = true }.accessibilityHidden(true)
            }.environment(\.layoutDirection, .leftToRight)
        }
    }
}
struct BigButton: View {
    let text: String; var busy = false; var color = Color(hex: 0xe8501a); var icon: String? = nil; let act: () -> Void
    var body: some View { Button(action: act) { HStack(spacing: 9) { if busy { ProgressView().tint(.white) } else if let icon { Image(systemName: icon) }; Text(text).font(.cairo(17, .black)) }.foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 54).background(color, in: .rect(cornerRadius: 15)) }.buttonStyle(Press()).disabled(busy) }
}
struct ErrorLine: View { let text: String?; var body: some View { if let text { Text(text).font(.cairo(13.5, .extra)).foregroundStyle(Color(hex: 0xb42318)).frame(maxWidth: .infinity, alignment: .leading).padding(12).background(Color(hex: 0xfdecea), in: .rect(cornerRadius: 12)) } } }

struct AuthView: View {
    enum Page { case login, signup, forgot }
    @Environment(Account.self) private var acc
    @State private var page = Page.login
    @State private var name = ""
    @State private var phone = ""
    @State private var pin = ""
    @State private var again = ""
    @State private var error: String?
    @State private var busy = false
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                AuthHead()
                VStack(alignment: .leading, spacing: 14) {
                    if let p = acc.pending { VerifyView(p: p) { e in error = e } } else { form }
                }.foregroundStyle(Color.ink).padding(.horizontal, 22).padding(.vertical, 16).frame(maxWidth: 520)
            }
        }.scrollDismissesKeyboard(.interactively).background(Color.bg)
        #if DEBUG
        .task { await TypeProbe.run() }
        #endif
    }
    @ViewBuilder private var form: some View {
        Text(page == .login ? "تسجيل الدخول" : page == .signup ? "إنشاء حساب جديد" : "إعادة تعيين رمز PIN").font(.cairo(25, .black)).accessibilityAddTraits(.isHeader)
        if page == .forgot { Text("اكتب رقمك واختر رمزاً جديداً، ثم أكّد الرقم عن طريق تليجرام.").font(.cairo(14, .medium)).foregroundStyle(Color.mute) }
        if page == .signup { Field(label: "الاسم", hint: "الاسم بالكامل", text: $name) }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-oldphone") { OldField(label: "رقم الموبايل", hint: "01xxxxxxxxx", text: $phone, phone: true) } else { Field(label: "رقم الموبايل", hint: "01xxxxxxxxx", text: $phone, phone: true) }
        #else
        Field(label: "رقم الموبايل", hint: "01xxxxxxxxx", text: $phone, phone: true)
        #endif
        PinField(label: page == .login ? "رمز PIN" : page == .signup ? "رمز PIN (6 أرقام)" : "رمز PIN الجديد (6 أرقام)", pin: $pin, eye: true)
        if page != .login { PinField(label: "تأكيد رمز PIN", pin: $again) }
        ErrorLine(text: error)
        BigButton(text: page == .login ? "تسجيل الدخول" : "متابعة", busy: busy) { Task { await go() } }.padding(.top, 4)
        if page == .login {
            link("نسيت رمز PIN؟") { move(.forgot) }
            HStack(spacing: 14) { Rectangle().fill(Color(hex: 0xdfe2e8)).frame(height: 1); Text("ليس لديك حساب؟").font(.cairo(14)).foregroundStyle(Color.mute).fixedSize(); Rectangle().fill(Color(hex: 0xdfe2e8)).frame(height: 1) }
            Button { move(.signup) } label: { HStack(spacing: 9) { Image(systemName: "person.badge.plus").foregroundStyle(Color(hex: 0xe8501a)); Text("تسجيل حساب جديد") }.font(.cairo(18, .black)).frame(maxWidth: .infinity).frame(height: 60).background(.white, in: .rect(cornerRadius: 15)).overlay(RoundedRectangle(cornerRadius: 15).stroke(Color(hex: 0xe8501a), lineWidth: 2)) }.buttonStyle(Press())
        } else { link(page == .signup ? "لديك حساب؟ تسجيل الدخول" : "العودة إلى تسجيل الدخول") { move(.login) } }
    }
    private func link(_ t: String, _ f: @escaping () -> Void) -> some View { Button(action: f) { Text(t).font(.cairo(15, .extra)).foregroundStyle(Color(hex: 0xc2410c)).frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect) }.buttonStyle(.plain) }
    private func move(_ p: Page) { page = p; pin = ""; again = ""; error = nil }
    private func go() async {
        error = nil
        if page == .signup, name.trimmingCharacters(in: .whitespaces).count < 2 { error = "يُرجى كتابة الاسم."; return }
        if !Acc.validPhone(phone) { error = Acc.text(["e": "phone"]); return }
        if pin.count < 6 { error = "يُرجى إدخال رمز PIN المكوّن من 6 أرقام."; return }
        if page != .login, pin != again { error = "رمز PIN غير متطابق."; again = ""; return }
        busy = true; defer { busy = false }
        error = page == .login ? await acc.login(phone, pin) : await acc.start(page == .signup ? "signup" : "reset", phone, pin, name)
        if page == .login { if error != nil { pin = "" } } else if error == nil { pin = ""; again = "" }
    }
}
struct VerifyView: View {
    @Environment(Account.self) private var acc
    @Environment(\.openURL) private var open
    @Environment(\.scenePhase) private var phase
    let p: Pending; let fail: (String) -> Void
    @State private var opened = false
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) { Text("تأكيد رقم الموبايل").font(.cairo(25, .black)).accessibilityAddTraits(.isHeader); Text("يتم تأكيد الرقم \(p.phone) عن طريق تطبيق تليجرام").font(.cairo(14, .medium)).foregroundStyle(Color.mute) }
            VStack(spacing: 0) {
                step(1, "اضغط على زر «فتح تليجرام»"); Divider(); step(2, "اضغط «ابدأ» ثم «مشاركة رقمي»"); Divider()
                step(3, p.kind == "reset" ? "اختر الرقم \(p.pick) عندما يُطلب منك" : "ارجع إلى التطبيق لإتمام التسجيل")
            }.padding(.horizontal, 16).background(.white, in: .rect(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(hex: 0xeef1f5)))
            if p.kind == "reset" { VStack(spacing: 0) { Text("الرقم المطلوب في تليجرام").font(.cairo(13)).foregroundStyle(Color.mute); Text("\(p.pick)").font(.cairo(44, .black)).foregroundStyle(Color(hex: 0xe8501a)) }.frame(maxWidth: .infinity).padding(.vertical, 8).background(.white, in: .rect(cornerRadius: 18)).accessibilityElement(children: .combine) }
            BigButton(text: "فتح تليجرام", color: Color(hex: 0x1b6fa8), icon: "paperplane.fill") { opened = true; open(p.url) }
            HStack(spacing: 10) { ProgressView(); Text("في انتظار التأكيد…").font(.cairo(14.5)).foregroundStyle(Color.mute) }.frame(maxWidth: .infinity).frame(height: 48).background(.white, in: .rect(cornerRadius: 14))
            Button { acc.cancel() } label: { Text("تغيير الرقم").font(.cairo(15, .extra)).foregroundStyle(Color(hex: 0xc2410c)).frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect) }.buttonStyle(.plain)
        }.task(id: phase) { guard phase == .active else { return }; while !Task.isCancelled, acc.pending == p { if let e = await acc.poll() { fail(e); return }; try? await Task.sleep(for: .seconds(2)) } }
    }
    private func step(_ n: Int, _ t: String) -> some View { HStack(spacing: 12) { Text("\(n)").font(.cairo(15, .black)).foregroundStyle(Color(hex: 0xc2410c)).frame(width: 30, height: 30).background(Color(hex: 0xfff0e8), in: .circle); Text(t).font(.cairo(15)); Spacer(minLength: 0) }.padding(.vertical, 12) }
}

struct Block: View {       // شاشة كاملة: صيانة أو تحديث
    let icon: String, title: String, text: String; var button: (String, URL)? = nil
    var body: some View { VStack(spacing: 14) { Image(systemName: icon).font(.system(size: 46)).foregroundStyle(Color(hex: 0xe8501a)); Text(title).font(.cairo(22, .black)); Text(text).font(.cairo(15, .medium)).foregroundStyle(Color.mute).multilineTextAlignment(.center); if let b = button { Link(destination: b.1) { Text(b.0).font(.cairo(16, .black)).foregroundStyle(.white).padding(.horizontal, 30).frame(height: 52).background(Color(hex: 0xe8501a), in: .rect(cornerRadius: 15)) } } }.foregroundStyle(Color.ink).padding(30).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.bg) }
}
struct MessagesSheet: View {
    @Environment(Account.self) private var acc
    let rows: [AccMessage]
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 12) {
            Text("رسالة من الإدارة").font(.cairo(21, .black)).accessibilityAddTraits(.isHeader)
            ForEach(rows) { m in VStack(alignment: .leading, spacing: 4) { Text(m.body).font(.cairo(15.5)).textSelection(.enabled); Text(ago(m.at)).font(.cairo(12, .medium)).foregroundStyle(Color.mute) }.frame(maxWidth: .infinity, alignment: .leading).padding(14).background(.white, in: .rect(cornerRadius: 16)) }
            BigButton(text: "حسناً") { Task { await acc.seen() } }
        }.foregroundStyle(Color.ink).padding(20).padding(.top, 10) }.background(Color.bg)
    }
}

struct AccountView: View {
    @Environment(Account.self) private var acc
    @Environment(AppState.self) private var app
    @State private var edit: Edit?
    @State private var out = false
    enum Edit: String, Identifiable { case name, pin; var id: String { rawValue } }
    var body: some View {
        ScrollView {
            if let u = acc.user {
                VStack(spacing: 14) {
                    HStack(spacing: 14) { Avatar(name: u.name, size: 62); VStack(alignment: .leading, spacing: 2) { Text(u.name).font(.cairo(20, .black)); Text(u.phone).font(.cairo(14, .medium)).foregroundStyle(Color.mute).environment(\.layoutDirection, .leftToRight) }; Spacer(minLength: 0) }.padding(16).background(.white, in: .rect(cornerRadius: 18))
                    if u.admin { NavigationLink(value: Route.admin) { Row(icon: "slider.horizontal.3", title: "لوحة التحكم", sub: "إدارة المستخدمين والتطبيق").group() }.buttonStyle(Press()) }
                    NavigationLink(value: Route.sub) { Row(icon: "bolt", title: "الاشتراك", sub: "التتبع السريع لأسعار منتجاتك").group() }.buttonStyle(Press())
                    Group {
                        Button { edit = .name } label: { Row(icon: "person", title: "تعديل الاسم") }; Divider(); Button { edit = .pin } label: { Row(icon: "lock", title: "تغيير رمز PIN") }
                    }.buttonStyle(.plain).grouped()
                    Group { Button { out = true } label: { Row(icon: "rectangle.portrait.and.arrow.forward", title: "تسجيل الخروج") }}.buttonStyle(.plain).grouped()
                    Text("يتم حفظ منتجاتك وقائمة المشتريات على حسابك، وتعود عند تسجيل الدخول من أي جهاز.").font(.cairo(12.5, .medium)).foregroundStyle(Color.mute)
                }.foregroundStyle(Color.ink).padding(16)
            }
        }.background(Color.bg).navigationTitle("حسابي").navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("هل تريد تسجيل الخروج؟", isPresented: $out, titleVisibility: .visible) { Button("تسجيل الخروج", role: .destructive) { Task { await acc.logout() } }; Button("إلغاء", role: .cancel) {} }
        .sheet(item: $edit) { e in EditSheet(e: e).environment(acc).environment(app).environment(\.layoutDirection, .rightToLeft).presentationDetents(e == .name ? [.height(300)] : [.large]).presentationDragIndicator(.visible) }
    }
}
struct EditSheet: View {
    @Environment(Account.self) private var acc
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    let e: AccountView.Edit
    @State private var name = ""
    @State private var pin = ""
    @State private var new = ""
    @State private var again = ""
    @State private var error: String?
    @State private var busy = false
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 14) {
            Text(e == .name ? "تعديل الاسم" : "تغيير رمز PIN").font(.cairo(22, .black))
            if e == .name { Field(label: "الاسم", hint: "الاسم بالكامل", text: $name) } else {
                PinField(label: "رمز PIN الحالي", pin: $pin, eye: true); PinField(label: "رمز PIN الجديد", pin: $new); PinField(label: "تأكيد رمز PIN الجديد", pin: $again) }
            ErrorLine(text: error)
            BigButton(text: "حفظ", busy: busy) { Task { await go() } }
        }.foregroundStyle(Color.ink).padding(20).padding(.top, 10) }.background(Color.bg).onAppear { name = acc.user?.name ?? "" }
    }
    private func go() async {
        error = nil; var b: J = ["pin": pin]
        if e == .name { b = ["pin": NSNull(), "new_name": name] } else if pin.count < 6 { error = "يُرجى إدخال رمز PIN الحالي."; return }
        if e == .pin { if new.count < 6 { error = "يُرجى إدخال رمز PIN الجديد."; return }; if new != again { error = "رمز PIN غير متطابق."; again = ""; return }; b["new_pin"] = new }
        busy = true; defer { busy = false }
        guard let r = try? await acc.call("change", b) else { error = Acc.offline; return }
        guard r["ok"] as? Bool == true else { error = r["e"] as? String == "bad" ? "رمز PIN الحالي غير صحيح." : Acc.text(r); return }
        dismiss()
        if let u = Account.user(r["user"]) { acc.user = u; Disk.save(u, "user") }; app.say("تم الحفظ")
    }
}

// MARK: قطع مشتركة
struct Avatar: View { let name: String; var size: CGFloat = 42; var body: some View { Text(String(name.prefix(1))).font(.cairo(size * 0.4, .black)).foregroundStyle(Color(hex: 0xc2410c)).frame(width: size, height: size).background(Color(hex: 0xfff0e8), in: .circle).accessibilityHidden(true) } }
struct Row<End: View>: View {
    let icon: String, title: String; var sub = "", red = false; @ViewBuilder var end: End
    var body: some View {
        HStack(spacing: 12) {
            if !icon.isEmpty { Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color(hex: red ? 0xb42318 : 0xc2410c)).frame(width: 36, height: 36).background(Color(hex: red ? 0xfdecea : 0xfff0e8), in: .rect(cornerRadius: 11)) }
            VStack(alignment: .leading, spacing: 0) { Text(title).font(.cairo(15, .extra)).foregroundStyle(red ? Color(hex: 0xb42318) : Color.ink); if !sub.isEmpty { Text(sub).font(.cairo(12, .medium)).foregroundStyle(Color.mute).lineLimit(2) } }.multilineTextAlignment(.leading)
            Spacer(minLength: 6); end
        }.padding(.horizontal, 14).padding(.vertical, 7).frame(minHeight: 56).contentShape(.rect)
    }
}
extension Row where End == AnyView { init(icon: String, title: String, sub: String = "", red: Bool = false) { self.init(icon: icon, title: title, sub: sub, red: red) { AnyView(Image(systemName: "chevron.forward").font(.system(size: 12, weight: .bold)).foregroundStyle(Color(hex: 0x9ca3af))) } } }
extension View {
    func group() -> some View { background(.white, in: .rect(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(hex: 0xeef1f5))) }
    func grouped() -> some View { VStack(spacing: 0) { self }.group() }
}

#if DEBUG
struct OldField: View {
    let label: String, hint: String; @Binding var text: String; var phone = false
    @FocusState private var focus: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.cairo(15, .extra)).accessibilityHidden(true)
            TextField("", text: $text, prompt: phone ? nil : Text(hint).foregroundStyle(Color.mute)).font(.cairo(17, .bold)).focused($focus).accessibilityLabel(label)
                .keyboardType(phone ? .numberPad : .default).textContentType(phone ? .telephoneNumber : .name).autocorrectionDisabled()
                .multilineTextAlignment(.leading).overlay(alignment: .leading) { if phone, text.isEmpty { Text(hint).font(.cairo(17, .bold)).foregroundStyle(Color.mute).allowsHitTesting(false).accessibilityHidden(true) } }.environment(\.layoutDirection, phone ? .leftToRight : .rightToLeft)
                .padding(.horizontal, 16).frame(height: 54).background(.white, in: .rect(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(focus ? Color.brand : Color(hex: 0xe3e6ec), lineWidth: 1.5))
                .contentShape(.rect).onTapGesture { focus = true }
                .onChange(of: text) { _, n in if phone { let p = Acc.phone(n); if p != n { text = p } } else if n.count > 60 { text = String(n.prefix(60)) } }
        }
    }
}
/// بيكتب في الخانة زي الكيبورد، عشان ناخد صورة والخانة مفتوحة
enum TypeProbe {
    @MainActor static func run() async {
        guard ProcessInfo.processInfo.arguments.contains("-typephone") else { return }
        try? await Task.sleep(for: .seconds(5))
        func find(_ v: UIView) -> UITextField? { if let f = v as? UITextField, f.accessibilityLabel == "رقم الموبايل" || f.keyboardType == .numberPad { return f }; for s in v.subviews { if let f = find(s) { return f } }; return nil }
        guard let w = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first, let f = find(w) else { print("PROBE no field"); return }
        f.becomeFirstResponder(); try? await Task.sleep(for: .seconds(2)); for c in "01012345678" { f.insertText(String(c)); try? await Task.sleep(for: .milliseconds(120)) }
        print("PROBE", f.text ?? "", f.bounds, f.isFirstResponder)
    }
}
#endif
