import Foundation
import SwiftUI

// MARK: - Modello

/// Un controller collegato, come lo vede la libreria dei controller del motore (la stessa che usano i giochi).
nonisolated struct Pad: Decodable, Identifiable, Hashable, Sendable {
    let id: Int
    let name: String
    let guid: String
    /// Riconosciuto come controller completo: i giochi lo vedono come un controller Xbox.
    let gamepad: Bool
    let buttons: Int
    let hats: Int
    let axes: [Int]
}

/// Un tasto, una croce direzionale o un asse che cambia.
nonisolated struct PadEvent: Decodable, Sendable {
    /// "b" tasto, "h" croce direzionale, "a" asse.
    let e: String
    let id: Int
    let i: Int
    let v: Int
}

private nonisolated struct DeviceList: Decodable { let devices: [Pad] }

/// Configurazione creata con la procedura guidata: una riga nel formato standard delle mappature dei controller.
nonisolated struct SavedMapping: Codable, Hashable, Sendable {
    var guid: String
    var name: String
    var mapping: String
}

/// Le configurazioni dei controller (`controllers.json`), valide per tutti i container.
nonisolated enum ControllerMappings {
    static var file: URL { Paths.appSupport.appending(path: "controllers.json") }

    static func load() -> [SavedMapping] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        return (try? JSONDecoder().decode([SavedMapping].self, from: data)) ?? []
    }

    static func save(_ list: [SavedMapping]) {
        Paths.ensure(Paths.appSupport)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? enc.encode(list).write(to: file, options: .atomic)
    }

    /// Il valore per `SDL_GAMECONTROLLERCONFIG`: una mappatura per riga. Nil se non ce ne sono.
    static func environmentValue() -> String? {
        let lines = load().map(\.mapping)
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
}

// MARK: - Lettura dei controller

/// Tiene aperto `rmg-controller` (dentro RMG.app) finché qualcuno guarda i controller.
@Observable
final class ControllerMonitor {
    private(set) var devices: [Pad] = []
    private(set) var running = false
    /// È arrivato almeno un elenco dei controller.
    private(set) var loaded = false
    private(set) var problem: String?
    /// Chi vuole i singoli tasti (la procedura guidata).
    var onEvent: ((PadEvent) -> Void)?

    private var process: Process?
    private var reader: Task<Void, Never>?

    static var helper: URL { Bundle.main.bundleURL.appending(path: "Contents/MacOS/rmg-controller") }

    func start(engine: Engine?) {
        guard process == nil else { return }
        guard let engine else { problem = String(localized: "Servono i componenti Windows: preparali in Impostazioni → Avanzate."); return }
        let lib = engine.frameworks.appending(path: "libSDL2-2.0.0.dylib")
        guard Paths.exists(Self.helper), Paths.exists(lib) else {
            problem = String(localized: "Il lettore dei controller non è disponibile in questa installazione di RMG.")
            return
        }
        var env = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("DYLD_") && !$0.key.hasPrefix("SDL_") }
        env["DYLD_FALLBACK_LIBRARY_PATH"] = engine.frameworks.path + ":/usr/lib"
        env["SDL_JOYSTICK_MFI"] = "0" // come nei giochi (WineEnvironment)
        if let maps = ControllerMappings.environmentValue() { env["SDL_GAMECONTROLLERCONFIG"] = maps }

        let p = Process()
        p.executableURL = Self.helper
        p.arguments = [lib.path]
        p.environment = env
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch {
            problem = String(localized: "Non riesco ad avviare il lettore dei controller: \(error.localizedDescription)")
            return
        }
        problem = nil
        loaded = false
        process = p
        running = true
        let handle = out.fileHandleForReading
        reader = Task { [weak self] in
            do {
                for try await line in handle.bytes.lines { self?.handle(line) }
            } catch {}
            self?.ended(p)
        }
    }

    func stop() {
        reader?.cancel()
        reader = nil
        if let p = process, p.isRunning { p.terminate() }
        process = nil
        running = false
    }

    /// Dopo aver salvato una configurazione: la libreria la legge solo all'avvio.
    func restart(engine: Engine?) {
        stop()
        devices = []
        start(engine: engine)
    }

    private func ended(_ p: Process) {
        guard process === p else { return }
        process = nil
        running = false
        if p.terminationStatus != 0 && p.terminationStatus != 15 {
            problem = String(localized: "Il lettore dei controller si è chiuso (codice \(p.terminationStatus)).")
        }
    }

    private func handle(_ line: String) {
        let data = Data(line.utf8)
        if line.hasPrefix("{\"devices\"") {
            if let list = try? JSONDecoder().decode(DeviceList.self, from: data) { devices = list.devices; loaded = true }
        } else if let event = try? JSONDecoder().decode(PadEvent.self, from: data) {
            onEvent?(event)
        }
    }
}

// MARK: - Procedura guidata

/// Un passo: cosa premere e in che ruolo lo registra la mappatura.
private struct MappingStep {
    enum Kind { case button, stick, trigger }
    let key: String
    let title: String
    let hint: String
    let kind: Kind
}

private let mappingSteps: [MappingStep] = [
    .init(key: "a", title: String(localized: "Tasto in basso"), hint: String(localized: "A su Xbox · ✕ su PlayStation"), kind: .button),
    .init(key: "b", title: String(localized: "Tasto a destra"), hint: String(localized: "B su Xbox · ○ su PlayStation"), kind: .button),
    .init(key: "x", title: String(localized: "Tasto a sinistra"), hint: String(localized: "X su Xbox · □ su PlayStation"), kind: .button),
    .init(key: "y", title: String(localized: "Tasto in alto"), hint: String(localized: "Y su Xbox · △ su PlayStation"), kind: .button),
    .init(key: "dpup", title: String(localized: "Croce direzionale: su"), hint: String(localized: "Premi la freccia in su"), kind: .button),
    .init(key: "dpdown", title: String(localized: "Croce direzionale: giù"), hint: String(localized: "Premi la freccia in giù"), kind: .button),
    .init(key: "dpleft", title: String(localized: "Croce direzionale: sinistra"), hint: String(localized: "Premi la freccia a sinistra"), kind: .button),
    .init(key: "dpright", title: String(localized: "Croce direzionale: destra"), hint: String(localized: "Premi la freccia a destra"), kind: .button),
    .init(key: "leftshoulder", title: String(localized: "Dorsale sinistro"), hint: String(localized: "LB su Xbox · L1 su PlayStation"), kind: .button),
    .init(key: "rightshoulder", title: String(localized: "Dorsale destro"), hint: String(localized: "RB su Xbox · R1 su PlayStation"), kind: .button),
    .init(key: "lefttrigger", title: String(localized: "Grilletto sinistro"), hint: String(localized: "LT su Xbox · L2 su PlayStation"), kind: .trigger),
    .init(key: "righttrigger", title: String(localized: "Grilletto destro"), hint: String(localized: "RT su Xbox · R2 su PlayStation"), kind: .trigger),
    .init(key: "back", title: String(localized: "Select"), hint: String(localized: "View su Xbox · Select o Share su PlayStation"), kind: .button),
    .init(key: "start", title: String(localized: "Start"), hint: String(localized: "Menu su Xbox · Start o Options su PlayStation"), kind: .button),
    .init(key: "guide", title: String(localized: "Tasto centrale"), hint: String(localized: "Il tasto Xbox o PS. Se non c'è, premi «Salta»."), kind: .button),
    .init(key: "leftstick", title: String(localized: "Pressione della levetta sinistra"), hint: String(localized: "Premi la levetta sinistra verso il basso (L3)"), kind: .button),
    .init(key: "rightstick", title: String(localized: "Pressione della levetta destra"), hint: String(localized: "Premi la levetta destra verso il basso (R3)"), kind: .button),
    .init(key: "leftx", title: String(localized: "Levetta sinistra: destra"), hint: String(localized: "Spingi la levetta sinistra tutta a destra"), kind: .stick),
    .init(key: "lefty", title: String(localized: "Levetta sinistra: giù"), hint: String(localized: "Spingi la levetta sinistra tutta in giù"), kind: .stick),
    .init(key: "rightx", title: String(localized: "Levetta destra: destra"), hint: String(localized: "Spingi la levetta destra tutta a destra"), kind: .stick),
    .init(key: "righty", title: String(localized: "Levetta destra: giù"), hint: String(localized: "Spingi la levetta destra tutta in giù"), kind: .stick),
]

/// Registra i tasti premuti e costruisce la riga di mappatura.
@Observable
private final class MappingRecorder {
    let pad: Pad
    private(set) var step = 0
    private(set) var results: [String: String] = [:]
    /// Ultimo comando registrato, da mostrare come conferma.
    private(set) var lastCaptured: String?

    private var baseline: [Int: Int] = [:]
    private var current: [Int: Int] = [:]
    private var used: Set<String> = []
    /// Dopo una registrazione aspetto che il comando venga rilasciato, così una pressione vale per un passo solo.
    private var waitingRelease: (kind: String, index: Int)?

    init(pad: Pad) {
        self.pad = pad
        for (i, v) in pad.axes.enumerated() { baseline[i] = v; current[i] = v }
    }

    var done: Bool { step >= mappingSteps.count }
    var currentStep: MappingStep? { done ? nil : mappingSteps[step] }

    /// Posizione di riposo delle levette e dei grilletti: da prendere con il controller fermo.
    func takeBaseline() { baseline = current }

    func skip() { advance() }

    func back() {
        guard step > 0 else { return }
        step -= 1
        if let old = results.removeValue(forKey: mappingSteps[step].key) { used.subtract(sources(of: old)) }
        waitingRelease = nil
    }

    func handle(_ e: PadEvent) {
        guard e.id == pad.id else { return }
        if e.e == "a" { current[e.i] = e.v }
        if let w = waitingRelease {
            guard w.kind == e.e, w.index == e.i else { return }
            let released = switch e.e {
            case "a": abs(e.v - (baseline[e.i] ?? 0)) < 8000
            default: e.v == 0
            }
            if released { waitingRelease = nil }
            return
        }
        guard let s = currentStep, let value = binding(for: e, kind: s.kind) else { return }
        guard used.isDisjoint(with: sources(of: value)) else { return }
        results[s.key] = value
        used.formUnion(sources(of: value))
        lastCaptured = s.title
        waitingRelease = (e.e, e.i)
        advance()
    }

    private func advance() { if step < mappingSteps.count { step += 1 } }

    /// Il comando fisico, nella sintassi delle mappature: b3, h0.4, a1, a1~, +a2, -a2.
    private func binding(for e: PadEvent, kind: MappingStep.Kind) -> String? {
        switch e.e {
        case "b" where e.v == 1 && kind != .stick:
            return "b\(e.i)"
        case "h" where [1, 2, 4, 8].contains(e.v) && kind == .button:
            return "h\(e.i).\(e.v)"
        case "a":
            let base = baseline[e.i] ?? 0
            let delta = e.v - base
            guard abs(delta) > 16000 else { return nil }
            if kind == .stick { return delta > 0 ? "a\(e.i)" : "a\(e.i)~" }
            if base < -16000 { return "a\(e.i)" }      // a riposo in fondo (grilletti analogici)
            if base > 16000 { return "a\(e.i)~" }
            return delta > 0 ? "+a\(e.i)" : "-a\(e.i)"  // metà asse (croce direzionale come asse)
        default:
            return nil
        }
    }

    /// Le parti fisiche occupate da un comando, per non usarle due volte.
    private func sources(of binding: String) -> Set<String> {
        var b = binding
        if b.hasSuffix("~") { b.removeLast() }
        if b.hasPrefix("+") { return ["a\(b.dropFirst(2))+"] }
        if b.hasPrefix("-") { return ["a\(b.dropFirst(2))-"] }
        if b.hasPrefix("a") { return ["\(b)+", "\(b)-"] }
        return [b]
    }

    /// La riga completa: «GUID,nome,a:b0,b:b1,…,»
    var mappingLine: String {
        let name = pad.name.replacingOccurrences(of: ",", with: " ")
        let pairs = mappingSteps.compactMap { s in results[s.key].map { "\(s.key):\($0)" } }
        return ([pad.guid, name.isEmpty ? "Controller" : name] + pairs).joined(separator: ",") + ","
    }
}

struct ControllerSetupSheet: View {
    let pad: Pad
    let monitor: ControllerMonitor
    let onSave: (SavedMapping) -> Void
    @Environment(\.dismiss) private var dismiss
    @ViewState private var recorder: MappingRecorder?
    @ViewState private var started = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "gamecontroller.fill")
                    .font(.title2).foregroundStyle(Color.rmgPurple)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Configura «\(pad.name)»").font(.title2.weight(.semibold))
                    Text("Premi i tasti che ti chiedo: i giochi lo vedranno come un controller Xbox.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }

            Group {
                if let r = recorder, started { steps(r) } else { intro }
            }
            .frame(maxWidth: .infinity, minHeight: 220)

            HStack {
                Button("Annulla", role: .cancel) { dismiss() }
                Spacer()
                if let r = recorder, started {
                    if r.done {
                        Button("Salva") { save(r) }
                            .buttonStyle(.glassProminent)
                            .disabled(r.results.isEmpty)
                    } else {
                        Button("Indietro") { r.back() }.disabled(r.step == 0)
                        Button("Salta") { r.skip() }
                    }
                } else {
                    Button("Inizia") { start() }.buttonStyle(.glassProminent)
                }
            }
            .controlSize(.large)
        }
        .padding(24)
        .frame(width: 520)
        .onAppear {
            let r = MappingRecorder(pad: pad)
            recorder = r
            monitor.onEvent = { [weak r] in r?.handle($0) }
            PadNavigator.shared.paused += 1
        }
        .onDisappear {
            monitor.onEvent = nil
            PadNavigator.shared.paused -= 1
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Appoggia il controller e non toccare le levette.", systemImage: "hand.raised")
            Label("Se ha un tasto «Analog», accendilo prima di iniziare: così levette e croce direzionale restano separate.",
                  systemImage: "dot.radiowaves.left.and.right")
            Label("Se il controller non ha un tasto, premi «Salta».", systemImage: "forward")
        }
        .font(.callout)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func steps(_ r: MappingRecorder) -> some View {
        VStack(spacing: 14) {
            ProgressView(value: Double(r.step), total: Double(mappingSteps.count))
            if let s = r.currentStep {
                Spacer(minLength: 0)
                Text(s.title).font(.title.weight(.semibold))
                Text(s.hint).font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Spacer(minLength: 0)
                Text(r.lastCaptured.map { "✓ \($0)" } ?? " ")
                    .font(.callout).foregroundStyle(.green)
            } else {
                Spacer(minLength: 0)
                Image(systemName: "checkmark.circle.fill").font(.system(size: 44)).foregroundStyle(.green)
                Text("Fatto: \(r.results.count) comandi registrati").font(.title3.weight(.semibold))
                Text("Salva per usarlo nei giochi. Se un container è acceso (per esempio Steam), chiudilo e riaprilo.")
                    .font(.callout).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
        }
    }

    private func start() {
        recorder?.takeBaseline()
        started = true
    }

    private func save(_ r: MappingRecorder) {
        onSave(SavedMapping(guid: pad.guid, name: pad.name, mapping: r.mappingLine))
        dismiss()
    }
}

// MARK: - Sezione nelle Impostazioni

struct ControllersSection: View {
    @Environment(EngineStore.self) private var engines
    @Environment(AppSettings.self) private var settings
    @ViewState private var monitor = ControllerMonitor()
    @ViewState private var saved = ControllerMappings.load()
    @ViewState private var setupPad: Pad?
    @ViewState private var forgetting: SavedMapping?
    @ViewState private var notAccepted: String?

    var body: some View {
        Section {
            if let problem = monitor.problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            } else if monitor.devices.isEmpty {
                Text(monitor.loaded ? "Nessun controller collegato. Collegalo via USB o Bluetooth: compare qui da solo."
                                    : "Cerco i controller…")
                    .foregroundStyle(.secondary)
            }
            ForEach(monitor.devices) { pad in row(pad) }
            ForEach(saved.filter { s in !monitor.devices.contains { $0.guid == s.guid } }, id: \.guid) { s in
                LabeledContent {
                    Button("Dimentica…") { forgetting = s }
                } label: {
                    Label { Text(s.name); Text("Configurato · non collegato") } icon: { Image(systemName: "gamecontroller") }
                }
            }
            if let notAccepted {
                Label(notAccepted, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
        } header: {
            Text("Controller")
        } footer: {
            Text("I controller Xbox, PlayStation e Switch funzionano da soli: i giochi li vedono come un controller Xbox. Gli altri, per esempio un pad PS2 con adattatore USB, si configurano una volta qui e valgono in tutti i container.")
        }
        .onAppear { monitor.start(engine: engines.engine(settings.defaultEngine)) }
        .onDisappear { monitor.stop() }
        .sheet(item: $setupPad) { pad in
            ControllerSetupSheet(pad: pad, monitor: monitor) { save($0) }
        }
        .confirmationDialog("Dimenticare la configurazione di «\(forgetting?.name ?? "")»?",
                            isPresented: .constant(forgetting != nil), titleVisibility: .visible) {
            Button("Dimentica", role: .destructive) {
                if let f = forgetting { forget(f) }
                forgetting = nil
            }
            Button("Annulla", role: .cancel) { forgetting = nil }
        } message: {
            Text("I giochi non lo vedranno più come un controller Xbox. Puoi rifare la configurazione quando vuoi.")
        }
    }

    private func row(_ pad: Pad) -> some View {
        let mine = saved.first { $0.guid == pad.guid }
        return LabeledContent {
            HStack(spacing: 10) {
                if pad.gamepad {
                    StatusBadge(text: mine == nil ? String(localized: "Pronto") : String(localized: "Configurato"), color: .green)
                } else {
                    StatusBadge(text: String(localized: "Da configurare"), color: .orange)
                }
                if let mine {
                    Menu {
                        Button("Rifai la configurazione…") { setupPad = pad }
                        Button("Dimentica la configurazione…", role: .destructive) { forgetting = mine }
                    } label: {
                        Text("Modifica")
                    }
                    .fixedSize()
                } else if !pad.gamepad {
                    Button("Configura…") { setupPad = pad }
                }
            }
        } label: {
            Label {
                Text(pad.name.isEmpty ? String(localized: "Controller") : pad.name)
                Text(pad.gamepad ? "I giochi lo vedono come un controller Xbox"
                                 : "\(pad.buttons) tasti · i giochi recenti non lo vedono finché non lo configuri")
            } icon: {
                Image(systemName: "gamecontroller.fill").foregroundStyle(Color.rmgPurple)
            }
        }
    }

    private func save(_ m: SavedMapping) {
        saved = saved.filter { $0.guid != m.guid } + [m]
        ControllerMappings.save(saved)
        notAccepted = nil
        monitor.restart(engine: engines.engine(settings.defaultEngine))
        PadNavigator.shared.reload()
        // Controllo che la configurazione sia stata accettata.
        Task {
            try? await Task.sleep(for: .seconds(2))
            if let pad = monitor.devices.first(where: { $0.guid == m.guid }), !pad.gamepad {
                notAccepted = String(localized: "«\(m.name)» non risulta ancora configurato. Prova a rifare la configurazione.")
            }
        }
    }

    private func forget(_ m: SavedMapping) {
        saved.removeAll { $0.guid == m.guid }
        ControllerMappings.save(saved)
        monitor.restart(engine: engines.engine(settings.defaultEngine))
        PadNavigator.shared.reload()
    }
}
