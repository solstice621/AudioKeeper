import Cocoa
import CoreAudio
import AVFoundation

func defaultOutputID() -> AudioDeviceID {
    var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
    var id: AudioDeviceID = 0
    var size = UInt32(MemoryLayout.size(ofValue: id))
    guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr else { return kAudioObjectUnknown }
    return id
}

func restartProcess() -> Never {
    let executable = Bundle.main.executablePath ?? CommandLine.arguments[0]
    var arguments: [UnsafeMutablePointer<CChar>?] = CommandLine.arguments.map { strdup($0) }
    arguments.append(nil)
    execv(executable, arguments)
    _exit(1)
}

// CoreAudio can wedge while tearing down an audio unit after a route change
// (AudioUnitReset waits forever on a busy HAL IO thread). That used to block
// the main thread and freeze the app at full CPU. The watchdog runs on its own
// queue and replaces the process if the main run loop stops making progress.
final class Watchdog {
    private let timeout: TimeInterval
    private let lock = NSLock()
    private let queue = DispatchQueue(label: "local.audiokeeper.watchdog", qos: .utility)
    private var lastHeartbeat = DispatchTime.now()
    private var timer: DispatchSourceTimer?

    init(timeout: TimeInterval) {
        self.timeout = timeout
    }

    func start() {
        lock.lock()
        lastHeartbeat = .now()
        lock.unlock()
        let source = DispatchSource.makeTimerSource(queue: queue)
        source.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(200))
        source.setEventHandler { [weak self] in self?.check() }
        source.resume()
        timer = source
    }

    func heartbeat() {
        lock.lock()
        lastHeartbeat = .now()
        lock.unlock()
    }

    private func check() {
        lock.lock()
        let elapsed = Double(DispatchTime.now().uptimeNanoseconds - lastHeartbeat.uptimeNanoseconds) / 1_000_000_000
        lock.unlock()
        guard elapsed > timeout else { return }
        NSLog("AudioKeeper: main thread stalled for %.1f seconds; restarting", elapsed)
        restartProcess()
    }
}

class Keeper: NSObject, NSApplicationDelegate {
    private let watchdog = Watchdog(timeout: 5)
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let status = NSMenuItem()
    let labels = ["纯静音", "微弱噪声  −100 dBFS", "微弱噪声  −80 dBFS", "暂停"]
    var mode = min(3, max(0, UserDefaults.standard.integer(forKey: "mode")))
    var choices = [NSMenuItem]()
    var engine: AVAudioEngine?
    var player: AVAudioPlayerNode?
    var lastOutput: AudioDeviceID = kAudioObjectUnknown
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
        menu.addItem(withTitle: "退出 AudioKeeper", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        watchdog.start()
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
        watchdog.heartbeat()
        for c in choices { c.state = c.tag == mode ? .on : .off }
        // Track route changes only. Any default output can play the stream.
        let output = defaultOutputID()
        if output != lastOutput {
            stop()
            lastOutput = output
        }
        let enabled = output != kAudioObjectUnknown && mode != 3
        if !enabled { stop() }
        if enabled && (engine?.isRunning != true || player?.isPlaying != true) {
            stop()
            do { try start() } catch { NSLog("%@", error.localizedDescription) }
        }
        let active = engine?.isRunning == true && player?.isPlaying == true
        status.title = mode == 3 ? "已暂停" : !enabled ? "等待系统音频输出" : active ? "后台输出中" : "启动失败，正在重试"
        item.button?.image = NSImage(systemSymbolName: active ? "waveform.circle.fill" : "waveform.circle", accessibilityDescription: "AudioKeeper")
        item.button?.toolTip = status.title
        watchdog.heartbeat()
    }
}
let app = NSApplication.shared
let keeper = Keeper()
app.delegate = keeper
app.run()
