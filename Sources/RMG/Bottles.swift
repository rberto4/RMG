import Foundation

nonisolated enum WindowsVersion: String, Codable, CaseIterable, Identifiable, Sendable {
    case win11, win10, win81, win7
    var id: String { rawValue }
    var title: String {
        switch self {
        case .win11: String(localized: "Windows 11")
        case .win10: String(localized: "Windows 10")
        case .win81: String(localized: "Windows 8.1")
        case .win7: String(localized: "Windows 7")
        }
    }
}

/// Impostazioni di esecuzione. Le stesse chiavi serviranno anche per le impostazioni del singolo gioco.
nonisolated struct RunSettings: Codable, Hashable, Sendable {
    var renderer: Renderer = .d3dmetal
    var esync = true
    var msync = true
    var metalHUD = false
    var retina = false
    var advertiseAVX = true
    var metalFX = false
    var diagnostic = false
    var env: [String: String] = [:]
    var dllOverrides = ""

    init() {}

    // Decodifica tollerante: i campi mancanti prendono il valore di default.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = RunSettings()
        renderer = (try? c.decode(Renderer.self, forKey: .renderer)) ?? d.renderer
        esync = (try? c.decode(Bool.self, forKey: .esync)) ?? d.esync
        msync = (try? c.decode(Bool.self, forKey: .msync)) ?? d.msync
        metalHUD = (try? c.decode(Bool.self, forKey: .metalHUD)) ?? d.metalHUD
        retina = (try? c.decode(Bool.self, forKey: .retina)) ?? d.retina
        advertiseAVX = (try? c.decode(Bool.self, forKey: .advertiseAVX)) ?? d.advertiseAVX
        metalFX = (try? c.decode(Bool.self, forKey: .metalFX)) ?? d.metalFX
        diagnostic = (try? c.decode(Bool.self, forKey: .diagnostic)) ?? d.diagnostic
        env = (try? c.decode([String: String].self, forKey: .env)) ?? d.env
        dllOverrides = (try? c.decode(String.self, forKey: .dllOverrides)) ?? d.dllOverrides
    }
}

/// Contenuto di `bottle.json`.
nonisolated struct BottleFile: Codable, Hashable, Sendable {
    var id = UUID()
    var name: String
    var engine: String?
    var windows: WindowsVersion = .win10
    var settings = RunSettings()
    var created = Date.now
    /// Programmi eseguiti di recente con «Esegui», il più recente per primo: percorsi relativi al C: (o assoluti).
    var recent: [String]?
    /// Launcher installato con la configurazione guidata (`Launcher.id`): «Avvia» apre lui.
    var launcher: String?
}

/// Una bottiglia: `<Libreria RMG>/Bottles/<cartella>/` con `bottle.json` e `prefix/`.
nonisolated struct Bottle: Identifiable, Hashable, Sendable {
    var file: BottleFile
    var folder: URL
    /// Launcher trovato nel C: (calcolato alla lettura, non salvato).
    var launcher: InstalledLauncher?
    var id: UUID { file.id }
    var name: String { file.name }
    var prefix: URL { folder.appending(path: "prefix", directoryHint: .isDirectory) }
    var driveC: URL { prefix.appending(path: "drive_c", directoryHint: .isDirectory) }
    var logsDir: URL { Paths.logs.appending(path: Paths.safeName(name), directoryHint: .isDirectory) }
    var isInitialized: Bool { Paths.exists(prefix.appending(path: "system.reg")) }

    /// I programmi recenti che esistono ancora.
    var recentPrograms: [URL] {
        (file.recent ?? []).map { $0.hasPrefix("/") ? URL(filePath: $0) : driveC.appending(path: $0) }.filter { Paths.exists($0) }
    }
}

@Observable
final class BottleStore {
    private(set) var bottles: [Bottle] = []

    // Creazione in corso
    private(set) var creatingName: String?
    private(set) var createStep = ""
    var createError: String?
    private var createTask: Task<Void, Never>?

    /// Ultimo elenco noto dei container, sul Mac: serve per i dischi scollegati già all'avvio.
    private static let cacheFile = LibraryStore.cacheDir.appending(path: "bottles.json")
    private struct Known: Codable { var folder: String; var file: BottleFile }

    /// Legge i container da tutti i posti (Libreria RMG e dischi aggiunti).
    /// Per un disco scollegato tiene l'ultimo elenco noto, così giochi e container non spariscono.
    func reload(_ settings: AppSettings) {
        let known = bottles.isEmpty ? Self.readCache() : bottles
        var found: [Bottle] = []
        for place in settings.containerPlaces {
            guard let dir = place.bottlesDir else {
                found += known.filter { place.contains($0.folder) }
                continue
            }
            let dirs = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            found += dirs.compactMap { folder in
                guard let data = try? Data(contentsOf: folder.appending(path: "bottle.json")),
                      let file = try? Self.decoder.decode(BottleFile.self, from: data) else { return nil }
                var bottle = Bottle(file: file, folder: folder)
                bottle.launcher = Launchers.installed(in: bottle)
                return bottle
            }
        }
        // Lo stesso container in due cartelle (per esempio una copia lasciata indietro): vale quella raggiungibile
        // e, tra queste, quella usata per ultima.
        let used = { (b: Bottle) -> Date in
            ((try? b.prefix.appending(path: "system.reg").resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate) ?? .distantPast
        }
        let ranked = found.map { ($0, isAvailable($0), used($0)) }
            .sorted { $0.1 != $1.1 ? $0.1 : $0.2 > $1.2 }
            .map(\.0)
        var seen = Set<UUID>()
        bottles = ranked.filter { seen.insert($0.id).inserted }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        learnLauncherIcons()
        writeCache()
    }

    private static func readCache() -> [Bottle] {
        guard let data = try? Data(contentsOf: cacheFile), let list = try? decoder.decode([Known].self, from: data) else { return [] }
        return list.map { Bottle(file: $0.file, folder: URL(filePath: $0.folder, directoryHint: .isDirectory)) }
    }

    private func writeCache() {
        Paths.ensure(LibraryStore.cacheDir)
        let list = bottles.map { Known(folder: $0.folder.standardizedFileURL.path, file: $0.file) }
        try? Self.encoder.encode(list).write(to: Self.cacheFile, options: .atomic)
    }

    /// Ricontrolla quali launcher sono installati (dopo un'installazione). Solo controlli di esistenza dei file.
    func refreshLaunchers() {
        for i in bottles.indices where isAvailable(bottles[i]) {
            let found = Launchers.installed(in: bottles[i])
            if found != bottles[i].launcher { bottles[i].launcher = found }
        }
        learnLauncherIcons()
    }

    private func learnLauncherIcons() {
        for b in bottles { if let l = b.launcher { LauncherArt.shared.learn(from: l) } }
    }

    /// Il container è raggiungibile (il suo disco è collegato).
    func isAvailable(_ bottle: Bottle) -> Bool { Paths.exists(bottle.folder.appending(path: "bottle.json")) }

    func bottle(_ id: UUID?) -> Bottle? { bottles.first { $0.id == id } }

    func save(_ bottle: Bottle) {
        try? Self.encoder.encode(bottle.file).write(to: bottle.folder.appending(path: "bottle.json"), options: .atomic)
        if let i = bottles.firstIndex(where: { $0.id == bottle.id }) { bottles[i] = bottle; writeCache() }
    }

    /// Ricorda un programma eseguito nel container, per rilanciarlo senza sceglierlo di nuovo.
    func remember(_ program: URL, in bottle: Bottle) {
        guard var b = self.bottle(bottle.id) else { return }
        let c = b.driveC.standardizedFileURL.path + "/"
        let p = program.standardizedFileURL.path
        let key = p.hasPrefix(c) ? String(p.dropFirst(c.count)) : p
        var list = (b.file.recent ?? []).filter { $0 != key }
        list.insert(key, at: 0)
        b.file.recent = Array(list.prefix(6))
        save(b)
    }

    private func uniqueFolder(for name: String, in dir: URL) -> URL {
        var candidate = dir.appending(path: Paths.safeName(name), directoryHint: .isDirectory)
        var n = 2
        while Paths.exists(candidate) {
            candidate = dir.appending(path: "\(Paths.safeName(name)) \(n)", directoryHint: .isDirectory)
            n += 1
        }
        return candidate
    }

    // MARK: Creazione

    func create(name: String, engine: Engine, windows: WindowsVersion, settings: AppSettings, runner: WineRunner,
                in place: ContainerPlace? = nil, launcher: String? = nil, completion: @escaping (Bottle?) -> Void) {
        guard createTask == nil,
              let dir = place?.bottlesDir ?? settings.bottlesDir ?? settings.containerPlaces.first(where: \.isAvailable)?.bottlesDir
        else { return }
        createError = nil
        creatingName = name
        let folder = uniqueFolder(for: name, in: dir)
        let bottle = Bottle(file: BottleFile(name: name, engine: engine.folder, windows: windows, launcher: launcher), folder: folder)

        createTask = Task {
            do {
                createStep = String(localized: "Preparo la cartella…")
                try FileManager.default.createDirectory(at: bottle.prefix, withIntermediateDirectories: true)
                save(bottle)

                createStep = String(localized: "Preparo Windows… può volerci un minuto")
                try await runner.runAndWait(["wineboot", "--init"], in: bottle, engine: engine, logName: "wineboot", neutral: true)

                createStep = String(localized: "Imposto \(windows.title)…")
                try await runner.runAndWait(["winecfg", "-v", windows.rawValue], in: bottle, engine: engine, logName: "winecfg", neutral: true)

                createStep = String(localized: "Sistemo le cartelle utente…")
                Self.detachUserFolders(bottle)

                guard bottle.isInitialized else {
                    throw RMGError.message(String(localized: "Windows non è stato preparato correttamente. Guarda il log in \(bottle.logsDir.path)."))
                }
                reload(settings)
                completion(self.bottle(bottle.id))
            } catch {
                await runner.killAll(bottle, engine: engine)
                // Cartella appena creata da questa procedura: la rimuovo solo se l'utente ha annullato.
                if error is CancellationError {
                    try? FileManager.default.removeItem(at: folder)
                } else {
                    createError = error.localizedDescription
                }
                reload(settings)
                completion(nil)
            }
            creatingName = nil
            createTask = nil
        }
    }

    func cancelCreate() { createTask?.cancel() }

    /// Wine collega Documenti, Scrivania ecc. alle cartelle del Mac. Le rendo cartelle vere dentro la bottiglia,
    /// così salvataggi e impostazioni dei giochi viaggiano con la libreria (anche su SSD esterno).
    /// Rimuove solo i link simbolici, mai il loro contenuto.
    static func detachUserFolders(_ bottle: Bottle) {
        let fm = FileManager.default
        let users = bottle.driveC.appending(path: "users")
        let people = ((try? fm.contentsOfDirectory(at: users, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent != "Public" }
        for user in people {
            for item in (try? fm.contentsOfDirectory(at: user, includingPropertiesForKeys: nil)) ?? [] {
                guard let dest = try? fm.destinationOfSymbolicLink(atPath: item.path), dest.hasPrefix("/") else { continue }
                try? fm.removeItem(at: item) // rimuove il link, non la cartella del Mac
                try? fm.createDirectory(at: item, withIntermediateDirectories: true)
                // Wine sostituisce le cartelle vuote con link all'aggiornamento del prefix: un file le tiene "piene".
                fm.createFile(atPath: item.appending(path: ".rmg").path, contents: nil)
            }
        }
    }

    // MARK: Duplica / Elimina

    func duplicate(_ bottle: Bottle, settings: AppSettings) async throws {
        let dir = bottle.folder.deletingLastPathComponent() // accanto all'originale, sullo stesso disco
        let name = "\(bottle.name) copia"
        let dest = uniqueFolder(for: name, in: dir)
        let status = try await Shell.run(URL(filePath: "/usr/bin/ditto"), [bottle.folder.path, dest.path])
        guard status == 0 else { throw RMGError.message(String(localized: "Copia non riuscita (codice \(status)).")) }
        var copy = Bottle(file: bottle.file, folder: dest)
        copy.file.id = UUID()
        copy.file.name = name
        copy.file.created = .now
        save(copy)
        reload(settings)
    }

    /// Sposta la bottiglia nel Cestino (recuperabile). Da chiamare solo dopo la conferma dell'utente.
    /// Cartella di destinazione per spostare un container in un altro posto.
    func destination(for bottle: Bottle, in place: ContainerPlace) -> URL? {
        place.bottlesDir.map { uniqueFolder(for: bottle.folder.lastPathComponent, in: $0) }
    }

    func moveToTrash(_ bottle: Bottle, settings: AppSettings) throws {
        try FileManager.default.trashItem(at: bottle.folder, resultingItemURL: nil)
        reload(settings)
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
