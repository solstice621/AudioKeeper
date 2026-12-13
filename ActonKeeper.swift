import Cocoa
import CoreAudio
import AVFoundation

func outputName() -> String {
    var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
    var id: AudioDeviceID = 0
    var size = UInt32(MemoryLayout.size(ofValue: id))
    guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr else { return "" }
    address.mSelector = kAudioObjectPropertyName
    var value: Unmanaged<CFString>?
    size = UInt32(MemoryLayout.size(ofValue: value))
    guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return "" }
    return (value?.takeRetainedValue() as String?) ?? ""
}

class Keeper: NSObject, NSApplicationDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let status = NSMenuItem()
    let labels = ["纯静音", "微弱噪声  −100 dBFS", "微弱噪声  −80 dBFS", "暂停"]
    var mode = min(3, max(0, UserDefaults.standard.integer(forKey: "mode")))
    var choices = [NSMenuItem]()
    var engine: AVAudioEngine?
    var player: AVAudioPlayerNode?
    var timer: Timer?
    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        menu.addItem(status)
        menu.addItem(.separator())
        for (i, label) in labels.enumerated() {
            let choice = menu.addItem(withTitle: label, action: #selector(selectMode(_:)), keyEquivalent: "")
            choice.tag = i
            choice.target = self
            choices.append(choice)
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出 ActonKeeper", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        refresh()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(reset), name: NSWorkspace.didWakeNotification, object: nil)
    }
    @objc func selectMode(_ sender: NSMenuItem) {
        mode = sender.tag
        UserDefaults.standard.set(mode, forKey: "mode")
        reset()
    }
    @objc func reset() {
        stop()
        refresh()
    }
    func stop() {
        player?.stop()
        engine?.stop()
        player = nil
        engine = nil
    }
    func start() throws {
        let e = AVAudioEngine()
        let p = AVAudioPlayerNode()
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44100)!
        buffer.frameLength = buffer.frameCapacity
        let peak: Float = [0, 0.00001, 0.0001][mode]
        for channel in 0..<2 {
            let samples = buffer.floatChannelData![channel]
            for i in 0..<44100 { samples[i] = peak == 0 ? 0 : Float.random(in: -peak...peak) }
        }
        e.attach(p)
        e.connect(p, to: e.mainMixerNode, format: format)
        p.scheduleBuffer(buffer, at: nil, options: .loops)
        try e.start()
        p.play()
        engine = e
        player = p
    }
    func refresh() {
        for c in choices { c.state = c.tag == mode ? .on : .off }
        let target = outputName().uppercased() == "ACTON III"
        let enabled = target && mode != 3
        if !enabled { stop() }
        if enabled && (engine?.isRunning != true || player?.isPlaying != true) {
            stop()
            do { try start() } catch { NSLog("%@", error.localizedDescription) }
        }
        let active = engine?.isRunning == true && player?.isPlaying == true
        status.title = mode == 3 ? "已暂停" : !target ? "等待切换到 ACTON III" : active ? "ACTON III · 保活中" : "启动失败，正在重试"
        item.button?.image = NSImage(systemSymbolName: active ? "waveform.circle.fill" : "waveform.circle", accessibilityDescription: "ActonKeeper")
        item.button?.toolTip = status.title
    }
}
let app = NSApplication.shared
let keeper = Keeper()
app.delegate = keeper
app.run()
