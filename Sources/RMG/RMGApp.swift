import AppKit
import SwiftUI

@main
struct RMGApp: App {
    @ViewState private var settings = AppSettings()
    @ViewState private var engines = EngineStore()
    @ViewState private var bottles = BottleStore()
    @ViewState private var runner = WineRunner()
    @ViewState private var library = LibraryStore()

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
                .tint(.rmgPurple)
                .frame(minWidth: 960, minHeight: 640)
        }
        .windowToolbarStyle(.unified)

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

struct RootView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(EngineStore.self) private var engines
    @Environment(BottleStore.self) private var bottles
    @Environment(WineRunner.self) private var runner
    @Environment(LibraryStore.self) private var library
    @ViewState private var selection: SidebarItem? = .library
    @ViewState private var rosettaMissing = false
    @ViewState private var libraryLostAlert = false

    var body: some View {
        NavigationSplitView {
            // Selezione disegnata a mano: quella di sistema usa l'accento del Mac, non il viola di iOS.
            List {
                SidebarRow(title: "Libreria", icon: "square.grid.2x2", item: .library, selection: $selection)
                SidebarRow(title: "Container", icon: "shippingbox", item: .bottles, selection: $selection)
                SidebarRow(title: "Guida", icon: "questionmark.circle", item: .guide, selection: $selection)
                SidebarRow(title: "Impostazioni", icon: "gearshape", item: .settings, selection: $selection)
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210)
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
            switch selection ?? .library {
            case .library: LibraryView()
            case .bottles: BottlesView()
            case .guide: NavigationStack { GuideView() }
            case .settings: SettingsView()
            }
        }
        .task {
            bottles.reload(settings)
            library.load(settings)
            runner.watch(bottles.bottles)
            runner.onGameEnded = { session in
                guard let id = session.gameID else { return }
                library.recordSession(id, seconds: session.duration, settings: settings)
            }
            rosettaMissing = !Rosetta.isInstalled
            engines.importIfNeeded(settings: settings)
        }
        .onChange(of: bottles.bottles) { runner.watch(bottles.bottles) }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didMountNotification)) { _ in volumesChanged() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didUnmountNotification)) { _ in volumesChanged() }
        .alert("Rosetta 2 non è installata", isPresented: $rosettaMissing) {
            Button("Installa") { Task { rosettaMissing = !(await Rosetta.install()) } }
            Button("Più tardi", role: .cancel) {}
        } message: {
            Text("I giochi Windows sono programmi Intel: per farli girare su Apple Silicon serve Rosetta.")
        }
        .alert("Disco della libreria scollegato", isPresented: $libraryLostAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Il disco con la Libreria RMG è stato scollegato mentre un gioco era aperto: ho chiuso il gioco. I progressi non salvati potrebbero essere persi.")
        }
    }

    private func volumesChanged() {
        let wasAvailable = settings.libraryRoot != nil
        settings.refresh()
        bottles.reload(settings)
        library.load(settings)
        if wasAvailable && settings.libraryRoot == nil && !runner.running.isEmpty {
            runner.terminateEverything()
            libraryLostAlert = true
        }
    }
}

/// Etichetta "stato" piccola e colorata.
struct StatusBadge: View {
    let text: String
    let color: Color
    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .foregroundStyle(color)
            .glassEffect(.regular.tint(color.opacity(0.15)), in: .capsule)
    }
}

/// Nell'SDK di macOS 27 `@State` è una macro il cui plugin (SwiftUIMacros) c'è solo dentro Xcode.
/// Con i soli Command Line Tools uso il property wrapper `State` classico tramite questo alias.
/// Quando Xcode è installato si può tornare a scrivere `@State`.
typealias ViewState<Value> = SwiftUI.State<Value>
