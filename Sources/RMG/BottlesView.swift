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
                if settings.libraryRoot == nil {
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
                Button("Nuovo container", systemImage: "plus") { showNew = true }
                    .disabled(engines.engines.isEmpty || settings.libraryRoot == nil)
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
    @ViewState private var hover = false

    var body: some View {
        let games = library.games.filter { $0.bottleID == bottle.id }.count
        HStack(spacing: 14) {
            GlyphTile(systemImage: "shippingbox.fill", size: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(bottle.name).font(.title3.weight(.semibold)).lineLimit(1)
                Text(games == 1 ? "1 gioco" : "\(games) giochi").font(.callout).foregroundStyle(.secondary)
                Text("\(bottle.file.windows.title) · \(bottle.file.settings.renderer.title)")
                    .font(.caption).foregroundStyle(.tertiary)
            }
            Spacer(minLength: 0)
            if runner.isActive(bottle) {
                StatusBadge(text: "In esecuzione", color: .green)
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

    var body: some View {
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
        bottles.create(name: name.trimmingCharacters(in: .whitespaces), engine: engine, windows: windows,
                       settings: settings, runner: runner) { created in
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

    var body: some View {
        if let bottle = bottles.bottle(bottleID) {
            content(bottle)
        } else {
            ContentUnavailableView("Container non trovato", systemImage: "shippingbox")
        }
    }

    private func content(_ bottle: Bottle) -> some View {
        let engine = engines.engine(bottle.file.engine)
        return ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header(bottle, engine: engine)
                if engine == nil {
                    Label("I componenti Windows non sono pronti: controlla Impostazioni → Avanzate.",
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                actions(bottle, engine: engine)
                if let note {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "info.circle").foregroundStyle(.tint)
                        Text(note).font(.callout).frame(maxWidth: .infinity, alignment: .leading)
                        Button("Ho capito") { self.note = nil }.buttonStyle(.glass).controlSize(.small)
                    }
                    .padding(14)
                    .glassEffect(in: .rect(cornerRadius: 14))
                }
                quickExit(bottle)
                keptSetups(bottle, engine: engine)
                sessions(bottle)
                BottleSettingsForm(bottle: bottle)
            }
            .padding(24)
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
        HStack(alignment: .center, spacing: 16) {
            GlyphTile(systemImage: "shippingbox.fill", size: 68)
            VStack(alignment: .leading, spacing: 4) {
                Text(bottle.name).font(.largeTitle.weight(.bold))
                Text("\(bottle.file.windows.title) · \(size.map(Paths.bytes) ?? "…")")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if runner.isActive(bottle) { StatusBadge(text: "In esecuzione", color: .green) }
        }
    }

    private func actions(_ bottle: Bottle, engine: Engine?) -> some View {
        let columns = [GridItem(.adaptive(minimum: 170), spacing: 10)]
        return GlassEffectContainer {
          VStack(alignment: .leading, spacing: 12) {
            runMenu(bottle, engine: engine)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                action("Apri C:", "internaldrive") { NSWorkspace.shared.open(bottle.driveC) }
                Menu {
                    tool("Prompt dei comandi", "terminal", "cmd", bottle, engine)
                    tool("Gestione attività", "chart.bar.doc.horizontal", "taskmgr", bottle, engine)
                    Divider()
                    tool("Configurazione di Windows", "slider.horizontal.3", "winecfg", bottle, engine)
                    tool("Editor del registro", "list.bullet.indent", "regedit", bottle, engine)
                } label: {
                    Label("Strumenti", systemImage: "wrench.and.screwdriver").frame(maxWidth: .infinity, alignment: .leading)
                }
                .menuStyle(.button)
                .buttonStyle(.glass)
                .disabled(engine == nil)
                action("Chiudi tutto", "xmark.octagon") {
                    guard let engine else { return }
                    Task { await runner.killAll(bottle, engine: engine) }
                }
                .disabled(engine == nil || !runner.isActive(bottle))
                action("Duplica", "plus.square.on.square") {
                    busy = true
                    Task {
                        do { try await bottles.duplicate(bottle, settings: settings) } catch { errorText = error.localizedDescription }
                        busy = false
                    }
                }
                .disabled(busy || runner.isActive(bottle))
                action("Elimina…", "trash") { confirmDelete = true }
                    .disabled(runner.isActive(bottle))
            }
          }
        }
        .controlSize(.large)
    }

    private func action(_ title: String, _ icon: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Label(title, systemImage: icon).frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.glass)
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
        action(title, icon) {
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
            VStack(alignment: .leading, spacing: 8) {
                if !list.isEmpty { Text("Attività").font(.headline) }
                ForEach(list) { s in
                    HStack {
                        Image(systemName: s.ended == nil ? "circle.fill" : "checkmark.circle")
                            .foregroundStyle(s.ended == nil ? .green : .secondary)
                            .font(.caption)
                        Text(s.title).font(.body.weight(.medium))
                        Text(s.ended == nil ? "in esecuzione dalle \(s.started.formatted(date: .omitted, time: .shortened))"
                                            : "terminato (codice \(s.exitCode ?? 0))")
                            .foregroundStyle(.secondary).font(.callout)
                        Spacer()
                        Button("Log") { logToShow = LogRef(url: s.log) }.buttonStyle(.glass)
                    }
                }
                if !oldLogs.isEmpty {
                    DisclosureGroup("Log precedenti") {
                        ForEach(oldLogs.prefix(6), id: \.self) { url in
                            HStack {
                                Image(systemName: "doc.text").foregroundStyle(.secondary).font(.caption)
                                Text(url.deletingPathExtension().lastPathComponent).font(.callout)
                                Spacer()
                                Button("Log") { logToShow = LogRef(url: url) }.buttonStyle(.glass)
                            }
                        }
                    }
                }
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
            VStack(alignment: .leading, spacing: 8) {
                Text("Setup conservati").font(.headline)
                Text("Se un launcher non parte più dopo un aggiornamento, reinstallalo da qui.").font(.caption).foregroundStyle(.secondary)
                ForEach(setups, id: \.self) { url in
                    HStack {
                        Image(systemName: "shippingbox").foregroundStyle(.secondary)
                        Text(url.lastPathComponent).font(.callout)
                        Spacer()
                        Button("Reinstalla", systemImage: "wrench.and.screwdriver") { confirmReinstall = url }
                            .buttonStyle(.glass)
                            .disabled(engine == nil)
                    }
                }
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
                        Button("Log") { logToShow = LogRef(url: last.log) }.buttonStyle(.glass)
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

nonisolated struct LogRef: Identifiable, Hashable {
    let url: URL
    var id: URL { url }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
