import SwiftUI

// MARK: - Dictionary

/// Names and terms Ovoz must spell the user's way.
struct DictionaryPage: View {
    @ObservedObject var library: Library
    @ObservedObject var hub: Hub
    @State private var word = ""
    @State private var heard = ""
    @State private var editing: UUID?
    @State private var search = ""
    @State private var focus = 0
    static let few = 14                 // more than these need a search

    var body: some View {
        Sheet(title: L("Ismlar va atamalar xatosiz", "Имена и термины без ошибок", "Names and terms, spelled right"),
              note: L("So‘zni bir marta kiriting, Ovoz uni doim shunday yozadi: qo‘shimchalari bilan ham.",
                      "Добавьте слово один раз, и Ovoz всегда будет писать его так.",
                      "Add a word once, and Ovoz always writes it that way.")) {
            if library.dictionary.count > DictionaryPage.few {
                Field(prompt: L("Qidirish", "Поиск", "Search"), text: $search, symbol: "magnifyingglass", focus: hub.find).frame(width: 190)
            }
        } content: {
            form.padding(.bottom, 32)
            if library.dictionary.isEmpty { examples } else {
                Flow(gap: 9, line: 10) {
                    ForEach(shown) { e in
                        WordChip(e: e, on: editing == e.id, edit: { edit(e) }, remove: { remove(e) }).transition(.scale(scale: 0.8).combined(with: .opacity))
                    }
                }
                .animation(.spring(response: 0.32, dampingFraction: 0.84), value: shown.map(\.id))
                if shown.isEmpty { Text(L("Bunday so‘z yo‘q", "Такого слова нет", "No such word")).note(14) }
            }
        }
    }

    private var form: some View {
        HStack(alignment: .bottom, spacing: 14) {
            Labeled(L("To‘g‘ri yozilishi", "Как правильно", "How it’s spelled")) {
                Field(prompt: "Toshkent", text: $word, focus: focus, submit: save)
            }
            Labeled(L("Hozirgi yozilishi (ixtiyoriy)", "Как сейчас (необязательно)", "What Ovoz writes now (optional)")) {
                Field(prompt: "tashkent", text: $heard, submit: save)
            }
            HStack(spacing: 8) {
                Button(editing == nil ? L("Qo‘shish", "Добавить", "Add") : L("Saqlash", "Сохранить", "Save"), action: save)
                    .buttonStyle(Cap()).disabled(word.trimmingCharacters(in: .whitespaces).isEmpty)
                if editing != nil { Button(L("Bekor", "Отмена", "Cancel"), action: clear).buttonStyle(Cap(kind: .line)).keyboardShortcut(.cancelAction) }
            }
            .frame(height: 41)
        }
    }

    private var shown: [DictionaryEntry] {
        let q = search.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? library.dictionary : library.dictionary.filter { $0.word.has(q) || $0.heardAs.has(q) }
    }

    private var examples: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("Masalan:", "Например:", "For example:")).note(14)
            Flow(gap: 9, line: 10) {
                ForEach([("Dilnoza", "dil noza"), ("Toshkent", "tashkent"), ("GitHub", "git hub")], id: \.0) { e in
                    Button { word = e.0; heard = e.1; focus += 1 } label: { WordFace(word: e.0, heard: e.1).padding(.horizontal, 17).frame(height: 40) }
                        .buttonStyle(.plain)
                        .background(Capsule().strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                }
            }
        }
    }

    private func save() {
        let w = word.trimmingCharacters(in: .whitespaces), h = heard.trimmingCharacters(in: .whitespaces)
        guard !w.isEmpty else { return }
        if let i = library.dictionary.firstIndex(where: { $0.id == editing }) {
            library.dictionary[i].word = w
            library.dictionary[i].heardAs = h
        } else if library.dictionary.contains(where: { $0.word == w && $0.heardAs.lowercased() == h.lowercased() }) {
            hub.say(L("Bu so‘z allaqachon bor", "Это слово уже есть", "That word is already here"))
        } else {
            library.dictionary.insert(DictionaryEntry(word: w, heardAs: h), at: 0)
        }
        clear()
        focus += 1
    }
    private func edit(_ e: DictionaryEntry) { editing = e.id; word = e.word; heard = e.heardAs; focus += 1 }
    private func clear() { editing = nil; word = ""; heard = "" }

    private func remove(_ e: DictionaryEntry) {
        guard let i = library.dictionary.firstIndex(where: { $0.id == e.id }) else { return }
        library.dictionary.remove(at: i)
        if editing == e.id { clear() }
        hub.say(L("O‘chirildi: ", "Удалено: ", "Removed: ") + e.word) { [library] in library.dictionary.insert(e, at: min(i, library.dictionary.count)) }
    }
}

/// "tashkent → Toshkent"
private struct WordFace: View {
    let word: String
    let heard: String
    var body: some View {
        HStack(spacing: 8) {
            if !heard.isEmpty {
                Text(heard).strikethrough().foregroundStyle(Theme.muted)
                Image(systemName: "arrow.right").font(.system(size: 9.5, weight: .bold)).foregroundStyle(Theme.accent)
            }
            Text(word).fontWeight(.semibold)
        }
        .font(.ovoz(14)).lineLimit(1)
        .accessibilityElement(children: .ignore).accessibilityLabel(heard.isEmpty ? word : "\(heard) → \(word)")
    }
}

private struct WordChip: View {
    let e: DictionaryEntry
    let on: Bool
    let edit: () -> Void, remove: () -> Void
    @State private var over = false

    var body: some View {
        HStack(spacing: 2) {
            Button(action: edit) { WordFace(word: e.word, heard: e.heardAs).padding(.leading, 17).frame(height: 40).contentShape(Rectangle()) }
                .buttonStyle(.plain).help(L("O‘zgartirish", "Изменить", "Edit"))
            IconButton(symbol: "xmark", label: L("O‘chirish: ", "Удалить: ", "Remove: ") + e.word, size: 9.5, action: remove).padding(.trailing, 5)
        }
        .background(Capsule().fill(Theme.soft))
        .overlay(Capsule().strokeBorder(Theme.accent, lineWidth: 2).opacity(on ? 1 : over ? 0.35 : 0))
        .onHover { over = $0 }.animation(.easeOut(duration: 0.12), value: over)
    }
}

/// A field with its name above it.
struct Labeled<C: View>: View {
    let name: String
    let content: C
    init(_ name: String, @ViewBuilder content: () -> C) { self.name = name; self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(name).font(.ovoz(12.5, .medium)).lineLimit(1).accessibilityHidden(true)
            content.environment(\.controlName, name)
        }
    }
}

// MARK: - Snippets

/// A few spoken words that become a whole text.
struct SnippetsPage: View {
    @ObservedObject var library: Library
    @ObservedObject var hub: Hub
    @State private var editing: UUID?
    @State private var fresh: Snippet?

    var body: some View {
        Sheet(title: L("Ikki so‘z ayting, butun matn yozilsin", "Скажите два слова, появится весь текст", "Say two words, get the whole text"),
              note: L("Tez-tez yozadigan manzil, imzo yoki javobingizni bir marta saqlang.",
                      "Сохраните адрес, подпись или ответ, который пишете часто.",
                      "Save the address, signature or reply you keep typing.")) {
            if fresh == nil, !library.snippets.isEmpty {
                Button(L("Yangi shablon", "Новый шаблон", "New snippet")) { add(Snippet(trigger: "", text: "")) }.buttonStyle(Cap())
            }
        } content: {
            if let f = fresh {
                SnippetEditor(snippet: f, save: { library.snippets.insert($0, at: 0); fresh = nil }, cancel: { fresh = nil }).padding(.bottom, 18)
            }
            if library.snippets.isEmpty { if fresh == nil { examples } } else {
                VStack(spacing: 0) {
                    ForEach(library.snippets) { s in
                        if editing == s.id {
                            SnippetEditor(snippet: s, save: { new in
                                if let i = library.snippets.firstIndex(where: { $0.id == s.id }) { library.snippets[i] = new }
                                editing = nil
                            }, cancel: { editing = nil }).padding(.vertical, 10)
                        } else {
                            SnippetRow(s: s, edit: { editing = s.id; fresh = nil }, copy: { hub.copy(s.text) }, remove: { remove(s) })
                        }
                    }
                }
            }
        }
    }

    private var examples: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("Bittasidan boshlang, keyin o‘zingizniki bilan almashtiring:", "Начните с готового и впишите своё:", "Start from one of these and put in your own:")).note(14).padding(.bottom, 8)
            ForEach([Snippet(trigger: L("mening pochtam", "моя почта", "my email"), text: "aziz@example.uz"),
                     Snippet(trigger: L("manzilim", "мой адрес", "my address"), text: L("Toshkent shahri, Yunusobod tumani, 4-mavze, 12-uy", "Ташкент, Юнусабадский район, 4-й квартал, дом 12", "12 Block 4, Yunusabad, Tashkent")),
                     Snippet(trigger: L("imzo", "подпись", "sign off"), text: L("Hurmat bilan,\nAziz Karimov", "С уважением,\nАзиз Каримов", "Best regards,\nAziz Karimov"))], id: \.trigger) { s in
                Button { add(s) } label: { SnippetFace(s: s).padding(.vertical, 10).contentShape(Rectangle()) }.buttonStyle(.plain)
            }
        }
    }

    private func add(_ s: Snippet) { editing = nil; withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { fresh = s } }

    private func remove(_ s: Snippet) {
        guard let i = library.snippets.firstIndex(where: { $0.id == s.id }) else { return }
        library.snippets.remove(at: i)
        hub.say(L("O‘chirildi: ", "Удалено: ", "Removed: ") + s.trigger) { [library] in library.snippets.insert(s, at: min(i, library.snippets.count)) }
    }
}

/// What you say, and what gets typed.
private struct SnippetFace: View {
    let s: Snippet
    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            HStack(spacing: 9) {
                Image(systemName: "waveform").font(.system(size: 13, weight: .semibold))
                Text(s.trigger).font(.ovoz(14, .semibold)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.key))
            .frame(width: 210, alignment: .leading)
            Text(s.text).font(.ovoz(14.5)).lineSpacing(4).lineLimit(4).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 9).frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct SnippetRow: View {
    let s: Snippet
    let edit: () -> Void, copy: () -> Void, remove: () -> Void
    @State private var over = false

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button(action: edit) { SnippetFace(s: s).contentShape(Rectangle()) }.buttonStyle(.plain).help(L("O‘zgartirish", "Изменить", "Edit"))
            HStack(spacing: 0) {
                IconButton(symbol: "doc.on.doc", label: L("Nusxalash", "Скопировать", "Copy"), action: copy)
                IconButton(symbol: "pencil", label: L("O‘zgartirish", "Изменить", "Edit"), action: edit)
                IconButton(symbol: "trash", label: L("O‘chirish", "Удалить", "Delete"), action: remove)
            }
            .padding(.top, 5).shown(over)
        }
        .padding(.horizontal, 14).padding(.vertical, 13)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.soft).opacity(over ? 1 : 0))
        .padding(.horizontal, -14).contentShape(Rectangle()).onHover { over = $0 }
        .contextMenu {
            Button(L("Nusxalash", "Скопировать", "Copy"), action: copy)
            Button(L("O‘zgartirish", "Изменить", "Edit"), action: edit)
            Button(L("O‘chirish", "Удалить", "Delete"), role: .destructive, action: remove)
        }
    }
}

private struct SnippetEditor: View {
    @State var snippet: Snippet
    let save: (Snippet) -> Void, cancel: () -> Void
    @State private var focus = 0

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Labeled(L("Siz aytasiz", "Вы говорите", "You say")) { Field(prompt: L("mening pochtam", "моя почта", "my email"), text: $snippet.trigger, focus: focus) }.frame(width: 230)
            VStack(alignment: .leading, spacing: 12) {
                Labeled(L("Ovoz yozadi", "Ovoz пишет", "Ovoz types")) { TextArea(text: $snippet.text, prompt: "aziz@example.uz") }
                HStack(spacing: 8) {
                    Button(L("Saqlash", "Сохранить", "Save")) { save(clean) }.buttonStyle(Cap(small: true)).disabled(clean.trigger.isEmpty || clean.text.isEmpty).keyboardShortcut(.return, modifiers: .command)
                    Button(L("Bekor", "Отмена", "Cancel"), action: cancel).buttonStyle(Cap(kind: .line, small: true)).keyboardShortcut(.cancelAction)
                }
            }
        }
        .onAppear { focus += 1 }
    }
    private var clean: Snippet {
        var s = snippet
        s.trigger = s.trigger.trimmingCharacters(in: .whitespacesAndNewlines)
        s.text = s.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return s
    }
}

/// Several lines of text on the same ground as Field; Return makes a new line.
struct TextArea: View {
    @Binding var text: String
    let prompt: String
    @FocusState private var focused: Bool
    @Environment(\.controlName) private var name

    var body: some View {
        Growing(name: name, text: $text, size: 14, focus: $focused).frame(minHeight: 60, alignment: .top)
            .overlay(alignment: .topLeading) { if text.isEmpty { Text(prompt).font(.ovoz(14)).foregroundStyle(Theme.muted).padding(.leading, 5).allowsHitTesting(false) } }
            .padding(.horizontal, 9).padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.soft).onTapGesture { focused = true })     // the editor is only as high as its text
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Theme.accent, lineWidth: 2).opacity(focused ? 1 : 0))
            .animation(.easeOut(duration: 0.12), value: focused)
    }
}
