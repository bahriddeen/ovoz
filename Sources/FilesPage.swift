import SwiftUI
import UniformTypeIdentifiers

struct FilesPage: View {
    let c: Controller
    @ObservedObject var settings: Settings
    @ObservedObject var library: Library
    @ObservedObject var files: Files
    let hub: Hub
    @State private var above = false            // files are being dragged over the page

    var body: some View {
        Sheet(title: L("Yozuvni matnga aylantiring", "Превратите запись в текст", "Turn a recording into text"),
              note: L("Audio yoki video tashlang. Matn va subtitr shu fayl yoniga saqlanadi, siz esa gapirishda davom etaverasiz.",
                      "Перетащите аудио или видео. Текст и субтитры сохранятся рядом с файлом, а диктовать можно и дальше.",
                      "Drop in audio or video. The text and subtitles are saved next to the file, and you can keep dictating meanwhile.")) {
            drop
            ForEach(files.jobs) { JobRow(job: $0, files: files).padding(.top, 14) }
            if !library.files.isEmpty {
                Text(L("Tayyor matnlar", "Готовые тексты", "Finished")).font(.ovoz(16, .bold)).tracking(-0.3).padding(.top, 34).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
                LazyVStack(spacing: 0) { ForEach(library.files) { TranscriptRow(t: $0, library: library, hub: hub) } }
            }
        }
        .dropDestination(for: URL.self) { urls, _ in take(urls) } isTargeted: { above = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: files.jobs.map(\.id))
        .animation(.easeOut(duration: 0.15), value: above)
    }

    private var drop: some View {
        VStack(spacing: 16) {
            Text(above ? L("Qo‘yib yuboring", "Отпускайте", "Let go") : L("Faylni shu yerga tashlang", "Перетащите файл сюда", "Drop a file here")).heading(20)
            HStack(spacing: 10) {
                Button(L("Fayl tanlash", "Выбрать файл", "Choose a file")) { c.transcribeFiles() }.buttonStyle(Cap(kind: .white))
                if settings.languages.count > 1 {
                    Menu {
                        Picker("", selection: Binding(get: { files.language ?? "" }, set: { files.language = $0.nonEmpty })) {
                            Text(L("Tilni o‘zi aniqlasin", "Определить язык самому", "Detect the language")).tag("")
                            ForEach(settings.languages, id: \.self) { Text(Catalog.language($0)?.native ?? $0).tag($0) }
                        }
                        .pickerStyle(.inline).labelsHidden()
                    } label: {
                        HStack(spacing: 7) {
                            Text(files.language.map { Catalog.language($0)?.native ?? $0 } ?? L("Tilni o‘zi aniqlaydi", "Язык определит сам", "Language: automatic"))
                            Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .bold)).accessibilityHidden(true)
                        }
                        .font(.ovoz(13, .semibold)).padding(.horizontal, 16).frame(height: 40)
                        .background(Capsule().fill(Color(0x7A150D, dark: 0x250806))).contentShape(Capsule())
                    }
                    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                }
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .containerRelativeFrame(.vertical) { page, _ in files.jobs.isEmpty && library.files.isEmpty ? max(196, page - 62) : 196 }     // 62: the page's own margins
        .background(Cloth(voice: c.voice) { Weave(eye: CGPoint(x: $0.width / 2, y: $0.height / 2), first: above ? 150 : 132, gap: 92, thick: 54) })
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .scaleEffect(above ? 1.012 : 1)
    }

    private func take(_ urls: [URL]) -> Bool {
        let media = urls.filter { (UTType(filenameExtension: $0.pathExtension)?.conforms(to: .audiovisualContent) ?? false) }
        if media.isEmpty { hub.say(L("Bu audio yoki video emas", "Это не аудио и не видео", "That’s not audio or video")) } else if c.license.active { files.add(media) } else { c.showLicense() }
        return !media.isEmpty
    }
}

private struct JobRow: View {
    let job: Files.Job
    let files: Files

    var body: some View {
        HStack(spacing: 16) {
            FileIcon(path: job.url.path)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(job.url.lastPathComponent).font(.ovoz(14.5, .semibold)).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    if job.error == nil { Text(job.progress > 0 ? job.progress.formatted(.percent.precision(.fractionLength(0)).locale(Tongue.current.locale)) : L("Navbatda", "В очереди", "Waiting")).note().monospacedDigit() }
                }
                if let e = job.error { Text(e).font(.ovoz(13)).foregroundStyle(Theme.accent) } else { Progress(value: job.progress) }
            }
            IconButton(symbol: "xmark", label: job.error == nil ? L("To‘xtatish", "Остановить", "Stop") : L("Yopish", "Закрыть", "Dismiss")) { files.drop(job.id) }
        }
        .padding(16).background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.soft))
    }
}

/// How far along: a recording whose bars turn red one by one.
struct Progress: View {
    let value: Double
    var body: some View {
        GeometryReader { g in
            let n = max(1, Int(g.size.width / 6))
            HStack(alignment: .center, spacing: 0) {
                ForEach(0..<n, id: \.self) { i in
                    Capsule().fill(Double(i) < value * Double(n) ? Theme.voice : Theme.muted.opacity(0.3))
                        .frame(width: 3, height: 4 + 14 * Weave.hash(i, 2)).frame(width: 6)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 18).animation(.easeOut(duration: 0.3), value: value)
        .accessibilityElement(children: .ignore).accessibilityLabel(L("Bajarildi", "Готово", "Progress")).accessibilityValue(value.formatted(.percent.precision(.fractionLength(0))))
    }
}

private struct FileIcon: View {
    let path: String
    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(for: UTType(filenameExtension: (path as NSString).pathExtension) ?? .audio)).resizable().frame(width: 34, height: 34).accessibilityHidden(true)
    }
}

private struct TranscriptRow: View {
    let t: Transcript
    let library: Library
    let hub: Hub
    @State private var over = false

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            FileIcon(path: t.path)
            VStack(alignment: .leading, spacing: 5) {
                Text(t.name).font(.ovoz(14.5, .semibold)).lineLimit(1).truncationMode(.middle)
                Text([clock(t.seconds), Catalog.language(t.language)?.native ?? "", words(t.text.split { $0.isWhitespace }.count), t.date.dayName].joined(separator: " · ")).note(12.5)
                if !t.saved {
                    Text(L("Fayl yoniga saqlab bo‘lmadi. Matnni shu yerdan nusxalang yoki saqlang.",
                           "Рядом с файлом сохранить не удалось. Скопируйте или сохраните текст отсюда.",
                           "Couldn’t save next to the file. Copy or save the text from here.")).font(.ovoz(12.5)).foregroundStyle(Theme.accent)
                }
                Folded(text: Text(t.text).font(.ovoz(14)), lines: 2).lineSpacing(4).padding(.top, 3)
            }
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                IconButton(symbol: "doc.on.doc", label: L("Nusxalash", "Скопировать", "Copy")) { hub.copy(t.text) }
                Menu {
                    Button(L("Finder’da ko‘rsatish", "Показать в Finder", "Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: t.path)]) }
                        .disabled(!FileManager.default.fileExists(atPath: t.path))
                    Button(L("Matn sifatida saqlash…", "Сохранить текст…", "Save as text…")) { save(t.text, "txt") }
                    Button(L("Subtitr sifatida saqlash…", "Сохранить субтитры…", "Save as subtitles…")) { save(t.srt, "srt") }
                } label: {
                    Image(systemName: "square.and.arrow.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.muted).frame(width: 30, height: 30).contentShape(Circle())
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().help(L("Saqlash", "Сохранить", "Save")).accessibilityLabel(L("Saqlash", "Сохранить", "Save"))
                IconButton(symbol: "trash", label: L("Ro‘yxatdan olib tashlash", "Убрать из списка", "Remove from the list"), action: remove)
            }
            .shown(over)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.soft).opacity(over ? 1 : 0))
        .padding(.horizontal, -14).contentShape(Rectangle()).onHover { over = $0 }
        .accessibilityElement(children: .contain)
    }

    private func save(_ text: String, _ ext: String) {
        let p = NSSavePanel()
        p.nameFieldStringValue = ((t.name as NSString).deletingPathExtension) + "." + ext
        p.directoryURL = URL(fileURLWithPath: t.path).deletingLastPathComponent()
        guard p.runModal() == .OK, let url = p.url else { return }
        do { try text.write(to: url, atomically: true, encoding: .utf8); hub.say(L("Saqlandi", "Сохранено", "Saved")) }
        catch { hub.say(error.localizedDescription) }
    }

    private func remove() {
        guard let i = library.files.firstIndex(where: { $0.id == t.id }) else { return }
        let gone = library.files.remove(at: i)
        hub.say(t.saved ? L("Olib tashlandi. Saqlangan fayllar joyida.", "Убрано из списка. Сохранённые файлы на месте.", "Removed. The saved files are still there.")
                        : L("Olib tashlandi", "Убрано из списка", "Removed")) { [library] in library.files.insert(gone, at: min(i, library.files.count)) }
    }
}
