import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Presentazione del primo avvio: benvenuto, preparazione del Mac, cos'è un container,
/// creazione del primo container e primi passi. Si riapre da Aiuto → Benvenuto in RMG.
struct OnboardingView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    @Environment(EngineStore.self) private var engines
    @Environment(BottleStore.self) private var bottles
    @Environment(WineRunner.self) private var runner
    @Environment(AppNavigation.self) private var nav

    enum Page: Int, CaseIterable { case welcome, mac, container, create, ready }

    @ViewState private var page = Page.welcome
    @ViewState private var created: Bottle?

    var body: some View {
        VStack(spacing: 0) {
            header
            ZStack {
                switch page {
                case .welcome: WelcomePage()
                case .mac: PrepareMacPage()
                case .container: ContainerExplainedPage()
                case .create: CreateContainerPage(created: $created)
                case .ready: ReadyPage(container: created ?? bottles.bottles.first, finish: finish)
                }
            }
            .id(page)
            .transition(.blurReplace)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 56)
            footer
        }
        .frame(width: 780, height: 620)
        .rmgBackground()
        .tint(.rmgPurple)
        .interactiveDismissDisabled()
    }

    // MARK: Barra in alto e in basso

    private var header: some View {
        HStack {
            HStack(spacing: 6) {
                ForEach(Page.allCases, id: \.self) { p in
                    Capsule()
                        .fill(p == page ? AnyShapeStyle(Color.rmgPurple) : AnyShapeStyle(Color.primary.opacity(0.15)))
                        .frame(width: p == page ? 22 : 7, height: 7)
                }
            }
            .animation(.snappy, value: page)
            .accessibilityElement()
            .accessibilityLabel("Passo \(page.rawValue + 1) di \(Page.allCases.count)")
            Spacer()
            if page != .ready {
                Button("Salta") { finish(.library) }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Chiudi la presentazione: la ritrovi in Aiuto → Benvenuto in RMG")
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 22)
    }

    private var footer: some View {
        HStack {
            if page != .welcome {
                Button("Indietro") { go(-1) }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                    .disabled(bottles.creatingName != nil)
            }
            Spacer()
            primaryButton
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 24)
    }

    @ViewBuilder private var primaryButton: some View {
        switch page {
        case .welcome:
            Button("Inizia") { go(1) }
                .buttonStyle(.glassProminent).controlSize(.large).keyboardShortcut(.defaultAction)
        case .create:
            // Il pulsante "Crea" sta nella pagina; qui si va avanti (anche senza crearlo).
            if created == nil {
                Button("Più tardi") { go(1) }
                    .buttonStyle(.glass).controlSize(.large)
                    .disabled(bottles.creatingName != nil)
            } else {
                Button("Continua") { go(1) }
                    .buttonStyle(.glassProminent).controlSize(.large).keyboardShortcut(.defaultAction)
            }
        case .ready:
            Button("Inizia a giocare") { finish(created == nil ? .library : .bottles) }
                .buttonStyle(.glassProminent).controlSize(.large).keyboardShortcut(.defaultAction)
        default:
            Button("Continua") { go(1) }
                .buttonStyle(.glassProminent).controlSize(.large).keyboardShortcut(.defaultAction)
        }
    }

    private func go(_ delta: Int) {
        guard let next = Page(rawValue: page.rawValue + delta) else { return }
        withAnimation(.smooth(duration: 0.35)) { page = next }
    }

    private func finish(_ destination: SidebarItem) {
        settings.onboardingDone = true
        nav.selection = destination
        dismiss()
    }
}

// MARK: - Pezzi comuni

/// Titolo grande di una pagina, con simbolo o icona sopra.
private struct PageTitle<Art: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var art: Art

    var body: some View {
        VStack(spacing: 14) {
            art
            Text(title)
                .font(.system(size: 34, weight: .bold))
                .multilineTextAlignment(.center)
            Text(subtitle)
                .font(.title3)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Riga con icona viola, titolo e spiegazione.
private struct FeatureRow: View {
    let icon: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            GlyphTile(systemImage: icon, size: 42)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(text).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - 1. Benvenuto

private struct WelcomePage: View {
    var body: some View {
        VStack(spacing: 30) {
            Spacer(minLength: 0)
            PageTitle(title: "Benvenuto in RMG", subtitle: "I tuoi giochi Windows sul Mac, in un posto solo.") {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 128, height: 128)
                    .shadow(color: Color.rmgPurple.opacity(0.45), radius: 30, y: 10)
            }
            VStack(alignment: .leading, spacing: 18) {
                FeatureRow(icon: "square.grid.2x2.fill", title: "Una libreria per tutti i giochi",
                           text: "Copertine, tempo di gioco e un clic su Gioca, come in Apple Games.")
                FeatureRow(icon: "shippingbox.fill", title: "Ogni launcher nel suo container",
                           text: "Epic, Steam, Rockstar… ognuno nel suo spazio, senza pestarsi i piedi.")
                FeatureRow(icon: "wand.and.stars", title: "Niente da configurare",
                           text: "RMG sceglie la grafica giusta e, se un gioco si chiude, ti dice perché.")
            }
            .frame(maxWidth: 480)
            Spacer(minLength: 0)
        }
    }
}

// MARK: - 2. Prepariamo il Mac

private struct PrepareMacPage: View {
    @Environment(AppSettings.self) private var settings
    @Environment(EngineStore.self) private var engines
    @Environment(BottleStore.self) private var bottles
    @Environment(LibraryStore.self) private var library
    @Environment(WineRunner.self) private var runner
    @ViewState private var rosetta = Rosetta.isInstalled
    @ViewState private var installingRosetta = false
    @ViewState private var volume: VolumeInfo?
    @ViewState private var libraryMessage: String?

    var body: some View {
        VStack(spacing: 26) {
            Spacer(minLength: 0)
            PageTitle(title: "Prepariamo il Mac", subtitle: "Faccio quasi tutto da solo: ci vuole al massimo un minuto.") {
                GlyphTile(systemImage: "macbook", size: 72)
            }
            VStack(spacing: 0) {
                CheckRow(icon: "cpu", title: "Rosetta 2",
                         text: "Traduce per il chip Apple i programmi Intel, come i giochi Windows.") {
                    if rosetta {
                        Done()
                    } else if installingRosetta {
                        ProgressView().controlSize(.small)
                    } else {
                        Button("Installa") { installRosetta() }.buttonStyle(.glassProminent)
                    }
                }
                Divider().padding(.leading, 58)
                CheckRow(icon: "square.stack.3d.up.fill", title: "Componenti Windows",
                         text: componentsText) {
                    if engines.importing != nil {
                        ProgressView(value: engines.importProgress).frame(width: 90)
                    } else if !engines.engines.isEmpty {
                        Done()
                    } else {
                        Button("Riprova") { engines.reload(); engines.importIfNeeded(settings: settings) }
                            .buttonStyle(.glass)
                    }
                }
                Divider().padding(.leading, 58)
                CheckRow(icon: "externaldrive.fill", title: "Dove salvo i giochi", text: libraryText) {
                    if canChangeLibrary {
                        Button("Cambia…", action: chooseLibrary).buttonStyle(.glass)
                    } else {
                        Done()
                    }
                }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 18)
            .glassEffect(.regular, in: .rect(cornerRadius: 22))
            .frame(maxWidth: 600)
            if let libraryMessage {
                Label(libraryMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(.orange)
                    .frame(maxWidth: 600, alignment: .leading)
            }
            Spacer(minLength: 0)
        }
        .task(id: settings.libraryRoot) { volume = VolumeInfo.of(settings.libraryRoot ?? Paths.home) }
    }

    private var componentsText: String {
        if engines.importing != nil { return engines.importStep.isEmpty ? "Li sto preparando…" : engines.importStep }
        if !engines.engines.isEmpty { return "Windows, DirectX e la grafica su Metal sono pronti." }
        if let error = engines.importError { return error }
        return "Non li trovo sul Mac: la Guida spiega come procurarli."
    }

    private var libraryText: String {
        guard let volume else { return "Nella Libreria RMG." }
        let place = volume.isInternal ? "Su questo Mac" : "Sul disco «\(volume.name)»"
        let free = "\(place) · \(Paths.bytes(volume.freeBytes)) liberi."
        return volume.freeBytes < 130_000_000_000
            ? free + " Un gioco recente occupa anche 100 GB: puoi usare un SSD esterno APFS."
            : free + " Puoi cambiarlo anche dopo, in Impostazioni."
    }

    /// Si cambia qui solo finché la libreria è vuota; per spostarne una piena c'è Impostazioni → Archiviazione.
    private var canChangeLibrary: Bool { bottles.bottles.isEmpty && library.games.isEmpty }

    private func installRosetta() {
        installingRosetta = true
        Task {
            _ = await Rosetta.install()
            rosetta = Rosetta.isInstalled
            installingRosetta = false
        }
    }

    private func chooseLibrary() {
        guard let (url, vol) = LibraryFolderPanel.choose() else { return }
        switch vol.verdict {
        case .blocked(let reason):
            libraryMessage = reason + " Inizializzalo in APFS con Utility Disco (cancella il contenuto del disco) o scegline un altro."
        case .caseSensitive:
            libraryMessage = "Il disco «\(vol.name)» distingue maiuscole e minuscole: alcuni giochi non troverebbero i propri file. Scegli un disco APFS normale."
        case .ok:
            libraryMessage = nil
            settings.setLibrary(url)
            bottles.reload(settings)
            library.load(settings)
            runner.watch(bottles.bottles)
        }
    }

    private struct Done: View {
        var body: some View {
            Image(systemName: "checkmark.circle.fill")
                .font(.title2)
                .foregroundStyle(.green)
                .transition(.scale.combined(with: .opacity))
                .accessibilityLabel("Pronto")
        }
    }
}

private struct CheckRow<Trailing: View>: View {
    let icon: String
    let title: String
    let text: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(Color.rmgPurple)
                .frame(width: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
            }
            Spacer(minLength: 12)
            trailing
        }
        .padding(.vertical, 12)
        .animation(.smooth, value: text)
    }
}

// MARK: - 3. Cos'è un container

private struct ContainerExplainedPage: View {
    var body: some View {
        VStack(spacing: 28) {
            Spacer(minLength: 0)
            PageTitle(title: "Cos'è un container",
                      subtitle: "Un piccolo PC Windows dentro il Mac. Ci installi un launcher e i suoi giochi.") {
                ContainerIllustration()
            }
            VStack(alignment: .leading, spacing: 16) {
                FeatureRow(icon: "square.on.square", title: "Uno per launcher",
                           text: "Un container per Epic, uno per Steam e così via: se uno ha un problema, gli altri non se ne accorgono.")
                FeatureRow(icon: "archivebox.fill", title: "Tutto dentro",
                           text: "Launcher, giochi e salvataggi stanno nel container, nella Libreria RMG.")
                FeatureRow(icon: "trash.fill", title: "Si elimina in sicurezza",
                           text: "Eliminare un container lo sposta nel Cestino, sempre dopo una conferma.")
            }
            .frame(maxWidth: 520)
            Spacer(minLength: 0)
        }
    }
}

/// Tre container finti in fila, con il Mac sullo sfondo.
private struct ContainerIllustration: View {
    @ViewState private var appeared = false

    var body: some View {
        HStack(spacing: 14) {
            card("Epic Games", games: 3, delay: 0)
            card("Steam", games: 5, delay: 0.08)
            card("Rockstar", games: 2, delay: 0.16)
        }
        .padding(16)
        .background {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Color.rmgPurple.opacity(0.08))
                .overlay {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .strokeBorder(Color.rmgPurple.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                }
        }
        .overlay(alignment: .topLeading) {
            Label("Il tuo Mac", systemImage: "apple.logo")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8).padding(.vertical, 3)
                .glassEffect(.regular, in: .capsule)
                .offset(x: 16, y: -10)
        }
        .onAppear { appeared = true }
    }

    private func card(_ name: String, games: Int, delay: Double) -> some View {
        VStack(spacing: 8) {
            GlyphTile(systemImage: "shippingbox.fill", size: 40)
            Text(name).font(.callout.weight(.semibold))
            HStack(spacing: 3) {
                ForEach(0..<min(games, 3), id: \.self) { _ in
                    Image(systemName: "gamecontroller.fill").font(.caption2)
                }
            }
            .foregroundStyle(Color.rmgPurple)
            Text("Windows · \(games) giochi").font(.caption2).foregroundStyle(.secondary)
        }
        .frame(width: 128, height: 128)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
        .scaleEffect(appeared ? 1 : 0.85)
        .opacity(appeared ? 1 : 0)
        .animation(.spring(duration: 0.5, bounce: 0.3).delay(delay), value: appeared)
    }
}

// MARK: - 4. Crea il primo container

private struct CreateContainerPage: View {
    @Binding var created: Bottle?
    @Environment(AppSettings.self) private var settings
    @Environment(EngineStore.self) private var engines
    @Environment(BottleStore.self) private var bottles
    @Environment(WineRunner.self) private var runner
    @ViewState private var name = ""
    @FocusState private var focused: Bool

    private static let suggestions = ["Epic Games", "Steam", "GOG Galaxy", "Ubisoft Connect", "EA app", "Battle.net", "Rockstar Games"]

    var body: some View {
        VStack(spacing: 26) {
            Spacer(minLength: 0)
            PageTitle(title: created == nil ? "Crea il tuo primo container" : "Container pronto",
                      subtitle: created == nil
                        ? "Chiamalo come il launcher che vuoi installare."
                        : "Ora puoi installarci il launcher.") {
                GlyphTile(systemImage: created == nil ? "plus" : "checkmark", size: 72)
                    .contentTransition(.symbolEffect(.replace))
            }
            Group {
                if let created {
                    doneCard(created)
                } else if let creating = bottles.creatingName {
                    progressCard(creating)
                } else {
                    form
                }
            }
            .frame(maxWidth: 520)
            .transition(.blurReplace)
            Spacer(minLength: 0)
        }
        .animation(.smooth, value: bottles.creatingName)
        .animation(.smooth, value: created?.id)
        .onAppear { focused = created == nil }
    }

    private var form: some View {
        VStack(spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "shippingbox.fill").foregroundStyle(Color.rmgPurple)
                TextField("Nome", text: $name, prompt: Text("es. Epic Games"))
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($focused)
                    .onSubmit(create)
                Button("Crea", action: create)
                    .buttonStyle(.glassProminent)
                    .disabled(!canCreate)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 16))

            FlowLayout(spacing: 8) {
                ForEach(Self.suggestions, id: \.self) { s in
                    Button(s) { name = s }
                        .buttonStyle(.glass)
                        .controlSize(.small)
                }
            }

            if engines.engines.isEmpty {
                Label(engines.importing != nil ? "Aspetto che i componenti Windows siano pronti…" : "Prima servono i componenti Windows (passo precedente).",
                      systemImage: "hourglass")
                    .font(.callout).foregroundStyle(.secondary)
            } else if !bottles.bottles.isEmpty {
                Label("Hai già \(bottles.bottles.count == 1 ? "un container" : "\(bottles.bottles.count) container"): puoi crearne un altro o andare avanti.",
                      systemImage: "info.circle")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if let error = bottles.createError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(.red)
            }
        }
    }

    private func progressCard(_ creating: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Creo «\(creating)»").font(.headline)
                Spacer()
                Button("Annulla", role: .cancel) { bottles.cancelCreate() }.buttonStyle(.glass)
            }
            ProgressView().progressViewStyle(.linear)
            Text(bottles.createStep).font(.callout).foregroundStyle(.secondary)
                .contentTransition(.opacity)
                .animation(.smooth, value: bottles.createStep)
        }
        .padding(20)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
    }

    private func doneCard(_ bottle: Bottle) -> some View {
        HStack(spacing: 14) {
            GlyphTile(systemImage: "shippingbox.fill", size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(bottle.name).font(.title3.weight(.semibold))
                Text("Windows pronto · lo trovi in Container").font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "checkmark.circle.fill").font(.title).foregroundStyle(.green)
        }
        .padding(18)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
    }

    private var canCreate: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && !engines.engines.isEmpty && bottles.creatingName == nil
    }

    private func create() {
        guard canCreate, let engine = engines.engine(settings.defaultEngine) else { return }
        bottles.create(name: name.trimmingCharacters(in: .whitespaces), engine: engine, windows: .win10,
                       settings: settings, runner: runner) { bottle in
            if let bottle { created = bottle }
        }
    }
}

// MARK: - 5. Tutto pronto

private struct ReadyPage: View {
    let container: Bottle?
    let finish: (SidebarItem) -> Void
    @Environment(EngineStore.self) private var engines
    @Environment(WineRunner.self) private var runner
    @ViewState private var error: String?

    var body: some View {
        VStack(spacing: 26) {
            Spacer(minLength: 0)
            PageTitle(title: "Tutto pronto!", subtitle: "Ecco come arrivare al primo gioco.") {
                GlyphTile(systemImage: "sparkles", size: 72)
            }
            VStack(alignment: .leading, spacing: 0) {
                step(1, "Installa il launcher",
                     container.map { "Scarica il setup dal sito del launcher e aprilo in «\($0.name)»." }
                        ?? "Crea un container in Container, poi aprici il setup del launcher.") {
                    if let container {
                        Button("Scegli il setup…") { pickSetup(container) }
                            .buttonStyle(.glassProminent)
                    }
                }
                Divider().padding(.leading, 52)
                step(2, "Scarica i giochi", "Accedi al launcher e scarica i giochi come su un PC.") { EmptyView() }
                Divider().padding(.leading, 52)
                step(3, "Aggiungili alla Libreria", "In Libreria premi Aggiungi gioco, scegli il gioco e poi Gioca.") { EmptyView() }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 18)
            .glassEffect(.regular, in: .rect(cornerRadius: 22))
            .frame(maxWidth: 600)

            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill").font(.callout).foregroundStyle(.red)
            }
            Button("Se qualcosa non va, apri la Guida", systemImage: "questionmark.circle") { finish(.guide) }
                .buttonStyle(.plain)
                .foregroundStyle(Color.rmgPurple)
            Spacer(minLength: 0)
        }
    }

    private func step<T: View>(_ n: Int, _ title: String, _ text: String, @ViewBuilder trailing: () -> T) -> some View {
        HStack(spacing: 16) {
            Text("\(n)")
                .font(.title3.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(Circle().fill(LinearGradient.rmg))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            trailing()
        }
        .padding(.vertical, 12)
    }

    private func pickSetup(_ bottle: Bottle) {
        guard let engine = engines.engine(bottle.file.engine) else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ["exe", "msi"].compactMap { UTType(filenameExtension: $0) }
        panel.directoryURL = Paths.home.appending(path: "Downloads")
        panel.prompt = "Installa"
        panel.message = "Scegli il setup del launcher da installare in «\(bottle.name)»."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            do {
                _ = try await runner.runFile(url, in: bottle, engine: engine)
                finish(.bottles)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

// MARK: - Layout a capo per i suggerimenti

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map { $0.width }.max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX + (bounds.width - row.width) / 2 // righe centrate
            for i in row.items {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [(items: [Int], width: CGFloat, height: CGFloat)] {
        var rows: [(items: [Int], width: CGFloat, height: CGFloat)] = []
        var current: (items: [Int], width: CGFloat, height: CGFloat) = ([], 0, 0)
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            let extra = current.items.isEmpty ? size.width : current.width + spacing + size.width
            if extra > width, !current.items.isEmpty {
                rows.append(current)
                current = ([i], size.width, size.height)
            } else {
                current = (current.items + [i], extra, max(current.height, size.height))
            }
        }
        if !current.items.isEmpty { rows.append(current) }
        return rows
    }
}
