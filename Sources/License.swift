import Combine
import Foundation
import IOKit
import SwiftUI

/// The key a buyer gets by email from Polar, who sells Ovoz. The internet is needed once, to tie the key to this Mac;
/// from then on Ovoz works without it. What's sent: the key, and the kind of Mac ("Mac15,3"). Never a word of dictation.
final class License: ObservableObject {
    enum Answer: Equatable { case ok(String?), unknown, full, ended, unreachable }

    @Published private(set) var active = false
    @Published private(set) var busy = false
    @Published private(set) var problem: Answer?
    private(set) var key: String

    private let d = UserDefaults.standard
    private let mac: String
    private let send: (String, [String: String]) async -> (Int, Data)?
    private var timer: Timer?

    /// `mac` and `send` are given only by the tests.
    init(mac: String = License.thisMac, send: @escaping (String, [String: String]) async -> (Int, Data)? = License.polar) {
        self.mac = mac
        self.send = send
        key = d.string(forKey: "licenseKey") ?? ""
        // settings copied to another Mac don't unlock that one: it needs a place of its own
        active = d.string(forKey: "licenseActivation") != nil && d.string(forKey: "licenseMac") == mac
    }

    @MainActor func unlock(_ typed: String) async {
        let typed = typed.filter { !$0.isWhitespace }
        guard !typed.isEmpty, !busy else { return }
        busy = true
        problem = nil
        let answer = await ask("activate", ["key": typed, "label": License.model])
        busy = false
        guard case .ok(let id?) = answer else { problem = answer == .ok(nil) ? .unreachable : answer; return }
        key = typed
        d.set(typed, forKey: "licenseKey")
        d.set(id, forKey: "licenseActivation")
        d.set(mac, forKey: "licenseMac")
        d.set(Date(), forKey: "licenseChecked")
        active = true
    }

    /// Gives this Mac's place back, so the key can be used on another one. False when that couldn't be done.
    @MainActor func release() async -> Bool {
        guard active, !busy else { return false }
        busy = true
        defer { busy = false }
        switch await ask("deactivate", mine) {
        case .ok, .unknown: lock(); return true         // unknown: its place was already given back
        default: return false
        }
    }

    /// Once a week: was the key refunded, or this Mac removed on Polar's page? Without internet nothing changes.
    @MainActor func check(now: Date = Date()) async {
        guard active, !busy, now.timeIntervalSince(d.object(forKey: "licenseChecked") as? Date ?? .distantPast) > 7 * 86400 else { return }
        switch await ask("validate", mine) {
        case .ok: d.set(now, forKey: "licenseChecked")
        case .unknown: lock(); problem = .ended
        default: break
        }
    }
    func watch() {
        Task { await check() }
        timer = Timer.scheduledTimer(withTimeInterval: 86400, repeats: true) { [weak self] _ in Task { await self?.check() } }
    }

    private var mine: [String: String] { ["key": key, "activation_id": d.string(forKey: "licenseActivation") ?? ""] }
    private func lock() {       // the key stays, to be used again
        d.removeObject(forKey: "licenseActivation")
        active = false
    }

    // MARK: Polar

    private func ask(_ what: String, _ body: [String: String]) async -> Answer {
        guard let (status, data) = await send(what, body.merging(["organization_id": "501caf1e-069a-4c1b-839c-6e7fe33880fb"]) { a, _ in a }) else { return .unreachable }
        return License.read(status, data)
    }

    /// Only a clear "no" about the key counts as one. Anything else (an outage, a hotel's Wi-Fi page) is "try again later".
    static func read(_ status: Int, _ data: Data) -> Answer {
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let error = json?["error"] as? String
        switch status {
        case 200, 201: return json == nil ? .unreachable : .ok(json?["id"] as? String)
        case 204: return .ok(nil)
        case 404 where error == "ResourceNotFound": return .unknown
        case 403 where error == "NotPermitted": return (json?["detail"] as? String ?? "").contains("limit already reached") ? .full : .ended
        default: return .unreachable
        }
    }

    static func polar(_ what: String, _ body: [String: String]) async -> (Int, Data)? {
        // these three calls need no secret: the key itself is the proof
        var r = URLRequest(url: URL(string: "https://api.polar.sh/v1/customer-portal/license-keys/" + what)!, timeoutInterval: 20)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try? JSONEncoder().encode(body)
        guard let (data, answer) = try? await URLSession.shared.data(for: r), let http = answer as? HTTPURLResponse else { return nil }
        return (http.statusCode, data)
    }

    // MARK: this Mac

    /// Never leaves the Mac.
    static let thisMac: String = {
        let s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        defer { IOObjectRelease(s) }
        return IORegistryEntryCreateCFProperty(s, "IOPlatformUUID" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String ?? "mac"
    }()
    private static let model: String = {
        var n = 0
        sysctlbyname("hw.model", nil, &n, nil, 0)
        var s = [CChar](repeating: 0, count: max(n, 1))
        sysctlbyname("hw.model", &s, &n, nil, 0)
        return String(cString: s)
    }()

    #if SNAPSHOT
    func pretend(_ on: Bool, _ p: Answer? = nil) { active = on; key = on ? "OVOZ-1234-ABCD" : ""; problem = p }
    #endif
}

/// Ovoz's pages on the web.
enum Site {
    static func page(_ name: String = "") -> String { "https://ovoz.bahriddin.com/" + (Tongue.current == .uz ? "" : Tongue.current.rawValue + "/") + name }
    static let purchases = "https://polar.sh/neco/portal"      // Polar's page for buyers: their keys and Macs
    static let help = "https://t.me/bahriddin4"
    static func open(_ url: String) { NSWorkspace.shared.open(URL(string: url)!) }
}

/// Where the key goes in, and what to do when it doesn't work.
struct LicenseForm: View {
    @ObservedObject var license: License
    @State private var typed: String

    init(license: License) { self.license = license; _typed = State(initialValue: license.key) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Field(prompt: "OVOZ-…", text: $typed, submit: unlock).environment(\.controlName, L("Kalit", "Ключ", "Key"))
            if let problem = license.problem { Text(words(problem)).font(.ovoz(13.5, .medium)).foregroundStyle(Theme.accent).lineSpacing(3).fixedSize(horizontal: false, vertical: true) }
            HStack(spacing: 10) {
                Button(license.busy ? L("Tekshirilyapti…", "Проверяем…", "Checking…") : L("Ovoz’ni ochish", "Открыть Ovoz", "Unlock Ovoz"), action: unlock)
                    .buttonStyle(Cap()).disabled(license.busy || typed.allSatisfy(\.isWhitespace))
                switch license.problem {
                case .full: Button(L("Xaridlarim", "Мои покупки", "My purchases")) { Site.open(Site.purchases) }.buttonStyle(Cap(kind: .line))
                case .ended: Button(L("Telegram’da yozish", "Написать в Telegram", "Write on Telegram")) { Site.open(Site.help) }.buttonStyle(Cap(kind: .line))
                default: Button(L("Kalit sotib olish", "Купить ключ", "Buy a key")) { Site.open(Site.page("pricing")) }.buttonStyle(Cap(kind: .line))
                }
            }
        }
    }

    private func unlock() { Task { await license.unlock(typed) } }

    private func words(_ p: License.Answer) -> String {
        switch p {
        case .full: return L("Bu kalitning hamma o‘rinlari band. Eski Mac’da: Sozlamalar → Kalitni bo‘shatish. U Mac yo‘q bo‘lsa, uni “Xaridlarim” sahifasidan olib tashlang.",
                             "Все места этого ключа заняты. На старом Mac откройте Настройки → Освободить ключ. Если того Mac уже нет, уберите его на странице «Мои покупки».",
                             "Every place on this key is taken. On the old Mac, open Settings → Free up the key. If you no longer have that Mac, remove it on the My purchases page.")
        case .ended: return L("Bu kalit endi ishlamaydi. Xato deb o‘ylasangiz, Telegram’da yozing.", "Этот ключ больше не действует. Если это ошибка, напишите в Telegram.", "This key no longer works. If that’s a mistake, write on Telegram.")
        case .unreachable: return L("Kalitni tekshirib bo‘lmadi. Internetni tekshirib, yana urinib ko‘ring.", "Не получилось проверить ключ. Проверьте интернет и попробуйте ещё раз.", "Couldn’t check the key. Check your internet and try again.")
        default: return L("Bunday kalit topilmadi. Uni xatdan to‘liq nusxalab qo‘ying.", "Такого ключа нет. Скопируйте его из письма целиком.", "There’s no such key. Copy all of it from the email.")
        }
    }
}
