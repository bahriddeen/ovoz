// Headless check of the engine and the text pipeline on real speech: ./build.sh, then Tests/run.sh
import AppKit
import Foundation

var failed = false
func check(_ ok: Bool, _ what: String) { print(ok ? "PASS" : "FAIL", what); if !ok { failed = true } }
func eq(_ a: String, _ b: String, _ what: String) {
    check(a == b, what)
    if a != b { print("   got:", a.debugDescription, "\n  want:", b.debugDescription) }
}
func load(_ p: String) async -> [Float] { try! await decodeAudio(URL(fileURLWithPath: p)) }
let dir = CommandLine.arguments[1]

// MARK: engine
let e = Engine()
try! e.setup()
let en = await load(dir + "/en.aiff"), ru = await load(dir + "/ru.aiff"), uz = await load(dir + "/uz.aiff")
check(en.count > 16000 * 4 && en.count < 16000 * 8, "decodes a file to 16 kHz mono (\(en.count) samples)")
let three = ["en", "ru", "uz"]
check(e.detect(en, among: three) == "en", "detects English among en/ru/uz")
check(e.detect(ru, among: three) == "ru", "detects Russian among en/ru/uz")
check(e.detect(uz, among: three) == "uz", "detects Uzbek among en/ru/uz")
check(e.codes("uz").contains("uz-Cyrl"), "uz pack has Cyrillic: \(e.codes("uz"))")
let tEn = e.target(pack: "en-ru-uk", bases: ["en"], variants: [:])
eq(tEn.langs, "en", "target for English")
eq(e.target(pack: "uz", bases: ["uz"], variants: ["uz": "uz-Cyrl"]).langs, "uz-Cyrl", "target honours the chosen variant")
eq(e.target(pack: "uz", bases: ["uz"], variants: ["uz": "bogus"]).langs, "uz-Latn", "unknown variant falls back to the first")
let enText = joinWords(try! e.transcribe(en, tEn))
print("  en:", enText)
check(enText.lowercased().contains("speech recognition"), "transcribes English")
let ruText = joinWords(try! e.transcribe(ru, e.target(pack: "en-ru-uk", bases: ["ru"], variants: [:])))
print("  ru:", ruText)
check(ruText.hasPrefix("Привет"), "transcribes Russian, first word kept")
print("  uz:", joinWords(try! e.transcribe(uz, e.target(pack: "uz", bases: ["uz"], variants: [:]))))
do { _ = try e.models("mn"); check(Engine.isInstalled("mn"), "missing pack throws") } catch { check(true, "missing pack throws: \(error.localizedDescription)") }

let s = try! e.session(tEn)
let t0 = Date()
for i in stride(from: 0, to: en.count, by: 1600) { s.push(Array(en[i..<min(i + 1600, en.count)])) }
s.push([Float](repeating: 0, count: 16000))
let live = joinWords(s.finish())
print("  live:", live, String(format: "(%.2fs for %.1fs audio)", Date().timeIntervalSince(t0), Double(en.count) / 16000))
check(live.lowercased().contains("speech recognition"), "live session transcribes English")
let sub = srt(try! e.transcribe(en, tEn))
check(sub.hasPrefix("1\n00:00:00,0"), "srt has timed cues, not shifted by the lead-in")

// MARK: text pipeline
let p = Pipeline()
eq(p.process("So, um, I think we should go.", lang: "en"), "So, I think we should go.", "filler with commas")
eq(p.process("Um, let's start. Uh, the plan is simple.", lang: "en"), "Let's start. The plan is simple.", "fillers at sentence starts")
eq(p.process("Ну, э, давай встретимся завтра.", lang: "ru"), "Ну, давай встретимся завтра.", "Russian filler")
eq(p.process("Umbrella and hummus are fine.", lang: "en"), "Umbrella and hummus are fine.", "no false filler")
eq(p.process("Dear team. New line. Thanks for the update.", lang: "en"), "Dear team.\nThanks for the update.", "new line")
eq(p.process("First point. New paragraph. Second point.", lang: "en"), "First point.\n\nSecond point.", "new paragraph")
eq(p.process("Привет. Новая строка. как дела?", lang: "ru"), "Привет.\nКак дела?", "Russian new line")
eq(p.process("Bir, ikki, uç. Şahar.", lang: "uz"), "Bir, ikki, uch. Shahar.", "Uzbek Latin spelling")
eq(p.process("Salom. Yangi qator. qalaysiz?", lang: "uz"), "Salom.\nQalaysiz?", "Uzbek new line")
eq(p.process("Send it to John. Actually no, scratch that. Send it to Mary.", lang: "en"), "Send it to John. Send it to Mary.", "scratch that removes its own sentence")
eq(p.process("Meet at 5 pm. Scratch that. Meet at 6 pm.", lang: "en"), "Meet at 6 pm.", "scratch that removes the sentence before")
var d = Pipeline(); d.dictionary = [DictionaryEntry(word: "Ovoz"), DictionaryEntry(word: "Toshkent", heardAs: "tashkent")]
eq(d.process("I built ovoz in tashkent.", lang: "en"), "I built Ovoz in Toshkent.", "dictionary")
eq(d.process("Tashkentdan keldim, tashkentlik do‘stim Ovozni ko‘rdi. Ovozlarni eshitdi.", lang: "uz"), "Toshkentdan keldim, tashkentlik do‘stim Ovozni ko‘rdi. Ovozlarni eshitdi.", "dictionary with Uzbek endings")
eq(d.process("The ovozda tashkents.", lang: "en"), "The ovozda tashkents.", "no Uzbek endings in English")
d.dictionary = [DictionaryEntry(word: "O‘ktam", heardAs: "o'ktam"), DictionaryEntry(word: "Git", heardAs: "git")]
eq(d.process("Menga oʻktamning raqami kerak, gitda emas.", lang: "uz"), "Menga O‘ktamning raqami kerak, gitda emas.", "any apostrophe; no endings on short words")
var sn = Pipeline(); sn.snippets = [Snippet(trigger: "my email", text: "me@example.com")]
eq(sn.process("My email.", lang: "en"), "me@example.com", "snippet as the whole dictation")
eq(sn.process("Write to my email please.", lang: "en"), "Write to me@example.com please.", "snippet inside a sentence")
var c = Pipeline(); c.style = .casual
eq(c.process("Sounds good. See you at 5.", lang: "en"), "Sounds good. See you at 5", "casual style")
c.style = .veryCasual
eq(c.process("Sounds good. I will see you at 5.5 pm. NASA called.", lang: "en"), "sounds good I will see you at 5.5 pm NASA called", "very casual style")
eq(c.process("Wait... What?", lang: "en"), "wait... what?", "very casual keeps an ellipsis")
eq(Pipeline.fit("Hello there.", after: "Hi,", style: .formal), " hello there.", "continues after a comma")
eq(Pipeline.fit("Hello there.", after: "Done.", style: .formal), " Hello there.", "new sentence after a full stop")
eq(Pipeline.fit("Hello there.", after: "Done. ", style: .formal), "Hello there.", "no double space")
eq(Pipeline.fit("I think so.", after: "and", style: .casual), " I think so.", "keeps “I”")
eq(Pipeline.fit(", right?", after: "ok", style: .formal), ", right?", "no space before a comma")
eq(Pipeline.fit("Hello.", after: "", style: .formal), "Hello.", "empty field")
eq(Pipeline.fit("Hello.", after: nil, style: .formal), "Hello.", "unknown field left alone")
eq(c.process("Sounds good. See you at 5.", lang: "en"), "sounds good see you at 5", "very casual lowers every sentence start")
check(Pipeline.compare("Um, hi there", "Hi there") == [.gone("Um,"), .gone("hi"), .new("Hi"), .same("there")], "compares word by word")
func learned(_ a: String, _ b: String, _ lang: String) -> [String] { Pipeline.corrections(from: a, to: b, lang: lang).map { $0.heardAs + ">" + $0.word } }
check(learned("Men tashkentga boraman.", "Men Toshkentga boraman.", "uz") == ["tashkent>Toshkent"], "learns a corrected word without its ending")
check(learned("Bugun omida keldi", "Bugun Umida keldi", "uz") == ["omida>Umida"], "keeps -da, names end in it")
check(learned("dil noza keldi, github", "Dilnoza keldi, GitHub", "uz") == ["dil noza>Dilnoza", ">GitHub"], "learns two words as one, and capitals")
check(learned("a b c d e f", "g h i j k l", "en").isEmpty && learned("same text", "same text", "en").isEmpty, "a rewritten text teaches nothing")

// MARK: languages of the interface
check(Tongue.ofThisMac(["en-UZ", "uz-UZ"], region: "US") == .uz && Tongue.ofThisMac(["en-US"], region: "UZ") == .uz
      && Tongue.ofThisMac(["ru-RU", "en-US"], region: "RU") == .ru && Tongue.ofThisMac(["de-DE"], region: "DE") == .en, "picks the interface language")
Tongue.current = .ru
eq([1, 2, 5, 11, 12, 21, 104, 1000].map(words).joined(separator: ", ").replacingOccurrences(of: "\u{00A0}", with: " "),
   "1 слово, 2 слова, 5 слов, 11 слов, 12 слов, 21 слово, 104 слова, 1 000 слов", "Russian plurals")
Tongue.current = .en
eq(words(1) + words(2), "1\u{00A0}word2\u{00A0}words", "English plurals")

check(AppCategory.of(bundleID: "com.tinyspeck.slackmacgap") == .work && AppCategory.of(bundleID: "ru.keepcoder.Telegram") == .personal
      && AppCategory.of(bundleID: "com.apple.mail") == .email && AppCategory.of(bundleID: "com.apple.TextEdit") == .other, "app categories")
// MARK: what's kept on the Mac
precondition(Library.dir.path.hasPrefix(dir), "the tests must not touch the real library: \(Library.dir.path)")
func entry(_ daysAgo: Double, _ text: String) -> HistoryEntry { HistoryEntry(date: Date().addingTimeInterval(-daysAgo * 86400), text: text, raw: text, language: "en", app: "Notes", duration: 4) }
// a history as Ovoz 1.0 wrote it: no app ID, no day counts
let old = try! JSONSerialization.jsonObject(with: JSONEncoder().encode([entry(0, "one two three"), entry(1, "four five"), entry(40, "six")])) as! [[String: Any]]
try! JSONSerialization.data(withJSONObject: old.map { $0.filter { $0.key != "bundle" } }).write(to: Library.dir.appendingPathComponent("history.json"))
var lib = Library()
check(lib.history.count == 3 && lib.totalWords == 6 && lib.streak == 2, "reads a 1.0 history and counts its days")
lib.add(entry(0, "seven eight"), keep: .forever)
check(lib.history.count == 4 && lib.recent(1)[0].day.words == 5 && lib.last == "seven eight", "adds a dictation")
check(lib.expired(.week) == 1 && lib.expired(.never) == 4 && lib.expired(.forever) == 0, "says how many texts a shorter history deletes")
lib.prune(.week)
check(lib.history.count == 3 && lib.totalWords == 8, "deletes old texts, keeps the counts")
lib.add(entry(0, "nine"), keep: .never)
check(lib.history.isEmpty && lib.totalWords == 9 && lib.last == "nine", "keeps no text when the history is off, still counts and can paste it")
lib.add(entry(0, "ten"), keep: .forever)
lib.flush()
lib = Library()
check(lib.history.map(\.text) == ["ten"] && lib.totalWords == 10, "finds everything again after a restart")
lib.forgetAll()
lib.flush()
lib = Library()
check(lib.history.isEmpty && lib.totalWords == 0 && lib.last == nil, "forgets everything when asked")
lib.history = (0..<6000).map { entry(Double($0) / 100, "text \($0)") }
lib.add(entry(0, "one more"), keep: .forever)
check(lib.history.count == 6001, "keeps everything when asked to keep it for good")
lib.history = []
lib.flush()
try! "[{\"broken".write(to: Library.dir.appendingPathComponent("notes.json"), atomically: true, encoding: .utf8)
lib = Library()
lib.notes = [Note(text: "new")]
lib.flush()
let aside = try! FileManager.default.contentsOfDirectory(at: Library.dir, includingPropertiesForKeys: nil).filter { $0.lastPathComponent.hasPrefix("notes damaged") }
check(aside.count == 1 && (try? String(contentsOf: aside[0], encoding: .utf8)) == "[{\"broken" && Library().notes.map(\.text) == ["new"], "sets an unreadable file aside instead of writing over it")

check("Ikki kilo yong‘oq, YONG‘OQ".places(of: "yong'oq") == [NSRange(location: 10, length: 7), NSRange(location: 19, length: 7)]
      && "Ещё раз".has("еще") && "Türkçe".has("turkce") && !"olma".has("anor") && !"olma".has(""), "a search finds any apostrophe, case and accent")
var note = Note(text: "Title\nBody\nmore")
note.title = "New\ntitle"
note.body = ""
eq(note.text, "New title", "a note is a title line and a body")

try! "mine".write(toFile: dir + "/talk.txt", atomically: true, encoding: .utf8)
let talk = Transcript(path: dir + "/talk.mp4", language: "en", seconds: 1, text: "hi", srt: "1", saved: false)
check(Files.save(talk) && (try? String(contentsOfFile: dir + "/talk.txt", encoding: .utf8)) == "mine" && (try? String(contentsOfFile: dir + "/talk 2.txt", encoding: .utf8)) == "hi",
      "never writes over a file next to the recording")
check(!Files.save(Transcript(path: "/System/x.mp4", language: "en", seconds: 1, text: "hi", srt: "", saved: false)), "says when it can't save there")

// the page's button used to ignore the language chosen beside it
let settings = Settings()
settings.languages = ["ru", "uk"]
let recordings = Files(asr: e, library: lib, settings: settings)
recordings.language = "uk"
recordings.add([URL(fileURLWithPath: dir + "/ru.aiff")])
while recordings.jobs.contains(where: { $0.error == nil }) { try! await Task.sleep(nanoseconds: 50_000_000) }
check(lib.files.first?.language == "uk", "reads a recording in the language chosen for it")
settings.languages = ["ru"]
check(recordings.language == nil, "forgets that choice when the language is no longer one of the user's")

// MARK: the key: a small Polar that lets one Mac in
final class Shop { var up = true, sold = true, mac: String?, last: [String: String] = [:] }
let shop = Shop()
let answer: (String, [String: String]) async -> (Int, Data)? = { what, body in
    shop.last = body
    func say(_ n: Int, _ s: String) -> (Int, Data) { (n, Data(s.utf8)) }
    guard shop.up else { return nil }
    guard body["key"] == "OVOZ-1", shop.sold || what == "activate" else { return say(404, #"{"error":"ResourceNotFound","detail":"Not found"}"#) }
    if what == "activate" {
        guard shop.sold else { return say(403, #"{"error":"NotPermitted","detail":"License key is no longer active. This license key can not be activated."}"#) }
        guard shop.mac == nil else { return say(403, #"{"error":"NotPermitted","detail":"License key activation limit already reached"}"#) }
        shop.mac = UUID().uuidString
        return say(200, "{\"id\":\"\(shop.mac!)\"}")
    }
    guard body["activation_id"] == shop.mac else { return say(404, #"{"error":"ResourceNotFound","detail":"Not found"}"#) }
    if what == "deactivate" { shop.mac = nil; return say(204, "") }
    return say(200, #"{"id":"x","status":"granted"}"#)
}
func later(_ days: Double) -> Date { Date().addingTimeInterval(days * 86400) }
func key(_ mac: String = "A") -> License { License(mac: mac, send: answer) }     // as after starting the app again
var k = key()
check(!k.active, "locked without a key")
await k.unlock("OVOZ-2"); check(!k.active && k.problem == .unknown, "a wrong key doesn't unlock")
shop.up = false; await k.unlock("OVOZ-1"); check(!k.active && k.problem == .unreachable, "no internet: says so, stays locked"); shop.up = true
await k.unlock(" OVOZ-1\n"); check(k.active && k.problem == nil, "the right key unlocks, spaces around it or not")
check(shop.last["label"]?.contains("Mac") == true && shop.last.count == 3, "sends only the key, the shop and the kind of Mac: \(shop.last.keys.sorted())")
shop.up = false; k = key(); await k.check(now: later(400)); check(k.active, "stays unlocked after a restart and a year offline"); shop.up = true
check(!key("B").active, "settings copied to another Mac don't unlock it")
let b = key("B"); await b.unlock("OVOZ-1"); check(!b.active && b.problem == .full, "one key, one Mac")
k = key(); check(k.active, "a refused Mac doesn't lock the first one")
shop.up = false; check(await !k.release() && k.active, "can't be freed offline, and stays unlocked"); shop.up = true
check(await k.release() && !k.active && !key().active && k.key == "OVOZ-1", "freed: this Mac locks, and remembers the key")
await b.unlock("OVOZ-1"); check(b.active && key("B").active, "and the other Mac can use it")
shop.sold = false
await b.check(now: later(6)); check(b.active, "asks once a week, not more")
await b.check(now: later(8)); check(!b.active && b.problem == .ended && !key("B").active, "a refunded key stops working")
await b.unlock("OVOZ-1"); check(!b.active && b.problem == .ended, "and can't be used again")
check(License.read(200, Data("<html>Sign in to Wi-Fi".utf8)) == .unreachable && License.read(404, Data("<html>".utf8)) == .unreachable && License.read(500, Data()) == .unreachable && License.read(404, Data(#"{"detail":"Not Found"}"#.utf8)) == .unreachable,
      "a Wi-Fi sign-in page or an outage says nothing about the key")

let space = Shortcut(key: 49, mods: Shortcut.option, name: "space")
check(Shortcut.load(nil, or: space) == space && Shortcut.load("off", or: space) == nil && Shortcut.load("ctrlCmdV", or: space)?.caps == ["⌃", "⌘", "V"]
      && Shortcut.load(Shortcut(key: 9, mods: 4352, name: ":").stored, or: space)?.name == ":" && Shortcut.load("nonsense", or: space) == space, "reads shortcuts, also those of 1.0")

// the pill's window is never shown here; it only answers where it would take a click
_ = NSApplication.shared
let pill = PillWindow(Voice()), pf = pill.panel.frame
func takes(_ x: CGFloat, _ y: CGFloat) -> Bool { pill.aim(NSPoint(x: pf.midX + x, y: pf.minY + y)); return !pill.panel.ignoresMouseEvents }
check(!takes(0, 100) && !takes(-60, 16) && !takes(60, 16) && !takes(0, 5) && !takes(0, 30), "clicks around the idle pill go to the app below")
check(takes(0, 16) && pill.model.over && takes(60, 40) && !takes(0, 100) && !pill.model.over && !takes(60, 40), "the pill itself takes them, grows under the mouse and lets go")
pill.model.phase = .listening(handsFree: true, command: false); pill.model.preview = "words above the pill"
check(takes(-70, 30) && takes(70, 30) && !takes(0, 80) && !takes(200, 30), "hands-free: only its buttons' capsule takes clicks, the words above don't")
pill.model.phase = .listening(handsFree: false, command: false); check(!takes(0, 30), "nothing to click while the key is held")
pill.model.phase = .idle; pill.model.showIdle = false; check(!takes(0, 16), "a hidden pill takes no clicks")

Tongue.current = .uz
check(["tg", "ky", "de"].compactMap(Catalog.language).map(\.localName) == ["tojikcha", "qirg‘izcha", "nemischa"], "Uzbek names of languages")
check(Set(Catalog.languages.map(\.pack)).isSubset(of: Set(Catalog.packs.keys)), "every language's pack exists")
check(Set(Catalog.languages.map(\.code)).count == Catalog.languages.count, "no duplicate languages (\(Catalog.languages.count))")
exit(failed ? 1 : 0)
