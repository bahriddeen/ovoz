import SwiftUI

struct HistoryPage: View {
    let c: Controller
    @ObservedObject var settings: Settings
    @ObservedObject var library: Library
    @ObservedObject var hub: Hub
    @State private var search = ""
    @State private var app = ""                 // only this app's texts
    @State private var days: [DayGroup] = []

    struct DayGroup: Identifiable {
        let id: Date
        var entries: [HistoryEntry]
    }

    var body: some View {
        ScrollViewReader { scroll in
            Sheet(title: title, note: note) {
                if !library.history.isEmpty {
                    HStack(spacing: 8) {
                        if apps.count > 1 { appFilter }
                        Field(prompt: L("Qidirish", "Поиск", "Search"), text: $search, symbol: "magnifyingglass", focus: hub.find).frame(width: 176)
                    }
                }
            } content: {
                if library.totalWords > 0 || settings.keep != .never {      // before the first word: a silent line
                    VoiceChart(library: library) { day in withAnimation(.easeInOut(duration: 0.35)) { scroll.scrollTo(day, anchor: .top) } }
                        .padding(.bottom, 26)
                }
                if days.isEmpty { nothing } else { list }
            }
        }
        .onAppear { group(library.history) }
        .onReceive(library.$history) { group($0) }
        .onChange(of: search) { group(library.history) }
        .onChange(of: app) { group(library.history) }
    }

    // MARK: words about the numbers

    private var title: String {
        let week = library.recent(7).reduce(0) { $0 + $1.day.words }
        if week > 0 { return L("Shu hafta \(words(week)) aytdingiz", "\(words(week)) за неделю", "You’ve said \(words(week)) this week") }
        if library.totalWords > 0 { return L("Jami \(words(library.totalWords)) aytdingiz", "Всего \(words(library.totalWords))", "You’ve said \(words(library.totalWords)) so far") }
        return L("Birinchi gapingizni ayting", "Скажите первую фразу", "Say your first sentence")
    }

    private var note: String {
        guard library.totalWords > 0 else { return "" }
        let week = library.recent(7).map(\.day), saved = Library.minutesSaved(week), streak = library.streak
        var s: [String] = []
        if saved > 0 {
            let m = count(saved, "daqiqa", ("минуту", "минуты", "минут"), ("minute", "minutes"))
            s.append(L("Qo‘lda yozsangiz, \(m) ko‘proq ketardi.", "Печатать руками было бы на \(m) дольше.", "Typing it would have taken \(m) longer."))
        }
        if streak > 2 {
            s.append(L("Ketma-ket \(streak) kun.", "\(count(streak, "", ("день", "дня", "дней"), ("", ""))) подряд.", "\(streak) days in a row."))
        }
        return s.joined(separator: " ")
    }

    // MARK: list

    private var apps: [String] {
        var seen = Set<String>()
        return library.history.prefix(400).compactMap { $0.app.nonEmpty }.filter { seen.insert($0).inserted }
    }

    /// Every app, or only one: its icon stands on the button then.
    private var appFilter: some View {
        Menu {
            Picker(L("Ilova", "Приложение", "App"), selection: $app) {
                Text(L("Hamma ilovalar", "Все приложения", "All apps")).tag("")
                ForEach(apps, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.inline).labelsHidden()
        } label: {
            Group {
                if app.isEmpty { Image(systemName: "square.grid.2x2").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.muted) }
                else { AppIcon(bundle: library.history.first { $0.app == app }?.bundle, name: app, size: 24) }
            }
            .frame(width: 40, height: 40).background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.soft)).contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .help(L("Ilova bo‘yicha", "По приложению", "By app")).accessibilityLabel(L("Ilova bo‘yicha", "По приложению", "By app"))
    }

    private var wanted: String { search.trimmingCharacters(in: .whitespaces) }

    private func group(_ history: [HistoryEntry]) {
        let q = wanted, cal = Calendar.current
        var out: [DayGroup] = []
        for e in history where (app.isEmpty || e.app == app) && (q.isEmpty || e.text.has(q)) {
            if let last = out.last, cal.isDate(last.id, inSameDayAs: e.date) { out[out.count - 1].entries.append(e) }
            else { out.append(DayGroup(id: cal.startOfDay(for: e.date), entries: [e])) }
        }
        days = out
    }

    private var list: some View {
        LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
            ForEach(days) { day in
                Section {
                    ForEach(day.entries) { HistoryRow(e: $0, wanted: wanted, library: library, hub: hub) }
                    Color.clear.frame(height: 20)
                } header: {
                    HStack(alignment: .firstTextBaseline) {
                        Text(day.id.dayName).font(.ovoz(16, .bold)).tracking(-0.3).accessibilityAddTraits(.isHeader)
                        Spacer()
                        Text(words(day.entries.reduce(0) { $0 + $1.words })).note(12.5)
                    }
                    .padding(.vertical, 9).background(Theme.paper)
                }
                .id(day.id)
            }
        }
    }

    @ViewBuilder private var nothing: some View {
        if !search.isEmpty || !app.isEmpty {
            Empty(title: L("Topilmadi", "Ничего не найдено", "Nothing found"),
                  text: L("Bunday so‘z aytilmagan. Boshqacha yozib ko‘ring.", "Такого вы не говорили. Попробуйте другое слово.", "You haven’t said that. Try another word.")) {
                Button(L("Qidiruvni tozalash", "Сбросить поиск", "Clear the search")) { search = ""; app = "" }.buttonStyle(Cap(kind: .line))
            }
        } else if settings.keep == .never {
            Empty(title: L("Matnlar saqlanmayapti", "Тексты не сохраняются", "Texts aren’t kept"),
                  text: L("Siz tarixni o‘chirib qo‘ygansiz. Faqat so‘zlar soni hisoblanadi.", "История выключена. Считается только число слов.", "You turned history off. Only the number of words is counted.")) {
                Button(L("Sozlamalarda o‘zgartirish", "Изменить в настройках", "Change in Settings")) { hub.page = .settings }.buttonStyle(Cap(kind: .line))
            }
        } else {
            FirstWords(key: settings.talkKey)
        }
    }
}

/// How to start, for a history that's still empty.
private struct FirstWords: View {
    let key: TalkKey
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            row([key.short], L("bosib turing", "удерживайте", "hold"), L("Istalgan ilovada matn maydonini bosing, tugmani bosib turing va gapiring. Qo‘yib yuborsangiz, matn yoziladi.",
                                          "Щёлкните поле ввода в любом приложении, удерживайте клавишу и говорите. Отпустите, и текст появится.",
                                          "Click into a text field in any app, hold the key and speak. Let go, and the text is there."))
            row([key.short, key.short], L("ikki marta", "дважды", "twice"), L("Qo‘lni bo‘shatib gapirish. Yana bir bosilsa, tugaydi.", "Диктовка без рук. Ещё одно нажатие закончит её.", "Hands-free. One more press finishes."))
            row(["esc"], "", L("Bekor qilish. Hech narsa yozilmaydi.", "Отмена. Ничего не напечатается.", "Cancel. Nothing is typed."))
        }
        .frame(maxWidth: 620, alignment: .leading)
    }
    private func row(_ keys: [String], _ how: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 20) {
            HStack(spacing: 6) {
                ForEach(Array(keys.enumerated()), id: \.offset) { Keycap(text: $1, talk: $1 != "esc", size: 13) }
                Text(how).note(12.5)
            }
            .frame(width: 170, alignment: .leading)
            Text(text).font(.ovoz(14.5)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 16).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
        .accessibilityElement(children: .combine)
    }
}

private struct HistoryRow: View {
    let e: HistoryEntry
    let wanted: String                                  // what's being searched for, marked in the text
    let library: Library
    let hub: Hub
    @State private var over = false
    @State private var heard = false                    // showing what was heard before clean-up
    @State private var draft: String?                   // being corrected
    @FocusState private var typing: Bool
    @State private var offers: [DictionaryEntry] = []   // corrected words, to remember for next time
    @State private var copied = false

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            AppIcon(bundle: e.bundle, name: e.app, size: 28).padding(.top, 1).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                if draft != nil { editor } else { text }
                meta
                if !offers.isEmpty { remember }
            }
            Spacer(minLength: 0)
            if draft == nil {
                HStack(spacing: 0) {
                    IconButton(symbol: copied ? "checkmark" : "doc.on.doc", label: L("Nusxalash", "Скопировать", "Copy"), action: copy)
                    IconButton(symbol: "pencil", label: L("Tuzatish", "Исправить", "Correct"), action: correct)
                    IconButton(symbol: "trash", label: L("O‘chirish", "Удалить", "Delete"), action: delete)
                }
                .shown(over || copied)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.soft).opacity(over || draft != nil ? 1 : 0))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.accent, lineWidth: 2).opacity(typing ? 1 : 0))
        .padding(.horizontal, -14)
        .contentShape(Rectangle())
        .onHover { over = $0 }
        .contextMenu {
            Button(L("Nusxalash", "Скопировать", "Copy"), action: copy)
            Button(L("Tuzatish", "Исправить", "Correct"), action: correct)
            Divider()
            Button(L("O‘chirish", "Удалить", "Delete"), role: .destructive, action: delete)
        }
        .accessibilityElement(children: .contain)
    }

    private var text: some View {
        Folded(text: Text(heard ? HistoryRow.marked(e.raw, e.text) : found).font(.ovoz(14.5)), lines: 7, whole: !wanted.isEmpty).lineSpacing(4)
    }

    private var found: AttributedString {
        var a = AttributedString(e.text)
        for p in e.text.places(of: wanted) { if let r = Range(p, in: a) { a[r].backgroundColor = Theme.accent.opacity(0.2) } }
        return a
    }

    private var isCommand: Bool { e.raw.hasPrefix("⌘ ") }

    private var meta: some View {
        HStack(spacing: 6) {
            Text(([e.date.clock, e.app.nonEmpty, Catalog.language(e.language)?.native] as [String?]).compactMap { $0 }.joined(separator: " · "))
            if isCommand {
                Text("·"); Image(systemName: "wand.and.stars").font(.system(size: 10, weight: .semibold)); Text(e.raw.dropFirst(2)).lineLimit(1)
            } else if e.raw != e.text, !e.raw.isEmpty, draft == nil {
                Text("·")
                Button(heard ? L("tozalangani", "чистый текст", "cleaned up") : L("eshitilgani", "как услышано", "as heard")) { withAnimation(.easeOut(duration: 0.18)) { heard.toggle() } }
                    .buttonStyle(.plain).foregroundStyle(over || heard ? Theme.accent : Theme.muted).underline(over)
            }
        }
        .note(12.5)
    }

    /// What was heard, with everything Ovoz took out struck through and what it wrote instead in red.
    static func marked(_ raw: String, _ text: String) -> AttributedString {
        var out = AttributedString()
        for p in Pipeline.compare(raw, text) {
            var a: AttributedString
            switch p {
            case .same(let w): a = AttributedString(w)
            case .gone(let w): a = AttributedString(w); a.strikethroughStyle = .single; a.foregroundColor = Theme.muted
            case .new(let w): a = AttributedString(w); a.foregroundColor = Theme.accent; a.font = .ovoz(14.5, .bold)
            }
            out += (out.characters.isEmpty ? AttributedString() : AttributedString(" ")) + a
        }
        return out
    }

    // MARK: correcting

    private var editor: some View {
        VStack(alignment: .leading, spacing: 10) {
            Growing(name: L("Tuzatish", "Исправить", "Correct"), text: Binding(get: { draft ?? "" }, set: { draft = $0 }), size: 14.5, focus: $typing)
                .padding(.leading, -5)
                .onKeyPress(keys: [.return]) { k in                  // with ⇧ or ⌥ it stays a new line
                    guard k.modifiers.isDisjoint(with: [.shift, .option]) else { return .ignored }
                    save()
                    return .handled
                }
                .onAppear { DispatchQueue.main.async { typing = true } }     // at once, the box isn't in the window yet and the search field would get the cursor
            HStack(spacing: 8) {
                Button(L("Saqlash", "Сохранить", "Save"), action: save).buttonStyle(Cap(small: true)).keyboardShortcut(.return, modifiers: .command)
                Button(L("Bekor", "Отмена", "Cancel")) { draft = nil }.buttonStyle(Cap(kind: .line, small: true)).keyboardShortcut(.cancelAction)
            }
        }
    }

    private func correct() { heard = false; offers = []; draft = e.text }

    private func save() {
        guard let new = draft?.trimmingCharacters(in: .whitespacesAndNewlines), !new.isEmpty else { return draft = nil }
        draft = nil
        guard new != e.text, let i = library.history.firstIndex(where: { $0.id == e.id }) else { return }
        let known = Set(library.dictionary.map { $0.word + "\n" + $0.heardAs })
        offers = Pipeline.corrections(from: e.text, to: new, lang: e.language).filter { !known.contains($0.word + "\n" + $0.heardAs) }
        library.history[i].text = new
    }

    private var remember: some View {
        Flow(gap: 8, line: 8) {
            Text(L("Keyingi safar ham shunday yozilsinmi?", "Писать так и в следующий раз?", "Write it this way next time too?")).note(12.5).frame(height: 30)
            ForEach(offers) { o in
                Button {
                    library.dictionary.insert(o, at: 0)
                    withAnimation(.easeOut(duration: 0.18)) { offers.removeAll { $0.id == o.id } }
                    hub.say(L("Lug‘atga qo‘shildi: ", "Добавлено в словарь: ", "Added to the dictionary: ") + o.word)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.accent)
                        if !o.heardAs.isEmpty { Text(o.heardAs).strikethrough().foregroundStyle(Theme.muted) }
                        Text(o.word)
                    }
                }
                .buttonStyle(Cap(kind: .line, small: true))
            }
            IconButton(symbol: "xmark", label: L("Yo‘q", "Нет", "No"), size: 10) { withAnimation(.easeOut(duration: 0.18)) { offers = [] } }
        }
        .padding(.top, 4)
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(e.text, forType: .string)
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
    }

    private func delete() {
        guard let i = library.history.firstIndex(where: { $0.id == e.id }) else { return }
        let gone = library.history.remove(at: i)
        hub.say(L("O‘chirildi", "Удалено", "Deleted")) { [library] in
            library.history.insert(gone, at: library.history.firstIndex { $0.date < gone.date } ?? library.history.count)
        }
    }
}

/// The last weeks as one long recording: a bar for each day you spoke, as tall as you spoke much, a dot for a silent one.
struct VoiceChart: View {
    @ObservedObject var library: Library
    let pick: (Date) -> Void
    @State private var over: Int?
    private let pitch: CGFloat = 12, high: CGFloat = 96

    var body: some View {
        GeometryReader { g in
            let n = max(7, Int(g.size.width / pitch)), days = library.recent(n)
            let top = CGFloat(max(40, days.map(\.day.words).max() ?? 0)), left = g.size.width - CGFloat(n) * pitch
            let x = { (i: Int) in left + (CGFloat(i) + 0.5) * pitch }
            ZStack(alignment: .topLeading) {
                ForEach(0..<n, id: \.self) { i in
                    let w = days[i].day.words
                    Capsule().fill(w > 0 ? Theme.voice : Theme.muted.opacity(0.45))
                        .frame(width: w > 0 ? pitch * 0.6 : 4, height: w > 0 ? max(pitch, high * CGFloat(w) / top) : 4)
                        .opacity(over == nil || over == i ? 1 : 0.32)
                        .position(x: x(i), y: high / 2)
                }
                if let i = over, i < n {
                    let d = days[i]
                    Text(d.date.dayName + ": " + (d.day.words > 0 ? words(d.day.words) : L("jim", "тишина", "silent")))
                        .font(.ovoz(12.5, .semibold)).fixedSize().position(x: min(max(x(i), 92), g.size.width - 92), y: high + 17)
                } else {
                    ForEach(months(days, room: g.size.width, x), id: \.at) { m in Text(m.name).note(12.5).fixedSize().position(x: m.at, y: high + 17) }
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { p in
                switch p {
                case .active(let at): let i = Int((at.x - left) / pitch); over = (0..<n).contains(i) ? i : nil
                case .ended: over = nil
                }
            }
            .onTapGesture { if let i = over, i < n, days[i].day.words > 0 { pick(days[i].date) } }
            .animation(.easeOut(duration: 0.1), value: over)
        }
        .frame(height: high + 28)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Kunlar bo‘yicha so‘zlar", "Слова по дням", "Words by day"))
        .accessibilityValue(library.recent(14).filter { $0.day.words > 0 }.map { "\($0.date.dayName): \(words($0.day.words))" }.joined(separator: ", "))
    }

    /// Month names under their first day, and "today" under the last bar.
    private func months(_ days: [(date: Date, day: Day)], room: CGFloat, _ x: (Int) -> CGFloat) -> [(name: String, at: CGFloat)] {
        var out: [(name: String, at: CGFloat)] = []
        for (i, d) in days.enumerated() where Calendar.current.component(.day, from: d.date) == 1 && x(i) > 24 && x(i) < room - 90 {
            let m = d.date.written(format: "LLLL")
            out.append((m.prefix(1).uppercased() + m.dropFirst(), x(i) + 18))
        }
        out.append((L("Bugun", "Сегодня", "Today"), room - (Tongue.current == .ru ? 27 : 20)))
        return out
    }
}
