import SwiftUI

/// The languages Ovoz listens for lie on the cloth; every other one is a click away below.
struct LanguagesPage: View {
    let c: Controller
    @ObservedObject var settings: Settings
    @ObservedObject var downloader: Downloader
    @ObservedObject var hub: Hub
    @State private var search = ""
    @State private var scripts: [String: [String]] = [:]     // language → ways to write it, when there are several

    var body: some View {
        Sheet(title: L("Qaysi tillarda gapirasiz?", "На каких языках вы говорите?", "Which languages do you speak?"),
              note: L("Ovoz ularni o‘zi ajratadi. Faqat keraklisini tanlang: til qancha kam bo‘lsa, shuncha kam adashadi.",
                      "Ovoz различает их сам. Выберите только нужные: чем их меньше, тем реже он ошибается.",
                      "Ovoz tells them apart by itself. Choose only what you need: the fewer, the fewer mix-ups.")) {
            chosen
            if settings.languages.count > 1 { listening.padding(.top, 18) }
            HStack(alignment: .center, spacing: 20) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Yana til qo‘shish", "Добавить ещё", "Add another")).font(.ovoz(16, .bold)).tracking(-0.3).accessibilityAddTraits(.isHeader)
                    Text(L("Har biri bir marta yuklab olinadi, taxminan 35 MB.", "Каждый скачивается один раз, около 35 МБ.", "Each one downloads once, about 35 MB.")).note()
                }
                Spacer()
                Field(prompt: L("Qidirish", "Поиск", "Search"), text: $search, symbol: "magnifyingglass", focus: hub.find).frame(width: 210)
            }
            .padding(.top, 34).padding(.bottom, 18)
            LanguageCloud(settings: settings, search: $search)
        }
        .animation(.spring(response: 0.34, dampingFraction: 0.85), value: settings.languages)
        .onAppear(perform: loadScripts)
        .onChange(of: settings.languages) { loadScripts() }
        .onReceive(downloader.$progress) { _ in loadScripts() }
    }

    private var chosen: some View {
        Flow(gap: 11, line: 11) {
            ForEach(settings.languages, id: \.self) { code in
                LanguageChip(code: code, settings: settings, downloader: downloader, scripts: scripts[code] ?? []).transition(.scale(scale: 0.7).combined(with: .opacity))
            }
        }
        .padding(30).frame(maxWidth: .infinity, minHeight: 132, alignment: .leading)
        .background(Cloth(voice: c.voice) { Weave(eye: CGPoint(x: $0.width * 0.84, y: $0.height * 0.5), first: 60, gap: 84, thick: 48) })
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    /// All of them, or one for now: surer when you know you'll keep to it.
    private var listening: some View {
        let options = [("", L("O‘zi aniqlasin", "Определять самому", "Detect by itself"))] + settings.languages.map { ($0, L("faqat ", "только ", "only ") + (Catalog.language($0)?.native ?? $0)) }
        let value = Binding(get: { settings.only.flatMap { settings.languages.contains($0) ? $0 : nil } ?? "" }, set: { settings.only = $0.nonEmpty })
        let name = L("Hozir tinglansin", "Слушать сейчас", "Listen for")
        return HStack(spacing: 13) {
            Text(name).note(13.5).accessibilityHidden(true)
            ViewThatFits(in: .horizontal) { Choice(options: options, value: value); Pick(options: options, value: value) }.environment(\.controlName, name)
        }
    }

    private func loadScripts() {
        let langs = settings.languages
        c.asr.queue.async {
            var out: [String: [String]] = [:]
            for code in langs {
                guard let l = Catalog.language(code), Engine.isInstalled(l.pack) else { continue }
                let ways = c.asr.codes(l.pack).filter { Catalog.base($0) == code }
                if ways.count > 1 { out[code] = ways }
            }
            DispatchQueue.main.async { if scripts != out { scripts = out } }
        }
    }
}

/// A chosen language: how it's written, how far its download is, and a way out.
struct LanguageChip: View {
    let code: String
    @ObservedObject var settings: Settings
    @ObservedObject var downloader: Downloader
    var scripts: [String] = []

    var body: some View {
        let l = Catalog.language(code), pack = l?.pack ?? ""
        HStack(spacing: 9) {
            Text(l?.native ?? code).font(.ovoz(17, .bold)).tracking(-0.3)
            if let p = downloader.progress[pack] {
                Text(p.formatted(.percent.precision(.fractionLength(0)))).font(.ovoz(12.5, .semibold)).monospacedDigit().opacity(0.75)
            } else if downloader.failed[pack] != nil {
                Button(L("Qayta yuklash", "Скачать снова", "Try again")) { downloader.download(pack) }.buttonStyle(.plain).font(.ovoz(12.5, .semibold)).underline().help(downloader.failed[pack] ?? "")
            } else if scripts.count > 1 {
                Menu {
                    Picker(L("Yozuv", "Письменность", "Script"), selection: Binding(get: { settings.variants[code] ?? scripts[0] }, set: { settings.variants[code] = $0 })) {
                        ForEach(scripts, id: \.self) { Text(LanguageChip.script($0)).tag($0) }
                    }
                    .pickerStyle(.inline).labelsHidden()
                } label: {
                    HStack(spacing: 4) {
                        Text(LanguageChip.script(settings.variants[code] ?? scripts[0])).font(.ovoz(12.5, .semibold))
                        Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .bold)).accessibilityHidden(true)
                    }
                    .opacity(0.75).contentShape(Rectangle())
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel(L("Yozuv", "Письменность", "Script")).accessibilityValue(LanguageChip.script(settings.variants[code] ?? scripts[0]))
            }
            if settings.languages.count > 1 {
                Button { settings.languages.removeAll { $0 == code } } label: {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).opacity(0.7).frame(width: 26, height: 26).contentShape(Circle())
                }
                .buttonStyle(.plain).help(L("Olib tashlash", "Убрать", "Remove")).accessibilityLabel(L("Olib tashlash: ", "Убрать: ", "Remove: ") + (l?.native ?? code))
            }
        }
        .foregroundStyle(Color(0x8B1A12)).lineLimit(1).fixedSize()
        .padding(.leading, 21).padding(.trailing, settings.languages.count > 1 ? 10 : 21).frame(height: 48)
        .background(alignment: .leading) {
            Capsule().fill(.white)
            if let p = downloader.progress[pack] { GeometryReader { g in Color(0xFFD9D3).frame(width: g.size.width * p) }.clipShape(Capsule()).animation(.easeOut(duration: 0.25), value: p) }
        }
        .contextMenu {
            if settings.languages.first != code {      // the live words start in the first language's model, and it wins when unsure
                Button(L("Birinchi qilish", "Сделать первым", "Put first")) { settings.languages.removeAll { $0 == code }; settings.languages.insert(code, at: 0) }
            }
        }
        .accessibilityElement(children: .contain)
    }

    static func script(_ code: String) -> String {
        guard let part = code.split(separator: "-", maxSplits: 1).dropFirst().first else { return L("Oddiy", "Обычная", "Standard") }
        switch part {
        case "Latn": return L("Lotin", "Латиница", "Latin")
        case "Cyrl": return L("Kirill", "Кириллица", "Cyrillic")
        case "Latin-Russian": return L("Lotin, ruscha so‘zlar kirillda", "Латиница, русские слова кириллицей", "Latin, Russian words in Cyrillic")
        case "Hans": return L("Soddalashtirilgan", "Упрощённая", "Simplified")
        case "Hant": return L("An’anaviy", "Традиционная", "Traditional")
        default: return ["Hira": "Hiragana", "Kana": "Katakana", "Jpan": "Kanji + kana"][String(part)] ?? String(part)
        }
    }
}

/// Every language not chosen yet, those spoken around Uzbekistan first.
struct LanguageCloud: View {
    @ObservedObject var settings: Settings
    @Binding var search: String

    var body: some View {
        let found = LanguageCloud.find(search), list = found.filter { !settings.languages.contains($0.code) }
        VStack(alignment: .leading, spacing: 0) {
            if found.isEmpty { Text(L("Ovoz bu tilni bilmaydi", "Этого языка Ovoz не знает", "Ovoz doesn’t know that language")).note(14) }
            else if list.isEmpty { Text(L("Bu til tanlangan", "Этот язык уже выбран", "You’ve already chosen that one")).note(14) }
            Flow(gap: 8, line: 9) {
                ForEach(list) { l in Item(l: l) { settings.languages.append(l.code); search = "" }.transition(.scale(scale: 0.8).combined(with: .opacity)) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private struct Item: View {
        let l: Catalog.Language
        let add: () -> Void
        @State private var over = false
        var body: some View {
            Button(action: add) {
                HStack(spacing: 7) {
                    Text(l.native).font(.ovoz(14, .semibold))
                    let name = l.localName
                    if name.lowercased() != l.native.lowercased() { Text(name).note(12.5) }
                }
                .lineLimit(1).padding(.horizontal, 15).frame(height: 36)
                .background(Capsule().fill(Theme.soft).opacity(over ? 1 : 0)).overlay(Capsule().strokeBorder(over ? Theme.accent : Theme.line, lineWidth: 1.5))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain).onHover { over = $0 }.help(L("Qo‘shish", "Добавить", "Add"))
        }
    }

    static func find(_ search: String) -> [Catalog.Language] {
        let near = ["uz", "ru", "en", "kk", "tg", "ky", "tk", "tr", "az", "de", "ko", "ar", "fa"], q = search.trimmingCharacters(in: .whitespaces)
        let all = near.compactMap(Catalog.language) + Catalog.languages.filter { !near.contains($0.code) }
        return q.isEmpty ? all : all.filter { l in [l.native, l.name, l.localName].contains { $0.has(q) } }
    }
}

extension Catalog.Language {
    /// Its name in the interface language: "nemischa", "немецкий", "German".
    var localName: String {
        guard Tongue.current != .en, let n = Tongue.current.locale.localizedString(forLanguageCode: code) else { return name }
        guard Tongue.current == .uz else { return n }
        let one = n.replacingOccurrences(of: "\u{2BB}", with: "‘")      // macOS mixes both apostrophes, and "nemischa" with "tojik"
        return one.hasSuffix("cha") ? one : one + "cha"
    }
}
