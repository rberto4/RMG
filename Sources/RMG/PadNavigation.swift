import AppKit
import SwiftUI

// MARK: - Comandi

/// I tasti usati per muoversi in RMG, nella disposizione standard (A in basso, B a destra, X a sinistra, Y in alto).
enum PadButton: Hashable, Sendable {
    case a, b, x, y, lb, rb, menu
    /// Select / View / Share (a sinistra di Start) e il tasto centrale (Xbox, PS), che non tutti hanno.
    case view, guide

    /// Numero del tasto nella disposizione standard di SDL.
    init?(sdl: Int) {
        switch sdl {
        case 0: self = .a
        case 1: self = .b
        case 2: self = .x
        case 3: self = .y
        case 4: self = .view
        case 5: self = .guide
        case 6: self = .menu
        case 9: self = .lb
        case 10: self = .rb
        default: return nil
        }
    }
}

enum PadCommand: Hashable, Sendable {
    case up, down, left, right
    case press(PadButton)
}

/// Simboli dei tasti nella legenda.
enum PadStyle: Sendable {
    case xbox, playstation

    /// Tipo di controller secondo SDL: 3, 4 e 7 sono PlayStation.
    init(sdlType: Int) { self = [3, 4, 7].contains(sdlType) ? .playstation : .xbox }

    func symbol(_ b: PadButton) -> String {
        switch (self, b) {
        case (.xbox, .a): "a.circle.fill"
        case (.xbox, .b): "b.circle.fill"
        case (.xbox, .x): "x.circle.fill"
        case (.xbox, .y): "y.circle.fill"
        case (.xbox, .lb): "lb.rectangle.roundedbottom.fill"
        case (.xbox, .rb): "rb.rectangle.roundedbottom.fill"
        case (.playstation, .a): "xmark.circle.fill"
        case (.playstation, .b): "circle.circle.fill"
        case (.playstation, .x): "square.circle.fill"
        case (.playstation, .y): "triangle.circle.fill"
        case (.playstation, .lb): "l1.rectangle.roundedbottom.fill"
        case (.playstation, .rb): "r1.rectangle.roundedbottom.fill"
        case (_, .menu): "line.3.horizontal.circle.fill"
        case (_, .view): "rectangle.on.rectangle.circle.fill"
        case (_, .guide): "house.circle.fill"
        }
    }
}

/// Una voce della legenda: un tasto (o la croce direzionale) e cosa fa.
struct PadHint: Hashable, Sendable {
    enum Key: Hashable, Sendable { case button(PadButton), dpad, shoulders }
    let key: Key
    let label: String

    init(_ button: PadButton, _ label: String) { key = .button(button); self.label = label }
    init(dpad label: String) { key = .dpad; self.label = label }
    init(shoulders label: String) { key = .shoulders; self.label = label }
}

// MARK: - Navigatore

/// Legge il controller mentre RMG è in primo piano e passa i comandi alla pagina visibile.
/// Quando RMG passa in secondo piano (per esempio parte un gioco) il lettore si chiude: il controller è tutto del gioco.
@Observable
final class PadNavigator {
    static let shared = PadNavigator()

    private(set) var connected = false
    private(set) var style = PadStyle.xbox
    /// L'utente sta usando il controller: si vedono la selezione e la legenda. Il mouse la nasconde.
    private(set) var usingPad = false
    /// La legenda della pagina che riceve i comandi.
    private(set) var hints: [PadHint] = []

    /// Pagine che ricevono i comandi: l'ultima registrata (quella più in alto) li riceve.
    @ObservationIgnored private var handlers: [(id: UUID, hints: [PadHint], exclusive: Bool, handle: (PadCommand) -> Bool)] = []
    @ObservationIgnored private var process: Process?
    @ObservationIgnored private var reader: Task<Void, Never>?
    @ObservationIgnored private var repeater: Task<Void, Never>?
    @ObservationIgnored private var held: PadCommand?
    @ObservationIgnored private var stickX = 0
    @ObservationIgnored private var stickY = 0
    @ObservationIgnored private var engine: Engine?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var mouseMonitor: Any?
    /// Pausa (per esempio durante la configurazione di un controller).
    @ObservationIgnored var paused = 0

    /// Da chiamare quando i componenti Windows sono pronti: il lettore usa la libreria dei controller del motore.
    func setUp(engine: Engine?) {
        self.engine = engine
        if observers.isEmpty {
            let nc = NotificationCenter.default
            observers = [
                nc.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
                    MainActor.assumeIsolated { PadNavigator.shared.start() }
                },
                nc.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { _ in
                    MainActor.assumeIsolated { PadNavigator.shared.stop() }
                },
                // Rete di sicurezza: alla prima finestra in primo piano l'app può non risultare ancora attiva.
                nc.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { _ in
                    MainActor.assumeIsolated { if NSApp.isActive { PadNavigator.shared.start() } }
                },
            ]
            if ProcessInfo.processInfo.environment["RMG_PAD_DEBUG"] == "1" {
                observers.append(DistributedNotificationCenter.default().addObserver(
                    forName: Notification.Name("local.rmg.pad"), object: nil, queue: .main) { note in
                    let name = note.object as? String ?? ""
                    MainActor.assumeIsolated { PadNavigator.shared.debugInject(name) }
                })
            }
            mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .scrollWheel]) { event in
                MainActor.assumeIsolated { if PadNavigator.shared.usingPad { PadNavigator.shared.usingPad = false } }
                return event
            }
        }
        if NSApp.isActive { start() }
    }

    // MARK: Pagine

    /// `exclusive`: la pagina copre tutto (Big Picture): niente comandi né legenda globali sotto di lei.
    func register(_ id: UUID, hints: [PadHint], exclusive: Bool = false, handle: @escaping (PadCommand) -> Bool) {
        handlers.removeAll { $0.id == id }
        handlers.append((id, hints, exclusive, handle))
        refreshHints()
    }

    /// Aggiorna le azioni di una pagina già registrata. Non tocca niente di osservato: si può chiamare dentro `body`.
    func updateHandler(_ id: UUID, handle: @escaping (PadCommand) -> Bool) {
        guard let i = handlers.firstIndex(where: { $0.id == id }) else { return }
        handlers[i].handle = handle
    }

    /// Aggiorna la legenda di una pagina (cambia con la selezione).
    func updateHints(_ id: UUID, hints: [PadHint]) {
        guard let i = handlers.firstIndex(where: { $0.id == id }) else { return }
        handlers[i].hints = hints
        refreshHints()
    }

    /// Comandi validi ovunque (cambio di sezione, schermo intero), dopo quelli della pagina.
    /// `idle`: legenda in più quando nessuna pagina riceve comandi.
    @ObservationIgnored private var global: (always: [PadHint], idle: [PadHint], handle: (PadCommand) -> Bool)?

    func unregister(_ id: UUID) {
        handlers.removeAll { $0.id == id }
        refreshHints()
    }

    func setGlobal(always: [PadHint], idle: [PadHint], handle: @escaping (PadCommand) -> Bool) {
        global = (always, idle, handle)
        refreshHints()
    }

    private func refreshHints() {
        let page = handlers.last?.hints ?? []
        let used = Set(page.map(\.key))
        var new = page
        if handlers.last?.exclusive != true { new += (global?.always ?? []).filter { !used.contains($0.key) } }
        if handlers.isEmpty { new += global?.idle ?? [] }
        if new != hints { hints = new }
    }

    // MARK: Lettore

    fileprivate func start() {
        guard process == nil, let engine else { return }
        let lib = engine.frameworks.appending(path: "libSDL2-2.0.0.dylib")
        guard Paths.exists(ControllerMonitor.helper), Paths.exists(lib) else { return }
        var env = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("DYLD_") && !$0.key.hasPrefix("SDL_") }
        env["DYLD_FALLBACK_LIBRARY_PATH"] = engine.frameworks.path + ":/usr/lib"
        env["SDL_JOYSTICK_MFI"] = "0"
        if let maps = ControllerMappings.environmentValue() { env["SDL_GAMECONTROLLERCONFIG"] = maps }

        let p = Process()
        p.executableURL = ControllerMonitor.helper
        p.arguments = ["--nav", lib.path]
        p.environment = env
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return }
        process = p
        let handle = out.fileHandleForReading
        reader = Task {
            do {
                for try await line in handle.bytes.lines { PadNavigator.shared.handle(line) }
            } catch {}
        }
    }

    fileprivate func stop() {
        reader?.cancel()
        reader = nil
        repeater?.cancel()
        held = nil
        stickX = 0
        stickY = 0
        if let p = process, p.isRunning {
            p.terminate()
            let pid = p.processIdentifier
            Task {
                try? await Task.sleep(for: .seconds(1))
                if p.isRunning { kill(pid, SIGKILL) }
            }
        }
        process = nil
    }

    /// Dopo aver salvato o dimenticato una configurazione: il lettore la legge solo all'avvio.
    func reload() {
        stop()
        if NSApp.isActive { start() }
    }

    private struct PadList: Decodable {
        struct Pad: Decodable { let type: Int }
        let pads: [Pad]
    }

    private struct Input: Decodable {
        let e: String
        let b: Int?
        let a: Int?
        let v: Int
    }

    private func handle(_ line: String) {
        let data = Data(line.utf8)
        if line.hasPrefix("{\"pads\"") {
            guard let list = try? JSONDecoder().decode(PadList.self, from: data) else { return }
            connected = !list.pads.isEmpty
            if let first = list.pads.first { style = PadStyle(sdlType: first.type) }
            if !connected { usingPad = false }
            return
        }
        guard let input = try? JSONDecoder().decode(Input.self, from: data) else { return }
        switch input.e {
        case "p":
            guard let b = input.b else { return }
            let direction: PadCommand? = switch b {
            case 11: .up
            case 12: .down
            case 13: .left
            case 14: .right
            default: nil
            }
            if let direction {
                input.v == 1 ? press(direction) : release(direction)
            } else if input.v == 1, let button = PadButton(sdl: b) {
                send(.press(button))
            }
        case "s":
            guard let axis = input.a else { return }
            let old = axis == 0 ? stickX : stickY
            if axis == 0 { stickX = input.v } else { stickY = input.v }
            let dir: (Int) -> PadCommand = { axis == 0 ? ($0 < 0 ? .left : .right) : ($0 < 0 ? .up : .down) }
            if old != 0 { release(dir(old)) }
            if input.v != 0 { press(dir(input.v)) }
        default:
            break
        }
    }

    /// Una direzione tenuta premuta si ripete, come una freccia della tastiera.
    private func press(_ c: PadCommand) {
        held = c
        send(c)
        repeater?.cancel()
        repeater = Task {
            try? await Task.sleep(for: .milliseconds(420))
            while !Task.isCancelled, PadNavigator.shared.held == c {
                PadNavigator.shared.send(c)
                try? await Task.sleep(for: .milliseconds(130))
            }
        }
    }

    private func release(_ c: PadCommand) {
        guard held == c else { return }
        held = nil
        repeater?.cancel()
    }

    private func send(_ c: PadCommand) {
        guard paused == 0, NSApp.isActive, NSApp.keyWindow?.attachedSheet == nil, NSApp.modalWindow == nil else { return }
        if !usingPad {
            // Il primo tasto mostra solo dove si è: non fa partire niente per sbaglio.
            withAnimation(.smooth(duration: 0.2)) { usingPad = true }
            if case .press = c { return }
        }
        dispatch(c)
    }

    private func dispatch(_ c: PadCommand) {
        for h in handlers.reversed() {
            if h.handle(c) || h.exclusive { return }
        }
        _ = global?.handle(c)
    }

    /// Solo per lo sviluppo (RMG_PAD_DEBUG=1): comandi finti, per provare la navigazione senza controller.
    /// `xcrun`-free: `osascript -l JavaScript -e '…postNotificationName("local.rmg.pad", object: "down")'`.
    func debugInject(_ name: String) {
        let map: [String: PadCommand] = ["up": .up, "down": .down, "left": .left, "right": .right,
                                         "a": .press(.a), "b": .press(.b), "x": .press(.x), "y": .press(.y),
                                         "lb": .press(.lb), "rb": .press(.rb), "menu": .press(.menu),
                                         "view": .press(.view), "guide": .press(.guide)]
        guard let c = map[name] else { return }
        connected = true
        if !usingPad { usingPad = true }
        dispatch(c)
    }
}

// MARK: - Pagine guidabili

extension View {
    /// La pagina riceve i comandi del controller finché è visibile. `handle` restituisce false per i comandi che non usa.
    func padControls(hints: [PadHint], exclusive: Bool = false, handle: @escaping (PadCommand) -> Bool) -> some View {
        modifier(PadControlsModifier(hints: hints, exclusive: exclusive, handle: handle))
    }
}

private struct PadControlsModifier: ViewModifier {
    let hints: [PadHint]
    let exclusive: Bool
    let handle: (PadCommand) -> Bool
    @ViewState private var id = UUID()

    func body(content: Content) -> some View {
        // Ogni nuova versione della vista porta azioni aggiornate: le passo al navigatore (senza invalidare niente).
        let _ = PadNavigator.shared.updateHandler(id, handle: handle)
        content
            .onAppear { PadNavigator.shared.register(id, hints: hints, exclusive: exclusive, handle: handle) }
            .onDisappear { PadNavigator.shared.unregister(id) }
            .onChange(of: hints) { PadNavigator.shared.updateHints(id, hints: hints) }
    }
}

/// Bordo della selezione fatta col controller.
struct PadFocusRing: ViewModifier {
    let focused: Bool
    var cornerRadius: CGFloat = 16
    var scale: CGFloat = 1.05

    func body(content: Content) -> some View {
        let on = focused && PadNavigator.shared.usingPad
        content
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius + 4, style: .continuous)
                    .strokeBorder(Color.white.opacity(on ? 0.95 : 0), lineWidth: 3)
                    .padding(-5)
                    .shadow(color: Color.rmgPurple.opacity(on ? 0.9 : 0), radius: 10)
            }
            .scaleEffect(on ? scale : 1)
            .animation(.spring(duration: 0.25), value: on)
    }
}

extension View {
    func padFocus(_ focused: Bool, cornerRadius: CGFloat = 16, scale: CGFloat = 1.05) -> some View {
        modifier(PadFocusRing(focused: focused, cornerRadius: cornerRadius, scale: scale))
    }
}

// MARK: - Legenda

struct PadLegend: View {
    /// Più grande, per la TV (Big Picture).
    var large = false

    var body: some View {
        let pad = PadNavigator.shared
        if pad.connected && pad.usingPad && !pad.hints.isEmpty {
            HStack(spacing: large ? 32 : 22) {
                ForEach(pad.hints, id: \.self) { hint in
                    HStack(spacing: 7) {
                        switch hint.key {
                        case .button(let b): Image(systemName: pad.style.symbol(b))
                        case .dpad: Image(systemName: "dpad.fill")
                        case .shoulders:
                            Image(systemName: pad.style.symbol(.lb))
                            Image(systemName: pad.style.symbol(.rb))
                        }
                        Text(hint.label)
                    }
                }
            }
            .font(large ? .title2.weight(.semibold) : .callout.weight(.semibold))
            .imageScale(.large)
            .fixedSize() // mai etichette troncate, anche mentre la legenda cambia
            .padding(.horizontal, large ? 30 : 22)
            .padding(.vertical, large ? 15 : 11)
            .glassEffect(.regular, in: .capsule)
            .padding(.bottom, large ? 30 : 18)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
