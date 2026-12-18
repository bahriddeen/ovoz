// Headless check of the engine and the text pipeline on real speech: ./build.sh, then Tests/run.sh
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
check(AppCategory.of(bundleID: "com.tinyspeck.slackmacgap") == .work && AppCategory.of(bundleID: "ru.keepcoder.Telegram") == .personal
      && AppCategory.of(bundleID: "com.apple.mail") == .email && AppCategory.of(bundleID: "com.apple.TextEdit") == .other, "app categories")
check(Set(Catalog.languages.map(\.pack)).isSubset(of: Set(Catalog.packs.keys)), "every language's pack exists")
check(Set(Catalog.languages.map(\.code)).count == Catalog.languages.count, "no duplicate languages (\(Catalog.languages.count))")
exit(failed ? 1 : 0)
