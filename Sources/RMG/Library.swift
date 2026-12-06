import AppKit
import Foundation

/// Un gioco della libreria. Tutti i percorsi sono relativi: l'exe al `drive_c` della bottiglia, le copertine a `Covers/`.
nonisolated struct Game: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var name: String
    var bottleID: UUID
    var bottleName: String          // per mostrarla anche a disco scollegato
    var exe: String                 // es. "Program Files/Rockstar Games/Grand Theft Auto V Enhanced/PlayGTAV.exe"
    var arguments = ""
    var settings: RunSettings?      // nil = usa quelle della bottiglia
    var cover: String?
    var hero: String?
    var playSeconds: Double = 0
    var lastPlayed: Date?
    var lastSessionSeconds: Double?
    var added = Date.now
    /// Gioco aggiunto da solo (vedi `InstalledGames`): la chiave per non riaggiungerlo se l'utente lo toglie.
    var importKey: String?

    /// Cartella dell'exe in formato Windows, per riconoscere i processi del gioco (es. GTA5_Enhanced.exe lanciato da PlayGTAV.exe).
    var windowsDir: String {
        let dir = (exe as NSString).deletingLastPathComponent
        return "C:\\" + dir.replacing("/", with: "\\") + "\\"
    }

    var argumentList: [String] { Self.splitArguments(arguments) }

    /// Divide gli argomenti rispettando le virgolette: `-a "due parole"` → ["-a", "due parole"].
    static func splitArguments(_ s: String) -> [String] {
        var out: [String] = [], cur = "", quoted = false
        for ch in s {
            if ch == "\"" { quoted.toggle(); continue }
            if ch == " " && !quoted {
                if !cur.isEmpty { out.append(cur); cur = "" }
            } else {
                cur.append(ch)
            }
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }
}

nonisolated struct LibraryFile: Codable, Sendable {
    var games: [Game] = []
    /// Giochi installati che l'utente ha tolto dalla libreria: l'aggiunta automatica non li rimette (vedi `InstalledGames.importKey`).
    var ignoredImports: [String]?
    /// Solo nella copia sul Mac: modifiche fatte con il disco della libreria scollegato, da riportare sul disco.
    var pendingSync: Bool?
}

/// `library.json` vive nella Libreria RMG (così un altro Mac la ritrova). Una copia, con le copertine,
/// resta in cache sul Mac: con l'SSD scollegato si gioca con i container rimasti sul Mac e le modifiche
/// (tempo di gioco, giochi aggiunti) vanno nella copia, che torna sul disco appena lo si ricollega.
@Observable
final class LibraryStore {
    private(set) var games: [Game] = []
    private(set) var ignoredImports: Set<String> = []
    /// Giochi appena aggiunti da soli, da annunciare nella libreria.
    var justImported: [UUID] = []
    private var importing = false

    static let cacheDir = Paths.appSupport.appending(path: "Cache", directoryHint: .isDirectory)
    static let cacheFile = cacheDir.appending(path: "library.json")
    static let coverCache = cacheDir.appending(path: "Covers", directoryHint: .isDirectory)

    func load(_ settings: AppSettings) {
        let cache = (try? Data(contentsOf: Self.cacheFile)).flatMap { try? BottleStore.decoder.decode(LibraryFile.self, from: $0) }
        guard let root = settings.libraryRoot else {
            // Disco scollegato: lavoro sulla copia del Mac.
            if let cache { games = cache.games; ignoredImports = Set(cache.ignoredImports ?? []) }
            return
        }
        let lib = (try? Data(contentsOf: root.appending(path: "library.json")))
            .flatMap { try? BottleStore.decoder.decode(LibraryFile.self, from: $0) } ?? LibraryFile()
        games = lib.games
        ignoredImports = Set(lib.ignoredImports ?? [])
        if let cache, cache.pendingSync == true {
            // Riporto sul disco quello che è cambiato mentre era scollegato: la copia del Mac è più recente.
            let offline = Set(cache.games.map(\.id))
            games = cache.games + games.filter { !offline.contains($0.id) }
            ignoredImports.formUnion(cache.ignoredImports ?? [])
            copyCachedArt(to: root.appending(path: "Covers", directoryHint: .isDirectory))
            save(settings)
        } else {
            writeCache()
        }
    }

    func save(_ settings: AppSettings) {
        guard let root = settings.libraryRoot else { writeCache(pending: true); return }
        try? BottleStore.encoder.encode(file).write(to: root.appending(path: "library.json"), options: .atomic)
        writeCache()
    }

    /// Copertine create con il disco scollegato: stanno solo nella cache del Mac.
    private func copyCachedArt(to dir: URL) {
        Paths.ensure(dir)
        for name in games.flatMap({ [$0.cover, $0.hero] }).compactMap({ $0 }) where Paths.isPlainFileName(name) {
            let src = Self.coverCache.appending(path: name), dst = dir.appending(path: name)
            if Paths.exists(src) && !Paths.exists(dst) { try? FileManager.default.copyItem(at: src, to: dst) }
        }
    }

    private var file: LibraryFile {
        LibraryFile(games: games, ignoredImports: ignoredImports.isEmpty ? nil : ignoredImports.sorted())
    }

    private func writeCache(pending: Bool = false) {
        Paths.ensure(Self.cacheDir)
        var f = file
        f.pendingSync = pending ? true : nil
        try? BottleStore.encoder.encode(f).write(to: Self.cacheFile, options: .atomic)
    }

    func game(_ id: UUID?) -> Game? { games.first { $0.id == id } }

    func add(_ game: Game, settings: AppSettings) {
        games.append(game)
        // Aggiunto a mano: se era stato tolto, l'aggiunta automatica torna a seguirlo.
        if let key = Self.importKey(of: game) { ignoredImports.remove(key) }
        save(settings)
    }

    func update(_ game: Game, settings: AppSettings) {
        guard let i = games.firstIndex(where: { $0.id == game.id }) else { return }
        games[i] = game
        save(settings)
    }

    /// Toglie il gioco dalla libreria. Non tocca i file del gioco né la bottiglia.
    func remove(_ game: Game, settings: AppSettings) {
        games.removeAll { $0.id == game.id }
        // Copertina e sfondo li ha creati RMG (vedi `setArt`): via con il gioco, nella libreria e nella cache.
        for name in [game.cover, game.hero].compactMap({ $0 }) where Paths.isPlainFileName(name) {
            if let dir = settings.coversDir { try? FileManager.default.removeItem(at: dir.appending(path: name)) }
            try? FileManager.default.removeItem(at: Self.coverCache.appending(path: name))
        }
        justImported.removeAll { $0 == game.id }
        // Se è un gioco installato con un launcher, non lo riaggiungo da solo.
        if let key = Self.importKey(of: game), !games.contains(where: { Self.importKey(of: $0) == key }) {
            ignoredImports.insert(key)
        }
        save(settings)
    }

    // MARK: Aggiunta automatica

    private static func importKey(of game: Game) -> String? {
        game.importKey ?? InstalledGames.importKey(bottleID: game.bottleID, exe: game.exe)
    }

    /// Il gioco è già in libreria: stessa chiave, oppure un gioco dello stesso container con l'eseguibile nella sua cartella
    /// (per esempio aggiunto a mano prima).
    private func owns(_ f: InstalledGames.Found, in bottle: Bottle) -> Bool {
        games.contains { g in
            Self.importKey(of: g) == f.key || (g.bottleID == bottle.id && g.exe.lowercased().hasPrefix(f.folder + "/"))
        }
    }

    /// Aggiunge i giochi installati nei container (Steam, Epic, GOG, Rockstar) che non sono ancora in libreria,
    /// con copertina e sfondo.
    func importInstalled(from bottles: [Bottle], settings: AppSettings) async {
        guard settings.autoImport, !importing, !bottles.isEmpty else { return }
        importing = true
        defer { importing = false }
        let known = ignoredImports.union(games.compactMap(Self.importKey))
        let found = await Task.detached(priority: .utility) {
            bottles.flatMap { InstalledGames.all(in: $0, skipping: known) }
        }.value
        let key = settings.steamGridDBKey
        for f in found {
            guard let bottle = bottles.first(where: { f.key.hasPrefix($0.id.uuidString + ":") }),
                  !ignoredImports.contains(f.key), !owns(f, in: bottle) else { continue }
            var game = Game(name: f.name, bottleID: bottle.id, bottleName: bottle.name, exe: f.exe)
            game.importKey = f.key
            games.append(game)
            justImported.append(game.id)
            save(settings)
            let art = await InstalledGames.art(for: f, steamGridDBKey: key)
            if let cover = art.cover { setArt(cover, ext: "jpg", kind: .cover, for: game.id, settings: settings) }
            if let hero = art.hero { setArt(hero, ext: "jpg", kind: .hero, for: game.id, settings: settings) }
        }
    }

    func recordSession(_ id: UUID, seconds: Double, settings: AppSettings) {
        guard var g = game(id) else { return }
        g.playSeconds += seconds
        g.lastSessionSeconds = seconds
        g.lastPlayed = .now
        update(g, settings: settings)
    }

    var lastPlayed: Game? {
        games.filter { $0.lastPlayed != nil }.max { $0.lastPlayed! < $1.lastPlayed! }
    }

    // MARK: Copertine

    enum ArtKind: String { case cover, hero }

    func artURL(_ game: Game, _ kind: ArtKind, settings: AppSettings) -> URL? {
        guard let name = kind == .cover ? game.cover : game.hero, Paths.isPlainFileName(name) else { return nil }
        if let dir = settings.coversDir, Paths.exists(dir.appending(path: name)) { return dir.appending(path: name) }
        let cached = Self.coverCache.appending(path: name)
        return Paths.exists(cached) ? cached : nil
    }

    /// Salva un'immagine (dati originali) come copertina o sfondo del gioco, nella libreria e nella cache del Mac.
    func setArt(_ data: Data, ext: String, kind: ArtKind, for id: UUID, settings: AppSettings) {
        guard var g = game(id) else { return }
        let dir = settings.coversDir // nil con il disco scollegato: per ora solo nella cache
        // Nome nuovo a ogni cambio, così le viste ricaricano l'immagine.
        let name = "\(id.uuidString)-\(kind.rawValue)-\(Int(Date.now.timeIntervalSince1970)).\(ext)"
        let old = kind == .cover ? g.cover : g.hero
        if let dir { Paths.ensure(dir); try? data.write(to: dir.appending(path: name)) }
        Paths.ensure(Self.coverCache)
        try? data.write(to: Self.coverCache.appending(path: name))
        // Vecchia immagine gestita da RMG, non un file dell'utente. Il nome viene da library.json:
        // se non è un semplice nome di file (es. "../…") non lo tocco.
        if let old, Paths.isPlainFileName(old) {
            if let dir { try? FileManager.default.removeItem(at: dir.appending(path: old)) }
            try? FileManager.default.removeItem(at: Self.coverCache.appending(path: old))
        }
        if kind == .cover { g.cover = name } else { g.hero = name }
        update(g, settings: settings)
    }

    private static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "webp", "heic", "gif", "tiff", "bmp"]

    func setArt(fromFile url: URL, kind: ArtKind, for id: UUID, settings: AppSettings) {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= SteamGridDB.maxImageBytes, let data = try? Data(contentsOf: url), NSImage(data: data) != nil else { return }
        let ext = Self.imageExtensions.contains(url.pathExtension.lowercased()) ? url.pathExtension.lowercased() : "png"
        setArt(data, ext: ext, kind: kind, for: id, settings: settings)
    }
}

extension Double {
    /// "12 h 5 min", "8 min", "meno di un minuto"
    var playTimeText: String {
        let minutes = Int(self / 60)
        if minutes < 1 { return String(localized: "meno di un minuto") }
        if minutes < 60 { return "\(minutes) min" }
        return String(localized: "\(minutes / 60) h \(minutes % 60) min")
    }
}
