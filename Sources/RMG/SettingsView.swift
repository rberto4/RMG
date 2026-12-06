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
    @ViewState private var padSection = 10

    var body: some View {
        ScrollViewReader { proxy in
        Form {
            Section {
                LanguagePicker()
                Toggle("Aggiungi da sola i giochi installati",
                       isOn: Binding(get: { settings.autoImport }, set: { settings.autoImport = $0 }))
                SecureField("Chiave SteamGridDB", text: Binding(get: { settings.steamGridDBKey }, set: { settings.steamGridDBKey = $0 }),
                            prompt: Text("facoltativa"))
            } header: {
                Text("Generale")
            } footer: {
                Text("I giochi di Steam, Epic Games, GOG e Rockstar entrano da soli in libreria. Con una chiave gratuita di SteamGridDB (steamgriddb.com → Preferenze → API) arrivano anche copertine e sfondi.")
            }
            .id(10)

            Section {
                LabeledContent("Posizione") {
                    Text(settings.libraryURL.path)
                        .textSelection(.enabled)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                if let volume {
                    LabeledContent("Disco") {
                        HStack(spacing: 6) {
                            Text(verbatim: [volume.name, volume.formatDescription, volume.isInternal ? nil : String(localized: "esterno")]
                                .compactMap { $0 }.joined(separator: " · "))
                            if let usbSpeed {
                                Text(verbatim: "·").foregroundStyle(.secondary)
                                Text(usbSpeed >= 1_000_000_000 ? "USB \(usbSpeed / 1_000_000_000) Gb/s" : "USB \(usbSpeed / 1_000_000) Mb/s (lento)")
                                    .foregroundStyle(usbSpeed < 5_000_000_000 ? .orange : .secondary)
                            }
                        }
                        .fixedSize()
                    }
                    LabeledContent("Spazio libero") {
                        Text(Paths.bytes(volume.freeBytes))
                            .monospacedDigit()
                            .foregroundStyle(volume.freeBytes < 130_000_000_000 ? .orange : .primary)
                    }
                    if !volume.isInternal {
                        LabeledContent("Spotlight") {
                            if spotlightExcluded {
                                Text("Escluso").foregroundStyle(.secondary)
                            } else {
                                Button("Escludi il disco") { excludeFromSpotlight(volume) }
                                    .help("Spotlight indicizzerebbe migliaia di file dei giochi rallentando il disco.")
                            }
                        }
                    }
                }
                if settings.libraryRoot == nil {
                    LabeledContent("Stato") { StatusBadge(text: String(localized: "Disco non collegato"), color: .orange) }
                }
                HStack {
                    Button("Cambia…", action: chooseFolder)
                    Button("Mostra nel Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([settings.libraryURL])
                    }
                    .disabled(settings.libraryRoot == nil)
                    if !settings.isDefaultLibrary {
                        Button("Usa la cartella predefinita") { apply(Paths.defaultLibrary) }
                    }
                }
                .buttonStyle(.soft)
            } header: {
                Text("Libreria RMG")
            } footer: {
                Text("Contiene container, giochi e copertine. Su un disco esterno serve APFS.")
            }
            .id(0)

            OtherPlacesSection().id(1)

            ControllersSection().id(4)

            ComponentsSection().id(6)
        }
        .onChange(of: padSection) { _, new in
            withAnimation(.smooth(duration: 0.3)) { proxy.scrollTo(new, anchor: .top) }
        }
        }
        .padControls(hints: [PadHint(dpad: String(localized: "Scorri"))]) { c in
            guard c == .up || c == .down else { return false }
            let ids = [10, 0, 1, 4, 6]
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
                            Text("\(Paths.bytes(vol.freeBytes)) liberi").foregroundStyle(.secondary).monospacedDigit().fixedSize()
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
                Button("Aggiungi un disco…", action: choose)
                if !hasInternal {
                    Button("Usa anche questo Mac") { add(Self.onThisMac) }
                }
            }
        } header: {
            Text("Altri dischi per i container")
        } footer: {
            Text("Per spostare un container apri la sua pagina e scegli «Sposta su…»: i giochi restano in libreria.")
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

/// Lingua dell'app: quella del sistema oppure una scelta qui (vale solo per RMG, dopo un riavvio).
struct LanguagePicker: View {
    @ViewState private var choice = AppLanguage.chosen ?? ""

    var body: some View {
        Picker("Lingua", selection: $choice) {
            Text("Come il sistema").tag("")
            Divider()
            ForEach(AppLanguage.all, id: \.code) { Text(verbatim: $0.name).tag($0.code) }
        }
        .onChange(of: choice) { AppLanguage.chosen = choice.isEmpty ? nil : choice }
        if AppLanguage.needsRestart(for: choice) {
            LabeledContent("La nuova lingua si vede dopo il riavvio.") {
                Button("Riavvia RMG") { AppLanguage.relaunch() }
            }
            .foregroundStyle(.secondary)
        }
    }
}

enum AppLanguage {
    /// Nomi nella propria lingua, come in Impostazioni di Sistema.
    static let all = [(code: "en", name: "English"), (code: "it", name: "Italiano"), (code: "es", name: "Español"), (code: "fr", name: "Français")]
    /// La lingua in uso adesso (quella con cui l'app è partita).
    static let current = Bundle.main.preferredLocalizations.first ?? "en"

    /// La lingua scelta in RMG, o nil per seguire il sistema (`AppleLanguages` nelle preferenze dell'app).
    static var chosen: String? {
        get {
            (UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?["AppleLanguages"] as? [String])?.first
                .flatMap { code in all.first { code.hasPrefix($0.code) }?.code }
        }
        set {
            if let newValue { UserDefaults.standard.set([newValue], forKey: "AppleLanguages") }
            else { UserDefaults.standard.removeObject(forKey: "AppleLanguages") }
        }
    }

    /// La lingua che si avrebbe con questa scelta ("" = sistema).
    static func needsRestart(for choice: String) -> Bool {
        let wanted = choice.isEmpty
            ? Bundle.preferredLocalizations(from: Bundle.main.localizations.filter { $0 != "Base" }, forPreferences: Locale.preferredLanguages).first ?? "en"
            : choice
        return wanted != current
    }

    /// Chiude RMG e lo riapre appena è chiuso.
    static func relaunch() {
        let p = Process()
        p.executableURL = URL(filePath: "/bin/sh")
        p.arguments = ["-c", "while /bin/kill -0 \"$1\" 2>/dev/null; do /bin/sleep 0.2; done; /usr/bin/open \"$2\"",
                       "sh", String(ProcessInfo.processInfo.processIdentifier), Bundle.main.bundleURL.path]
        try? p.run()
        NSApp.terminate(nil)
    }
}
