#if os(macOS)
import AppKit
import SwiftUI
import Combine
import PredictiveCore
import ApplicationServices
import IOKit.hid

final class PanelState: ObservableObject {
    @Published var status = "Detenido"
    @Published var keyboardEnabled = false
    @Published var context = ""
    @Published var words: [String] = []
    @Published var letters: [String] = []
    @Published var pages = [0, 0]
    @Published var wordMode = false
    @Published var hasContext = false
}

struct KeyboardPanel: View {
    @ObservedObject var state: PanelState
    private let symbols = ["↑", "→", "↓", "←", "△", "○", "×", "□"]

    private func display(_ value: String) -> String {
        value == "\n" ? "↵" : value == "\t" ? "⇥" : value
    }

    private func pad(_ side: Int) -> some View {
        VStack(spacing: 4) {
            Text("\(side == 0 ? "L3" : "R3") · página \(state.pages[side] + 1)").font(.caption).foregroundStyle(.secondary)
            ForEach(0..<3) { row in
                HStack(spacing: 5) {
                    ForEach(0..<3) { column in
                        let position = [[-1, 0, -1], [3, -1, 1], [-1, 2, -1]][row][column]
                        if position < 0 { Color.clear.frame(width: 45, height: 38) }
                        else {
                            let index = side * 4 + position
                            VStack(spacing: 1) {
                                Text(symbols[index]).font(.caption2).foregroundStyle(.secondary)
                                Text(state.wordMode ? "\(index + 1)" : display(state.letters.indices.contains(index) ? state.letters[index] : "—")).font(.system(size: 19, weight: .semibold, design: .rounded))
                            }
                            .frame(width: 45, height: 38)
                            .background(state.wordMode ? Color.purple.opacity(0.23) : Color.secondary.opacity(0.13), in: RoundedRectangle(cornerRadius: side == 0 ? 7 : 19))
                        }
                    }
                }
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "gamecontroller.fill")
                Text("DS4 Predictive").font(.headline)
                Spacer()
                Text(state.status).font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Text(state.hasContext ? (state.context.isEmpty ? "Listo para escribir" : state.context) : "Sin contexto accesible · escritura directa").lineLimit(1).truncationMode(.head)
                Spacer()
                Text(!state.keyboardEnabled ? "TECLADO OFF" : state.wordMode ? "PALABRAS" : "LETRAS").font(.caption.bold()).foregroundStyle(state.wordMode ? Color.purple : Color.secondary)
            }
            .padding(8).background(Color.secondary.opacity(0.09), in: RoundedRectangle(cornerRadius: 7))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 4), spacing: 5) {
                ForEach(0..<8) { index in
                    HStack(spacing: 5) {
                        Text(symbols[index]).font(.system(size: 13, weight: .bold)).foregroundStyle(.secondary)
                        Text(state.words.indices.contains(index) ? state.words[index] : "—").font(.system(size: 12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.65)
                        Spacer(minLength: 0)
                    }
                    .padding(7).background(state.wordMode ? Color.purple.opacity(0.23) : Color.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
                }
            }
            HStack {
                Spacer(); pad(0); Spacer(); pad(1); Spacer()
            }
            Text("L1 Borrar  ·  R1 Palabras  ·  L2/R2 Espacio  ·  Stick izquierdo Cursor").font(.caption2).foregroundStyle(.secondary)
        }
        .padding(14).frame(width: 510)
    }
}

final class AccessoryApp: NSObject, NSApplicationDelegate {
    private let engine = LanguageEngine()
    private let input = SystemInput()
    private let preferences = Preferences()
    private lazy var service = DualShockService(preferences: preferences)
    private var subscriptions = Set<AnyCancellable>()
    private var settingsWindow: NSWindow?
    private var keyboardItem: NSMenuItem?
    private var serviceItem: NSMenuItem?
    private var keyboardEnabled = false
    private let state = PanelState()
    private var router = ButtonRouter()
    private var prediction: Prediction = LanguageEngine().predict(TextContext(before: ""))
    private var layout = CharacterLayout(ranked: LanguageEngine.alphabet)
    private var lastSnapshot: EditorSnapshot?
    private var timer: Timer?
    private var statusItem: NSStatusItem?
    private var panel: NSPanel?
    private var running = false
    private var pendingUntil = 0.0
    private var learningEnabled = false
    private struct Learned: Codable { let word: String; let history: [String] }
    private var learned: [Learned] = []
    private var importedCorpus: String = ""
    private var lastCompleted: String?
    private var lastCompletionTime = 0.0
    private let defaults = UserDefaults.standard

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let url = Bundle.module.url(forResource: "seed", withExtension: "txt"), let text = try? String(contentsOf: url, encoding: .utf8) { engine.train(text) }
        if let saved = defaults.data(forKey: "learned"), let entries = try? JSONDecoder().decode([Learned].self, from: saved) {
            learned = entries
            for entry in entries { engine.learn(entry.word, history: entry.history) }
        }
        importedCorpus = defaults.string(forKey: "corpus") ?? ""
        engine.train(importedCorpus)
        learningEnabled = defaults.bool(forKey: "learning")
        setupMenu()
        setupPanel()
        service.onInputReport = { [weak self] id, bytes in
            guard let self, self.running, let report = DS4Report.decode(id: id, bytes: bytes) else { return }
            self.receive(report)
        }
        service.$status.sink { [weak self] status in
            self?.state.status = status
            self?.statusItem?.button?.toolTip = status
        }.store(in: &subscriptions)
        service.$isRunning.combineLatest(service.$selectedID).sink { [weak self] running, id in
            self?.updateKeyboardActivity(serviceRunning: running, selectedID: id)
        }.store(in: &subscriptions)
        Publishers.CombineLatest3(service.$isRunning, service.$activity, preferences.$menuFeedback)
            .sink { [weak self] running, activity, feedback in
                self?.updateMenuIcon(running: running, activity: activity, feedback: feedback)
            }.store(in: &subscriptions)
        if preferences.startAutomatically { service.start() }
        else { service.discover() }
        refresh(force: true)
    }

    func applicationWillTerminate(_ notification: Notification) { service.shutdown(); timer?.invalidate() }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    private func setupMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "gamecontroller", accessibilityDescription: "DS4 Predictive")
        statusItem = item
        let menu = NSMenu()
        @discardableResult func add(_ title: String, _ selector: Selector) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
            item.target = self; menu.addItem(item)
            return item
        }
        serviceItem = add("Iniciar mando", #selector(toggle))
        keyboardItem = add("Activar teclado predictivo", #selector(toggleKeyboard))
        add("Ajustes del trackpad…", #selector(showSettings))
        add("Mostrar / ocultar panel", #selector(togglePanel))
        add("Solicitar permisos", #selector(requestPermissions))
        add("Importar corpus UTF-8…", #selector(importCorpus))
        add("Activar / desactivar aprendizaje local", #selector(toggleLearning))
        add("Salir", #selector(quit))
        item.menu = menu
    }

    private func setupPanel() {
        let view = NSHostingController(rootView: KeyboardPanel(state: state))
        let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 510, height: 300), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.contentViewController = view
        window.setContentSize(view.sizeThatFits(in: NSSize(width: 510, height: 800)))
        window.isFloatingPanel = true
        window.level = .floating
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.ignoresMouseEvents = true
        window.isOpaque = false
        window.backgroundColor = .windowBackgroundColor
        if let screen = NSScreen.main { window.setFrameOrigin(NSPoint(x: screen.visibleFrame.midX - window.frame.width / 2, y: screen.visibleFrame.minY + 24)) }
        panel = window
        window.orderOut(nil)
    }

    @objc private func requestPermissions() {
        service.requestAccessibility()
        service.requestInputMonitoring()
    }

    @objc private func toggle() { service.toggle() }

    @objc private func toggleKeyboard() {
        keyboardEnabled.toggle()
        keyboardItem?.title = keyboardEnabled ? "Desactivar teclado predictivo" : "Activar teclado predictivo"
        if keyboardEnabled, !service.isRunning { service.start() }
        updateKeyboardActivity(serviceRunning: service.isRunning, selectedID: service.selectedID)
        if keyboardEnabled { panel?.orderFrontRegardless() }
    }

    private func updateKeyboardActivity(serviceRunning: Bool, selectedID: String) {
        router.reset()
        state.wordMode = false
        timer?.invalidate()
        timer = nil
        pendingUntil = 0
        lastSnapshot = nil
        running = keyboardEnabled && serviceRunning && !selectedID.isEmpty
        state.keyboardEnabled = keyboardEnabled
        if running {
            let timer = Timer(timeInterval: 0.12, repeats: true) { [weak self] _ in self?.refresh() }
            self.timer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
        refresh(force: true)
    }

    private func updateMenuIcon(running: Bool, activity: GestureActivity, feedback: Bool) {
        var image = NSImage(systemSymbolName: running ? "gamecontroller.fill" : "gamecontroller", accessibilityDescription: "DS4 Predictive")
        if running && feedback {
            let (r, g, b) = activity.rgb
            let color = activity == .idle ? NSColor.systemBlue : NSColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
            if let colored = image?.withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [color])) {
                image = colored
                image?.isTemplate = false
            }
        } else { image?.isTemplate = true }
        statusItem?.button?.image = image
        serviceItem?.title = running ? "Detener mando" : "Iniciar mando"
    }

    @objc private func showSettings() {
        if settingsWindow == nil {
            let controller = NSHostingController(rootView: SettingsView(preferences: preferences, service: service))
            let window = NSWindow(contentViewController: controller)
            window.title = "DS4 Predictive · Trackpad"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.setContentSize(controller.sizeThatFits(in: NSSize(width: 760, height: 1000)))
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func togglePanel() { if panel?.isVisible == true { panel?.orderOut(nil) } else { panel?.orderFrontRegardless() } }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func toggleLearning() {
        learningEnabled.toggle(); defaults.set(learningEnabled, forKey: "learning")
        state.status = learningEnabled ? "Aprendizaje local activado" : "Aprendizaje local desactivado"
    }
    @objc private func importCorpus() {
        let dialog = NSOpenPanel(); dialog.allowedFileTypes = ["txt"]; dialog.allowsMultipleSelection = false
        guard dialog.runModal() == .OK, let url = dialog.url,
              let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let bytes = attributes[.size] as? NSNumber, bytes.intValue <= 2_000_000,
              let text = try? String(contentsOf: url, encoding: .utf8), importedCorpus.utf8.count + text.utf8.count <= 2_000_000 else { return }
        engine.train(text); importedCorpus += "\n" + text; defaults.set(importedCorpus, forKey: "corpus"); refresh(force: true)
    }

    private func extraWords(_ snapshot: EditorSnapshot?) -> [String] {
        guard let snapshot, !snapshot.context.prefix.isEmpty, snapshot.context.prefix.count <= 32 else { return [] }
        let prefix = snapshot.context.prefix
        return NSSpellChecker.shared.completions(forPartialWordRange: NSRange(location: 0, length: prefix.utf16.count), in: prefix, language: "es", inSpellDocumentWithTag: 0) ?? []
    }

    private func refresh(force: Bool = false) {
        guard force || ProcessInfo.processInfo.systemUptime >= pendingUntil else { return }
        let snapshot = running ? input.snapshot() : nil
        guard force || snapshot != lastSnapshot else { return }
        lastSnapshot = snapshot
        prediction = engine.predict(snapshot?.context ?? TextContext(before: ""), extraWords: extraWords(snapshot))
        layout = CharacterLayout(ranked: prediction.characters)
        state.words = snapshot?.range.length == 0 ? prediction.words : []
        state.context = snapshot.map { String(($0.value as NSString).substring(to: $0.range.location).suffix(70)) } ?? ""
        state.hasContext = snapshot != nil
        publishLayout()
    }

    private func publishLayout() {
        state.letters = (0..<8).map { layout.character(at: $0) ?? "—" }
        state.pages = layout.pages
    }

    private func learn(_ word: String, history: [String]) {
        guard learningEnabled, !word.isEmpty, word.count <= 64, word.allSatisfy(\.isLetter) else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if lastCompleted == word, now - lastCompletionTime < 0.4 { return }
        lastCompleted = word; lastCompletionTime = now
        let entry = Learned(word: word, history: history)
        engine.learn(word, history: history)
        learned.append(entry)
        if learned.count > 10000 { learned.removeFirst(learned.count - 10000) }
        if let data = try? JSONEncoder().encode(learned) { defaults.set(data, forKey: "learned") }
    }

    private func updateAfterInput() {
        pendingUntil = ProcessInfo.processInfo.systemUptime + 0.045
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.045) { [weak self] in self?.refresh(force: true) }
    }

    private func receive(_ report: DS4Report) {
        guard running else { return }
        let time = ProcessInfo.processInfo.systemUptime
        for action in router.route(report, time: time) {
            switch action {
            case .mode(let enabled): state.wordMode = enabled
            case .page(let side): if !state.wordMode { layout.advance(side); publishLayout() }
            case .delete: input.key(51); updateAfterInput()
            case .arrow(let direction): input.key([126, 124, 125, 123][direction]); updateAfterInput()
            case .space:
                if let snapshot = input.snapshot(), snapshot.range.length == 0, snapshot.context.suffix.isEmpty { learn(snapshot.context.prefix, history: snapshot.context.history) }
                input.key(49); updateAfterInput()
            case .select(let index):
                if state.wordMode {
                    guard state.words.indices.contains(index), let snapshot = lastSnapshot else { continue }
                    let word = state.words[index]
                    if input.complete(word, expected: snapshot) { learn(word, history: snapshot.context.history); updateAfterInput() }
                    else { refresh(force: true) }
                } else if let value = layout.character(at: index) {
                    input.type(value); updateAfterInput()
                }
            }
        }
    }
}
#endif
