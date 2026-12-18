import AppKit
import AVFoundation
import SwiftUI

enum Page: String, CaseIterable, Identifiable, Hashable {
    case home, dictionary, snippets, style, notes, languages, settings
    var id: String { rawValue }
    var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
    var icon: String {
        ["home": "house", "dictionary": "character.book.closed", "snippets": "text.badge.plus", "style": "textformat",
         "notes": "note.text", "languages": "globe", "settings": "gearshape"][rawValue]!
    }
    static let main: [Page] = [.home, .dictionary, .snippets, .style, .notes]
}

/// The main window. The app shows in the Dock and ⌘Tab only while it's open.
final class HubWindow: NSObject, NSWindowDelegate {
    private static var current: HubWindow?
    private let window: NSWindow
    private let nav = NavState()

    final class NavState: ObservableObject { @Published var page: Page? = .home }

    static func show(_ c: Controller, page: Page?) {
        if current == nil { current = HubWindow(c) }
        if let page { current!.nav.page = page }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        current!.window.makeKeyAndOrderFront(nil)
    }

    private init(_ c: Controller) {
        let host = NSHostingController(rootView: HubView(c: c, settings: c.settings, library: c.library,
                                                         downloader: c.downloader, nav: nav))
        host.sizingOptions = []                       // the user sizes the window, not the page's content
        host.sceneBridgingOptions = [.toolbars, .title]
        window = NSWindow(contentViewController: host)
        super.init()
        window.title = "Ovoz"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 760, height: 500)
        window.setContentSize(NSSize(width: 920, height: 620))
        window.center()
        window.setFrameAutosaveName("OvozWindow")
        window.delegate = self
    }

    func windowWillClose(_ n: Notification) { NSApp.setActivationPolicy(.accessory) }
}

struct HubView: View {
    let c: Controller
    @ObservedObject var settings: Settings
    @ObservedObject var library: Library
    @ObservedObject var downloader: Downloader
    @ObservedObject var nav: HubWindow.NavState

    var body: some View {
        NavigationSplitView {
            List(selection: $nav.page) {
                Section { ForEach(Page.main) { Label($0.title, systemImage: $0.icon).tag($0) } }
                Section {
                    Label(Page.languages.title, systemImage: Page.languages.icon).tag(Page.languages)
                    Label(Page.settings.title, systemImage: Page.settings.icon).tag(Page.settings)
                }
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 260)
        } detail: {
            Group {
                switch nav.page ?? .home {
            case .home: HomePage(c: c, settings: settings, library: library)
            case .dictionary: DictionaryPage(library: library)
            case .snippets: SnippetsPage(library: library)
            case .style: StylePage(settings: settings)
            case .notes: NotesPage(library: library, settings: settings)
            case .languages: LanguagesPage(c: c, settings: settings, downloader: downloader)
                case .settings: SettingsPage(c: c, settings: settings)
                }
            }
            // on every page, so the toolbar keeps one height and pages don't jump when you switch
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    Menu {
                        ForEach(settings.languages, id: \.self) { Text(Catalog.language($0)?.native ?? $0) }
                        Divider()
                        Button("Edit Languages…") { nav.page = .languages }
                    } label: {
                        Label("Languages", systemImage: "globe")
                    }
                    .help("Listening for " + settings.languages.compactMap { Catalog.language($0)?.name }.joined(separator: ", "))
                }
            }
        }
    }
}

// MARK: - Home

struct HomePage: View {
    let c: Controller
    @ObservedObject var settings: Settings
    @ObservedObject var library: Library
    @State private var search = ""

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if groups.isEmpty {
                if library.history.isEmpty {
                    ContentUnavailableView("Nothing dictated yet", systemImage: "waveform",
                                           description: Text("Click into any text field, hold \(settings.talkKey.short) and speak."))
                } else {
                    ContentUnavailableView.search(text: search)
                }
                Spacer(minLength: 0)
            } else {
                List {
                    ForEach(groups, id: \.0) { day, entries in
                        Section(day) { ForEach(entries) { HistoryRow(entry: $0, library: library) } }
                    }
                }
                .listStyle(.inset)
            }
        }
        .navigationTitle("Home")
        .searchable(text: $search, placement: .toolbar, prompt: "Search history")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text("Hold")
                    Keycap(text: settings.talkKey.short, large: true)
                    Text("to dictate")
                }
                .font(.system(size: 22, weight: .semibold))
                Text("Double-tap for hands-free. Esc cancels.")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !library.history.isEmpty {
                stat(library.totalWords.formatted(), "words")
                if library.wordsPerMinute > 0 { stat("\(library.wordsPerMinute)", "words a minute") }
                if library.streak > 1 { stat("\(library.streak)", "days in a row") }
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 20)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(value).font(.system(size: 20, weight: .semibold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var groups: [(String, [HistoryEntry])] {
        let q = search.trimmingCharacters(in: .whitespaces)
        let list = q.isEmpty ? library.history : library.history.filter { $0.text.localizedCaseInsensitiveContains(q) }
        let cal = Calendar.current
        var out: [(String, [HistoryEntry])] = []
        for e in list {
            let day = cal.isDateInToday(e.date) ? "Today" : cal.isDateInYesterday(e.date) ? "Yesterday"
                : e.date.formatted(.dateTime.weekday(.wide).day().month(.wide))
            if out.last?.0 == day { out[out.count - 1].1.append(e) } else { out.append((day, [e])) }
        }
        return out
    }
}

struct HistoryRow: View {
    let entry: HistoryEntry
    @ObservedObject var library: Library
    @State private var hover = false
    @State private var showRaw = false
    @State private var copied = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(showRaw ? entry.raw : entry.text)
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Text(entry.date, format: .dateTime.hour().minute())
                    if !entry.app.isEmpty { Text(entry.app) }
                    if showRaw { Text("Before clean-up") }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Button(action: copy) {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
            }
            .buttonStyle(.borderless).help("Copy")
            .opacity(hover || copied ? 1 : 0)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .contextMenu {
            Button("Copy", action: copy)
            if entry.raw != entry.text { Button(showRaw ? "Show Final Text" : "Show What Was Heard") { showRaw.toggle() } }
            Divider()
            Button("Delete", role: .destructive) { library.history.removeAll { $0.id == entry.id } }
        }
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(entry.text, forType: .string)
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
    }
}

// MARK: - Dictionary and snippets

struct DictionaryPage: View {
    @ObservedObject var library: Library
    @State private var word = ""
    @State private var heard = ""
    @State private var selection = Set<UUID>()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                TextField("Word or name", text: $word)
                TextField("Ovoz writes it as (optional)", text: $heard)
                Button("Add", action: add).disabled(word.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .textFieldStyle(.roundedBorder).onSubmit(add).padding(12)
            Divider()
            if library.dictionary.isEmpty {
                ContentUnavailableView("No words yet", systemImage: "character.book.closed",
                                       description: Text("Add names and terms Ovoz should always spell your way."))
                    .frame(maxHeight: .infinity)
            } else {
                Table(library.dictionary, selection: $selection) {
                    TableColumn("Word", value: \.word)
                    TableColumn("Replaces") { Text($0.heardAs).foregroundStyle(.secondary) }
                }
                .contextMenu(forSelectionType: UUID.self) { ids in
                    Button("Delete", role: .destructive) { delete(ids) }.disabled(ids.isEmpty)
                }
                .onDeleteCommand { delete(selection) }
            }
        }
        .navigationTitle("Dictionary")
    }

    private func add() {
        let w = word.trimmingCharacters(in: .whitespaces)
        guard !w.isEmpty else { return }
        library.dictionary.insert(DictionaryEntry(word: w, heardAs: heard.trimmingCharacters(in: .whitespaces)), at: 0)
        word = ""; heard = ""
    }

    private func delete(_ ids: Set<UUID>) { library.dictionary.removeAll { ids.contains($0.id) } }
}

struct SnippetsPage: View {
    @ObservedObject var library: Library
    @State private var trigger = ""
    @State private var text = ""
    @State private var selection = Set<UUID>()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                TextField("When I say", text: $trigger).frame(maxWidth: 220)
                TextField("Type this", text: $text)
                Button("Add", action: add).disabled(trigger.trimmingCharacters(in: .whitespaces).isEmpty || text.isEmpty)
            }
            .textFieldStyle(.roundedBorder).onSubmit(add).padding(12)
            Divider()
            if library.snippets.isEmpty {
                ContentUnavailableView("No snippets yet", systemImage: "text.badge.plus",
                                       description: Text("Say a short phrase, get your email address, a link or a sign-off."))
                    .frame(maxHeight: .infinity)
            } else {
                Table(library.snippets, selection: $selection) {
                    TableColumn("When I say", value: \.trigger).width(min: 120, ideal: 180, max: 260)
                    TableColumn("Ovoz types") { Text($0.text).lineLimit(2).foregroundStyle(.secondary) }
                }
                .contextMenu(forSelectionType: UUID.self) { ids in
                    Button("Delete", role: .destructive) { delete(ids) }.disabled(ids.isEmpty)
                }
                .onDeleteCommand { delete(selection) }
            }
        }
        .navigationTitle("Snippets")
    }

    private func add() {
        let t = trigger.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, !text.isEmpty else { return }
        library.snippets.insert(Snippet(trigger: t, text: text), at: 0)
        trigger = ""; text = ""
    }

    private func delete(_ ids: Set<UUID>) { library.snippets.removeAll { ids.contains($0.id) } }
}

// MARK: - Style

struct StylePage: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Form {
            ForEach(AppCategory.allCases) { cat in
                Section {
                    Picker(cat.title, selection: Binding(get: { settings.style(for: cat) },
                                                         set: { settings.styles[cat.rawValue] = $0.rawValue })) {
                        ForEach(Style.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text(settings.style(for: cat).example).foregroundStyle(.secondary)
                } footer: {
                    Text(cat.apps).font(.caption).foregroundStyle(.tertiary)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Style")
    }
}

// MARK: - Notes

struct NotesPage: View {
    @ObservedObject var library: Library
    @ObservedObject var settings: Settings
    @State private var selected: UUID?

    var body: some View {
        HStack(spacing: 0) {
            List(selection: $selected) {
                ForEach(library.notes) { n in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(n.title).lineLimit(1)
                        Text(n.date, format: .dateTime.day().month().hour().minute()).font(.caption).foregroundStyle(.secondary)
                    }
                    .tag(n.id)
                    .contextMenu { Button("Delete", role: .destructive) { delete(n.id) } }
                }
            }
            .frame(width: 220)
            .onDeleteCommand { if let selected { delete(selected) } }
            Divider()
            if let i = library.notes.firstIndex(where: { $0.id == selected }) {
                TextEditor(text: Binding(get: { library.notes[i].text },
                                         set: { library.notes[i].text = $0; library.notes[i].date = Date() }))
                    .font(.system(size: 14)).lineSpacing(3).scrollContentBackground(.hidden)
                    .padding(.horizontal, 20).padding(.vertical, 16)
            } else {
                ContentUnavailableView {
                    Label("No note selected", systemImage: "note.text")
                } description: {
                    Text("For longer thoughts: start a note, hold \(settings.talkKey.short) and keep talking.")
                } actions: {
                    Button("New Note", action: newNote)
                }
            }
        }
        .navigationTitle("Notes")
        .toolbar { ToolbarItem { Button(action: newNote) { Label("New Note", systemImage: "square.and.pencil") } } }
        .onAppear { if selected == nil { selected = library.notes.first?.id } }
        .onChange(of: selected) { library.notes.removeAll { $0.text.isEmpty && $0.id != selected } }
    }

    private func newNote() {
        let n = Note(text: "")
        library.notes.insert(n, at: 0)
        selected = n.id
    }

    private func delete(_ id: UUID) {
        library.notes.removeAll { $0.id == id }
        if selected == id { selected = library.notes.first?.id }
    }
}

// MARK: - Languages

struct LanguagesPage: View {
    let c: Controller
    @ObservedObject var settings: Settings
    @ObservedObject var downloader: Downloader
    @State private var adding = false
    @State private var variantChoices: [String: [String]] = [:]

    var body: some View {
        List {
            Section {
                ForEach(settings.languages, id: \.self) { row($0) }
                    .onMove { settings.languages.move(fromOffsets: $0, toOffset: $1) }
            } footer: {
                Text("Ovoz tells these apart by itself. Drag to reorder: when unsure, it picks the first.")
                    .font(.caption).foregroundStyle(.secondary).padding(.top, 6)
            }
        }
        .listStyle(.inset)
        .navigationTitle("Languages")
        .toolbar { ToolbarItem { Button { adding = true } label: { Label("Add Languages", systemImage: "plus") } } }
        .sheet(isPresented: $adding) { AddLanguages(settings: settings, close: { adding = false }) }
        .onAppear(perform: loadVariants)
        .onChange(of: settings.languages) { loadVariants() }
        .onReceive(downloader.$progress) { _ in loadVariants() }
    }

    private func row(_ code: String) -> some View {
        let l = Catalog.language(code)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(l?.native ?? code)
                Text(l?.name ?? code).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let choices = variantChoices[code], choices.count > 1 {
                Picker("Script", selection: Binding(get: { settings.variants[code] ?? choices[0] }, set: { settings.variants[code] = $0 })) {
                    ForEach(choices, id: \.self) { Text(variantName($0)).tag($0) }
                }
                .labelsHidden().frame(width: 200)
            }
            status(l).frame(width: 96, alignment: .trailing)
            Button { settings.languages.removeAll { $0 == code } } label: { Image(systemName: "minus.circle") }
                .buttonStyle(.borderless).help("Remove \(l?.name ?? code)")
                .disabled(settings.languages.count == 1)
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private func status(_ l: Catalog.Language?) -> some View {
        if let l {
            if let p = downloader.progress[l.pack] {
                ProgressView(value: p).frame(width: 80)
            } else if downloader.failed[l.pack] != nil {
                Button("Try Again") { downloader.download(l.pack) }.controlSize(.small)
            } else if Engine.isInstalled(l.pack) {
                Label("Ready", systemImage: "checkmark.circle.fill").labelStyle(.iconOnly).foregroundStyle(.green).help("Downloaded")
            } else {
                Button("Download") { downloader.download(l.pack) }.controlSize(.small)
            }
        }
    }

    private func loadVariants() {
        let langs = settings.languages
        c.asr.queue.async {
            var out: [String: [String]] = [:]
            for code in langs {
                guard let l = Catalog.language(code), Engine.isInstalled(l.pack) else { continue }
                out[code] = c.asr.codes(l.pack).filter { Catalog.base($0) == code }
            }
            DispatchQueue.main.async { variantChoices = out }
        }
    }

    private func variantName(_ code: String) -> String {
        let names = ["Latn": "Latin", "Cyrl": "Cyrillic", "Latin-Russian": "Latin, Russian words in Cyrillic",
                     "Hans": "Simplified", "Hant": "Traditional", "Hira": "Hiragana", "Kana": "Katakana", "Jpan": "Kanji and kana"]
        let parts = code.split(separator: "-", maxSplits: 1)
        guard parts.count > 1 else { return "Standard" }
        return names[String(parts[1])] ?? String(parts[1])
    }
}

struct AddLanguages: View {
    @ObservedObject var settings: Settings
    let close: () -> Void
    @State private var search = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add Languages").font(.headline)
            TextField("Search", text: $search).textFieldStyle(.roundedBorder)
            List(filtered) { l in
                Toggle(isOn: Binding(get: { settings.languages.contains(l.code) }, set: { on in
                    if on { settings.languages.append(l.code) }
                    else if settings.languages.count > 1 { settings.languages.removeAll { $0 == l.code } }
                })) {
                    Text(l.native)
                    Text(l.name)
                }
                .toggleStyle(.checkbox)
            }
            .listStyle(.inset)
            HStack {
                Text("About 35 MB each, downloaded once.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Done", action: close).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20).frame(width: 420, height: 520)
    }

    private var filtered: [Catalog.Language] {
        let q = search.trimmingCharacters(in: .whitespaces)
        let all = Catalog.languages.sorted { $0.name < $1.name }
        return q.isEmpty ? all : all.filter { $0.name.localizedCaseInsensitiveContains(q) || $0.native.localizedCaseInsensitiveContains(q) }
    }
}

// MARK: - Settings

struct SettingsPage: View {
    let c: Controller
    @ObservedObject var settings: Settings
    @State private var mics: [InputDevice] = []
    @State private var login = false
    @State private var micOK = false
    @State private var axOK = false
    @State private var fnConflict = false
    private let timer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section("General") {
                Picker("Appearance", selection: $settings.appearance) { ForEach(Appearance.allCases) { Text($0.title).tag($0) } }
                Picker("Show the pill", selection: $settings.pill) { ForEach(PillMode.allCases) { Text($0.title).tag($0) } }
                Toggle("Open at login", isOn: Binding(get: { login }, set: { c.launchAtLogin = $0; login = c.launchAtLogin }))
            }
            Section("Keyboard") {
                Picker("Hold to talk", selection: $settings.talkKey) { ForEach(TalkKey.allCases) { Text($0.title).tag($0) } }
                if settings.talkKey == .fn && fnConflict {
                    LabeledContent {
                        Button("Fix in Settings…") { FnKey.openSettings() }
                    } label: {
                        Text("fn also \(FnKey.conflictName)")
                        Text("Set “Press 🌐 key to” to “Do Nothing”.")
                    }
                }
                Picker(selection: $settings.toggleCombo) { ForEach(Combo.toggles) { Text($0.title).tag($0) } } label: {
                    Text("Start or stop")
                    if c.toggleTaken { Text("Another app uses this shortcut.").foregroundStyle(.orange) }
                }
                Picker("Paste last dictation", selection: $settings.pasteLastCombo) { ForEach(Combo.pastes) { Text($0.title).tag($0) } }
            }
            Section("Writing") {
                Toggle("Remove filler words", isOn: $settings.removeFillers)
                Toggle(isOn: $settings.voiceCommands) {
                    Text("Voice commands")
                    Text("“New line”, “new paragraph”, “scratch that”")
                }
                Toggle("Fit spacing and capitals to the cursor", isOn: $settings.smartSpacing)
                Toggle(isOn: $settings.aiPolish) {
                    Text("Polish with Apple Intelligence")
                    Text(AI.available ? "Applies corrections like “at 2, no, 3”" : AI.unavailableReason)
                }
                .disabled(!AI.available)
                Toggle(isOn: $settings.commandMode) {
                    Text("Command Mode")
                    Text(AI.available ? "Hold ⌃ with \(settings.talkKey.short) and say how to change the selection" : AI.unavailableReason)
                }
                .disabled(!AI.available)
            }
            Section("Sound") {
                Picker("Microphone", selection: $settings.micUID) {
                    Text("System Default").tag("")
                    ForEach(mics) { Text($0.name).tag($0.uid) }
                }
                Toggle("Play sounds", isOn: $settings.sounds)
                Toggle("Mute other audio while dictating", isOn: $settings.muteWhileDictating)
                Toggle("Show words as I speak", isOn: $settings.livePreview)
                Toggle("Restore clipboard after pasting", isOn: $settings.restoreClipboard)
            }
            Section("Permissions") {
                permission("Microphone", micOK) {
                    AVCaptureDevice.requestAccess(for: .audio) { _ in }
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
                }
                permission("Accessibility", axOK) {
                    AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                }
                LabeledContent("Setup guide") { Button("Open") { c.showOnboarding() } }
            }
            Section {
                LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
            } footer: {
                Text("Free and offline. Speech recognition by tinyasr, under GPL-3.0.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        .onAppear { mics = AudioDevices.inputs(); login = c.launchAtLogin; refresh() }
        .onReceive(timer) { _ in refresh() }
    }

    /// Permissions and the fn setting change in System Settings, so look again while the page is open.
    private func refresh() {
        micOK = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        axOK = Inserter.trusted
        fnConflict = FnKey.conflicts
    }

    private func permission(_ name: String, _ ok: Bool, _ fix: @escaping () -> Void) -> some View {
        LabeledContent(name) {
            if ok { Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
            else { Button("Allow…", action: fix) }
        }
    }
}
