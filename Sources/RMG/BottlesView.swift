import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct BottlesView: View {
    @Environment(BottleStore.self) private var bottles
    @Environment(EngineStore.self) private var engines
    @Environment(AppSettings.self) private var settings
    @Environment(WineRunner.self) private var runner
    @ViewState private var path: [UUID] = []
    @ViewState private var showNew = false

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if bottles.bottles.isEmpty && !settings.containerPlaces.contains(where: \.isAvailable) {
                    ContentUnavailableView("Disco non collegato", systemImage: "externaldrive.badge.xmark",
                                           description: Text("Collega il disco con la Libreria RMG: i container tornano disponibili da soli."))
                } else if bottles.bottles.isEmpty {
                    ContentUnavailableView {
                        Label("Nessun container", systemImage: "shippingbox")
                    } description: {
                        Text("Un container è un piccolo Windows dove installare launcher e giochi.")
                    } actions: {
                        Button("Nuovo container") { showNew = true }
                            .buttonStyle(.glassProminent)
                            .disabled(engines.engines.isEmpty)
                        if engines.engines.isEmpty {
                            Text("Sto preparando i componenti Windows: un attimo.").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            SectionHeader(title: "I tuoi container", detail: "\(bottles.bottles.count)")
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 260, maximum: 380), spacing: 18)], spacing: 18) {
                                ForEach(bottles.bottles) { bottle in
                                    NavigationLink(value: bottle.id) { BottleRow(bottle: bottle) }
                                        .buttonStyle(.plain)
                                }
                            }
                            Text("Un container è un piccolo Windows: tieni insieme i giochi dello stesso launcher.")
                                .font(.callout).foregroundStyle(.secondary)
                                .padding(.top, 6)
                        }
                        .padding(28)
                    }
                }
            }
            .rmgBackground()
            .navigationTitle("Container")
            .navigationDestination(for: UUID.self) { id in BottleDetailView(bottleID: id) }
            .toolbar {
                ToolbarSpacer(.flexible)
                ToolbarItem(placement: .primaryAction) {
                    Button("Nuovo container", systemImage: "plus") { showNew = true }
                        .disabled(engines.engines.isEmpty || !settings.containerPlaces.contains(where: \.isAvailable))
                }
            }
        }
        .sheet(isPresented: $showNew) {
            NewBottleSheet { created in if let created { path = [created.id] } }
        }
    }
}

/// Scheda di un container nella griglia.
struct BottleRow: View {
    let bottle: Bottle
    @Environment(WineRunner.self) private var runner
    @Environment(LibraryStore.self) private var library
    @Environment(BottleStore.self) private var bottles
    @Environment(AppSettings.self) private var settings
    @ViewState private var hover = false

    var body: some View {
        let games = library.games.filter { $0.bottleID == bottle.id }.count
        HStack(spacing: 14) {
            GlyphTile(systemImage: "shippingbox.fill", size: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(bottle.name).font(.title3.weight(.semibold)).lineLimit(1)
                Text(games == 1 ? "1 gioco" : "\(games) giochi").font(.callout).foregroundStyle(.secondary)
                Text("\(bottle.file.windows.title) · \(bottle.file.settings.renderer.title)")
                    .font(.caption).foregroundStyle(.tertiary).lineLimit(1)
                if settings.containerPlaces.count > 1, let place = settings.place(of: bottle) {
                    Label(place.title, systemImage: place.volume?.isInternal == false ? "externaldrive" : "laptopcomputer")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1).fixedSize()
                }
            }
            Spacer(minLength: 0)
            if runner.isActive(bottle) {
                StatusBadge(text: "In esecuzione", color: .green)
            } else if !bottles.isAvailable(bottle) {
                StatusBadge(text: "Disco non collegato", color: .orange)
            } else {
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
        }
        .padding(16)
        .contentShape(.rect)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
        .scaleEffect(hover ? 1.015 : 1)
        .animation(.spring(duration: 0.3), value: hover)
        .onHover { hover = $0 }
    }
}

// MARK: - Nuovo container

struct NewBottleSheet: View {
    var onDone: (Bottle?) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(BottleStore.self) private var bottles
    @Environment(EngineStore.self) private var engines
    @Environment(AppSettings.self) private var settings
    @Environment(WineRunner.self) private var runner
    @ViewState private var name = ""
    @ViewState private var windows = WindowsVersion.win10
    @ViewState private var placeID: String?

    var body: some View {
        let places = settings.containerPlaces.filter(\.isAvailable)
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                GlyphTile(systemImage: "plus", size: 40)
                Text("Nuovo container").font(.title2.weight(.bold))
            }
            if let creating = bottles.creatingName {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Creo «\(creating)»").font(.headline)
                    ProgressView { Text(bottles.createStep) }.progressViewStyle(.linear)
                }
                HStack {
                    Spacer()
                    Button("Annulla creazione", role: .cancel) { bottles.cancelCreate() }
                }
            } else {
                Form {
                    TextField("Nome", text: $name, prompt: Text("es. il nome del launcher"))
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
                if let error = bottles.createError {
                    Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red).font(.callout)
                }
                HStack {
                    Spacer()
                    Button("Annulla", role: .cancel) { dismiss() }
                    Button("Crea", action: create)
                        .buttonStyle(.glassProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || engines.engines.isEmpty)
                }
            }
        }
        .padding(24)
        .frame(width: 460)
        .interactiveDismissDisabled(bottles.creatingName != nil)
    }

    private func create() {
        guard let engine = engines.engine(settings.defaultEngine) else { return }
        let place = settings.containerPlaces.first { $0.id == placeID && $0.isAvailable }
        bottles.create(name: name.trimmingCharacters(in: .whitespaces), engine: engine, windows: windows,
                       settings: settings, runner: runner, in: place) { created in
            if let created {
                dismiss()
                onDone(created)
            }
        }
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

    var body: some View {
        if let bottle = bottles.bottle(bottleID), !bottles.isAvailable(bottle) {
            ContentUnavailableView("Disco non collegato", systemImage: "externaldrive.badge.xmark",
                                   description: Text("«\(bottle.name)» è su «\(settings.place(of: bottle)?.title ?? "un altro disco")». Collegalo e il container torna disponibile da solo."))
        } else if let bottle = bottles.bottle(bottleID) {
            content(bottle)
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
        .task(id: bottle.id) { size = await Shell.diskUsage(bottle.folder) }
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
                        do { note = try await runner.reinstall(setup, in: bottle, engine: engine).note ?? "Setup avviato: segui l'installazione." }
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
                GlyphTile(systemImage: "shippingbox.fill", size: 76)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Text(bottle.name).font(.largeTitle.weight(.bold)).lineLimit(1)
                        if runner.isActive(bottle) { StatusBadge(text: "In esecuzione", color: .green) }
                    }
                    HStack(spacing: 6) {
                        InfoPill(icon: "macwindow", text: bottle.file.windows.title)
                        InfoPill(icon: "chart.pie", text: size.map(Paths.bytes) ?? "calcolo…")
                        if let place {
                            InfoPill(icon: place.volume?.isInternal == false ? "externaldrive" : "laptopcomputer", text: place.title)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                runMenu(bottle, engine: engine)
                if runner.isActive(bottle) {
                    Button("Chiudi tutto", systemImage: "stop.fill", role: .destructive) {
                        guard let engine else { return }
                        Task { await runner.killAll(bottle, engine: engine) }
                    }
                    .buttonStyle(.soft)
                    .disabled(engine == nil)
                }
            }
            .controlSize(.large)
        }
    }

    /// Strumenti di Windows: riquadri tutti uguali.
    private func windowsTools(_ bottle: Bottle, engine: Engine?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(title: "Windows")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 10)], spacing: 10) {
                ActionTile(title: "Disco C:", icon: "internaldrive") { NSWorkspace.shared.open(bottle.driveC) }
                tool("Prompt dei comandi", "terminal", "cmd", bottle, engine)
                tool("Gestione attività", "chart.bar.doc.horizontal", "taskmgr", bottle, engine)
                tool("Configurazione", "slider.horizontal.3", "winecfg", bottle, engine)
                tool("Registro", "list.bullet.indent", "regedit", bottle, engine)
            }
        }
    }

    /// Posizione, copia ed eliminazione del container.
    private func manage(_ bottle: Bottle) -> some View {
        let place = settings.place(of: bottle)
        let others = settings.containerPlaces.filter { $0.isAvailable && !$0.contains(bottle.folder) }
        let busyHere = busy || runner.isActive(bottle)
        return VStack(alignment: .leading, spacing: 12) {
            SectionLabel(title: "Container")
            VStack(spacing: 10) {
                CardRow(icon: place?.volume?.isInternal == false ? "externaldrive" : "laptopcomputer",
                        title: "Posizione",
                        subtitle: "\(place?.title ?? "—") · \(size.map(Paths.bytes) ?? "calcolo…")") {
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
                CardRow(icon: "plus.square.on.square", title: "Duplica",
                        subtitle: "Crea una copia indipendente sullo stesso disco.") {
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
                CardRow(icon: "trash", title: "Elimina container",
                        subtitle: "Il container e i programmi installati vanno nel Cestino.", iconColor: .red) {
                    Button("Elimina…", role: .destructive) { confirmDelete = true }
                        .buttonStyle(.soft)
                        .disabled(busyHere)
                }
            }
            .rmgCard(padding: 16)
        }
    }

    /// «Avvia»: rilancia l'ultimo programma; la freccia mostra gli altri recenti e permette di sceglierne uno nuovo.
    private func runMenu(_ bottle: Bottle, engine: Engine?) -> some View {
        let recent = bottle.recentPrograms
        return HStack(spacing: 6) {
            Button {
                if let last = recent.first { run(last, bottle: bottle, engine: engine) } else { pickAndRun(bottle, engine: engine) }
            } label: {
                Label(recent.first.map { "Avvia \($0.deletingPathExtension().lastPathComponent)" } ?? "Esegui un programma…",
                      systemImage: "play.fill")
                    .lineLimit(1)
                    .fixedSize()
            }
            .help(recent.first.map { "Avvia \($0.lastPathComponent)" } ?? "Scegli un programma Windows da eseguire.")
            Menu {
                ForEach(recent, id: \.self) { url in
                    Button(url.deletingPathExtension().lastPathComponent, systemImage: "app") { run(url, bottle: bottle, engine: engine) }
                }
                if !recent.isEmpty { Divider() }
                Button("Scegli un programma…", systemImage: "folder") { pickAndRun(bottle, engine: engine) }
            } label: {
                Image(systemName: "chevron.down")
            }
            .menuIndicator(.hidden)
            .help("Altri programmi")
        }
        .buttonStyle(.glassProminent)
        .menuStyle(.button)
        .disabled(engine == nil)
    }

    private func tool(_ title: String, _ icon: String, _ name: String, _ bottle: Bottle, _ engine: Engine?) -> some View {
        ActionTile(title: title, icon: icon) {
            guard let engine else { return }
            Task {
                do { try await runner.runTool(name, in: bottle, engine: engine) } catch { errorText = error.localizedDescription }
            }
        }
        .disabled(engine == nil)
    }

    @ViewBuilder private func sessions(_ bottle: Bottle) -> some View {
        let list = runner.sessions.filter { $0.bottleID == bottle.id }
        let oldLogs = recentLogs(bottle).filter { url in !list.contains { $0.log == url } }
        if !list.isEmpty || !oldLogs.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(title: "Attività")
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, s in
                        if i > 0 { Divider() }
                        CardRow(icon: s.ended == nil ? "play.circle.fill" : "checkmark.circle",
                                title: s.title,
                                subtitle: s.ended == nil ? "In esecuzione dalle \(s.started.formatted(date: .omitted, time: .shortened))"
                                                         : "Terminato (codice \(s.exitCode ?? 0))",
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

    private func recentLogs(_ bottle: Bottle) -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: bottle.logsDir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        func date(_ u: URL) -> Date { (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
        return files.filter { $0.pathExtension == "log" }.sorted { date($0) > date($1) }
    }

    private func pickAndRun(_ bottle: Bottle, engine: Engine?) {
        guard let engine else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ["exe", "msi", "bat"].compactMap { UTType(filenameExtension: $0) }
        panel.directoryURL = bottle.driveC
        panel.prompt = "Esegui"
        panel.message = "Scegli un programma Windows da eseguire in «\(bottle.name)»."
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
        let setups = KeptSetups.list(for: bottle)
        if !setups.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(title: "Setup conservati")
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(setups.enumerated()), id: \.element) { i, url in
                        if i > 0 { Divider() }
                        CardRow(icon: "shippingbox", title: url.deletingPathExtension().lastPathComponent,
                                subtitle: "Se il launcher non parte più dopo un aggiornamento, reinstallalo.") {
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
            let d = Diagnosis.analyze(log: last.log, settings: bottle.file.settings, hadOrphan: last.hadOrphan)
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
                                note = "Il container ora usa \(r.title). I giochi con impostazioni personalizzate mantengono il loro renderer."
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
                GridRow { Text("Dimensione").foregroundStyle(.secondary); Text(size.map(Paths.bytes) ?? "calcolo…") }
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
                switch job.state {
                case .measuring: ProgressView { Text("Calcolo la dimensione…") }
                case .copying:
                    ProgressView(value: job.progress) {
                        Text("\(Paths.bytes(job.copiedBytes)) di \(Paths.bytes(job.totalBytes))")
                    } currentValueLabel: { Text(job.remainingText ?? "") }
                case .verifying: ProgressView { Text("Verifico la copia file per file…") }
                case .done: Label("Copia verificata.", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                case .failed(let msg): Label(msg, systemImage: "xmark.octagon.fill").foregroundStyle(.red)
                case .idle: EmptyView()
                }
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
            finished = "Container spostato su «\(place.title)»."
        } else if trashOriginal {
            do {
                try FileManager.default.trashItem(at: bottle.folder, resultingItemURL: nil)
                finished = "Container spostato su «\(place.title)». L'originale è nel Cestino."
            } catch {
                finished = "Container copiato su «\(place.title)», ma non sono riuscito a mettere l'originale nel Cestino: \(error.localizedDescription)"
            }
        } else {
            var old = bottle
            old.file.id = UUID()
            old.file.name = "\(bottle.name) (copia)"
            bottles.save(old)
            finished = "Container copiato su «\(place.title)». L'originale resta come «\(old.file.name)»."
        }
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
