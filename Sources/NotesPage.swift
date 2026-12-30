import SwiftUI

/// Longer thoughts: a list, and the open note beside it.
struct NotesPage: View {
    @ObservedObject var library: Library
    @ObservedObject var settings: Settings
    @ObservedObject var hub: Hub
    @State private var open: UUID?
    @State private var search = ""
    static let few = 7                  // more than these need a search
    @FocusState private var typing: Place?
    private enum Place { case title, body }

    var body: some View {
        Group {
            if library.notes.isEmpty { nothing }
            else {
                HStack(spacing: 0) {
                    list.frame(width: 272)
                    Theme.line.frame(width: 1)
                    if let n = library.notes.first(where: { $0.id == open }) { editor(n) } else { Color.clear }
                }
            }
        }
        .onAppear { if open == nil { open = library.notes.first?.id }; makeIfAsked() }
        .onChange(of: hub.wantsNote) { makeIfAsked() }
        .onChange(of: open) { dropEmpty() }
        .onChange(of: search) { if let first = shown.first, !shown.contains(where: { $0.id == open }) { open = first.id } }
        .onDisappear { open = nil; dropEmpty() }
    }

    private var nothing: some View {
        Sheet(title: L("Ovoz chiqarib o‘ylang", "Думайте вслух", "Think out loud"),
              note: L("Uzun fikr, reja yoki maktub uchun joy. Eslatma oching, tugmani bosib turing va to‘xtamay gapiring.",
                      "Место для длинной мысли, плана или письма. Откройте заметку, удерживайте клавишу и говорите без остановки.",
                      "Room for a long thought, a plan or a letter. Open a note, hold the key and keep talking.")) {
            HStack(spacing: 14) {
                Button(L("Yangi eslatma", "Новая заметка", "New note")) { make() }.buttonStyle(Cap())
                Text("⌘N").note()
            }
            .padding(.top, 10)
        }
    }

    // MARK: list

    private var list: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(Page.notes.name).heading(27).accessibilityAddTraits(.isHeader)
                Spacer()
                IconButton(symbol: "square.and.pencil", label: L("Yangi eslatma (⌘N)", "Новая заметка (⌘N)", "New note (⌘N)"), size: 15) { make() }
            }
            .padding(.leading, 38).padding(.trailing, 14).padding(.top, 32).padding(.bottom, 14)
            if library.notes.count > NotesPage.few || !search.isEmpty {
                Field(prompt: L("Qidirish", "Поиск", "Search"), text: $search, symbol: "magnifyingglass", focus: hub.find).padding(.leading, 24).padding(.trailing, 14).padding(.bottom, 10)
            }
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(shown) { n in
                        NoteRow(note: n, on: n.id == open, pick: { open = n.id }, copy: { hub.copy(n.plain) }, delete: { delete(n.id) })
                    }
                    if shown.isEmpty { Text(L("Bunday eslatma yo‘q", "Такой заметки нет", "No such note")).note(14).frame(maxWidth: .infinity, alignment: .leading).padding(14) }
                }
                .padding(.leading, 24).padding(.trailing, 14).padding(.bottom, 24)
            }
        }
    }

    private var shown: [Note] {
        let q = search.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? library.notes : library.notes.filter { $0.text.has(q) }
    }

    // MARK: editor

    private func editor(_ n: Note) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 2) {
                TextField("", text: bind(n.id, \.title), prompt: Text(L("Sarlavha", "Заголовок", "Title")).foregroundStyle(Theme.muted), axis: .vertical)
                    .textFieldStyle(.plain).heading(25).focused($typing, equals: .title).onSubmit { typing = .body }
                    .accessibilityLabel(L("Sarlavha", "Заголовок", "Title"))
                Spacer(minLength: 12)
                IconButton(symbol: "doc.on.doc", label: L("Nusxalash", "Скопировать", "Copy")) { hub.copy(n.plain) }
                IconButton(symbol: "trash", label: L("O‘chirish", "Удалить", "Delete")) { delete(n.id) }
            }
            .padding(.leading, 40).padding(.trailing, 26).padding(.top, 33)
            TextEditor(text: bind(n.id, \.body))
                .font(.ovoz(15)).lineSpacing(6).scrollContentBackground(.hidden).focused($typing, equals: .body)
                .accessibilityLabel(L("Eslatma matni", "Текст заметки", "Note text"))
                .overlay(alignment: .topLeading) {
                    if n.body.isEmpty {
                        HStack(spacing: 7) {
                            Text(L("Yozing yoki", "Пишите или удерживайте", "Type, or hold"))
                            Keycap(text: settings.talkKey.short, talk: true, size: 11)
                            Text(L("ni bosib turib gapiring", "и говорите", "and speak"))
                        }
                        .font(.ovoz(15)).foregroundStyle(Theme.muted).padding(.leading, 5).allowsHitTesting(false)
                    }
                }
                .faded(bottom: 16).padding(.leading, 35).padding(.trailing, 30).padding(.top, 14)
            Text(words(n.words) + " · " + n.date.dayName + ", " + n.date.clock).note(12.5)
                .padding(.leading, 40).padding(.vertical, 16)
        }
        .frame(maxWidth: 820).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .id(n.id)       // a fresh editor per note, so undo never reaches into another one
    }

    /// By ID, not by position: the list may change while a field still holds the binding. The note being written goes on top.
    private func bind(_ id: UUID, _ part: WritableKeyPath<Note, String>) -> Binding<String> {
        Binding(get: { library.notes.first { $0.id == id }?[keyPath: part] ?? "" }, set: { new in
            guard let i = library.notes.firstIndex(where: { $0.id == id }), library.notes[i][keyPath: part] != new else { return }
            var all = library.notes, n = all.remove(at: i)
            n[keyPath: part] = new
            n.date = Date()
            all.insert(n, at: 0)
            if i == 0 { library.notes = all } else { withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) { library.notes = all } }
        })
    }

    private func makeIfAsked() { if hub.wantsNote { hub.wantsNote = false; make() } }

    private func make() {
        search = ""
        dropEmpty()
        let n = Note(text: "")
        library.notes.insert(n, at: 0)
        open = n.id
        DispatchQueue.main.async { typing = .body }
    }

    private func delete(_ id: UUID) {
        guard let i = library.notes.firstIndex(where: { $0.id == id }) else { return }
        let gone = library.notes.remove(at: i)
        if open == id { open = library.notes.indices.contains(i) ? library.notes[i].id : library.notes.last?.id }
        guard !gone.plain.isEmpty else { return }
        hub.say(L("Eslatma o‘chirildi", "Заметка удалена", "Note deleted")) { [library] in
            library.notes.insert(gone, at: min(i, library.notes.count))
            open = gone.id
        }
    }

    private func dropEmpty() { if library.notes.contains(where: { $0.plain.isEmpty && $0.id != open }) { library.notes.removeAll { $0.plain.isEmpty && $0.id != open } } }
}

private extension Note {
    var plain: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    var words: Int { text.split { $0.isWhitespace }.count }
}

private struct NoteRow: View {
    let note: Note
    let on: Bool
    let pick: () -> Void, copy: () -> Void, delete: () -> Void
    @State private var over = false

    var body: some View {
        let lines = note.plain.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        Button(action: pick) {
            VStack(alignment: .leading, spacing: 3) {
                Text(lines.first ?? L("Yangi eslatma", "Новая заметка", "New note")).font(.ovoz(14, .semibold)).lineLimit(1)
                (Text(Calendar.current.isDateInToday(note.date) ? note.date.clock : note.date.written("dMMM")).foregroundStyle(Theme.ink)
                 + Text("  " + (lines.dropFirst().first ?? ""))).note(12.5).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.soft).opacity(on ? 1 : over ? 0.55 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { over = $0 }.accessibilityAddTraits(on ? .isSelected : [])
        .contextMenu {
            Button(L("Nusxalash", "Скопировать", "Copy"), action: copy)
            Button(L("O‘chirish", "Удалить", "Delete"), role: .destructive, action: delete)
        }
    }
}
