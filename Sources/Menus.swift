import AppKit

extension Controller {
    // MARK: menu bar icon

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if let setupError { menu.addItem(withTitle: setupError, action: nil, keyEquivalent: "").image = symbol("exclamationmark.triangle") }
        if !license.active { add(L("Kalitni kiritish…", "Ввести ключ…", "Enter your key…"), "key", #selector(showLicense), to: menu) }
        if !Inserter.trusted { add(L("Sozlashni tugatish…", "Завершить настройку…", "Finish setting up…"), "exclamationmark.circle", #selector(showOnboarding), to: menu) }
        add(phase == .idle ? L("Gapirishni boshlash", "Начать диктовку", "Start dictating") : L("Gapirishni tugatish", "Закончить диктовку", "Finish dictating"),
            "mic", #selector(toggle), to: menu)
        if library.last != nil { add(L("Oxirgisini yana qo‘yish", "Вставить последнее ещё раз", "Paste the last one again"), "arrow.uturn.down", #selector(pasteLast), to: menu) }

        if !library.history.isEmpty {
            menu.addItem(.separator())
            menu.addItem(.sectionHeader(title: L("Nusxalash", "Скопировать", "Copy")))
            for e in library.history.prefix(4) {
                let flat = e.text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                let i = add(flat.count > 44 ? flat.prefix(42) + "…" : flat, nil, #selector(copyRecent), to: menu)
                i.representedObject = e.text
                i.toolTip = e.text
            }
        }
        menu.addItem(.separator())
        add(L("Tillar", "Языки", "Languages"), "globe", nil, to: menu).submenu = languageMenu()
        add(L("Mikrofon", "Микрофон", "Microphone"), "mic.badge.plus", nil, to: menu).submenu = microphoneMenu()
        add(L("Yozuvdan matn…", "Текст из записи…", "Transcribe a recording…"), "play.rectangle", #selector(transcribeFiles), to: menu)
        menu.addItem(.separator())
        add(L("Ovoz’ni ochish", "Открыть Ovoz", "Open Ovoz"), "macwindow", #selector(showHub), "o", to: menu)
        add(L("Sozlamalar…", "Настройки…", "Settings…"), "gearshape", #selector(showSettings), ",", to: menu)
        add(L("Chiqish", "Выйти", "Quit Ovoz"), "power", #selector(quit), "q", to: menu)
    }

    @discardableResult
    private func add(_ title: some StringProtocol, _ image: String?, _ action: Selector?, _ key: String = "", to m: NSMenu) -> NSMenuItem {
        let i = m.addItem(withTitle: String(title), action: action, keyEquivalent: key)
        i.target = self
        i.image = image.flatMap(symbol)
        return i
    }
    private func symbol(_ name: String) -> NSImage? { NSImage(systemSymbolName: name, accessibilityDescription: nil) }

    /// Listen for all chosen languages, or for just one of them.
    private func languageMenu() -> NSMenu {
        let m = NSMenu()
        if settings.languages.count > 1 {
            let auto = add(L("O‘zi aniqlasin", "Определять самому", "Detect by itself"), nil, #selector(listenOnly), to: m)
            auto.state = settings.only == nil ? .on : .off
            m.addItem(.separator())
        }
        for code in settings.languages {
            let i = add(Catalog.language(code)?.native ?? code, nil, #selector(listenOnly), to: m)
            i.representedObject = code
            i.state = settings.languages.count == 1 || settings.only == code ? .on : .off
        }
        m.addItem(.separator())
        add(L("Til qo‘shish…", "Добавить язык…", "Add a language…"), nil, #selector(showLanguages), to: m)
        return m
    }

    private func microphoneMenu() -> NSMenu {
        let m = NSMenu()
        add(L("Mac tanlagani", "Как в системе", "The Mac’s choice"), nil, #selector(useMicrophone), to: m).state = settings.micUID.isEmpty ? .on : .off
        m.addItem(.separator())
        for d in AudioDevices.inputs() {
            let i = add(d.name, nil, #selector(useMicrophone), to: m)
            i.representedObject = d.uid
            i.state = settings.micUID == d.uid ? .on : .off
        }
        return m
    }

    @objc private func copyRecent(_ i: NSMenuItem) {
        guard let t = i.representedObject as? String else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(t, forType: .string)
        flash(L("Nusxalandi", "Скопировано", "Copied"))
    }
    @objc private func listenOnly(_ i: NSMenuItem) { settings.only = settings.languages.count > 1 ? i.representedObject as? String : nil }
    @objc private func useMicrophone(_ i: NSMenuItem) { settings.micUID = i.representedObject as? String ?? "" }

    @objc func quit() { NSApp.terminate(nil) }
    @objc func showHub() { HubWindow.show(self, page: nil) }
    @objc func showSettings() { HubWindow.show(self, page: .settings) }
    @objc func showLanguages() { HubWindow.show(self, page: .languages) }
    @objc func showOnboarding() { OnboardingWindow.show(self) }
    @objc func showLicense() { OnboardingWindow.show(self, at: .license) }

    /// ⌘Z: what was just deleted comes back first, even with the cursor in a text box, which would answer ⌘Z itself.
    @objc func takeBack(_ sender: Any?) {
        if let t = HubWindow.hub.toast, t.undo != nil { HubWindow.hub.takeBack(t) } else { NSApp.sendAction(Selector(("undo:")), to: nil, from: sender) }
    }

    // MARK: the app's own menus

    /// Seen while a window is open. The Edit menu is also what makes ⌘C, ⌘V and ⌘Z work in Ovoz's own text fields,
    /// and so what lets dictated text land there.
    func buildMainMenu() {
        let main = NSMenu()
        func menu(_ title: String, _ build: (NSMenu) -> Void) {
            let m = NSMenu(title: title)
            build(m)
            main.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = m
        }
        func item(_ m: NSMenu, _ title: String, _ action: Selector, _ key: String = "", _ mods: NSEvent.ModifierFlags = .command, mine: Bool = false) {
            let i = m.addItem(withTitle: title, action: action, keyEquivalent: key)
            i.keyEquivalentModifierMask = mods
            if mine { i.target = self }
        }
        menu("Ovoz") { m in
            item(m, L("Sozlamalar…", "Настройки…", "Settings…"), #selector(showSettings), ",", mine: true)
            m.addItem(.separator())
            item(m, L("Ovoz’ni yashirish", "Скрыть Ovoz", "Hide Ovoz"), #selector(NSApplication.hide(_:)), "h")
            item(m, L("Boshqalarni yashirish", "Скрыть остальные", "Hide Others"), #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option])
            m.addItem(.separator())
            item(m, L("Ovoz’dan chiqish", "Завершить Ovoz", "Quit Ovoz"), #selector(quit), "q", mine: true)
        }
        menu(L("Fayl", "Файл", "File")) { m in
            item(m, L("Yangi eslatma", "Новая заметка", "New Note"), #selector(newNote), "n", mine: true)
            item(m, L("Yozuvdan matn…", "Текст из записи…", "Transcribe a Recording…"), #selector(transcribeFiles), "o", mine: true)
            m.addItem(.separator())
            item(m, L("Oynani yopish", "Закрыть окно", "Close Window"), #selector(NSWindow.performClose(_:)), "w")
        }
        menu(L("Tahrir", "Правка", "Edit")) { m in
            item(m, L("Qaytarish", "Отменить", "Undo"), #selector(takeBack), "z", mine: true)
            item(m, L("Yana qilish", "Повторить", "Redo"), Selector(("redo:")), "z", [.command, .shift])
            m.addItem(.separator())
            item(m, L("Kesish", "Вырезать", "Cut"), #selector(NSText.cut(_:)), "x")
            item(m, L("Nusxalash", "Скопировать", "Copy"), #selector(NSText.copy(_:)), "c")
            item(m, L("Qo‘yish", "Вставить", "Paste"), #selector(NSText.paste(_:)), "v")
            item(m, L("Hammasini belgilash", "Выделить всё", "Select All"), #selector(NSText.selectAll(_:)), "a")
            m.addItem(.separator())
            item(m, L("Qidirish", "Найти", "Find"), #selector(find), "f", mine: true)
        }
        menu(L("Ko‘rinish", "Вид", "View")) { m in
            for (n, p) in Page.allCases.enumerated() {
                let i = m.addItem(withTitle: p.name, action: #selector(openPage), keyEquivalent: "\(n + 1)")
                i.target = self
                i.representedObject = p.rawValue
            }
            m.addItem(.separator())
            item(m, L("To‘liq ekran", "На весь экран", "Enter Full Screen"), #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control])
        }
        menu(L("Oyna", "Окно", "Window")) { m in
            item(m, L("Yig‘ish", "Свернуть", "Minimize"), #selector(NSWindow.performMiniaturize(_:)), "m")
            item(m, L("Kattalashtirish", "Изменить масштаб", "Zoom"), #selector(NSWindow.performZoom(_:)))
        }
        NSApp.mainMenu = main
    }

    @objc private func openPage(_ i: NSMenuItem) { HubWindow.show(self, page: (i.representedObject as? String).flatMap(Page.init)) }
    @objc private func newNote() { HubWindow.show(self, page: .notes); HubWindow.hub.wantsNote = true }
    /// ⌘F: the search of the page that's open, or the history's where there's none.
    @objc private func find() {
        let hub = HubWindow.hub
        let here = hub.page == .languages || hub.page == .notes && library.notes.count > NotesPage.few || hub.page == .dictionary && library.dictionary.count > DictionaryPage.few
        HubWindow.show(self, page: here ? nil : .history)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { hub.find += 1 }
    }
}
