import AVFoundation
import CoreAudio

// MARK: - Microphone → 16 kHz mono float

struct InputDevice: Identifiable, Hashable { let id: AudioDeviceID; let uid: String; let name: String }

private func property<T>(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector,
                         _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, _ value: inout T) -> Bool {
    var addr = AudioObjectPropertyAddress(mSelector: sel, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    var size = UInt32(MemoryLayout<T>.size)
    return AudioObjectGetPropertyData(obj, &addr, 0, nil, &size, &value) == noErr
}

private func stringProperty(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector) -> String? {
    var s: Unmanaged<CFString>?
    guard property(obj, sel, kAudioObjectPropertyScopeGlobal, &s), let s else { return nil }
    return s.takeRetainedValue() as String
}

enum AudioDevices {
    /// Every device with an input stream.
    static func inputs() -> [InputDevice] {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap { id in
            var a = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioObjectPropertyScopeInput,
                                               mElement: kAudioObjectPropertyElementMain)
            var n: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &a, 0, nil, &n) == noErr, n > 0,
                  let uid = stringProperty(id, kAudioDevicePropertyDeviceUID),
                  let name = stringProperty(id, kAudioObjectPropertyName) else { return nil }
            return InputDevice(id: id, uid: uid, name: name)
        }
    }

    /// Mutes the default output while dictating; returns how to put it back (nil: nothing was changed).
    static func muteOutput() -> (() -> Void)? {
        var dev = AudioDeviceID(0)
        guard property(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice,
                       kAudioObjectPropertyScopeGlobal, &dev) else { return nil }
        var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeOutput,
                                              mElement: kAudioObjectPropertyElementMain)
        var was: UInt32 = 0, settable: DarwinBoolean = false
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectIsPropertySettable(dev, &addr, &settable) == noErr, settable.boolValue,
              AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &was) == noErr, was == 0 else { return nil }
        var on: UInt32 = 1
        guard AudioObjectSetPropertyData(dev, &addr, 0, nil, size, &on) == noErr else { return nil }
        return {
            var off: UInt32 = 0
            AudioObjectSetPropertyData(dev, &addr, 0, nil, size, &off)
        }
    }
}

final class Recorder {
    private var engine: AVAudioEngine?
    private let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)!

    /// A fresh engine per recording, so a changed device or format is always picked up.
    /// onAudio gets 16 kHz samples and the chunk's RMS level, on the audio thread.
    func start(deviceUID: String?, _ onAudio: @escaping ([Float], Float) -> Void) throws {
        #if SNAPSHOT
        if let f = Recorder.fake { return play(f, onAudio) }
        #endif
        let engine = AVAudioEngine()
        let input = engine.inputNode
        if let uid = deviceUID, var id = AudioDevices.inputs().first(where: { $0.uid == uid })?.id, let unit = input.audioUnit {
            AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0,
                                 &id, UInt32(MemoryLayout<AudioDeviceID>.size))
        }
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0, let conv = AVAudioConverter(from: format, to: target) else {
            throw OvozError(L("Mikrofon topilmadi", "Микрофон не найден", "No microphone found"))
        }
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { [target] buf, _ in
            let cap = AVAudioFrameCount(Double(buf.frameLength) * 16000 / format.sampleRate) + 64
            guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: cap) else { return }
            var fed = false
            conv.convert(to: out, error: nil) { _, status in
                if fed { status.pointee = .noDataNow; return nil }
                fed = true
                status.pointee = .haveData
                return buf
            }
            let pcm = Array(UnsafeBufferPointer(start: out.floatChannelData![0], count: Int(out.frameLength)))
            let rms = pcm.isEmpty ? 0 : sqrt(pcm.reduce(0) { $0 + $1 * $1 } / Float(pcm.count))
            onAudio(pcm, rms)
        }
        engine.prepare()
        try engine.start()
        self.engine = engine
    }

    #if SNAPSHOT
    static var fake: String?            // tests: a recording that is heard instead of the microphone
    private var ticking: Timer?
    private func play(_ path: String, _ onAudio: @escaping ([Float], Float) -> Void) {
        Task { @MainActor in
            let pcm = (try? await decodeAudio(URL(fileURLWithPath: path))) ?? []
            var at = 0
            ticking = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
                let part = Array(pcm[min(at, pcm.count)..<min(at + 1600, pcm.count)]) + [Float](repeating: 0, count: max(0, at + 1600 - max(at, pcm.count)))
                at += 1600
                onAudio(part, sqrt(part.reduce(0) { $0 + $1 * $1 } / 1600))
            }
        }
    }
    #endif

    func stop() {
        #if SNAPSHOT
        ticking?.invalidate()
        #endif
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }
}

/// Decodes any audio or video file to 16 kHz mono float.
func decodeAudio(_ url: URL) async throws -> [Float] {
    let asset = AVURLAsset(url: url)
    guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
        throw OvozError(L("Bu faylda ovoz yo‘q", "В этом файле нет звука", "There’s no sound in this file"))
    }
    let reader = try AVAssetReader(asset: asset)
    let out = AVAssetReaderTrackOutput(track: track, outputSettings: [
        AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000, AVNumberOfChannelsKey: 1,
        AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true,
        AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
    ])
    reader.add(out)
    reader.startReading()
    var pcm: [Float] = []
    while let sb = out.copyNextSampleBuffer(), let block = CMSampleBufferGetDataBuffer(sb) {
        let n = CMBlockBufferGetDataLength(block) / 4
        let start = pcm.count
        pcm += [Float](repeating: 0, count: n)
        _ = pcm[start...].withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: n * 4, destination: $0.baseAddress!) }
    }
    if reader.status == .failed { throw reader.error ?? OvozError(L("Faylni o‘qib bo‘lmadi", "Не удалось прочитать файл", "Can’t read this file")) }
    return pcm
}
