import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// "Aggiungi gioco" in tre schermate: bottiglia → provenienza → nome e copertina.
struct AddGameWizard: View {
    var onAdded: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(LibraryStore.self) private var library
    @Environment(BottleStore.self) private var bottles
    @Environment(EngineStore.self) private var engines
    @Environment(AppSettings.self) private var settings
    @Environment(WineRunner.self) private var runner

    enum Source { case installed, setup, folder }

    @ViewState private var step = 1
    // 1. Bottiglia
    @ViewState private var bottleID: UUID?
    @ViewState private var newBottle = false
    @ViewState private var newBottleName = ""
    // 2. Provenienza
    @ViewState private var source = Source.installed
    @ViewState private var setupRunning = false
    @ViewState private var folder: URL?
    @ViewState private var destName = ""
    @ViewState private var moveFolder = false
    @ViewState private var copyJob: CopyJob?
    @ViewState private var importedDir: URL?
    @ViewState private var exe: String?
    // 3. Nome e copertina
    @ViewState private var name = ""
    @ViewState private var arguments = ""
    @ViewState private var coverData: Data?
    @ViewState private var heroData: Data?
    @ViewState private var fetching = false
    @ViewState private var error: String?
    @ViewState private var askTrashSource = false
    @ViewState private var setupNote: String?
    @ViewState private var antiCheat: Compatibility.AntiCheat?

    private var bottle: Bottle? { bottles.bottle(bottleID) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Aggiungi gioco").font(.title2.weight(.semibold))
                Spacer()
                Text("Passo \(step) di 3").font(.callout).foregroundStyle(.secondary)
            }
            Group {
                switch step {
                case 1: stepBottle
                case 2: stepSource
                default: stepDetails
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red).font(.callout)
            }
            Spacer(minLength: 0)
            footer
        }
        .padding(24)
        .frame(width: 640, height: 520)
        .interactiveDismissDisabled(copyJob?.isRunning == true || bottles.creatingName != nil)
        .onAppear { bottleID = bottles.bottles.first?.id; newBottle = bottles.bottles.isEmpty }
        .alert("Spostare l'originale nel Cestino?", isPresented: $askTrashSource) {
            Button("Sposta nel Cestino", role: .destructive) {
                if let folder { try? FileManager.default.trashItem(at: folder, resultingItemURL: nil) }
            }
            Button("Tieni l'originale", role: .cancel) {}
        } message: {
            Text("La copia in «\(bottle?.name ?? "")» è stata verificata. Puoi spostare nel Cestino la cartella originale «\(folder?.lastPathComponent ?? "")» per liberare spazio.")
        }
    }

    // MARK: Passo 1

    private var stepBottle: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("In quale container va il gioco?").font(.headline)
            Text("I giochi dello stesso launcher stanno nello stesso container: installi il launcher una volta e da lì tutti i suoi giochi.")
                .font(.callout).foregroundStyle(.secondary)
            if let creating = bottles.creatingName {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Creo «\(creating)»").font(.headline)
                    ProgressView { Text(bottles.createStep) }
                }
                .padding(16).glassEffect(in: .rect(cornerRadius: 14))
            } else {
                Picker("Container", selection: $newBottle) {
                    Text("Container esistente").tag(false).disabled(bottles.bottles.isEmpty)
                    Text("Nuovo container").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                if newBottle {
                    TextField("Nome del nuovo container", text: $newBottleName, prompt: Text("es. il nome del launcher"))
                        .textFieldStyle(.roundedBorder)
                    Text("Verrà creato con Windows 10.").font(.caption).foregroundStyle(.secondary)
                } else {
                    List(bottles.bottles, selection: $bottleID) { b in
                        Label(b.name, systemImage: "wineglass").tag(b.id)
                    }
                    .frame(height: 180)
                    .clipShape(.rect(cornerRadius: 10))
                }
            }
        }
    }

    // MARK: Passo 2

    private var stepSource: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Da dove arriva il gioco?").font(.headline)
            Picker("Provenienza", selection: $source) {
                Text("Già installato").tag(Source.installed)
                Text("Installa da un setup").tag(Source.setup)
                Text("Importa una cartella").tag(Source.folder)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .disabled(copyJob?.isRunning == true)

            switch source {
            case .installed:
                Text("Scegli l'eseguibile del gioco nel disco C: del container. Se il gioco si avvia da un launcher, scegli il programma della sua cartella che lo avvia (spesso si chiama «Play…» o «Launcher»).")
                    .font(.callout).foregroundStyle(.secondary)
                exePicker(start: bottle?.driveC)
            case .setup:
                Text("RMG avvia l'installer nel container. Segui l'installazione e, quando è finita, scegli l'eseguibile del gioco.")
                    .font(.callout).foregroundStyle(.secondary)
                HStack {
                    Button("Scegli setup e installa…", systemImage: "shippingbox") { runSetup() }
                        .buttonStyle(.glassProminent)
                    if setupRunning { ProgressView().controlSize(.small); Text("Installazione avviata").font(.callout) }
                }
                if let setupNote { Label(setupNote, systemImage: "info.circle").font(.callout).foregroundStyle(.secondary) }
                exePicker(start: bottle?.driveC)
            case .folder:
                folderImport
            }
            if let antiCheat { antiCheatLabel(antiCheat) }
        }
    }

    private func antiCheatLabel(_ ac: Compatibility.AntiCheat) -> some View {
        Label(ac.message, systemImage: ac.kernel ? "hand.raised.fill" : "exclamationmark.shield")
            .font(.callout.weight(.medium)).foregroundStyle(ac.kernel ? .red : .orange)
    }

    @ViewBuilder private var folderImport: some View {
        if let job = copyJob {
            VStack(alignment: .leading, spacing: 8) {
                Text(job.move ? "Sposto «\(job.source.lastPathComponent)»…" : "Copio «\(job.source.lastPathComponent)»…").font(.headline)
                switch job.state {
                case .measuring: ProgressView { Text("Calcolo la dimensione…") }
                case .copying:
                    ProgressView(value: job.progress) {
                        Text("\(Paths.bytes(job.copiedBytes)) di \(Paths.bytes(job.totalBytes))")
                    } currentValueLabel: { Text(job.remainingText ?? "") }
                case .verifying: ProgressView { Text("Verifico la copia…") }
                case .done: Label("Fatto: la cartella è nel C: del container.", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                case .failed(let msg): Label(msg, systemImage: "xmark.octagon.fill").foregroundStyle(.red)
                case .idle: EmptyView()
                }
                if job.isRunning {
                    Button("Annulla", role: .cancel) { job.cancel() }.buttonStyle(.glass)
                } else if case .failed = job.state {
                    Button("Riprova") { copyJob = nil }.buttonStyle(.glass)
                }
            }
            .padding(16).glassEffect(in: .rect(cornerRadius: 14))
            if job.state == .done { exePicker(start: importedDir) }
        } else {
            Text("Per esempio la cartella di un gioco copiata da un PC Windows: RMG la mette nel C: del container.")
                .font(.callout).foregroundStyle(.secondary)
            HStack {
                Button(folder == nil ? "Scegli cartella…" : "Cambia cartella…", systemImage: "folder") { pickFolder() }
                    .buttonStyle(.glass)
                if let folder { Text(folder.path).font(.caption).lineLimit(1).truncationMode(.middle) }
            }
            if let folder, let bottle {
                let sameDisk = CopyJob.sameVolume(folder, bottle.driveC)
                Form {
                    TextField("Destinazione in C:\\", text: $destName)
                    Picker("Operazione", selection: $moveFolder) {
                        Text("Copia (l'originale resta dov'è)").tag(false)
                        Text(sameDisk ? "Sposta (istantaneo, stesso disco)" : "Sposta (copia, verifica, poi l'originale va nel Cestino)").tag(true)
                    }
                }
                .formStyle(.grouped)
                .scrollDisabled(true)
                .frame(height: 130)
                Button(moveFolder ? "Sposta nel container" : "Copia nel container") { startImport(folder, bottle: bottle) }
                    .buttonStyle(.glassProminent)
                    .disabled(destName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private func exePicker(start: URL?) -> some View {
        HStack {
            Button("Scegli l'eseguibile…", systemImage: "app.badge") { pickExe(start: start) }
                .buttonStyle(exe == nil ? AnyPrimitiveButtonStyle(.glassProminent) : AnyPrimitiveButtonStyle(.glass))
            if let exe { Label("C:\\" + exe.replacing("/", with: "\\"), systemImage: "checkmark.circle.fill").font(.caption).foregroundStyle(.green).lineLimit(2) }
        }
    }

    // MARK: Passo 3

    private var stepDetails: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(spacing: 8) {
                Group {
                    if let coverData, let img = NSImage(data: coverData) {
                        Image(nsImage: img).resizable().scaledToFill()
                    } else {
                        Placeholder(name: name)
                    }
                }
                .frame(width: 160, height: 240)
                .clipShape(.rect(cornerRadius: 14))
                .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                    _ = providers.first?.loadObject(ofClass: URL.self) { url, _ in
                        guard let url, let data = try? Data(contentsOf: url), NSImage(data: data) != nil else { return }
                        Task { @MainActor in coverData = data }
                    }
                    return true
                }
                Text("Trascina qui un'immagine").font(.caption).foregroundStyle(.secondary)
                Button("Scegli immagine…") { pickCover() }.buttonStyle(.glass).controlSize(.small)
                if !settings.steamGridDBKey.isEmpty {
                    Button(fetching ? "Cerco…" : "Cerca su SteamGridDB") { fetchCover() }
                        .buttonStyle(.glass).controlSize(.small).disabled(fetching || name.isEmpty)
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                if let antiCheat { antiCheatLabel(antiCheat) }
                Form {
                    TextField("Nome", text: $name)
                    TextField("Argomenti di avvio", text: $arguments, prompt: Text("es. -windowed"))
                    LabeledContent("Container", value: bottle?.name ?? "")
                    LabeledContent("Eseguibile", value: "C:\\" + (exe ?? "").replacing("/", with: "\\"))
                }
                .formStyle(.grouped)
            }
        }
    }


    // MARK: Pulsanti

    private var footer: some View {
        HStack {
            if step > 1 {
                Button("Indietro") { step -= 1; error = nil }
                    .disabled(copyJob?.isRunning == true)
            }
            Spacer()
            Button("Annulla", role: .cancel) { dismiss() }
                .disabled(copyJob?.isRunning == true || bottles.creatingName != nil)
            switch step {
            case 1:
                Button("Avanti") { goToSource() }
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(bottles.creatingName != nil || (newBottle ? newBottleName.trimmingCharacters(in: .whitespaces).isEmpty : bottleID == nil))
            case 2:
                Button("Avanti") {
                    if name.isEmpty, let exe { name = Self.suggestedName(exe) }
                    step = 3
                }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(exe == nil || copyJob?.isRunning == true)
            default:
                Button("Aggiungi alla libreria") { add() }
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    // MARK: Azioni

    private func goToSource() {
        error = nil
        guard newBottle else { step = 2; return }
        guard let engine = engines.engine(settings.defaultEngine) ?? engines.engines.first else {
            error = "I componenti Windows non sono ancora pronti: aspetta che finisca la preparazione (Impostazioni → Avanzate)."
            return
        }
        bottles.create(name: newBottleName.trimmingCharacters(in: .whitespaces), engine: engine, windows: .win10,
                       settings: settings, runner: runner) { created in
            if let created {
                bottleID = created.id
                newBottle = false
                step = 2
            } else {
                error = bottles.createError ?? "Creazione del container annullata."
            }
        }
    }

    private func pickExe(start: URL?) {
        guard let bottle else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ["exe", "bat"].compactMap { UTType(filenameExtension: $0) }
        panel.directoryURL = start ?? bottle.driveC
        panel.message = "Scegli l'eseguibile del gioco dentro il C: di «\(bottle.name)»."
        panel.prompt = "Scegli"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let base = bottle.driveC.resolvingSymlinksInPath().path + "/"
        let path = url.resolvingSymlinksInPath().path
        guard path.hasPrefix(base) else {
            error = "L'eseguibile deve stare nel disco C: del container «\(bottle.name)». Se il gioco è altrove, usa «Importa una cartella»."
            return
        }
        error = nil
        exe = String(path.dropFirst(base.count))
        antiCheat = Compatibility.antiCheat(inFolder: url.deletingLastPathComponent())
    }

    private func runSetup() {
        guard bottle != nil else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ["exe", "msi"].compactMap { UTType(filenameExtension: $0) }
        panel.message = "Scegli il setup del gioco o del launcher."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        startSetup(url)
    }

    private func startSetup(_ url: URL) {
        guard let bottle, let engine = engines.engine(bottle.file.engine) else { return }
        setupRunning = true
        Task {
            do {
                let plan = try await runner.runFile(url, in: bottle, engine: engine, forceInstaller: true)
                setupNote = plan.note
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func pickFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = "Scegli la cartella del gioco da importare."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        folder = url
        antiCheat = Compatibility.antiCheat(inFolder: url)
        destName = "Program Files/" + url.lastPathComponent
        if let bottle { moveFolder = CopyJob.sameVolume(url, bottle.driveC) }
    }

    private func startImport(_ folder: URL, bottle: Bottle) {
        let rel = destName.trimmingCharacters(in: .whitespaces).replacing("\\", with: "/").trimmingPrefix("/")
        let dest = bottle.driveC.appending(path: String(rel), directoryHint: .isDirectory)
        let sameDisk = CopyJob.sameVolume(folder, bottle.driveC)
        let job = CopyJob(source: folder, destination: dest, move: moveFolder && sameDisk)
        let trashAfter = moveFolder && !sameDisk
        copyJob = job
        job.start { ok in
            guard ok else { return }
            importedDir = dest
            if trashAfter { askTrashSource = true }
        }
    }

    private func pickCover() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        guard panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) else { return }
        coverData = data
    }

    private func fetchCover() {
        fetching = true
        Task {
            do {
                let art = try await SteamGridDB.fetch(name: name, key: settings.steamGridDBKey)
                coverData = art.cover ?? coverData
                heroData = art.hero
            } catch {
                self.error = error.localizedDescription
            }
            fetching = false
        }
    }

    private func add() {
        guard let bottle, let exe else { return }
        let game = Game(name: name.trimmingCharacters(in: .whitespaces), bottleID: bottle.id, bottleName: bottle.name,
                        exe: exe, arguments: arguments.trimmingCharacters(in: .whitespaces))

        library.add(game, settings: settings)
        if let coverData { library.setArt(coverData, ext: "png", kind: .cover, for: game.id, settings: settings) }
        if let heroData { library.setArt(heroData, ext: "png", kind: .hero, for: game.id, settings: settings) }
        dismiss()
        onAdded(game.id)
    }

    /// Nome del gioco dalla cartella dell'eseguibile, saltando le cartelle tecniche (regola generica):
    /// "Program Files/Rockstar Games/Grand Theft Auto V Enhanced/PlayGTAV.exe" → "Grand Theft Auto V Enhanced"
    /// ".../games/Far Cry 5/bin/FarCry5.exe" → "Far Cry 5"
    /// ".../Hogwarts Legacy/Phoenix/Binaries/Win64/HogwartsLegacy.exe" → "Hogwarts Legacy" (struttura Unreal)
    nonisolated static func suggestedName(_ exe: String) -> String {
        let fileName = ((exe as NSString).lastPathComponent as NSString).deletingPathExtension
        var folders = exe.split(separator: "/").dropLast().map(String.init)
        var afterBinaries = false
        while let folder = folders.last {
            let key = folder.lowercased()
            if technicalFolders.contains(key) || (key.hasPrefix("windows") && key.hasSuffix("noeditor")) {
                if key == "binaries" { afterBinaries = true }
                folders.removeLast()
                continue
            }
            if stopFolders.contains(key) { break }
            // Unreal: <Gioco>/<NomeProgetto>/Binaries/Win64. Il nome del progetto è interno, uso la cartella sopra.
            if afterBinaries, folders.count >= 2, !stopFolders.contains(folders[folders.count - 2].lowercased()) {
                return folders[folders.count - 2]
            }
            return folder
        }
        return fileName
    }

    /// Cartelle che contengono gli eseguibili ma non dicono il nome del gioco.
    private nonisolated static let technicalFolders: Set<String> = [
        "bin", "bin32", "bin64", "bin_x64", "bin_x86", "binaries", "binary",
        "win32", "win64", "x86", "x64", "x86_64", "amd64", "64bit", "32bit",
        "retail", "shipping", "release", "final", "client", "game", "exe", "launcher",
    ]
    /// Cartelle di sistema o dei launcher: sopra di loro non c'è più il nome del gioco.
    private nonisolated static let stopFolders: Set<String> = [
        "drive_c", "program files", "program files (x86)", "programdata", "users",
        "games", "common", "steamapps", "steam", "epic games", "gog games", "gog galaxy",
        "ubisoft", "ubisoft game launcher", "ea games", "origin games", "rockstar games",
    ]
}

/// Permette di scegliere lo stile del pulsante a runtime.
struct AnyPrimitiveButtonStyle: PrimitiveButtonStyle {
    private let make: (Configuration) -> AnyView
    init<S: PrimitiveButtonStyle>(_ style: S) { make = { AnyView(style.makeBody(configuration: $0)) } }
    func makeBody(configuration: Configuration) -> some View { make(configuration) }
}
