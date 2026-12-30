import SwiftUI

/// How texts look in each kind of app, shown in small windows of those apps.
struct StylePage: View {
    @ObservedObject var settings: Settings
    @ObservedObject var library: Library
    @State private var apps: [App] = []

    struct App: Identifiable, Hashable {
        let id: String              // bundle ID
        let name: String
    }

    var body: some View {
        Sheet(title: L("Har ilovaga o‘z uslubi", "Каждому приложению свой тон", "The right tone in every app"),
              note: L("Ovoz matn qayerga yozilayotganini biladi: xatga rasmiy, do‘stga erkin yozadi.",
                      "Ovoz знает, куда вы пишете: письмо выйдет официальным, сообщение другу свободным.",
                      "Ovoz knows where the text goes: formal in an email, relaxed with a friend.")) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 28, alignment: .top), GridItem(.flexible(), alignment: .top)], alignment: .leading, spacing: 34) {
                ForEach([AppCategory.email, .work, .personal, .other]) { cell($0) }
            }
        }
        .onAppear(perform: findApps)
    }

    private func cell(_ k: AppCategory) -> some View {
        let style = settings.style(for: k)
        return VStack(alignment: .leading, spacing: 13) {
            MiniWindow(kind: k, text: Pipeline.applyStyle(k.sample, style))
            HStack(spacing: 5) {
                Text(k.title).font(.ovoz(15, .bold)).tracking(-0.2).lineLimit(1)
                Spacer(minLength: 8)
                ForEach(apps.filter { settings.category(of: $0.id) == k }.prefix(k == .other ? 3 : 5)) { app in
                    Menu {
                        Section(app.name) {
                            ForEach(AppCategory.allCases.filter { $0 != k }) { to in Button(L("Ko‘chirish: ", "Переместить: ", "Move to: ") + to.title) { move(app, to) } }
                        }
                    } label: { AppIcon(bundle: app.id, name: app.name, size: 24) }
                        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().help(app.name).accessibilityLabel(app.name)
                }
                if k != .other { adder(k) }
            }
            .frame(height: 28)
            Choice(options: Style.allCases.map { ($0, $0.title) }, value: Binding(get: { style }, set: { settings.styles[k.rawValue] = $0.rawValue }), fill: true)
                .environment(\.controlName, k.title)
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.86), value: settings.appKinds)
    }

    /// Any app can be put into a group by hand.
    private func adder(_ k: AppCategory) -> some View {
        Menu {
            ForEach(apps.filter { settings.category(of: $0.id) != k }) { app in Button(app.name) { move(app, k) } }
        } label: {
            Image(systemName: "plus").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.muted)
                .frame(width: 24, height: 24).background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.soft)).contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .help(L("Ilova qo‘shish", "Добавить приложение", "Add an app"))
        .accessibilityLabel(L("Ilova qo‘shish: ", "Добавить приложение: ", "Add an app: ") + k.title)
    }

    private func move(_ app: App, _ k: AppCategory) {
        settings.appKinds[app.id] = AppCategory.of(bundleID: app.id) == k ? nil : k.rawValue
    }

    /// Apps you've dictated into, apps that are open, and known messengers and mail apps that are installed.
    private func findApps() {
        let known = ["ru.keepcoder.Telegram", "org.telegram.desktop", "net.whatsapp.WhatsApp", "com.apple.MobileSMS", "com.hnc.Discord", "com.viber.osx",
                     "org.whispersystems.signal-desktop", "com.tinyspeck.slackmacgap", "com.microsoft.teams2", "us.zoom.xos",
                     "com.apple.mail", "com.microsoft.Outlook", "com.readdle.SparkDesktop", "com.mimestream.Mimestream"]
        var seen = Set<String>(), out: [App] = []
        func add(_ id: String?) {
            guard let id, id != Bundle.main.bundleIdentifier, !seen.contains(id), let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return }
            seen.insert(id)
            out.append(App(id: id, name: FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")))
        }
        library.history.prefix(1000).forEach { add($0.bundle) }
        settings.appKinds.keys.sorted().forEach(add)
        known.forEach(add)
        NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.forEach { add($0.bundleIdentifier) }
        apps = out
    }
}

extension Style {
    var title: String {
        switch self {
        case .formal: return L("Rasmiy", "Строго", "Formal")
        case .casual: return L("Erkin", "Свободно", "Casual")
        case .veryCasual: return L("Juda erkin", "Просто", "Very casual")
        }
    }
}

extension AppCategory {
    var title: String {
        switch self {
        case .personal: return L("Shaxsiy yozishmalar", "Личные сообщения", "Personal messages")
        case .work: return L("Ish chatlari", "Рабочие чаты", "Work chats")
        case .email: return L("Xatlar", "Письма", "Email")
        case .other: return L("Qolgan hammasi", "Всё остальное", "Everything else")
        }
    }
    fileprivate var sample: String {
        switch self {
        case .personal: return L("Yo‘lga chiqdim. Besh daqiqada yetib boraman.", "Уже еду. Буду через пять минут.", "On my way. Be there in five minutes.")
        case .work: return L("Hisobot tayyor. Ko‘rib chiqsangiz, jo‘nataman.", "Отчёт готов. Посмотрите, и я его отправлю.", "The report is ready. Have a look and I’ll send it.")
        case .email: return L("Assalomu alaykum. Yig‘ilish payshanba kuniga ko‘chirildi.", "Добрый день. Встреча перенесена на четверг.", "Good afternoon. The meeting has moved to Thursday.")
        case .other: return L("Har kuni ertalab yarim soat yurish. Oyiga ikkita kitob.", "Каждое утро полчаса ходьбы. Две книги в месяц.", "Half an hour of walking every morning. Two books a month.")
        }
    }
}

/// A picture of the app the text lands in: its own font and colours, not Ovoz's.
private struct MiniWindow: View {
    let kind: AppCategory
    let text: String
    private let win = Color(0xFFFFFF, dark: 0x1E1E20), bar = Color(0xF4F2F1, dark: 0x2A2A2D), edge = Color(0x000000, 0.12, dark: 0xFFFFFF, 0.14)
    private let ink = Color(0x1B1B1D, dark: 0xF2F2F4), dim = Color(0x6B6B70, dark: 0xA2A2A8)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                HStack(spacing: 6) {
                    ForEach([0xFF5F57, 0xFEBC2E, 0x28C840] as [UInt32], id: \.self) { Circle().fill(Color($0)).frame(width: 9, height: 9) }
                    Spacer()
                }
                Text(["email": "Mail", "work": "Slack", "personal": "Telegram", "other": L("Eslatmalar", "Заметки", "Notes")][kind.rawValue]!).font(.system(size: 11.5, weight: .semibold))
            }
            .padding(.horizontal, 12).frame(height: 30).background(bar)
            edge.frame(height: 1)
            Group {
                switch kind {
                case .email: mail
                case .work: slack
                case .personal: chat
                case .other: note
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .font(.system(size: 13.5)).foregroundStyle(ink)
        .frame(height: 168).background(win)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(edge, lineWidth: 1))
        .shadow(color: Color(0x3C0F0A, 0.22, dark: 0x000000, 0.5), radius: 13, y: 9)
        .animation(.easeOut(duration: 0.2), value: text)
        .accessibilityElement(children: .ignore).accessibilityLabel(text)
    }

    private var says: some View { Text(text).lineSpacing(3).fixedSize(horizontal: false, vertical: true).contentTransition(.opacity) }

    private var mail: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach([(L("Kimga", "Кому", "To"), "Aziz Karimov"), (L("Mavzu", "Тема", "Subject"), L("Yig‘ilish", "Встреча", "Meeting"))], id: \.0) { a, b in
                HStack(spacing: 6) { Text(a + ":").foregroundStyle(dim); Text(b) }.font(.system(size: 12.5)).padding(.horizontal, 16).frame(height: 29)
                edge.frame(height: 1)
            }
            says.padding(16)
        }
    }
    private var slack: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("# " + L("loyiha", "проект", "project")).font(.system(size: 13, weight: .bold)).padding(.horizontal, 16).frame(height: 33)
            edge.frame(height: 1)
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(0x4A6FA5)).frame(width: 34, height: 34).overlay(Text("A").font(.system(size: 15, weight: .bold)).foregroundStyle(.white))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) { Text("Aziz").fontWeight(.bold); Text("10:24").font(.system(size: 11)).foregroundStyle(dim) }
                    says
                }
            }
            .padding(16)
        }
    }
    private var chat: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(L("Qayerdasan?", "Ты где?", "Where are you?")).padding(.horizontal, 13).padding(.vertical, 7)
                .background(UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 5, bottomTrailingRadius: 16, topTrailingRadius: 16, style: .continuous).fill(win))
            HStack {
                Spacer(minLength: 46)
                says.foregroundStyle(.white).padding(.horizontal, 13).padding(.vertical, 8)
                    .background(UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 16, bottomTrailingRadius: 5, topTrailingRadius: 16, style: .continuous).fill(Color(0x1F6AE0)))
            }
        }
        .padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(Color(0xDFE6EA, dark: 0x101418))
    }
    private var note: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("Yangi yil rejalari", "Планы на новый год", "New year plans")).font(.system(size: 16, weight: .bold))
            says
        }
        .padding(16)
    }
}
