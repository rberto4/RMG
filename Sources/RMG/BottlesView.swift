import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct BottlesView: View {
    @Environment(BottleStore.self) private var bottles
    @Environment(EngineStore.self) private var engines
    @Environment(AppSettings.self) private var settings
    @Environment(WineRunner.self) private var runner
    @ViewState private var path: [UUID] = []
    @ViewState private var newContainer: NewContainerRequest?
    /// Selezione fatta con il controller.
    @ViewState private var focus: ContainerFocus?
    @ViewState private var myWidth: CGFloat = 800
    @ViewState private var guidedWidth: CGFloat = 800
    @ViewState private var padError: String?

    private var canCreate: Bool { !engines.engines.isEmpty && settings.containerPlaces.contains(where: \.isAvailable) }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if bottles.bottles.isEmpty && !settings.containerPlaces.contains(where: \.isAvailable) {
                    ContentUnavailableView("Disco non collegato", systemImage: "externaldrive.badge.xmark",
                                           description: Text("Collega il disco con la Libreria RMG: i container tornano disponibili da soli."))
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 36) {
                                if bottles.bottles.isEmpty { emptyIntro } else { myContainers }
                                guided
                            }
                            .padding(28)
                            .padding(.bottom, 60) // spazio per la legenda del controller
                        }
                        .onChange(of: focus) { _, new in
                            guard let new else { return }
                            withAnimation(.smooth(duration: 0.3)) { proxy.scrollTo(new, anchor: .center) }
                        }
                    }
                }
            }
            .rmgBackground()
            .navigationTitle(Text(LocalizedStringResource("sezione.container", defaultValue: "Container")))
            .navigationDestination(for: UUID.self) { id in BottleDetailView(bottleID: id) }
            .padControls(hints: padHints, handle: pad)
            .alert("Errore", isPresented: .constant(padError != nil)) {
                Button("OK") { padError = nil }
            } message: { Text(padError ?? "") }
            .toolbar {
                ToolbarSpacer(.flexible)
                ToolbarItem(placement: .primaryAction) {
                    Button("Nuovo container", systemImage: "plus") { newContainer = NewContainerRequest(launcher: nil) }
                        .disabled(!canCreate)
                }
            }
        }
        .sheet(item: $newContainer) { request in
            NewBottleSheet(preset: request.launcher) { created in if let created { path = [created.id] } }
        }
    }

    private var myContainers: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: String(localized: "I tuoi container"), detail: "\(bottles.bottles.count)")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 260, maximum: 380), spacing: 18)], spacing: 18) {
                ForEach(bottles.bottles) { bottle in
                    NavigationLink(value: bottle.id) { BottleRow(bottle: bottle) }
                        .buttonStyle(.plain)
                        .padFocus(focus == .bottle(bottle.id), cornerRadius: 22)
                        .id(ContainerFocus.bottle(bottle.id))
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { myWidth = $0 }
        }
    }

    private var emptyIntro: some View {
        HStack(spacing: 18) {
            GlyphTile(systemImage: "shippingbox.fill", size: 64)
            VStack(alignment: .leading, spacing: 6) {
                Text("Nessun container").font(.title2.weight(.bold))
                Text("Un container è un piccolo Windows dove installare un launcher e i suoi giochi. Scegline uno qui sotto e penso io al resto, oppure creane uno vuoto con +.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if engines.engines.isEmpty {
                    Label("Sto preparando i componenti Windows: un attimo.", systemImage: "hourglass")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
        }
        .rmgCard(padding: 22)
    }

    /// Launcher installabili con un clic: container, setup ufficiale, installazione e «Avvia».
    private var guided: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                SectionHeader(title: String(localized: "Configurazione guidata"))
                Text("Scegli un launcher: creo il container, scarico il setup dal sito ufficiale e lo installo con le impostazioni giuste. Poi «Avvia» lo apre direttamente.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230, maximum: 340), spacing: 14)], spacing: 14) {
                ForEach(Launchers.all) { launcher in
                    LauncherCard(launcher: launcher,
                                 installedIn: bottles.bottles.first { $0.launcher?.launcher.id == launcher.id }) {
                        newContainer = NewContainerRequest(launcher: launcher)
                    }
                    .padFocus(focus == .launcher(launcher.id), cornerRadius: 20)
                    .id(ContainerFocus.launcher(launcher.id))
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { guidedWidth = $0 }
            .disabled(!canCreate)
        }
    }
}

// MARK: - Controller

/// Cosa è selezionato con il controller nella pagina Container.
enum ContainerFocus: Hashable {
    case bottle(UUID)
    case launcher(String)
}

extension BottlesView {
    /// Righe navigabili: i container (griglia adattiva da 260, spaziatura 18), poi i launcher (230, spaziatura 14).
    private var padRows: [[ContainerFocus]] {
        func chunk(_ items: [ContainerFocus], width: CGFloat, min: CGFloat, spacing: CGFloat) -> [[ContainerFocus]] {
            let n = max(1, Int((width + spacing) / (min + spacing)))
            return stride(from: 0, to: items.count, by: n).map { Array(items[$0 ..< Swift.min($0 + n, items.count)]) }
        }
        var rows = chunk(bottles.bottles.map { .bottle($0.id) }, width: myWidth, min: 260, spacing: 18)
        if canCreate { rows += chunk(Launchers.all.map { .launcher($0.id) }, width: guidedWidth, min: 230, spacing: 14) }
        return rows
    }

    /// Il launcher che «Avvia» può aprire subito (installato, container raggiungibile e spento).
    private func startable(_ b: Bottle) -> InstalledLauncher? {
        guard let l = b.launcher, bottles.isAvailable(b), !runner.isActive(b), engines.engine(b.file.engine) != nil else { return nil }
        return l
    }

    var padHints: [PadHint] {
        switch focus {
        case .bottle(let id):
            guard let b = bottles.bottle(id) else { return [] }
            if let l = startable(b) { return [PadHint(.a, String(localized: "Avvia \(l.launcher.name)")), PadHint(.y, String(localized: "Apri"))] }
            return [PadHint(.a, String(localized: "Apri"))]
        case .launcher(let id):
            return [PadHint(.a, Launchers.launcher(id).map { String(localized: "Installa \($0.name)") } ?? String(localized: "Installa"))]
        case nil:
            return []
        }
    }

    func pad(_ c: PadCommand) -> Bool {
        let rows = padRows
        guard !rows.isEmpty else { return false }
        guard let current = focus, let r = rows.firstIndex(where: { $0.contains(current) }),
              let col = rows[r].firstIndex(of: current) else {
            if [.press(.menu), .press(.lb), .press(.rb), .press(.b)].contains(c) { return false }
            focus = rows[0][0]
            return true
        }
        switch c {
        case .up, .down:
            let nr = r + (c == .up ? -1 : 1)
            if rows.indices.contains(nr) { focus = rows[nr][min(col, rows[nr].count - 1)] }
        case .left, .right:
            let nc = col + (c == .left ? -1 : 1)
            if rows[r].indices.contains(nc) { focus = rows[r][nc] }
        case .press(.a):
            switch current {
            case .bottle(let id):
                guard let b = bottles.bottle(id) else { return true }
                if let l = startable(b), let engine = engines.engine(b.file.engine) {
                    Task {
                        do { try await runner.startLauncher(l, in: b, engine: engine) }
                        catch { padError = error.localizedDescription }
                    }
                } else {
                    path = [id]
                }
            case .launcher(let id):
                if let l = Launchers.launcher(id) { newContainer = NewContainerRequest(launcher: l) }
            }
        case .press(.y):
            if case .bottle(let id) = current { path = [id] }
        default:
            return false
        }
        return true
    }
}

struct NewContainerRequest: Identifiable {
    let id = UUID()
    let launcher: Launcher?
}

/// Scheda di un launcher nella configurazione guidata.
private struct LauncherCard: View {
    let launcher: Launcher
    let installedIn: Bottle?
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    @ViewState private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                LauncherIcon(launcher: launcher, size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(launcher.name).font(.headline)
                    Text(installedIn.map { String(localized: "Installato in «\($0.name)»") } ?? launcher.summary)
                        .font(.caption).foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: installedIn == nil ? "arrow.down.circle.fill" : "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(installedIn == nil ? Color.rmgPurple : .green)
                    .symbolRenderingMode(.hierarchical)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect(cornerRadius: 20))
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 20, style: .continuous))
            .opacity(enabled ? 1 : 0.5)
            .scaleEffect(hover && enabled ? 1.015 : 1)
            .animation(.spring(duration: 0.3), value: hover)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(installedIn == nil ? "Crea un container e installa \(launcher.name)" : "Installa \(launcher.name) in un altro container")
        .accessibilityLabel(launcher.name)
    }
}

/// Scheda di un container nella griglia.
struct BottleRow: View {
    let bottle: Bottle
    @Environment(WineRunner.self) private var runner
    @Environment(LibraryStore.self) private var library
    @Environment(BottleStore.self) private var bottles
    @Environment(EngineStore.self) private var engines
    @Environment(AppSettings.self) private var settings
    @ViewState private var hover = false
    @ViewState private var errorText: String?

    var body: some View {
        let games = library.games.filter { $0.bottleID == bottle.id }.count
        HStack(spacing: 14) {
            ContainerIcon(bottle: bottle, size: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(bottle.name).font(.title3.weight(.semibold)).lineLimit(1)
                Text(games == 1 ? "1 gioco" : "\(games) giochi").font(.callout).foregroundStyle(.secondary)
                Text([bottle.launcher?.launcher.name, bottle.file.windows.title].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.tertiary).lineLimit(1)
                if !bottles.isAvailable(bottle) {
                    Label("Disco non collegato", systemImage: "externaldrive.badge.xmark")
                        .font(.caption.weight(.semibold)).foregroundStyle(.orange).lineLimit(1)
                } else if settings.containerPlaces.count > 1, let place = settings.place(of: bottle) {
                    Label(place.title, systemImage: place.volume?.isInternal == false ? "externaldrive" : "laptopcomputer")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            if runner.isActive(bottle) {
                StatusBadge(text: String(localized: "In esecuzione"), color: .green)
            } else if !bottles.isAvailable(bottle) {
                EmptyView()
            } else if let installed = bottle.launcher, let engine = engines.engine(bottle.file.engine) {
                Button {
                    Task {
                        do { try await runner.startLauncher(installed, in: bottle, engine: engine) }
                        catch { errorText = error.localizedDescription }
                    }
                } label: {
                    Image(systemName: "play.fill").font(.body.weight(.semibold)).frame(width: 18, height: 18)
                }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.circle)
                .help("Avvia \(installed.launcher.name)")
                .accessibilityLabel("Avvia \(installed.launcher.name)")
            } else {
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
        .scaleEffect(hover ? 1.015 : 1)
        .animation(.spring(duration: 0.3), value: hover)
        .onHover { hover = $0 }
        .alert("Errore", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("OK") { errorText = nil }
        } message: { Text(errorText ?? "") }
    }
}

// MARK: - Nuovo container

/// Nuovo container: vuoto oppure con un launcher, che RMG scarica e installa da solo.
struct NewBottleSheet: View {
    var preset: Launcher?
    var onDone: (Bottle?) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(BottleStore.self) private var bottles
    @Environment(EngineStore.self) private var engines
    @Environment(AppSettings.self) private var settings
    @Environment(WineRunner.self) private var runner
    @ViewState private var kind: Launcher?
    @ViewState private var name = ""
    @ViewState private var nameEdited = false
    @ViewState private var windows = WindowsVersion.win10
    @ViewState private var placeID: String?
    @ViewState private var install = LauncherInstall()
    @ViewState private var didAppear = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                Group {
                    if let kind { LauncherIcon(launcher: kind, size: 40) } else { GlyphTile(systemImage: "plus", size: 40) }
                }
                .contentTransition(.opacity)
                VStack(alignment: .leading, spacing: 2) {
                    Text(kind.map { "Installa \($0.name)" } ?? "Nuovo container").font(.title2.weight(.bold))
                    Text(kind == nil ? "Un Windows vuoto, in cui installare quello che vuoi." : "Container, download e installazione: penso a tutto io.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            .animation(.smooth, value: kind)

            if install.phase != .idle {
                LauncherInstallProgress(install: install, onPickProgram: pickProgram)
                    .rmgCard(padding: 18)
                installButtons
            } else if let creating = bottles.creatingName {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Creo «\(creating)»").font(.headline)
                    ProgressView { Text(bottles.createStep) }.progressViewStyle(.linear)
                }
                HStack {
                    Spacer()
                    Button("Annulla creazione", role: .cancel) { bottles.cancelCreate() }.buttonStyle(.soft)
                }
            } else {
                form
            }
        }
        .padding(24)
        .frame(width: 600)
        .interactiveDismissDisabled(bottles.creatingName != nil || install.phase == .downloading)
        .onAppear {
            guard !didAppear else { return }
            didAppear = true
            select(preset)
        }
        .onDisappear {
            // Chiudendo il foglio si interrompe solo il download; un setup già aperto continua da solo.
            if install.phase == .downloading || install.phase == .creating { install.cancel(bottles: bottles) }
        }
    }

    private var form: some View {
        let places = settings.containerPlaces.filter(\.isAvailable)
        return VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Tipo").font(.headline)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    typeTile(nil)
                    ForEach(Launchers.all) { typeTile($0) }
                }
            }
            Form {
                TextField("Nome", text: Binding(get: { name }, set: { name = $0; nameEdited = true }),
                          prompt: Text("es. il nome del launcher"))
                Picker("Windows", selection: $windows) {
                    ForEach(WindowsVersion.allCases) { Text($0.title).tag($0) }
                }
                if places.count > 1 {
                    Picker("Dove", selection: Binding(get: { placeID ?? places[0].id }, set: { placeID = $0 })) {
                        ForEach(places) { p in
                            Text("\(p.title) · \(p.volume.map { Paths.bytes($0.freeBytes) } ?? "?") liberi").tag(p.id)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .padding(.horizontal, -20)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
            if let kind {
                Label("Scarico il setup ufficiale dal sito di \(kind.name) (\(kind.site)) e lo avvio. Tu segui l'installazione; alla fine «Avvia» apre \(kind.name).",
                      systemImage: "checkmark.shield")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let error = bottles.createError {
                Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red).font(.callout)
            }
            HStack {
                Spacer()
                Button("Annulla", role: .cancel) { dismiss() }.buttonStyle(.soft)
                Button(kind == nil ? "Crea" : "Crea e installa", action: create)
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || engines.engines.isEmpty)
            }
        }
    }

    private func typeTile(_ launcher: Launcher?) -> some View {
        let selected = kind?.id == launcher?.id
        return Button { select(launcher) } label: {
            VStack(spacing: 6) {
                if let launcher { LauncherIcon(launcher: launcher, size: 34) } else { GlyphTile(systemImage: "shippingbox.fill", size: 34) }
                Text(launcher?.name ?? String(localized: "Vuoto")).font(.caption.weight(.medium)).lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 74)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(selected ? Color.rmgPurple.opacity(0.16) : Color.primary.opacity(0.05))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(selected ? Color.rmgPurple : Color.primary.opacity(0.07), lineWidth: selected ? 2 : 1)
            }
            .contentShape(.rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(launcher?.name ?? String(localized: "Container vuoto"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var installButtons: some View {
        let bottle = install.bottle.flatMap { bottles.bottle($0.id) }
        HStack {
            if install.phase == .creating || install.phase == .downloading {
                Spacer()
                Button("Annulla", role: .cancel) { install.cancel(bottles: bottles) }.buttonStyle(.soft)
            } else if install.phase == .installing {
                Text("Puoi chiudere: l'installazione continua e il container riconosce \(kind?.name ?? "il launcher") da solo.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Chiudi") { finish(bottle) }.buttonStyle(.soft)
            } else {
                Spacer()
                if bottle != nil { Button("Apri il container") { finish(bottle) }.buttonStyle(.soft) }
                else { Button("Chiudi") { dismiss() }.buttonStyle(.soft) }
                if install.phase == .done, let bottle, let installed = bottle.launcher, let engine = engines.engine(bottle.file.engine) {
                    Button("Avvia \(installed.launcher.name)", systemImage: "play.fill") {
                        Task { try? await runner.startLauncher(installed, in: bottle, engine: engine) }
                        finish(bottle)
                    }
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .controlSize(.large)
    }

    private func select(_ launcher: Launcher?) {
        kind = launcher
        if !nameEdited || name.isEmpty {
            name = launcher?.name ?? ""
            nameEdited = false
        }
    }

    private func finish(_ bottle: Bottle?) {
        dismiss()
        onDone(bottle)
    }

    private func create() {
        guard let engine = engines.engine(settings.defaultEngine) else { return }
        let place = settings.containerPlaces.first { $0.id == placeID && $0.isAvailable }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if let kind {
            install.start(kind, name: trimmed, windows: windows, place: place, engine: engine,
                          settings: settings, bottles: bottles, runner: runner)
            return
        }
        bottles.create(name: trimmed, engine: engine, windows: windows, settings: settings, runner: runner, in: place) { created in
            if let created { finish(created) }
        }
    }

    /// Il setup ha messo il launcher in un posto insolito: lo sceglie l'utente e diventa il programma di «Avvia».
    private func pickProgram() {
        guard let bottle = install.bottle else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "exe")].compactMap { $0 }
        panel.directoryURL = bottle.driveC
        panel.prompt = String(localized: "Scegli")
        panel.message = String(localized: "Scegli il programma di \(kind?.name ?? "launcher") in «\(bottle.name)».")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        bottles.remember(url, in: bottle)
        finish(bottles.bottle(bottle.id))
    }
}

// MARK: - Dettaglio container

struct BottleDetailView: View {
    let bottleID: UUID
    @Environment(BottleStore.self) private var bottles
    @Environment(EngineStore.self) private var engines
    @Environment(AppSettings.self) private var settings
    @Environment(WineRunner.self) private var runner
    @Environment(\.dismiss) private var dismiss
    @ViewState private var size: Int64?
    @ViewState private var confirmDelete = false
    @ViewState private var errorText: String?
    @ViewState private var logToShow: LogRef?
    @ViewState private var busy = false
    @ViewState private var note: String?
    @ViewState private var confirmReinstall: URL?
    @ViewState private var moveTo: ContainerPlace?
    /// Letti dal disco in `.task`, non a ogni aggiornamento della vista.
    @ViewState private var logFiles: [URL] = []
    @ViewState private var setupFiles: [URL] = []
    @ViewState private var installLauncher: Launcher?
    /// Selezione fatta con il controller.
    @ViewState private var focus: DetailFocus?
    @ViewState private var toolsWidth: CGFloat = 700

    /// Riquadri «Windows»: titolo, icona e strumento (`nil` = apri il disco C: nel Finder).
    private static let tools: [(title: String, icon: String, name: String?)] = [
        (String(localized: "Disco C:"), "internaldrive", nil),
        (String(localized: "Prompt dei comandi"), "terminal", "cmd"),
        (String(localized: "Gestione attività"), "chart.bar.doc.horizontal", "taskmgr"),
        ("Configurazione", "slider.horizontal.3", "winecfg"),
        ("Registro", "list.bullet.indent", "regedit"),
        ("Controller", "gamecontroller", "joy.cpl"),
    ]

    enum DetailFocus: Hashable { case run, closeAll, tool(Int) }

    var body: some View {
        if let bottle = bottles.bottle(bottleID), !bottles.isAvailable(bottle) {
            ContentUnavailableView("Disco non collegato", systemImage: "externaldrive.badge.xmark",
                                   description: Text("«\(bottle.name)» è su «\(settings.place(of: bottle)?.title ?? "un altro disco")». Collegalo e il container torna disponibile da solo."))
        } else if let bottle = bottles.bottle(bottleID) {
            content(bottle)
                .padControls(hints: padHints(bottle)) { padCommand($0, bottle) }
        } else {
            ContentUnavailableView("Container non trovato", systemImage: "shippingbox")
        }
    }

    private func content(_ bottle: Bottle) -> some View {
        let engine = engines.engine(bottle.file.engine)
        return ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                header(bottle, engine: engine)
                if engine == nil {
                    Label("I componenti Windows non sono pronti: controlla Impostazioni → Avanzate.",
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                if let note {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "info.circle").foregroundStyle(Color.rmgPurple)
                        Text(note).font(.callout).frame(maxWidth: .infinity, alignment: .leading)
                        Button("Ho capito") { self.note = nil }.buttonStyle(.soft).controlSize(.small)
                    }
                    .rmgCard(padding: 14)
                }
                quickExit(bottle)
                windowsTools(bottle, engine: engine)
                keptSetups(bottle, engine: engine)
                sessions(bottle)
                BottleSettingsForm(bottle: bottle)
                manage(bottle)
            }
            .padding(.horizontal, 36)
            .padding(.vertical, 30)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .rmgBackground()
        .navigationTitle(bottle.name)
        .floatingTabBar()
        .task(id: bottle.id) { size = await Shell.diskUsage(bottle.folder) }
        .task(id: "\(bottle.id)-\(runner.sessions.count)-\(runner.running.count)") {
            logFiles = Self.recentLogs(bottle)
            setupFiles = KeptSetups.list(for: bottle)
            bottles.refreshLaunchers()
        }
        .sheet(item: $installLauncher) { InstallLauncherSheet(bottle: bottle, launcher: $0) }
        .alert("Spostare «\(bottle.name)» nel Cestino?", isPresented: $confirmDelete) {
            Button("Sposta nel Cestino", role: .destructive) { delete(bottle, engine: engine) }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Il container e tutti i programmi installati (\(size.map(Paths.bytes) ?? "calcolo…")) vanno nel Cestino. Potrai recuperarli finché non svuoti il Cestino.")
        }
        .alert("Errore", isPresented: .constant(errorText != nil)) {
            Button("OK") { errorText = nil }
        } message: { Text(errorText ?? "") }
        .sheet(item: $logToShow) { LogView(url: $0.url) }
        .sheet(item: $moveTo) { MoveContainerSheet(bottle: bottle, place: $0) }
        .alert("Reinstallare «\(confirmReinstall?.deletingPathExtension().lastPathComponent ?? "")»?", isPresented: Binding(get: { confirmReinstall != nil }, set: { if !$0 { confirmReinstall = nil } })) {
            Button("Reinstalla") {
                if let setup = confirmReinstall, let engine {
                    Task {
                        do { note = try await runner.reinstall(setup, in: bottle, engine: engine).note ?? String(localized: "Setup avviato: segui l'installazione.") }
                        catch { errorText = error.localizedDescription }
                    }
                }
                confirmReinstall = nil
            }
            Button("Annulla", role: .cancel) { confirmReinstall = nil }
        } message: {
            Text("Chiudo i programmi aperti in «\(bottle.name)» e riavvio il setup, che si reinstalla sopra la versione attuale. Serve per esempio quando un launcher non parte più dopo un aggiornamento. Gli altri programmi e i giochi non vengono toccati.")
        }
    }

    private func header(_ bottle: Bottle, engine: Engine?) -> some View {
        let place = settings.place(of: bottle)
        return VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .center, spacing: 18) {
                ContainerIcon(bottle: bottle, size: 76)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Text(bottle.name).font(.largeTitle.weight(.bold)).lineLimit(1)
                        if runner.isActive(bottle) { StatusBadge(text: String(localized: "In esecuzione"), color: .green) }
                    }
                    HStack(spacing: 6) {
                        InfoPill(icon: "macwindow", text: bottle.file.windows.title)
                        InfoPill(icon: "chart.pie", text: size.map(Paths.bytes) ?? String(localized: "calcolo…"))
                        if let place {
                            InfoPill(icon: place.volume?.isInternal == false ? "externaldrive" : "laptopcomputer", text: place.title)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                runMenu(bottle, engine: engine)
                    .padFocus(focus == .run, cornerRadius: 16)
                if runner.isActive(bottle) {
                    Button("Chiudi tutto", systemImage: "stop.fill", role: .destructive) {
                        guard let engine else { return }
                        Task { await runner.killAll(bottle, engine: engine) }
                    }
                    .buttonStyle(.soft)
                    .disabled(engine == nil)
                    .padFocus(focus == .closeAll, cornerRadius: 16)
                }
            }
            .controlSize(.large)
        }
    }

    /// Strumenti di Windows: riquadri tutti uguali.
    private func windowsTools(_ bottle: Bottle, engine: Engine?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(title: String(localized: "Windows"))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 10)], spacing: 10) {
                ForEach(Self.tools.indices, id: \.self) { i in
                    let t = Self.tools[i]
                    ActionTile(title: t.title, icon: t.icon) { openTool(i, bottle, engine) }
                        .disabled(t.name != nil && engine == nil)
                        .padFocus(focus == .tool(i), cornerRadius: 14)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { toolsWidth = $0 }
        }
    }

    /// Posizione, copia ed eliminazione del container.
    private func manage(_ bottle: Bottle) -> some View {
        let place = settings.place(of: bottle)
        let others = settings.containerPlaces.filter { $0.isAvailable && !$0.contains(bottle.folder) }
        let busyHere = busy || runner.isActive(bottle)
        return VStack(alignment: .leading, spacing: 12) {
            SectionLabel(title: String(localized: "Container"))
            VStack(spacing: 10) {
                CardRow(icon: place?.volume?.isInternal == false ? "externaldrive" : "laptopcomputer",
                        title: String(localized: "Posizione"),
                        subtitle: String(localized: "\(place?.title ?? "—") · \(size.map(Paths.bytes) ?? "calcolo…")")) {
                    HStack(spacing: 8) {
                        Button("Mostra nel Finder") { NSWorkspace.shared.activateFileViewerSelecting([bottle.folder]) }
                            .buttonStyle(.soft)
                        if settings.containerPlaces.count > 1 {
                            Menu {
                                ForEach(others) { p in
                                    Button("\(p.title) · \(p.volume.map { Paths.bytes($0.freeBytes) } ?? "?") liberi",
                                           systemImage: p.volume?.isInternal == false ? "externaldrive" : "laptopcomputer") { moveTo = p }
                                }
                            } label: {
                                Text("Sposta su…")
                            }
                            .menuStyle(.button)
                            .buttonStyle(.soft)
                            .fixedSize()
                            .disabled(others.isEmpty || busyHere)
                            .help(others.isEmpty ? "Collega l'altro disco per spostare qui il container." : "Sposta il container su un altro disco.")
                        }
                    }
                }
                Divider()
                CardRow(icon: "plus.square.on.square", title: String(localized: "Duplica"),
                        subtitle: String(localized: "Crea una copia indipendente sullo stesso disco.")) {
                    Button(busy ? "Copio…" : "Duplica") {
                        busy = true
                        Task {
                            do { try await bottles.duplicate(bottle, settings: settings) } catch { errorText = error.localizedDescription }
                            busy = false
                        }
                    }
                    .buttonStyle(.soft)
                    .disabled(busyHere)
                }
                Divider()
                CardRow(icon: "trash", title: String(localized: "Elimina container"),
                        subtitle: String(localized: "Il container e i programmi installati vanno nel Cestino."), iconColor: .red) {
                    Button("Elimina…", role: .destructive) { confirmDelete = true }
                        .buttonStyle(.soft)
                        .disabled(busyHere)
                }
            }
            .rmgCard(padding: 16)
        }
    }

    /// «Avvia»: apre il launcher del container, altrimenti rilancia l'ultimo programma.
    /// La freccia mostra gli altri programmi recenti, permette di sceglierne uno nuovo o di installare un launcher.
    private func runMenu(_ bottle: Bottle, engine: Engine?) -> some View {
        let launcher = bottle.launcher
        let recent = bottle.recentPrograms.filter { $0.standardizedFileURL != launcher?.program.standardizedFileURL }
        return HStack(spacing: 6) {
            Button {
                primaryRun(bottle, engine: engine)
            } label: {
                Label(launcher.map { "Avvia \($0.launcher.name)" }
                        ?? recent.first.map { "Avvia \($0.deletingPathExtension().lastPathComponent)" }
                        ?? "Esegui un programma…",
                      systemImage: "play.fill")
                    .lineLimit(1)
                    .fixedSize()
            }
            .help(launcher.map { "Apri \($0.launcher.name)" } ?? recent.first.map { "Avvia \($0.lastPathComponent)" } ?? "Scegli un programma Windows da eseguire.")
            Menu {
                ForEach(recent, id: \.self) { url in
                    Button(url.deletingPathExtension().lastPathComponent, systemImage: "app") { run(url, bottle: bottle, engine: engine) }
                }
                if !recent.isEmpty { Divider() }
                Button("Scegli un programma…", systemImage: "folder") { pickAndRun(bottle, engine: engine) }
                if launcher == nil {
                    Menu("Installa un launcher", systemImage: "arrow.down.circle") {
                        ForEach(Launchers.all) { l in Button(l.name) { installLauncher = l } }
                    }
                }
            } label: {
                Image(systemName: "chevron.down")
            }
            .menuIndicator(.hidden)
            .help("Altri programmi")
            .accessibilityLabel("Altri programmi")
        }
        .buttonStyle(.glassProminent)
        .menuStyle(.button)
        .disabled(engine == nil)
    }

    /// L'azione di «Avvia»: il launcher, altrimenti l'ultimo programma, altrimenti la scelta di un programma.
    private func primaryRun(_ bottle: Bottle, engine: Engine?) {
        let launcher = bottle.launcher
        let recent = bottle.recentPrograms.filter { $0.standardizedFileURL != launcher?.program.standardizedFileURL }
        if let launcher { start(launcher, bottle: bottle, engine: engine) }
        else if let last = recent.first { run(last, bottle: bottle, engine: engine) }
        else { pickAndRun(bottle, engine: engine) }
    }

    private func openTool(_ i: Int, _ bottle: Bottle, _ engine: Engine?) {
        guard let name = Self.tools[i].name else { NSWorkspace.shared.open(bottle.driveC); return }
        guard let engine else { return }
        Task {
            do { try await runner.runTool(name, in: bottle, engine: engine) } catch { errorText = error.localizedDescription }
        }
    }

    // MARK: Controller

    private func padRows(_ bottle: Bottle) -> [[DetailFocus]] {
        let top: [DetailFocus] = runner.isActive(bottle) ? [.run, .closeAll] : [.run]
        let n = max(1, Int((toolsWidth + 10) / (128 + 10)))
        let tools = Self.tools.indices.map { DetailFocus.tool($0) }
        return [top] + stride(from: 0, to: tools.count, by: n).map { Array(tools[$0 ..< min($0 + n, tools.count)]) }
    }

    private func padHints(_ bottle: Bottle) -> [PadHint] {
        var h: [PadHint] = []
        switch focus {
        case .run:
            let name = bottle.launcher?.launcher.name
                ?? bottle.recentPrograms.first?.deletingPathExtension().lastPathComponent
            h.append(PadHint(.a, name.map { String(localized: "Avvia \($0)") } ?? String(localized: "Esegui un programma")))
        case .closeAll: h.append(PadHint(.a, String(localized: "Chiudi tutto")))
        case .tool(let i): h.append(PadHint(.a, String(localized: "Apri \(Self.tools[i].title)")))
        case nil: break
        }
        h.append(PadHint(.b, String(localized: "Indietro")))
        return h
    }

    private func padCommand(_ c: PadCommand, _ bottle: Bottle) -> Bool {
        let engine = engines.engine(bottle.file.engine)
        let rows = padRows(bottle)
        guard let current = focus, let r = rows.firstIndex(where: { $0.contains(current) }),
              let col = rows[r].firstIndex(of: current) else {
            if c == .press(.b) { dismiss(); return true }
            if [.press(.menu), .press(.lb), .press(.rb)].contains(c) { return false }
            focus = .run
            return true
        }
        switch c {
        case .up, .down:
            let nr = r + (c == .up ? -1 : 1)
            if rows.indices.contains(nr) { focus = rows[nr][min(col, rows[nr].count - 1)] }
        case .left, .right:
            let nc = col + (c == .left ? -1 : 1)
            if rows[r].indices.contains(nc) { focus = rows[r][nc] }
        case .press(.a):
            switch current {
            case .run: primaryRun(bottle, engine: engine)
            case .closeAll:
                if let engine { Task { await runner.killAll(bottle, engine: engine) } }
                focus = .run
            case .tool(let i): openTool(i, bottle, engine)
            }
        case .press(.b):
            dismiss()
        default:
            return false
        }
        return true
    }

    private func start(_ launcher: InstalledLauncher, bottle: Bottle, engine: Engine?) {
        guard let engine else { return }
        Task {
            do { try await runner.startLauncher(launcher, in: bottle, engine: engine) }
            catch { errorText = error.localizedDescription }
        }
    }

    @ViewBuilder private func sessions(_ bottle: Bottle) -> some View {
        let list = runner.sessions.filter { $0.bottleID == bottle.id }
        let oldLogs = logFiles.filter { url in !list.contains { $0.log == url } }
        if !list.isEmpty || !oldLogs.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(title: String(localized: "Attività"))
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, s in
                        if i > 0 { Divider() }
                        CardRow(icon: s.ended == nil ? "play.circle.fill" : "checkmark.circle",
                                title: s.title,
                                subtitle: s.ended == nil ? String(localized: "In esecuzione dalle \(s.started.formatted(date: .omitted, time: .shortened))")
                                                         : String(localized: "Terminato (codice \(s.exitCode ?? 0))"),
                                iconColor: s.ended == nil ? .green : .secondary) {
                            Button("Log") { logToShow = LogRef(url: s.log) }.buttonStyle(.soft).controlSize(.small)
                        }
                    }
                    if !oldLogs.isEmpty {
                        if !list.isEmpty { Divider() }
                        DisclosureGroup {
                            VStack(spacing: 6) {
                                ForEach(oldLogs.prefix(6), id: \.self) { url in
                                    HStack {
                                        Image(systemName: "doc.text").foregroundStyle(.secondary).frame(width: 28)
                                        Text(url.deletingPathExtension().lastPathComponent).font(.callout).lineLimit(1)
                                        Spacer()
                                        Button("Apri") { logToShow = LogRef(url: url) }.buttonStyle(.soft).controlSize(.small)
                                    }
                                }
                            }
                            .padding(.top, 8)
                        } label: {
                            Text("Log precedenti").foregroundStyle(.secondary)
                        }
                    }
                }
                .rmgCard(padding: 16)
            }
        }
    }

    private static func recentLogs(_ bottle: Bottle) -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: bottle.logsDir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        // Data letta una volta per file, non a ogni confronto dell'ordinamento.
        let dated = files.filter { $0.pathExtension == "log" }.map { url in
            (url, (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast)
        }
        return dated.sorted { $0.1 > $1.1 }.prefix(12).map(\.0)
    }

    private func pickAndRun(_ bottle: Bottle, engine: Engine?) {
        guard let engine else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ["exe", "msi", "bat"].compactMap { UTType(filenameExtension: $0) }
        panel.directoryURL = bottle.driveC
        panel.prompt = String(localized: "Esegui")
        panel.message = String(localized: "Scegli un programma Windows da eseguire in «\(bottle.name)».")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        run(url, bottle: bottle, engine: engine)
    }

    private func run(_ url: URL, bottle: Bottle, engine: Engine?) {
        guard let engine else { return }
        let antiCheat = Compatibility.looksLikeInstaller(url) ? nil : Compatibility.antiCheat(inFolder: url.deletingLastPathComponent())
        Task {
            do {
                let plan = try await runner.runFile(url, in: bottle, engine: engine)
                if !plan.isInstaller { bottles.remember(url, in: bottle) }
                note = [antiCheat?.message, plan.note].compactMap { $0 }.joined(separator: " ").nilIfEmpty
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    /// Setup eseguiti in questo container, conservati da RMG: si possono rilanciare per riparare un launcher.
    @ViewBuilder private func keptSetups(_ bottle: Bottle, engine: Engine?) -> some View {
        let setups = setupFiles
        if !setups.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(title: String(localized: "Setup conservati"))
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(setups.enumerated()), id: \.element) { i, url in
                        if i > 0 { Divider() }
                        CardRow(icon: "shippingbox", title: url.deletingPathExtension().lastPathComponent,
                                subtitle: String(localized: "Se il launcher non parte più dopo un aggiornamento, reinstallalo.")) {
                            Button("Reinstalla") { confirmReinstall = url }
                                .buttonStyle(.soft)
                                .disabled(engine == nil)
                        }
                    }
                }
                .rmgCard(padding: 16)
            }
        }
    }

    /// Se l'ultimo programma si è chiuso dopo pochi secondi, mostro le cause probabili e, se è chiaro, il renderer giusto.
    @ViewBuilder private func quickExit(_ bottle: Bottle) -> some View {
        if let last = runner.sessions.first(where: { $0.bottleID == bottle.id && $0.gameID == nil }),
           let ended = last.ended, !last.stoppedByUser, ended.timeIntervalSince(last.started) < Diagnosis.quickExit {
            let d = Diagnosis.cached(log: last.log, settings: bottle.file.settings, hadOrphan: last.hadOrphan)
            if !d.hints.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Label("«\(last.title)» si è chiuso dopo \(Int(ended.timeIntervalSince(last.started))) secondi", systemImage: "exclamationmark.triangle.fill")
                        .font(.headline).foregroundStyle(.orange)
                    ForEach(d.hints, id: \.self) { Label($0, systemImage: "lightbulb").font(.callout) }
                    HStack {
                        if let r = d.suggestedRenderer, r != bottle.file.settings.renderer {
                            Button("Usa \(r.title) per questo container", systemImage: "arrow.triangle.2.circlepath") {
                                var b = bottle
                                b.file.settings.renderer = r
                                bottles.save(b)
                                note = String(localized: "Il container ora usa \(r.title). I giochi con impostazioni personalizzate mantengono il loro renderer.")
                            }
                            .buttonStyle(.glassProminent)
                        }
                        Button("Log") { logToShow = LogRef(url: last.log) }.buttonStyle(.soft)
                    }
                }
                .padding(16)
                .glassEffect(in: .rect(cornerRadius: 16))
            }
        }
    }

    private func delete(_ bottle: Bottle, engine: Engine?) {
        do {
            try bottles.moveToTrash(bottle, settings: settings)
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}

// MARK: - Sposta container

/// Installa un launcher in un container che esiste già (scaricando il setup ufficiale).
struct InstallLauncherSheet: View {
    let bottle: Bottle
    let launcher: Launcher
    @Environment(\.dismiss) private var dismiss
    @Environment(BottleStore.self) private var bottles
    @Environment(EngineStore.self) private var engines
    @Environment(AppSettings.self) private var settings
    @Environment(WineRunner.self) private var runner
    @ViewState private var install = LauncherInstall()

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                LauncherIcon(launcher: launcher, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Installa \(launcher.name)").font(.title2.weight(.bold))
                    Text("Nel container «\(bottle.name)»").font(.callout).foregroundStyle(.secondary)
                }
            }
            if install.phase == .idle {
                Text("Scarico il setup ufficiale dal sito di \(launcher.name) (\(launcher.site)) e lo avvio. Tu segui l'installazione; alla fine «Avvia» apre \(launcher.name).")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else {
                LauncherInstallProgress(install: install).rmgCard(padding: 18)
            }
            HStack {
                Spacer()
                switch install.phase {
                case .idle:
                    Button("Annulla", role: .cancel) { dismiss() }.buttonStyle(.soft)
                    Button("Scarica e installa") {
                        guard let engine = engines.engine(bottle.file.engine) else { return }
                        install.install(launcher, into: bottle, engine: engine, settings: settings, bottles: bottles, runner: runner)
                    }
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut(.defaultAction)
                case .downloading:
                    Button("Annulla", role: .cancel) { install.cancel(bottles: bottles) }.buttonStyle(.soft)
                default:
                    if install.phase == .done {
                        Button("Fatto") { dismiss() }.buttonStyle(.glassProminent).keyboardShortcut(.defaultAction)
                    } else {
                        Button("Chiudi") { dismiss() }.buttonStyle(.soft)
                    }
                }
            }
            .controlSize(.large)
        }
        .padding(24)
        .frame(width: 520)
        .interactiveDismissDisabled(install.phase == .downloading)
        .onDisappear { if install.phase == .downloading { install.cancel(bottles: bottles) } }
    }
}

/// Sposta un container in un altro posto. Su un altro disco copia, verifica e chiede prima di mettere l'originale nel Cestino.
struct MoveContainerSheet: View {
    let bottle: Bottle
    let place: ContainerPlace
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    @Environment(BottleStore.self) private var bottles
    @Environment(WineRunner.self) private var runner
    @ViewState private var job: CopyJob?
    @ViewState private var size: Int64?
    @ViewState private var askTrash = false
    @ViewState private var finished: String?

    var body: some View {
        let free = place.volume?.freeBytes
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                GlyphTile(systemImage: "arrow.right", size: 40)
                Text("Sposta «\(bottle.name)»").font(.title2.weight(.bold))
            }
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                GridRow { Text("Da").foregroundStyle(.secondary); Text(settings.place(of: bottle)?.title ?? bottle.folder.deletingLastPathComponent().path) }
                GridRow { Text("A").foregroundStyle(.secondary); Text(place.title) }
                GridRow { Text("Dimensione").foregroundStyle(.secondary); Text(size.map(Paths.bytes) ?? String(localized: "calcolo…")) }
                GridRow {
                    Text("Spazio libero").foregroundStyle(.secondary)
                    Text(free.map(Paths.bytes) ?? "?")
                        .foregroundStyle(size != nil && free != nil && free! < size! + 1_000_000_000 ? .red : .primary)
                }
            }
            .font(.callout)

            if runner.isActive(bottle) {
                Label("Chiudi prima i programmi aperti in questo container.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
            if let finished {
                Label(finished, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else if let job {
                CopyProgressView(job: job, doneText: String(localized: "Copia verificata."))
            } else {
                Text("RMG copia il container, controlla la copia file per file e solo dopo, se vuoi, mette l'originale nel Cestino. I giochi restano in libreria: cambia solo il disco da cui si caricano.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                if job?.isRunning == true {
                    Button("Annulla", role: .cancel) { job?.cancel() }
                } else if finished != nil {
                    Button("Fine") { dismiss() }.keyboardShortcut(.defaultAction)
                } else if job?.state != .done {
                    Button("Annulla", role: .cancel) { dismiss() }
                    Button("Sposta", action: start)
                        .buttonStyle(.glassProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(runner.isActive(bottle) || !place.isAvailable || size == nil)
                }
            }
        }
        .padding(24)
        .frame(width: 520, height: 340)
        .interactiveDismissDisabled(job?.isRunning == true || (job?.state == .done && finished == nil))
        .task { size = await Shell.diskUsage(bottle.folder) }
        .alert("Spostare nel Cestino il container originale?", isPresented: $askTrash) {
            Button("Sposta nel Cestino", role: .destructive) { finish(trashOriginal: true) }
            Button("Tienilo come copia", role: .cancel) { finish(trashOriginal: false) }
        } message: {
            Text("La copia su «\(place.title)» è stata verificata e d'ora in poi RMG usa quella. L'originale (\(size.map(Paths.bytes) ?? "?")) finisce nel Cestino, da cui puoi ancora recuperarlo. Se lo tieni, resta come container a parte, «\(bottle.name) (copia)».")
        }
    }

    private func start() {
        guard let dest = bottles.destination(for: bottle, in: place) else { return }
        let move = CopyJob.sameVolume(bottle.folder, dest)
        let j = CopyJob(source: bottle.folder, destination: dest, move: move)
        job = j
        j.start { ok in
            guard ok else { return }
            if move { finish(trashOriginal: false, moved: true) } else { askTrash = true }
        }
    }

    /// Dopo la copia verificata: l'originale va nel Cestino oppure diventa un container separato (con un altro ID,
    /// così i giochi usano solo la copia nuova).
    private func finish(trashOriginal: Bool, moved: Bool = false) {
        if moved {
            finished = String(localized: "Container spostato su «\(place.title)».")
        } else if trashOriginal {
            do {
                try FileManager.default.trashItem(at: bottle.folder, resultingItemURL: nil)
                finished = String(localized: "Container spostato su «\(place.title)». L'originale è nel Cestino.")
            } catch {
                finished = String(localized: "Container copiato su «\(place.title)», ma non sono riuscito a mettere l'originale nel Cestino: \(error.localizedDescription)")
            }
        } else {
            var old = bottle
            old.file.id = UUID()
            old.file.name = "\(bottle.name) (copia)"
            bottles.save(old)
            finished = String(localized: "Container copiato su «\(place.title)». L'originale resta come «\(old.file.name)».")
        }
        settings.refresh() // spazio libero dei dischi cambiato
        bottles.reload(settings)
        runner.watch(bottles.bottles)
    }
}

nonisolated struct LogRef: Identifiable, Hashable {
    let url: URL
    var id: URL { url }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
