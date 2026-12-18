import Foundation
import AppKit
import Combine

/// One shared instance of the timer and sound engine, so the menu bar UI and URL commands drive the same state.
@MainActor
final class AppModel {
    static let shared = AppModel()
    let timer = PomodoroTimer()
    let sound = SoundEngine()
    let cues = BreathCues()
    private var fullScreenForBreak = false
    private var cueOwner: CueOwner?
    private var lastCueStep: Int?
    private var introSaid = false
    /// The step now playing: when it began (seconds into the session), how long it lasts, and whether it is counted aloud.
    private var stepBegan = 0.0
    private var stepLength = 0.0
    private var counting = false
    private var lastCount = 0
    private var lastPrompt = -1
    /// Set once a timed session has said its closing line, so the cues stay quiet until a new session starts.
    private var closed = false
    private var lastT = 0.0

    private var soundWatch: AnyCancellable?

    private init() {
        // Settings saved by earlier versions read correctly here (unknown cues play Bell, Spoken never lands under a meditation).
        BreatheSettings.upgrade()
        timer.onStateChange = { [weak self] in self?.timerChanged() }
        // Once the sound stops for any reason, it is no longer "Breathe's" sound, so Focus never stops a mix you started later.
        soundWatch = sound.$isPlaying.sink { [weak self] playing in if !playing { self?.startedForBreathe = false } }
    }

    enum CueOwner { case screen, fullScreen }

    /// Called often while a breathing screen is up. Plays a cue when a new inhale or exhale begins.
    /// `t` is seconds into the session. The full screen view wins over the Breathe screen, so a breath is never cued twice.
    /// `paused` holds the cues where they are (mid-word or mid-bell); they carry on from there on resume.
    func cueTick(_ owner: CueOwner, t: Double, pattern: BreathPattern, guided: Bool, running: Bool, paused: Bool = false) {
        if owner == .screen, BreatheOverlay.shared.isShowing { return }
        // A new session starts with the clock back near zero (or in its intro): the closing line's hush ends.
        if t < lastT - 1 { closed = false }
        lastT = t
        if closed { return }
        if running && paused {
            if cueOwner == owner { cues.pause() }
            return
        }
        if running && cueOwner == owner { cues.unpause() }
        let style = guided ? BreathCueStyle.meditating : BreathCueStyle.breathing
        // The voice speaks during guided breathing only: a meditation already has one.
        let spoken = !guided && BreatheSettings.spokenOn
        // Before the first breath, the voice names the exercise once.
        if running, spoken, t < 0 {
            if cueOwner != owner { cueOwner = owner; lastCueStep = nil; introSaid = false; lastPrompt = -1 }
            if !introSaid { introSaid = true; cues.speakIntro(pattern, volume: BreathCueStyle.volume) }
            return
        }
        guard running, style != .off || spoken, let step = pattern.cueStep(at: t) else { cueStop(owner); return }
        if cueOwner != owner { cueOwner = owner; lastCueStep = nil }
        if spoken { cues.preload() }
        guard step.index != lastCueStep else { speakExtras(step: step, t: t, pattern: pattern, spoken: spoken); return }
        let first = lastCueStep == nil
        lastCueStep = step.index
        // Picking up in the middle of a breath (after a pause) waits for the next one instead of cutting in.
        if first && step.elapsed > 0.5 { stepLength = 0; counting = false; return }
        stepBegan = t - step.elapsed
        stepLength = step.seconds
        lastCount = 0
        counting = spoken && BreatheSettings.countOn
            && BreathVoice.isCounting(breath: step.index / BreathPattern.slots, pattern: pattern)
        cues.play(style, step: step.kind, seconds: step.seconds, volume: BreathCueStyle.volume, spoken: spoken, counting: counting)
    }

    /// The spoken extras that fall between breath words: the count-in numbers, and a prompt where there is room.
    private func speakExtras(step: BreathPattern.CueStep, t: Double, pattern: BreathPattern, spoken: Bool) {
        guard spoken, stepLength > 0 else { return }
        let into = t - stepBegan
        if counting {
            let second = Int(into)
            if second > lastCount {
                lastCount = second
                if let word = BreathVoice.countWord(second: second, stepSeconds: stepLength) {
                    cues.sayCount(word, volume: BreathCueStyle.volume)
                }
            }
            return
        }
        // A written prompt is also spoken, every other one, but only when it is also on screen (Gentle guide).
        guard BreatheSettings.promptsOn, UserDefaults.standard.bool(forKey: "guideMe") else { return }
        let index = Guidance.index(at: t)
        guard index != lastPrompt, BreathVoice.speaksPrompt(index) else { return }
        let clip = BreathVoice.promptClip(index)
        guard let length = cues.seconds(of: clip),
              BreathVoice.promptFits(clipSeconds: length, stepSeconds: stepLength, stepElapsed: into) else { return }
        lastPrompt = index
        cues.sayClip(clip, volume: BreathCueStyle.volume)
    }

    /// A timed breathing session ran its full length: say the closing line (if the voice is on), then go quiet.
    func sessionCompleted() {
        guard !Meditation.shared.isActive, BreatheSettings.spokenOn, cueOwner != nil else { return }
        closed = true
        lastCueStep = nil
        cues.stopAfterClosing(volume: BreathCueStyle.volume)
        cueOwner = nil
    }

    func cueStop(_ owner: CueOwner) {
        guard cueOwner == owner else { return }
        cueOwner = nil
        lastCueStep = nil
        introSaid = false
        stepLength = 0; counting = false; lastPrompt = -1
        cues.stop()
    }

    /// Brings every hidden app back and drops the overlay, so quitting Tarn never leaves your screen changed.
    func restoreScreen() {
        cueStop(.fullScreen)
        BreatheOverlay.shared.close("quit")
        ScreenClearer.shared.restore()
    }

    /// Keeps sound and full screen breathing in step with the timer, whatever started the change (window, shortcut or tarnctl).
    private func timerChanged() {
        sound.sync(mode: timer.mode, phase: timer.phase, timerRunning: timer.isRunning)
        FloatingCircle.shared.refresh()
        if timer.fullScreenBreaks, timer.isRunning, timer.phase.isBreak, !BreatheOverlay.shared.isShowing {
            fullScreenForBreak = true
            BreatheOverlay.shared.show()
        } else if fullScreenForBreak, !timer.phase.isBreak {
            fullScreenForBreak = false
            BreatheOverlay.shared.close()
        }
    }

    /// Breathing sessions start a soft sound unless it is switched off in Settings. A mix already playing is left alone.
    func startBreatheSound() {
        guard UserDefaults.standard.object(forKey: "breatheSound") as? Bool ?? true, !sound.isPlaying else { return }
        let name = UserDefaults.standard.string(forKey: "lastPreset") ?? SoundPreset.natureCalm.name
        if let p = SoundPreset.all.first(where: { $0.name == name }) ?? SoundPreset.all.first { sound.applyPreset(p); startedForBreathe = true }
    }

    private(set) var startedForBreathe = false

    /// The Nature sounds switch in a running breathing session. Off fades the sound away quickly; on brings it back,
    /// even while it is still fading. While the session is paused nothing starts or stops (the caller applies it on resume).
    func natureChanged(_ on: Bool, paused: Bool) {
        guard !paused else { return }
        if on {
            if !sound.restoreFromQuiet() { startBreatheSound() }
        } else {
            sound.quietNow()
        }
    }

    /// You chose a mode yourself. Breathe starts the soft sound; going back to Focus fades out what Breathe started.
    func userChose(_ mode: Mode) {
        if mode == .breathe { startBreatheSound() }
        else if Meditation.shared.isActive { Meditation.shared.end(completed: false) }
        if mode != .breathe, startedForBreathe {
            startedForBreathe = false
            if !UserDefaults.standard.bool(forKey: "keepSoundAfterSession") { sound.stop() }
        }
    }

    /// One button: full screen, hide apps (if allowed), your last sound mix, and the optional Shortcut for Do Not Disturb.
    func calmMode() {
        guard BreatheOverlay.allowed else { return }
        timer.setMode(.breathe)
        startBreatheSound()
        runShortcutNamed(UserDefaults.standard.string(forKey: "calmStartShortcut") ?? "")
        BreatheOverlay.shared.calmActive = true
        BreatheOverlay.shared.show()
    }

    /// Handles tarn:// links, which is also what the tarnctl command line tool sends.
    func handle(_ url: URL) {
        guard url.scheme == "tarn" else { return }
        // Links and tarnctl can be switched off entirely in Settings. They are on by default.
        guard UserDefaults.standard.object(forKey: "allowLinks") as? Bool ?? true else { return }
        let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ k: String) -> String? { q.first { $0.name == k }?.value }
        switch url.host ?? "" {
        case "start", "work":
            timer.setMode(.pomodoro)
            let m = value("minutes").flatMap(Int.init).flatMap { PomodoroTimer.focusRange.contains($0) ? $0 : nil }
            timer.startWork(minutes: m)
        case "pause": timer.pause()
        case "resume": timer.start()
        case "toggle": timer.setMode(.pomodoro); timer.toggle()
        case "stop", "reset": timer.reset()
        case "skip": timer.skip()
        case "break":
            timer.setMode(.pomodoro); timer.startBreak()
        case "breathe":
            timer.setMode(.breathe)
            if value("fullscreen") == "1" { BreatheOverlay.shared.show() }
        case "sound":
            let preset: SoundPreset? = value("preset").flatMap { n in
                SoundPreset.all.first { $0.name.lowercased().hasPrefix(n.lowercased()) }
            }
            if let preset { sound.applyPreset(preset) }
            switch value("state") ?? (preset == nil ? "toggle" : "none") {
            case "on": if preset == nil { sound.play() }
            case "off": sound.pause()
            case "toggle": sound.toggle()
            default: break
            }
        case "window": WindowOpener.shared.show()
        case "settings":
            let section = SettingsSection.allCases.first { $0.rawValue.lowercased().hasPrefix((value("section") ?? "").lowercased()) && value("section") != nil }
            SettingsWindowOpener.shared.show(section ?? .focus)
        case "help": SettingsWindowOpener.shared.show(.help)
        case "about": AboutPanel.show()
        case "calm": calmMode()
        case "clear": ScreenClearer.shared.clear()
        case "restore": ScreenClearer.shared.restore()
        default: break
        }
        timer.writeStatus()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Opened from the disk image or Downloads? Offer to move into Applications first. If it moves, this copy quits.
        if MoveToApplications.offerIfNeeded() { return }
        WindowOpener.applyDockPolicy()
        AppIcons.apply()
        Task { @MainActor in AppModel.shared.timer.writeStatus() }   // so tarnctl status works straight after launch
        Task { @MainActor in FloatingCircle.shared.refresh() }
        // Start the updater at launch, so the weekly check runs if the person allowed it.
        Task { @MainActor in _ = UpdateChecker.shared }
        // On the very first launch, open a window so Tarn is easy to find even if the menu bar icon is hidden.
        if UserDefaults.standard.object(forKey: "welcomed") == nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { WindowOpener.shared.show() }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { AppModel.shared.restoreScreen() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        WindowOpener.shared.show()
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        Task { @MainActor in urls.forEach { AppModel.shared.handle($0) } }
    }
}

/// Hides other apps' windows (never quits them) and brings back exactly the ones it hid.
@MainActor
final class ScreenClearer: ObservableObject {
    static let shared = ScreenClearer()
    @Published private(set) var hidden: [NSRunningApplication] = []
    var isCleared: Bool { !hidden.isEmpty }

    func clear() {
        guard BreatheOverlay.allowed, hidden.isEmpty else { return }
        hidden = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isHidden && $0 != NSRunningApplication.current
        }
        hidden.forEach { $0.hide() }
    }

    func restore() {
        hidden.forEach { $0.unhide() }
        hidden = []
    }
}
