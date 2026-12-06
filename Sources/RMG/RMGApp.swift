import AppKit
import SwiftUI

@main
struct RMGApp: App {
    @ViewState private var settings = AppSettings()
    @ViewState private var engines = EngineStore()
    @ViewState private var bottles = BottleStore()
    @ViewState private var runner = WineRunner()
    @ViewState private var library = LibraryStore()
    @ViewState private var nav = AppNavigation()

    init() {
        // Il viola "Aspetto" del Mac tende al magenta: RMG usa il viola di iOS tramite .tint
        // e una barra laterale propria. Tolgo l'override di accento salvato dalle versioni precedenti.
        UserDefaults.standard.removeObject(forKey: "AppleAccentColor")
        UserDefaults.standard.removeObject(forKey: "AppleHighlightColor")
    }

    var body: some Scene {
        WindowGroup("RMG") {
            RootView()
                .environment(settings)
                .environment(engines)
                .environment(bottles)
                .environment(runner)
                .environment(library)
                .environment(nav)
                .tint(.rmgPurple)
                .frame(minWidth: 960, minHeight: 640)
        }
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .help) {
                Button("Guida di RMG") { nav.selection = .guide }
                    .keyboardShortcut("?", modifiers: .command)
                Button("Benvenuto in RMG…") { nav.showOnboarding = true }
            }
            CommandGroup(after: .toolbar) {
                Button(nav.bigPicture ? "Esci da Big Picture" : "Big Picture") { BigPictureMode.toggle(nav) }
                    .keyboardShortcut("b", modifiers: [.command, .shift])
            }
        }

        Settings {
            SettingsView()
                .environment(settings)
                .environment(engines)
                .environment(bottles)
                .environment(runner)
                .environment(library)
                .tint(.rmgPurple)
                .frame(width: 640, height: 640)
        }
    }
}

enum SidebarItem: Hashable {
    case library, bottles, guide, settings
}

/// Sezione visibile e presentazione del primo avvio: condivise con i comandi dei menu.
@Observable
final class AppNavigation {
    var selection: SidebarItem? = .library
    var showOnboarding = false
    /// Barra laterale nascosta: al suo posto c'è la barra mobile in alto.
    var showsTabs = false
    /// Big Picture aperta (vedi `BigPictureMode`).
    var bigPicture = false
}

struct RootView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(EngineStore.self) private var engines
    @Environment(BottleStore.self) private var bottles
    @Environment(WineRunner.self) private var runner
    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var nav
    @ViewState private var rosettaMissing = false
    @ViewState private var libraryLostAlert = false
    /// Barra laterale visibile oppure nascosta: senza barra laterale compare la barra mobile in alto.
    @ViewState private var columns = NavigationSplitViewVisibility.all
    @ViewState private var fullScreen = false
    @ViewState private var wideWindow: Bool?

    private var showsTabs: Bool { columns == .detailOnly }

    var body: some View {
        @Bindable var nav = nav
        NavigationSplitView(columnVisibility: $columns) {
            // Selezione disegnata a mano: quella di sistema usa l'accento del Mac, non il viola di iOS.
            List {
                SidebarRow(title: String(localized: "Libreria"), icon: "square.grid.2x2", item: .library, selection: $nav.selection)
                SidebarRow(title: String(localized: "sezione.container", defaultValue: "Container"), icon: "shippingbox", item: .bottles, selection: $nav.selection)
                SidebarRow(title: String(localized: "Guida"), icon: "questionmark.circle", item: .guide, selection: $nav.selection)
                SidebarRow(title: String(localized: "Impostazioni"), icon: "gearshape", item: .settings, selection: $nav.selection)
            }
            .navigationSplitViewColumnWidth(min: 210, ideal: 220)
            .safeAreaInset(edge: .top) { BrandHeader() }
            .safeAreaInset(edge: .bottom) {
                if engines.importing != nil {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Preparo i componenti per i giochi Windows…").font(.caption.weight(.medium))
                        ProgressView(value: engines.importProgress).controlSize(.small)
                    }
                    .padding(12)
                }
            }
        } detail: {
            Group {
                switch nav.selection ?? .library {
                case .library: LibraryView()
                case .bottles: BottlesView()
                case .guide: NavigationStack { GuideView() }
                case .settings: SettingsView()
                }
            }
            .floatingTabBar()
        }
        .onChange(of: columns, initial: true) { nav.showsTabs = showsTabs }
        // Barra del titolo trasparente e senza titolo: la sezione si vede dalla barra laterale o dalla barra mobile.
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .toolbarVisibility(nav.bigPicture ? .hidden : .automatic, for: .windowToolbar)
        .overlay {
            if nav.bigPicture {
                BigPictureView().transition(.opacity)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { adapt(width: $0) }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEnterFullScreenNotification)) { _ in
            fullScreen = true
            withAnimation(.smooth(duration: 0.4)) { columns = .detailOnly }
            FullScreenToolbar.makeTransparent()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { _ in
            fullScreen = false
            wideWindow = nil // ricalcolo dalla larghezza
        }
        .task {
            bottles.reload(settings)
            library.load(settings)
            runner.watch(bottles.bottles)
            runner.onGameEnded = { session in
                guard let id = session.gameID else { return }
                library.recordSession(id, seconds: session.duration, settings: settings)
                importGames()
                // Si stava giocando col controller: torno alla libreria senza bisogno del mouse.
                if PadNavigator.shared.usingPad { NSApp.activate() }
            }
            // Comandi validi in tutte le pagine: L1/R1 (LB/RB) cambiano sezione, Menu (Start/Options) apre la Big Picture.
            // Select e il tasto centrale restano a macOS (Apple Games e il menu della modalità gioco).
            PadNavigator.shared.setGlobal(always: [PadHint(shoulders: String(localized: "Sezioni")), PadHint(.menu, String(localized: "Big Picture"))],
                                          idle: [PadHint(.b, String(localized: "Libreria"))]) { c in
                let order: [SidebarItem] = [.library, .bottles, .guide, .settings]
                switch c {
                case .press(.lb), .press(.rb):
                    let i = order.firstIndex(of: nav.selection ?? .library) ?? 0
                    let step = c == .press(.lb) ? -1 : 1
                    nav.selection = order[(i + step + order.count) % order.count]
                case .press(.b):
                    nav.selection = .library
                case .press(.menu):
                    BigPictureMode.open(nav)
                default:
                    return false
                }
                return true
            }
            PadNavigator.shared.setUp(engine: engines.engine(settings.defaultEngine))
            engines.importIfNeeded(settings: settings)
            // Giochi installati con Steam: aggiunti da soli, anche quando un download finisce mentre RMG è aperto.
            importGames()
            Task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(60))
                    importGames()
                }
            }
            // Primo avvio: la presentazione controlla anche Rosetta. RMG_ONBOARDING=1 la mostra sempre (sviluppo).
            let forced = ProcessInfo.processInfo.environment["RMG_ONBOARDING"] == "1"
            if forced || (!settings.onboardingDone && bottles.bottles.isEmpty) {
                nav.showOnboarding = true
            } else {
                if !settings.onboardingDone { settings.onboardingDone = true } // chi usava già RMG
                rosettaMissing = !Rosetta.isInstalled
            }
        }
        .sheet(isPresented: $nav.showOnboarding) {
            OnboardingView()
        }
        .onChange(of: bottles.bottles) { runner.watch(bottles.bottles) }
        .onChange(of: engines.engines) { PadNavigator.shared.setUp(engine: engines.engine(settings.defaultEngine)) }
        .overlay(alignment: .bottom) { PadLegend(large: nav.bigPicture).animation(.smooth(duration: 0.25), value: PadNavigator.shared.usingPad) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in importGames() }
        .onChange(of: settings.autoImport) { importGames() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didMountNotification)) { _ in volumesChanged() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didUnmountNotification)) { _ in volumesChanged() }
        .alert("Rosetta 2 non è installata", isPresented: $rosettaMissing) {
            Button("Installa") { Task { rosettaMissing = !(await Rosetta.install()) } }
            Button("Più tardi", role: .cancel) {}
        } message: {
            Text("I giochi Windows sono programmi Intel: per farli girare su Apple Silicon serve Rosetta.")
        }
        .alert("Disco scollegato", isPresented: $libraryLostAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Il disco di un container è stato scollegato mentre un gioco era aperto: ho chiuso il gioco. I progressi non salvati potrebbero essere persi.")
        }
    }

    /// Finestra larga: barra laterale. Stretta: barra mobile in alto. Cambio solo quando si passa la soglia,
    /// così la scelta fatta a mano con il pulsante della barra laterale resta finché la finestra non cambia davvero.
    private func adapt(width: CGFloat) {
        guard !fullScreen else { return }
        let wide: Bool
        if width >= 1200 { wide = true } else if width < 1080 { wide = false } else { return }
        guard wide != wideWindow else { return }
        wideWindow = wide
        withAnimation(.smooth(duration: 0.4)) { columns = wide ? .all : .detailOnly }
    }

    private func importGames() {
        let available = bottles.bottles.filter(bottles.isAvailable)
        Task { await library.importInstalled(from: available, settings: settings) }
    }

    private func volumesChanged() {
        settings.refresh()
        bottles.reload(settings)
        library.load(settings)
        importGames()
        let gone = Set(bottles.bottles.filter { !bottles.isAvailable($0) }.map(\.id))
        if runner.terminate(bottles: gone) { libraryLostAlert = true }
    }
}

/// Etichetta "stato" piccola e colorata.
struct StatusBadge: View {
    let text: String
    let color: Color
    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8).padding(.vertical, 3)
            .foregroundStyle(color)
            .glassEffect(.regular.tint(color.opacity(0.15)), in: .capsule)
    }
}

/// Nell'SDK di macOS 27 `@State` è una macro il cui plugin (SwiftUIMacros) c'è solo dentro Xcode.
/// Con i soli Command Line Tools uso il property wrapper `State` classico tramite questo alias.
/// Quando Xcode è installato si può tornare a scrivere `@State`.
typealias ViewState<Value> = SwiftUI.State<Value>

/// A schermo intero macOS sposta la barra degli strumenti in una finestra a parte, con uno sfondo grigio suo
/// che `toolbarBackgroundVisibility` non tocca. Lo rendo trasparente, come nella finestra normale.
enum FullScreenToolbar {
    static func makeTransparent() {
        // La finestra della barra compare durante l'animazione: riprovo per qualche istante.
        for delay in [0.0, 0.3, 1.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                for w in NSApp.windows where String(describing: type(of: w)).contains("ToolbarFullScreenWindow") {
                    w.isOpaque = false
                    w.backgroundColor = .clear
                    if let root = w.contentView { hideBackgrounds(in: root) }
                }
            }
        }
    }

    private static func hideBackgrounds(in view: NSView) {
        if String(describing: type(of: view)) == "NSTitlebarBackgroundView" { view.alphaValue = 0 }
        for sub in view.subviews { hideBackgrounds(in: sub) }
    }
}
