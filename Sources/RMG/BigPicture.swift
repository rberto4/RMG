import AppKit
import GameController
import IOKit.ps
import SwiftUI

// MARK: - Apertura e chiusura

/// Big Picture: RMG a tutto schermo per la TV e il controller. Si apre con Start/Options (Menu), dal pulsante della
/// libreria o con ⇧⌘B; si chiude allo stesso modo o con B. Select e il tasto centrale restano a macOS (Apple Games).
enum BigPictureMode {
    /// Lo schermo intero l'ha messo la Big Picture: alla chiusura lo tolgo.
    private static var enteredFullScreen = false
    /// Dove stava la finestra prima che la spostassi su un altro schermo (la TV): alla chiusura la riporto lì.
    private static var homeFrame: NSRect?
    private static var windowedFrame: NSRect?

    private static var window: NSWindow? {
        NSApp.windows.first { $0.isVisible && $0.canBecomeMain && !String(describing: type(of: $0)).contains("FullScreen") }
    }

    static func toggle(_ nav: AppNavigation) { nav.bigPicture ? close(nav) : open(nav) }

    static func open(_ nav: AppNavigation) {
        guard !nav.bigPicture else { return }
        withAnimation(.smooth(duration: 0.45)) { nav.bigPicture = true }
        homeFrame = nil
        // Nelle prove (comandi finti del controller) resto in finestra, per non cambiare Space a chi usa il Mac.
        if ProcessInfo.processInfo.environment["RMG_PAD_DEBUG"] == "1" { return }
        if let w = window, !w.styleMask.contains(.fullScreen) {
            windowedFrame = w.frame
            enteredFullScreen = true
            w.toggleFullScreen(nil)
        }
    }

    static func close(_ nav: AppNavigation) {
        guard nav.bigPicture else { return }
        withAnimation(.smooth(duration: 0.35)) { nav.bigPicture = false }
        let home = homeFrame
        if enteredFullScreen, let w = window, w.styleMask.contains(.fullScreen) {
            leaveFullScreen(w) { if let home { w.setFrame(home, display: true) } }
        } else if let home, let w = window {
            w.setFrame(home, display: true)
        }
        enteredFullScreen = false
        homeFrame = nil
    }

    // MARK: Altri schermi (TV via AirPlay o HDMI)

    /// Lo schermo su cui sta la Big Picture.
    static var currentScreen: NSScreen? { window?.screen }

    /// Il prossimo schermo collegato, se ce n'è più di uno.
    static var nextScreen: NSScreen? {
        let all = NSScreen.screens
        guard all.count > 1 else { return nil }
        let i = currentScreen.flatMap { all.firstIndex(of: $0) } ?? 0
        return all[(i + 1) % all.count]
    }

    /// Sposta la Big Picture (a tutto schermo) su un altro schermo: esce dallo schermo intero, sposta la finestra
    /// e lo rimette. macOS non permette di farlo direttamente su una finestra già a tutto schermo.
    static func move(to target: NSScreen) {
        guard let w = window, w.screen != target else { return }
        if homeFrame == nil { homeFrame = windowedFrame ?? w.frame }
        let place: @MainActor () -> Void = {
            let f = target.visibleFrame
            let size = NSSize(width: min(w.frame.width, f.width), height: min(w.frame.height, f.height))
            w.setFrame(NSRect(x: f.midX - size.width / 2, y: f.midY - size.height / 2, width: size.width, height: size.height), display: true)
            enteredFullScreen = true
            w.toggleFullScreen(nil)
        }
        if w.styleMask.contains(.fullScreen) { leaveFullScreen(w, then: place) } else { place() }
    }

    /// Toglie lo schermo intero e aspetta che l'animazione finisca (al massimo 3 secondi).
    private static func leaveFullScreen(_ w: NSWindow, then: @escaping @MainActor () -> Void) {
        w.toggleFullScreen(nil)
        Task {
            for _ in 0..<30 where w.styleMask.contains(.fullScreen) { try? await Task.sleep(for: .milliseconds(100)) }
            try? await Task.sleep(for: .milliseconds(150))
            then()
        }
    }

    /// Apre Impostazioni di Sistema → Schermi, dove si sceglie la TV AirPlay da usare come schermo.
    static func openDisplaySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension") { NSWorkspace.shared.open(url) }
    }
}

// MARK: - Vista principale

struct BigPictureView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppSettings.self) private var settings
    @Environment(BottleStore.self) private var bottles
    @Environment(EngineStore.self) private var engines
    @Environment(WineRunner.self) private var runner
    @Environment(AppNavigation.self) private var nav

    @ViewState private var row = 0
    @ViewState private var columns: [String: Int] = [:]
    @ViewState private var detail: Game?
    @ViewState private var launching: Item?
    @ViewState private var error: String?
    @ViewState private var appeared = false
    @ViewState private var tvHelp = false
    @ViewState private var toast: String?
    @ViewState private var screens = NSScreen.screens.count
    @FocusState private var keyboard: Bool

    enum Item: Hashable, Identifiable {
        case game(Game), launcher(Bottle)
        var id: String {
            switch self {
            case .game(let g): "g" + g.id.uuidString
            case .launcher(let b): "l" + b.id.uuidString
            }
        }
    }

    struct Shelf: Identifiable {
        let id: String
        let title: String
        let items: [Item]
    }

    private var shelves: [Shelf] {
        let recent = library.games.filter { $0.lastPlayed != nil }.sorted { $0.lastPlayed! > $1.lastPlayed! }
        let all = library.games.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        let launchers = bottles.bottles.filter { $0.launcher != nil }
        return [
            Shelf(id: "recent", title: String(localized: "Continua a giocare"), items: recent.prefix(10).map(Item.game)),
            Shelf(id: "all", title: String(localized: "Tutti i giochi"), items: all.map(Item.game)),
            Shelf(id: "launchers", title: String(localized: "Launcher"), items: launchers.map(Item.launcher)),
        ].filter { !$0.items.isEmpty }
    }

    private var focused: Item? {
        let s = shelves
        guard s.indices.contains(row) else { return s.first?.items.first }
        let items = s[row].items
        return items[min(columns[s[row].id] ?? 0, items.count - 1)]
    }

    var body: some View {
        GeometryReader { geo in
            let unit = max(0.7, min(1.4, geo.size.height / 1000)) // tutto in proporzione allo schermo
            ZStack {
                Color.black
                Backdrop(item: detail.map(Item.game) ?? focused)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                Scrims()

                if shelves.isEmpty {
                    EmptyLibrary(unit: unit)
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        TopBar(unit: unit)
                        Spacer(minLength: 0)
                        if let focused { Info(item: focused, unit: unit).id(focused.id) }
                        ShelvesView(shelves: shelves, row: row, columns: columns, unit: unit, select: select)
                            .frame(height: max(geo.size.height * 0.4, 400 * unit))
                    }
                    .padding(.horizontal, 72 * unit)
                    .padding(.top, 40 * unit)
                    .padding(.bottom, 96 * unit) // spazio per la legenda dei tasti
                    .opacity(detail == nil ? 1 : 0)
                    .scaleEffect(detail == nil ? 1 : 0.97)
                }

                if let detail {
                    GameDetail(game: detail, unit: unit, play: { play(detail) })
                        .transition(.opacity.combined(with: .scale(scale: 1.03)))
                }
                if let launching {
                    Launching(item: launching, unit: unit)
                        .transition(.opacity)
                }
                if tvHelp {
                    TVHelp(unit: unit)
                        .transition(.opacity.combined(with: .scale(scale: 1.03)))
                }
                if let toast {
                    ScreenToast(name: toast, unit: unit)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .padding(.top, 36 * unit)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .opacity(appeared ? 1 : 0)
            .scaleEffect(appeared ? 1 : 1.04)
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .animation(.spring(response: 0.38, dampingFraction: 0.86), value: row)
        .animation(.spring(response: 0.38, dampingFraction: 0.86), value: columns)
        .animation(.smooth(duration: 0.35), value: detail)
        .animation(.smooth(duration: 0.3), value: launching)
        .animation(.smooth(duration: 0.3), value: tvHelp)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: toast)
        .padControls(hints: hints, exclusive: true, handle: handle)
        // Tastiera: frecce, Invio, Spazio ed Esc fanno come il controller.
        .focusable()
        .focusEffectDisabled()
        .focused($keyboard)
        .onKeyPress(phases: .down) { press in
            let c: PadCommand? = switch press.key {
            case .upArrow: .up
            case .downArrow: .down
            case .leftArrow: .left
            case .rightArrow: .right
            case .return: .press(.a)
            case .space: .press(.x)
            case .escape: .press(.b)
            default: nil
            }
            guard let c else { return .ignored }
            return handle(c) ? .handled : .ignored
        }
        .onAppear {
            keyboard = true
            withAnimation(.smooth(duration: 0.6)) { appeared = true }
        }
        .onChange(of: runner.sessions.map { "\($0.id)\($0.ended == nil)\($0.waitUntil == nil)" }) {
            // Tolgo il velo quando il gioco c'è davvero: con Steam o Epic la sessione esiste già mentre il launcher
            // si apre (può volerci qualche minuto), ma il gioco compare dopo.
            guard let item = launching, case .game(let g) = item,
                  let s = runner.sessions.first(where: { $0.gameID == g.id }) else { return }
            if s.ended != nil || s.waitUntil == nil { launching = nil }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            screensChanged()
        }
        .alert("Impossibile avviare", isPresented: .constant(error != nil)) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }

    // MARK: Comandi

    private var hints: [PadHint] {
        if tvHelp {
            return [PadHint(.a, String(localized: "Apri Schermi")), PadHint(.b, String(localized: "Indietro"))]
        }
        if let detail {
            let running = runner.runningGame(detail.id) != nil
            return [PadHint(.a, running ? String(localized: "Ferma") : String(localized: "Gioca")),
                    PadHint(.b, String(localized: "Indietro"))]
        }
        var h = [PadHint(dpad: String(localized: "Muovi"))]
        switch focused {
        case .game: h += [PadHint(.a, String(localized: "Dettagli")), PadHint(.x, String(localized: "Gioca"))]
        case .launcher: h += [PadHint(.a, String(localized: "Apri"))]
        case nil: break
        }
        h.append(PadHint(.y, screens > 1 ? String(localized: "Cambia schermo") : String(localized: "Gioca sulla TV")))
        return h + [PadHint(.b, String(localized: "Esci"))]
    }

    private func handle(_ c: PadCommand) -> Bool {
        NSCursor.setHiddenUntilMouseMoves(true)
        if launching != nil, c == .press(.b) { launching = nil; return true }
        if tvHelp {
            switch c {
            case .press(.a): BigPictureMode.openDisplaySettings()
            case .press(.b), .press(.y): tvHelp = false
            case .press(.menu): BigPictureMode.close(nav)
            default: break
            }
            return true
        }
        if c == .press(.y), detail == nil {
            otherScreen()
            return true
        }
        if let game = detail {
            switch c {
            case .press(.a), .press(.x): play(game)
            case .press(.b): detail = nil
            case .press(.menu): BigPictureMode.close(nav)
            default: break
            }
            return true
        }
        let s = shelves
        switch c {
        case .up, .down, .press(.lb), .press(.rb):
            let up = c == .up || c == .press(.lb)
            row = min(max(row + (up ? -1 : 1), 0), max(s.count - 1, 0))
        case .left, .right:
            guard s.indices.contains(row) else { break }
            let shelf = s[row]
            let col = columns[shelf.id] ?? 0
            columns[shelf.id] = min(max(col + (c == .left ? -1 : 1), 0), shelf.items.count - 1)
        case .press(.a):
            switch focused {
            case .game(let g): detail = g
            case .launcher(let b): open(b)
            case nil: break
            }
        case .press(.x):
            if case .game(let g) = focused { play(g) }
            if case .launcher(let b) = focused { open(b) }
        case .press(.b), .press(.menu):
            BigPictureMode.close(nav)
        default:
            break
        }
        return true
    }

    /// Y: con più schermi sposta la Big Picture sul prossimo (la TV), altrimenti spiega come collegarne uno.
    private func otherScreen() {
        if let next = BigPictureMode.nextScreen {
            BigPictureMode.move(to: next)
        } else {
            tvHelp = true
        }
    }

    /// Si è collegato (o scollegato) uno schermo: se è nuovo lo propongo, e chiudo l'aiuto se era aperto.
    private func screensChanged() {
        let count = NSScreen.screens.count
        defer { screens = count }
        guard count > screens, let next = BigPictureMode.nextScreen else { return }
        tvHelp = false
        let name = next.localizedName
        toast = name
        Task {
            try? await Task.sleep(for: .seconds(7))
            if toast == name { toast = nil }
        }
    }

    /// Clic col mouse: il primo seleziona, il secondo apre.
    private func select(_ shelfIndex: Int, _ itemIndex: Int) {
        let s = shelves
        guard s.indices.contains(shelfIndex) else { return }
        let already = row == shelfIndex && (columns[s[shelfIndex].id] ?? 0) == itemIndex
        row = shelfIndex
        columns[s[shelfIndex].id] = itemIndex
        if already { _ = handle(.press(.a)) }
    }

    private func play(_ game: Game) {
        if runner.runningGame(game.id) != nil {
            guard let bottle = bottles.bottle(game.bottleID), let engine = engines.engine(bottle.file.engine ?? settings.defaultEngine) else { return }
            Task { await runner.killAll(bottle, engine: engine) }
            return
        }
        launching = .game(game)
        Task {
            do {
                try await PlayButton.start(game, bottles: bottles, engines: engines, settings: settings, runner: runner)
                // Avviato direttamente: il gioco c'è già. Tramite launcher il velo resta finché compare (B lo toglie).
                if runner.runningGame(game.id)?.waitUntil == nil {
                    try? await Task.sleep(for: .seconds(4))
                    if launching == .game(game) { launching = nil }
                }
            } catch {
                launching = nil
                self.error = error.localizedDescription
            }
        }
    }

    private func open(_ bottle: Bottle) {
        guard let installed = bottle.launcher, bottles.isAvailable(bottle),
              let engine = engines.engine(bottle.file.engine ?? settings.defaultEngine) else { return }
        launching = .launcher(bottle)
        Task {
            do {
                try await runner.startLauncher(installed, in: bottle, engine: engine)
                try? await Task.sleep(for: .seconds(8))
            } catch {
                self.error = error.localizedDescription
            }
            launching = nil
        }
    }
}

// MARK: - Sfondo

/// L'immagine del gioco selezionato a tutto schermo, con dissolvenza e un lentissimo avvicinamento.
private struct Backdrop: View {
    let item: BigPictureView.Item?
    @Environment(LibraryStore.self) private var library
    @Environment(AppSettings.self) private var settings

    var body: some View {
        ZStack {
            if let item {
                Layer(image: image(for: item), fallback: fallback(for: item))
                    .id(item.id)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.7), value: item?.id)
        .clipped()
    }

    private func image(for item: BigPictureView.Item) -> NSImage? {
        guard case .game(let g) = item else { return nil }
        return ArtCache.image(library.artURL(g, .hero, settings: settings) ?? library.artURL(g, .cover, settings: settings))
    }

    private func fallback(for item: BigPictureView.Item) -> [Color] {
        switch item {
        case .game(let g):
            let hue = Double(abs(g.name.hashValueStable) % 360) / 360
            return [Color(hue: hue, saturation: 0.6, brightness: 0.35), Color(hue: hue, saturation: 0.7, brightness: 0.08)]
        case .launcher(let b):
            let colors = (b.launcher?.launcher.colors ?? [0x3A2E7A, 0x120E28]).map(Color.init(hex:))
            return colors.count > 1 ? colors : colors + [.black]
        }
    }

    private struct Layer: View {
        let image: NSImage?
        let fallback: [Color]
        @ViewState private var zoom = false

        var body: some View {
            Group {
                if let image {
                    Image(nsImage: image).resizable().scaledToFill()
                } else {
                    LinearGradient(colors: fallback, startPoint: .topTrailing, endPoint: .bottomLeading)
                }
            }
            .scaleEffect(zoom ? 1.07 : 1.0)
            .onAppear { withAnimation(.easeInOut(duration: 28).repeatForever(autoreverses: true)) { zoom = true } }
        }
    }
}

/// Sfumature per leggere i testi sopra qualunque immagine.
private struct Scrims: View {
    var body: some View {
        ZStack {
            LinearGradient(stops: [.init(color: .black.opacity(0.85), location: 0), .init(color: .black.opacity(0.45), location: 0.45),
                                   .init(color: .clear, location: 0.8)], startPoint: .leading, endPoint: .trailing)
            LinearGradient(stops: [.init(color: .clear, location: 0.35), .init(color: .black.opacity(0.75), location: 0.7),
                                   .init(color: .black.opacity(0.95), location: 1)], startPoint: .top, endPoint: .bottom)
            LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.18))
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Barra in alto

private struct TopBar: View {
    let unit: CGFloat
    @Environment(WineRunner.self) private var runner

    var body: some View {
        HStack(spacing: 14 * unit) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 40 * unit, height: 40 * unit)
            Text("RMG").font(.system(size: 22 * unit, weight: .heavy))
            Spacer()
            if !runner.running.isEmpty {
                Label("In esecuzione", systemImage: "play.circle.fill")
                    .foregroundStyle(.green)
            }
            TimelineView(.periodic(from: .now, by: 15)) { context in
                HStack(spacing: 22 * unit) {
                    if PadNavigator.shared.connected {
                        HStack(spacing: 7 * unit) {
                            Image(systemName: "gamecontroller.fill")
                            if let pad = Battery.controller() { BatteryLabel(level: pad, unit: unit) }
                        }
                        .foregroundStyle(.white.opacity(0.85))
                    }
                    if let mac = Battery.mac() { BatteryLabel(level: mac, unit: unit) }
                    Text(context.date, format: .dateTime.hour().minute())
                        .monospacedDigit()
                }
            }
        }
        .font(.system(size: 20 * unit, weight: .semibold))
        .foregroundStyle(.white)
    }
}

// MARK: - Batteria

/// Carica della batteria del Mac (se ne ha una) e del controller (se la comunica: i controller via cavo o
/// con adattatore USB no).
enum Battery {
    struct Level: Equatable {
        let percent: Int
        let charging: Bool
    }

    static func mac() -> Level? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let now = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
            let plugged = d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            return Level(percent: min(100, now * 100 / max), charging: plugged)
        }
        return nil
    }

    static func controller() -> Level? {
        guard let b = GCController.controllers().compactMap(\.battery).first(where: { $0.batteryState != .unknown }) else { return nil }
        return Level(percent: Int((b.batteryLevel * 100).rounded()), charging: b.batteryState != .discharging)
    }
}

/// Icona della batteria con la percentuale; rossa sotto il 20% se non è in carica.
private struct BatteryLabel: View {
    let level: Battery.Level
    let unit: CGFloat

    var body: some View {
        HStack(spacing: 7 * unit) {
            Text(verbatim: "\(level.percent)%").monospacedDigit()
            Image(systemName: symbol)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(low ? .red : .white)
        }
    }

    private var low: Bool { level.percent < 20 && !level.charging }

    private var symbol: String {
        if level.charging { return "battery.100percent.bolt" }
        switch level.percent {
        case 88...: return "battery.100percent"
        case 63..<88: return "battery.75percent"
        case 38..<63: return "battery.50percent"
        case 13..<38: return "battery.25percent"
        default: return "battery.0percent"
        }
    }
}

// MARK: - Informazioni sul gioco selezionato

private struct Info: View {
    let item: BigPictureView.Item
    let unit: CGFloat
    @Environment(WineRunner.self) private var runner
    @Environment(BottleStore.self) private var bottles
    @Environment(LibraryStore.self) private var library

    var body: some View {
        VStack(alignment: .leading, spacing: 12 * unit) {
            switch item {
            case .game(let g):
                Text(g.name)
                    .font(.system(size: 64 * unit, weight: .heavy))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .shadow(color: .black.opacity(0.5), radius: 18, y: 6)
                HStack(spacing: 10 * unit) {
                    if runner.runningGame(g.id) != nil {
                        Pill(text: String(localized: "In esecuzione"), color: .green, unit: unit)
                    } else if bottles.bottle(g.bottleID).map(bottles.isAvailable) != true {
                        Pill(text: String(localized: "Disco non collegato"), color: .orange, unit: unit)
                    }
                    Text(meta(g))
                        .foregroundStyle(.white.opacity(0.78))
                }
            case .launcher(let b):
                Text(b.launcher?.launcher.name ?? b.name)
                    .font(.system(size: 64 * unit, weight: .heavy))
                    .lineLimit(1)
                    .shadow(color: .black.opacity(0.5), radius: 18, y: 6)
                let count = library.games.filter { $0.bottleID == b.id }.count
                Text(count == 1 ? "Container «\(b.name)» · 1 gioco" : "Container «\(b.name)» · \(count) giochi")
                    .foregroundStyle(.white.opacity(0.78))
            }
        }
        .font(.system(size: 20 * unit, weight: .medium))
        .foregroundStyle(.white)
        .frame(maxWidth: 900 * unit, alignment: .leading)
        .padding(.bottom, 28 * unit)
        .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 10)), removal: .opacity))
    }

    private func meta(_ g: Game) -> String {
        var parts: [String] = []
        if g.playSeconds >= 60 { parts.append(String(localized: "\(g.playSeconds.playTimeText) di gioco")) }
        if let last = g.lastPlayed { parts.append(last.formatted(.relative(presentation: .named))) }
        parts.append(g.bottleName)
        return parts.joined(separator: "  ·  ")
    }
}

private struct Pill: View {
    let text: String
    let color: Color
    let unit: CGFloat

    var body: some View {
        Text(text)
            .font(.system(size: 15 * unit, weight: .bold))
            .foregroundStyle(color)
            .padding(.horizontal, 12 * unit)
            .padding(.vertical, 5 * unit)
            .background(color.opacity(0.18), in: .capsule)
    }
}

// MARK: - Scaffali

private struct ShelvesView: View {
    let shelves: [BigPictureView.Shelf]
    let row: Int
    let columns: [String: Int]
    let unit: CGFloat
    let select: (Int, Int) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 34 * unit) {
                    ForEach(Array(shelves.enumerated()), id: \.element.id) { index, shelf in
                        ShelfRow(shelf: shelf, active: index == row, column: columns[shelf.id] ?? 0, unit: unit) {
                            select(index, $0)
                        }
                        .id(shelf.id)
                        .opacity(index == row ? 1 : (index == row + 1 ? 0.45 : 0))
                    }
                }
            }
            .scrollDisabled(true)
            .scrollIndicators(.never)
            .scrollClipDisabled()
            .onChange(of: row, initial: true) {
                guard shelves.indices.contains(row) else { return }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.88)) { proxy.scrollTo(shelves[row].id, anchor: .top) }
            }
        }
    }
}

private struct ShelfRow: View {
    let shelf: BigPictureView.Shelf
    let active: Bool
    let column: Int
    let unit: CGFloat
    let tap: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16 * unit) {
            HStack(alignment: .firstTextBaseline, spacing: 10 * unit) {
                Text(shelf.title).font(.system(size: 24 * unit, weight: .bold))
                Text("\(shelf.items.count)").font(.system(size: 18 * unit, weight: .semibold)).foregroundStyle(.white.opacity(0.45))
            }
            .foregroundStyle(.white)
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 26 * unit) {
                        ForEach(Array(shelf.items.enumerated()), id: \.element.id) { index, item in
                            Tile(item: item, focused: active && index == column, unit: unit)
                                .id(item.id)
                                .onTapGesture { tap(index) }
                        }
                    }
                    .padding(.vertical, 30 * unit) // spazio per l'ingrandimento e l'ombra
                    .padding(.trailing, 400 * unit)
                }
                .scrollDisabled(true)
                .scrollIndicators(.never)
                .scrollClipDisabled()
                .onChange(of: column, initial: true) {
                    guard shelf.items.indices.contains(column) else { return }
                    // La selezione resta verso sinistra, come sulle TV: si vede cosa viene dopo.
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.88)) {
                        proxy.scrollTo(shelf.items[max(column - 1, 0)].id, anchor: .leading)
                    }
                }
            }
            .padding(.top, -12 * unit)
            .padding(.bottom, -30 * unit)
        }
    }
}

private struct Tile: View {
    let item: BigPictureView.Item
    let focused: Bool
    let unit: CGFloat
    @Environment(BottleStore.self) private var bottles
    @Environment(WineRunner.self) private var runner
    @Environment(LibraryStore.self) private var library
    @Environment(AppSettings.self) private var settings

    var body: some View {
        let width = 190 * unit
        let glow = accent ?? .rmgPurple
        content
            .frame(width: width, height: width * 1.5)
            .clipShape(.rect(cornerRadius: 18 * unit, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18 * unit, style: .continuous)
                    .strokeBorder(.white.opacity(focused ? 0.95 : 0.08), lineWidth: focused ? 3.5 * unit : 1)
            }
            .overlay(alignment: .topTrailing) { badge.padding(10 * unit) }
            .shadow(color: focused ? glow.opacity(0.75) : .black.opacity(0.5), radius: focused ? 28 * unit : 10 * unit, y: focused ? 10 * unit : 6 * unit)
            .scaleEffect(focused ? 1.1 : 1)
            .brightness(focused ? 0.03 : -0.08)
            .zIndex(focused ? 1 : 0)
            .animation(.spring(response: 0.32, dampingFraction: 0.72), value: focused)
    }

    private var accent: Color? {
        guard case .game(let g) = item else { return nil }
        return ArtCache.accent(for: library.artURL(g, .cover, settings: settings))
    }

    @ViewBuilder private var content: some View {
        switch item {
        case .game(let g):
            CoverView(game: g, dimmed: bottles.bottle(g.bottleID).map(bottles.isAvailable) != true)
        case .launcher(let b):
            let colors = (b.launcher?.launcher.colors ?? [0x3A2E7A, 0x120E28]).map(Color.init(hex:))
            ZStack {
                LinearGradient(colors: colors.count > 1 ? colors : colors + [.black], startPoint: .topLeading, endPoint: .bottomTrailing)
                VStack(spacing: 14 * unit) {
                    ContainerIcon(bottle: b, size: 84 * unit)
                        .shadow(color: .black.opacity(0.35), radius: 12, y: 4)
                    Text(b.name)
                        .font(.system(size: 17 * unit, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12 * unit)
                }
            }
        }
    }

    @ViewBuilder private var badge: some View {
        if case .game(let g) = item, runner.runningGame(g.id) != nil {
            Image(systemName: "play.circle.fill")
                .font(.system(size: 26 * unit))
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .green)
                .shadow(radius: 6)
        }
    }
}

// MARK: - Scheda del gioco

private struct GameDetail: View {
    let game: Game
    let unit: CGFloat
    let play: () -> Void
    @Environment(WineRunner.self) private var runner
    @Environment(BottleStore.self) private var bottles

    var body: some View {
        let running = runner.runningGame(game.id) != nil
        let available = bottles.bottle(game.bottleID).map(bottles.isAvailable) == true
        HStack(alignment: .center, spacing: 64 * unit) {
            CoverView(game: game)
                .frame(width: 340 * unit)
                .shadow(color: .black.opacity(0.6), radius: 40 * unit, y: 20 * unit)

            VStack(alignment: .leading, spacing: 22 * unit) {
                Text(game.name)
                    .font(.system(size: 72 * unit, weight: .heavy))
                    .lineLimit(3)
                    .minimumScaleFactor(0.5)
                    .shadow(color: .black.opacity(0.5), radius: 20, y: 8)

                HStack(spacing: 44 * unit) {
                    Stat(title: String(localized: "Tempo di gioco"), value: game.playSeconds.playTimeText, unit: unit)
                    if let last = game.lastPlayed {
                        Stat(title: String(localized: "Ultima partita"), value: last.formatted(.relative(presentation: .named)), unit: unit)
                    }
                    Stat(title: String(localized: "Container"), value: game.bottleName, unit: unit)
                }

                if !available {
                    Label("Il disco del container non è collegato.", systemImage: "externaldrive.badge.xmark")
                        .foregroundStyle(.orange)
                }

                Button(action: play) {
                    Label(running ? "Ferma" : "Gioca", systemImage: running ? "stop.fill" : "play.fill")
                        .font(.system(size: 26 * unit, weight: .bold))
                        .padding(.horizontal, 44 * unit)
                        .padding(.vertical, 18 * unit)
                        .foregroundStyle(running ? .white : .black)
                        .background(running ? AnyShapeStyle(Color.red.gradient) : AnyShapeStyle(Color.white), in: .capsule)
                        .shadow(color: (running ? Color.red : .white).opacity(0.35), radius: 24, y: 6)
                }
                .buttonStyle(.plain)
                .disabled(!available && !running)
                .opacity(available || running ? 1 : 0.4)
                .padding(.top, 10 * unit)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: 900 * unit, alignment: .leading)
            Spacer(minLength: 0)
        }
        .font(.system(size: 20 * unit, weight: .medium))
        .padding(.horizontal, 110 * unit)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            LinearGradient(colors: [.black.opacity(0.75), .black.opacity(0.35)], startPoint: .leading, endPoint: .trailing)
                .ignoresSafeArea()
        }
    }

    private struct Stat: View {
        let title: String
        let value: String
        let unit: CGFloat
        var body: some View {
            VStack(alignment: .leading, spacing: 4 * unit) {
                Text(title.uppercased())
                    .font(.system(size: 13 * unit, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(.white.opacity(0.55))
                Text(value).font(.system(size: 24 * unit, weight: .semibold))
            }
        }
    }
}

// MARK: - Avvio in corso

private struct Launching: View {
    let item: BigPictureView.Item
    let unit: CGFloat

    var body: some View {
        ZStack {
            Rectangle().fill(.black.opacity(0.7)).ignoresSafeArea()
            VStack(spacing: 26 * unit) {
                Group {
                    switch item {
                    case .game(let g): CoverView(game: g).frame(width: 180 * unit)
                    case .launcher(let b): ContainerIcon(bottle: b, size: 120 * unit)
                    }
                }
                .shadow(color: .black.opacity(0.6), radius: 30, y: 12)
                ProgressView().controlSize(.large).tint(.white)
                Text(title).font(.system(size: 28 * unit, weight: .bold))
                Text("Il gioco si apre tra poco: se prima deve aprirsi il launcher può volerci qualche minuto. Premi B per tornare indietro.")
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 640 * unit)
                    .font(.system(size: 17 * unit, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
            }
            .foregroundStyle(.white)
        }
    }

    private var title: String {
        switch item {
        case .game(let g): String(localized: "Avvio di \(g.name)…")
        case .launcher(let b): String(localized: "Avvio di \(b.launcher?.launcher.name ?? b.name)…")
        }
    }
}

// MARK: - Libreria vuota

private struct EmptyLibrary: View {
    let unit: CGFloat

    var body: some View {
        VStack(spacing: 18 * unit) {
            Image(systemName: "square.stack.3d.up.slash")
                .font(.system(size: 64 * unit))
                .foregroundStyle(.white.opacity(0.5))
            Text("La libreria è vuota").font(.system(size: 34 * unit, weight: .bold))
            Text("Aggiungi un gioco dalla finestra di RMG, poi torna qui.")
                .font(.system(size: 19 * unit))
                .foregroundStyle(.white.opacity(0.6))
        }
        .foregroundStyle(.white)
    }
}

// MARK: - TV e altri schermi

/// Come portare la Big Picture sulla TV: macOS non lascia alle app avviare AirPlay, quindi lo si fa
/// dal Centro di Controllo; poi RMG sposta la Big Picture sullo schermo nuovo.
private struct TVHelp: View {
    let unit: CGFloat

    var body: some View {
        ZStack {
            Rectangle().fill(.black.opacity(0.78)).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 30 * unit) {
                HStack(spacing: 18 * unit) {
                    Image(systemName: "airplay.video")
                        .font(.system(size: 46 * unit, weight: .semibold))
                        .foregroundStyle(.tint)
                    Text("Gioca sulla TV").font(.system(size: 46 * unit, weight: .heavy))
                }
                VStack(alignment: .leading, spacing: 22 * unit) {
                    Step(n: 1, unit: unit, text: "Apri il Centro di Controllo e scegli **Duplica schermo**.")
                    Step(n: 2, unit: unit, text: "Scegli la TV o il dispositivo AirPlay vicino.")
                    Step(n: 3, unit: unit, text: "La Big Picture compare sulla TV. Se la usi come schermo separato, premi **Y** per spostarla lì.")
                }
                Text("AirPlay aggiunge un po' di ritardo: va bene per molti giochi, per quelli più veloci è meglio un cavo HDMI. Anche l'audio passa alla TV.")
                    .font(.system(size: 17 * unit, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(maxWidth: 760 * unit, alignment: .leading)
                Button {
                    BigPictureMode.openDisplaySettings()
                } label: {
                    Label("Apri Impostazioni Schermi", systemImage: "display.2")
                        .font(.system(size: 20 * unit, weight: .bold))
                        .padding(.horizontal, 26 * unit)
                        .padding(.vertical, 14 * unit)
                        .background(.white, in: .capsule)
                        .foregroundStyle(.black)
                }
                .buttonStyle(.plain)
            }
            .padding(56 * unit)
            .frame(maxWidth: 900 * unit, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: 36 * unit))
            .foregroundStyle(.white)
        }
    }

    private struct Step: View {
        let n: Int
        let unit: CGFloat
        let text: LocalizedStringKey

        var body: some View {
            HStack(alignment: .firstTextBaseline, spacing: 18 * unit) {
                Text(verbatim: "\(n)")
                    .font(.system(size: 20 * unit, weight: .heavy))
                    .frame(width: 40 * unit, height: 40 * unit)
                    .background(.white.opacity(0.14), in: .circle)
                Text(text)
                    .font(.system(size: 24 * unit, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Avviso in alto quando si collega uno schermo (una TV AirPlay usata come schermo separato).
private struct ScreenToast: View {
    let name: String
    let unit: CGFloat

    var body: some View {
        HStack(spacing: 16 * unit) {
            Image(systemName: "tv.badge.wifi")
                .font(.system(size: 26 * unit, weight: .semibold))
            VStack(alignment: .leading, spacing: 2 * unit) {
                Text("Collegato: \(name)").font(.system(size: 20 * unit, weight: .bold))
                Text("Premi Y per spostare la Big Picture").font(.system(size: 16 * unit, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .padding(.horizontal, 26 * unit)
        .padding(.vertical, 16 * unit)
        .glassEffect(.regular, in: .capsule)
        .foregroundStyle(.white)
    }
}
