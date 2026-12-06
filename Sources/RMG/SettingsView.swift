import AppKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(BottleStore.self) private var bottles
    @Environment(LibraryStore.self) private var library
    @Environment(WineRunner.self) private var runner
    @ViewState private var volume: VolumeInfo?
    @ViewState private var usbSpeed: Int64?
    @ViewState private var blockedReason: String?
    @ViewState private var caseSensitiveCandidate: URL?
    @ViewState private var existingLibrary: URL?
    @ViewState private var moveTarget: LogRef?
    @ViewState private var spotlightExcluded = false

    /// Sezione raggiunta con il controller (si scorre una sezione alla volta).
    @ViewState private var padSection = 0

    var body: some View {
        ScrollViewReader { proxy in
        Form {
            Section {
                LabeledContent("Cartella") {
                    Text(settings.libraryURL.path)
                        .textSelection(.enabled)
                        .lineLimit(2)
                        .truncationMode(.middle)
                }
                if let volume {
                    LabeledContent("Disco", value: "\(volume.name) · \(volume.formatDescription)\(volume.isInternal ? "" : " · esterno")")
                    if let usbSpeed {
                        LabeledContent("Collegamento") {
                            Text(usbSpeed >= 1_000_000_000 ? "USB \(usbSpeed / 1_000_000_000) Gb/s" : "USB \(usbSpeed / 1_000_000) Mb/s (lento)")
                                .foregroundStyle(usbSpeed < 5_000_000_000 ? .orange : .primary)
                        }
                    }
                    LabeledContent("Spazio libero") {
                        Text(Paths.bytes(volume.freeBytes))
                            .font(.title3.weight(.semibold).monospacedDigit())
                            .foregroundStyle(volume.freeBytes < 130_000_000_000 ? .orange : .primary)
                    }
                }
                LabeledContent("Stato") {
                    if settings.libraryRoot != nil {
                        StatusBadge(text: String(localized: "Disponibile"), color: .green)
                    } else {
                        StatusBadge(text: String(localized: "Disco non collegato"), color: .orange)
                    }
                }
                HStack {
                    Button("Scegli cartella…", systemImage: "folder.badge.gearshape", action: chooseFolder)
                        .buttonStyle(.glassProminent)
                    Button("Mostra nel Finder", systemImage: "folder") {
                        NSWorkspace.shared.activateFileViewerSelecting([settings.libraryURL])
                    }
                    .buttonStyle(.soft)
                    .disabled(settings.libraryRoot == nil)
                    if !settings.isDefaultLibrary {
                        Button("Usa la cartella predefinita") { apply(Paths.defaultLibrary) }
                            .buttonStyle(.soft)
                    }
                }
            } header: {
                Text("Archiviazione")
            } footer: {
                Text("La Libreria RMG contiene container, giochi e copertine. Può stare su un SSD esterno formattato APFS.")
            }
            .id(0)

            OtherPlacesSection().id(1)

            if let volume, !volume.isInternal {
                Section {
                    LabeledContent("Spotlight") {
                        if spotlightExcluded {
                            StatusBadge(text: String(localized: "Escluso"), color: .green)
                        } else {
                            Button("Escludi il disco da Spotlight") { excludeFromSpotlight(volume) }
                        }
                    }
                } footer: {
                    Text("Spotlight indicizzerebbe migliaia di file dei giochi rallentando il disco. L'esclusione vale per tutto il disco «\(volume.name)».")
                }
                .id(2)
            }

            Section {
                Toggle("Aggiungi da sola i giochi installati dai launcher",
                       isOn: Binding(get: { settings.autoImport }, set: { settings.autoImport = $0 }))
            } header: {
                Text("Libreria")
            } footer: {
                Text("RMG controlla i container con Steam, Epic Games, GOG Galaxy e Rockstar Games e aggiunge alla libreria i giochi installati, con copertina e sfondo (a Steam si invia solo il numero del gioco, a SteamGridDB il nome). Un gioco tolto dalla libreria non viene riaggiunto.")
            }
            .id(7)

            Section {
                SecureField("API key", text: Binding(get: { settings.steamGridDBKey }, set: { settings.steamGridDBKey = $0 }),
                            prompt: Text("facoltativa"))
            } header: {
                Text("Copertine")
            } footer: {
                Text("Con una API key gratuita di SteamGridDB (steamgriddb.com → Preferenze → API) RMG scarica copertine e sfondi. A SteamGridDB viene inviato solo il nome del gioco.")
            }
            .id(3)

            ControllersSection().id(4)

            Section("Sistema") {
                LabeledContent("Rosetta 2") {
                    if Rosetta.isInstalled {
                        StatusBadge(text: String(localized: "Installata"), color: .green)
                    } else {
                        Button("Installa Rosetta") { Task { _ = await Rosetta.install() } }
                    }
                }
                LabeledContent("Dati dell'app") {
                    Button("Mostra nel Finder") { NSWorkspace.shared.activateFileViewerSelecting([Paths.appSupport]) }
                }
                LabeledContent("Log") {
                    Button("Mostra nel Finder") {
                        Paths.ensure(Paths.logs)
                        NSWorkspace.shared.activateFileViewerSelecting([Paths.logs])
                    }
                }
            }
            .id(5)

            ComponentsSection().id(6)
        }
        .onChange(of: padSection) { _, new in
            withAnimation(.smooth(duration: 0.3)) { proxy.scrollTo(new, anchor: .top) }
        }
        }
        .padControls(hints: [PadHint(dpad: String(localized: "Scorri"))]) { c in
            guard c == .up || c == .down else { return false }
            let ids = [0, 1] + (volume.map { $0.isInternal ? [] : [2] } ?? []) + [7, 3, 4, 5, 6]
            let i = ids.firstIndex(of: padSection) ?? 0
            padSection = ids[min(max(i + (c == .up ? -1 : 1), 0), ids.count - 1)]
            return true
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .rmgBackground()
        .navigationTitle("Impostazioni")
        .task(id: settings.libraryRoot) {
            volume = VolumeInfo.of(settings.libraryRoot ?? Paths.home)
            usbSpeed = settings.libraryRoot.flatMap { VolumeInfo.usbLinkSpeed(of: $0) }
            spotlightExcluded = volume.map { Paths.exists($0.mountPoint.appending(path: ".metadata_never_index")) } ?? false
        }
        .sheet(item: $moveTarget) { MoveLibrarySheet(destination: $0.url) }
        .alert("Qui c'è già una Libreria RMG", isPresented: .constant(existingLibrary != nil)) {
            Button("Usa quella libreria") {
                if let url = existingLibrary { switchLibrary(to: url) }
                existingLibrary = nil
            }
            Button("Annulla", role: .cancel) { existingLibrary = nil }
        } message: {
            Text("La cartella «\(existingLibrary?.lastPathComponent ?? "")» contiene già dei container o una library.json. Puoi usarla così com'è: la libreria attuale resta dov'è.")
        }
        .alert("Questo disco non va bene", isPresented: .constant(blockedReason != nil)) {
            Button("Apri Utility Disco") {
                NSWorkspace.shared.open(URL(filePath: "/System/Applications/Utilities/Disk Utility.app"))
                blockedReason = nil
            }
            Button("Annulla", role: .cancel) { blockedReason = nil }
        } message: {
            Text((blockedReason ?? "") + String(localized: "\n\nPuoi inizializzarlo in APFS con Utility Disco. Attenzione: inizializzare cancella tutto il contenuto del disco, quindi prima sposta altrove quello che ti serve."))
        }
        .alert("Disco APFS sensibile alle maiuscole", isPresented: .constant(caseSensitiveCandidate != nil)) {
            Button("Usa comunque") {
                if let url = caseSensitiveCandidate { apply(url) }
                caseSensitiveCandidate = nil
            }
            Button("Annulla", role: .cancel) { caseSensitiveCandidate = nil }
        } message: {
            Text("Windows non distingue maiuscole e minuscole nei nomi dei file: alcuni giochi possono non trovare i propri file. È consigliato APFS normale.")
        }
    }

    private func chooseFolder() {
        guard let (url, vol) = LibraryFolderPanel.choose() else { return }
        switch vol.verdict {
        case .blocked(let reason): blockedReason = reason
        case .caseSensitive: caseSensitiveCandidate = url
        case .ok: apply(url)
        }
    }

    private func apply(_ url: URL) {
        guard url.standardizedFileURL != settings.libraryURL.standardizedFileURL else { return }
        let fm = FileManager.default
        let destBottles = (try? fm.contentsOfDirectory(atPath: url.appending(path: "Bottles").path)) ?? []
        let destHasLibrary = Paths.exists(url.appending(path: "library.json")) || destBottles.contains { !$0.hasPrefix(".") }
        let mainBottles = bottles.bottles.filter { settings.containerPlaces.first?.contains($0.folder) == true }
        let currentHasContent = settings.libraryRoot != nil && (!mainBottles.isEmpty || !library.games.isEmpty)
        if destHasLibrary {
            existingLibrary = url
        } else if currentHasContent {
            moveTarget = LogRef(url: url)
        } else {
            switchLibrary(to: url)
        }
    }

    private func switchLibrary(to url: URL) {
        settings.setLibrary(url)
        bottles.reload(settings)
        library.load(settings)
        runner.watch(bottles.bottles)
    }

    private func excludeFromSpotlight(_ volume: VolumeInfo) {
        FileManager.default.createFile(atPath: volume.mountPoint.appending(path: ".metadata_never_index").path, contents: nil)
        spotlightExcluded = Paths.exists(volume.mountPoint.appending(path: ".metadata_never_index"))
    }
}

/// Altri dischi per i container: per esempio la libreria sul Mac e i giochi più grandi su un SSD esterno.
struct OtherPlacesSection: View {
    @Environment(AppSettings.self) private var settings
    @Environment(BottleStore.self) private var bottles
    @Environment(LibraryStore.self) private var library
    @Environment(WineRunner.self) private var runner
    @ViewState private var problem: String?
    @ViewState private var caseSensitiveCandidate: URL?

    /// Cartella sul Mac per i container, quando la Libreria RMG sta su un disco esterno.
    static let onThisMac = Paths.appSupport.appending(path: "Container", directoryHint: .isDirectory)

    var body: some View {
        let places = settings.containerPlaces
        let extras = places.filter { !$0.isMain }
        let hasInternal = places.contains { $0.volume?.isInternal == true }
        Section {
            ForEach(extras) { place in
                let count = bottles.bottles.filter { place.contains($0.folder) }.count
                LabeledContent {
                    HStack {
                        if !place.isAvailable {
                            StatusBadge(text: String(localized: "Disco non collegato"), color: .orange)
                        } else if let vol = place.volume {
                            Text("\(Paths.bytes(vol.freeBytes)) liberi").foregroundStyle(.secondary).monospacedDigit()
                        }
                        Button("Mostra", systemImage: "folder") {
                            if let dir = place.bottlesDir { NSWorkspace.shared.activateFileViewerSelecting([dir.deletingLastPathComponent()]) }
                        }
                        .labelStyle(.iconOnly)
                        .disabled(!place.isAvailable)
                        .help("Mostra nel Finder")
                        Button("Togli") { settings.removeContainerLocation(place.id) }
                            .disabled(count > 0)
                            .help(count > 0 ? "Prima sposta altrove i container che stanno qui." : "RMG smette di usare questa cartella. Non viene cancellato niente.")
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Label(place.title, systemImage: place.volume?.isInternal == false ? "externaldrive" : "laptopcomputer")
                        Text(count == 1 ? "1 container" : "\(count) container").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            HStack {
                Button("Aggiungi un disco…", systemImage: "externaldrive.badge.plus", action: choose)
                    .buttonStyle(.soft)
                if !hasInternal {
                    Button("Usa anche questo Mac", systemImage: "laptopcomputer") { add(Self.onThisMac) }
                        .buttonStyle(.soft)
                }
            }
        } header: {
            Text("Altri posti per i container")
        } footer: {
            Text(extras.isEmpty
                 ? "Puoi tenere alcuni container sul Mac e altri su un SSD esterno. Aggiungi qui l'altro disco, poi apri un container e scegli «Sposta su…»."
                 : "Per spostare un container apri la sua pagina e scegli «Sposta su…». I giochi restano in libreria. Conviene tenere la Libreria RMG sul Mac: così i giochi dei container sul Mac funzionano anche con l'SSD scollegato.")
        }
        .task { settings.refresh() } // spazio libero aggiornato quando si apre la pagina
        .alert("Non posso usare questa cartella", isPresented: .constant(problem != nil)) {
            Button("OK") { problem = nil }
        } message: { Text(problem ?? "") }
        .alert("Disco APFS sensibile alle maiuscole", isPresented: .constant(caseSensitiveCandidate != nil)) {
            Button("Usa comunque") {
                if let url = caseSensitiveCandidate { add(url) }
                caseSensitiveCandidate = nil
            }
            Button("Annulla", role: .cancel) { caseSensitiveCandidate = nil }
        } message: {
            Text("Windows non distingue maiuscole e minuscole nei nomi dei file: alcuni giochi possono non trovare i propri file. È consigliato APFS normale.")
        }
    }

    private func choose() {
        guard let (url, vol) = LibraryFolderPanel.choose(message: String(localized: "Scegli un disco (o una cartella) dove tenere altri container."),
                                                         rootFolder: "RMG Container") else { return }
        switch vol.verdict {
        case .blocked(let reason): problem = reason + String(localized: " Puoi inizializzarlo in APFS con Utility Disco (cancella tutto il contenuto del disco).")
        case .caseSensitive: caseSensitiveCandidate = url
        case .ok: add(url)
        }
    }

    private func add(_ url: URL) {
        Paths.ensure(url)
        if let error = settings.addContainerLocation(url) {
            problem = error
        } else {
            bottles.reload(settings)
            runner.watch(bottles.bottles)
        }
    }
}

/// Pannello per scegliere la cartella della Libreria RMG (Impostazioni e primo avvio).
enum LibraryFolderPanel {
    static func choose(message: String = String(localized: "Scegli dove tenere la Libreria RMG (container, giochi, copertine)."),
                       rootFolder: String = "RMG Library") -> (URL, VolumeInfo)? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = String(localized: "Usa questa cartella")
        panel.message = message
        guard panel.runModal() == .OK, var url = panel.url, let vol = VolumeInfo.of(url) else { return nil }
        // Se scelgo la radice di un disco, creo una cartella dedicata.
        if url.standardizedFileURL == vol.mountPoint.standardizedFileURL {
            url = url.appending(path: rootFolder, directoryHint: .isDirectory)
        }
        return (url, vol)
    }
}

/// Sposta (stesso disco) o copia e verifica (disco diverso) tutta la Libreria RMG.
struct MoveLibrarySheet: View {
    let destination: URL
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    @Environment(BottleStore.self) private var bottles
    @Environment(LibraryStore.self) private var library
    @Environment(WineRunner.self) private var runner
    @ViewState private var job: CopyJob?
    @ViewState private var size: Int64?
    @ViewState private var oldRoot: URL?
    @ViewState private var askTrash = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Sposta la Libreria RMG").font(.title2.weight(.semibold))
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                GridRow { Text("Da").foregroundStyle(.secondary); Text(settings.libraryURL.path).lineLimit(1).truncationMode(.middle) }
                GridRow { Text("A").foregroundStyle(.secondary); Text(destination.path).lineLimit(1).truncationMode(.middle) }
                GridRow { Text("Dimensione").foregroundStyle(.secondary); Text(size.map(Paths.bytes) ?? String(localized: "calcolo…")) }
                GridRow {
                    Text("Spazio libero").foregroundStyle(.secondary)
                    Text(VolumeInfo.of(destination.deletingLastPathComponent()).map { Paths.bytes($0.freeBytes) } ?? "?")
                }
            }
            .font(.callout)

            if !runner.running.isEmpty {
                Label("Chiudi prima i giochi e i programmi in esecuzione.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
            if let job {
                CopyProgressView(job: job, doneText: job.move ? String(localized: "Libreria spostata.") : String(localized: "Copia verificata: ora RMG usa la nuova posizione."))
            } else {
                Text(CopyJob.sameVolume(settings.libraryURL, destination)
                     ? "Stesso disco: lo spostamento è istantaneo."
                     : "Disco diverso: RMG copia tutto, verifica la copia e solo dopo, se vuoi, sposta l'originale nel Cestino.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                if job?.isRunning == true {
                    Button("Annulla", role: .cancel) { job?.cancel() }
                } else if job?.state == .done {
                    Button("Fine") { dismiss() }.keyboardShortcut(.defaultAction)
                } else {
                    Button("Annulla", role: .cancel) { dismiss() }
                    Button("Sposta qui", action: start)
                        .buttonStyle(.glassProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(!runner.running.isEmpty || settings.libraryRoot == nil)
                }
            }
        }
        .padding(24)
        .frame(width: 560, height: 360)
        .interactiveDismissDisabled(job?.isRunning == true)
        .task { if let root = settings.libraryRoot { size = await Shell.diskUsage(root) } }
        .alert("Spostare nel Cestino la libreria originale?", isPresented: $askTrash) {
            Button("Sposta nel Cestino", role: .destructive) {
                if let oldRoot { try? FileManager.default.trashItem(at: oldRoot, resultingItemURL: nil) }
            }
            Button("Tieni l'originale", role: .cancel) {}
        } message: {
            Text("La copia in «\(destination.path)» è stata verificata. L'originale in «\(oldRoot?.path ?? "")» occupa \(size.map(Paths.bytes) ?? "?"): finisce nel Cestino, da cui puoi ancora recuperarlo.")
        }
    }

    private func start() {
        guard let root = settings.libraryRoot else { return }
        let move = CopyJob.sameVolume(root, destination)
        let j = CopyJob(source: root, destination: destination, move: move)
        job = j
        j.start { ok in
            guard ok else { return }
            oldRoot = root
            settings.setLibrary(destination)
            bottles.reload(settings)
            library.load(settings)
            runner.watch(bottles.bottles)
            if !move { askTrash = true }
        }
    }
}
