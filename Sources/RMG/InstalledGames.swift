import AppKit
import Foundation

/// Giochi installati dai launcher dei container, che RMG aggiunge da solo alla libreria (per ora quelli di Steam).
/// Regole generiche: i dati vengono dai file di Steam (`appmanifest_*.acf`, `libraryfolders.vdf`), mai da elenchi di giochi.
nonisolated enum InstalledGames {
    struct Found: Sendable {
        /// Vedi `importKey`: identifica il gioco anche dopo che l'utente lo ha tolto dalla libreria.
        let key: String
        let appID: String
        let name: String
        /// Eseguibile relativo al `drive_c` (come `Game.exe`).
        let exe: String
        /// Immagini già scaricate da Steam nella sua cache, se ci sono.
        let localCover: URL?
        let localHero: URL?
    }

    /// Chiave di un gioco di Steam: container + cartella del gioco (`…/steamapps/common/<cartella>`), in minuscolo.
    /// Si ricava dal solo percorso dell'eseguibile, quindi vale anche per i giochi aggiunti a mano.
    static func importKey(bottleID: UUID, exe: String) -> String? {
        let parts = exe.split(separator: "/").map(String.init)
        guard let i = parts.indices.dropLast(2).last(where: {
            parts[$0].lowercased() == "steamapps" && parts[$0 + 1].lowercased() == "common"
        }) else { return nil }
        return bottleID.uuidString + ":" + parts[...(i + 2)].joined(separator: "/").lowercased()
    }

    /// I giochi di Steam installati nel container, esclusi quelli con chiave in `skipping`.
    static func steam(in bottle: Bottle, skipping: Set<String>) -> [Found] {
        guard let root = steamRoot(in: bottle) else { return [] }
        let driveC = bottle.driveC.standardizedFileURL.path + "/"
        var out: [Found] = []
        for steamapps in libraries(root: root, bottle: bottle) {
            let manifests = (try? FileManager.default.contentsOfDirectory(at: steamapps, includingPropertiesForKeys: nil)) ?? []
            for file in manifests where file.lastPathComponent.hasPrefix("appmanifest_") && file.pathExtension == "acf" {
                guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
                let v = SteamGames.keyValues(text)
                // StateFlags 4 = installato completamente (durante il download manca).
                guard let appID = v["appid"], appID.allSatisfy(\.isNumber), !steamComponents.contains(appID),
                      let dir = v["installdir"], !dir.isEmpty,
                      !dir.contains("/"), !dir.contains(".."), let flags = Int(v["stateflags"] ?? ""), flags & 4 != 0
                else { continue }
                let gameDir = steamapps.appending(path: "common/\(dir)", directoryHint: .isDirectory)
                let relDir = String(gameDir.standardizedFileURL.path.dropFirst(driveC.count))
                guard gameDir.standardizedFileURL.path.hasPrefix(driveC),
                      let key = importKey(bottleID: bottle.id, exe: relDir + "/x.exe"), !skipping.contains(key),
                      let exe = mainExecutable(in: gameDir) else { continue }
                let art = cachedArt(appID: appID, steamRoot: root)
                out.append(Found(key: key, appID: appID, name: v["name"].map(unescape) ?? dir,
                                 exe: String(exe.standardizedFileURL.path.dropFirst(driveC.count)),
                                 localCover: art.cover, localHero: art.hero))
            }
        }
        return out
    }

    // MARK: Steam

    /// Componenti di Steam stesso, non giochi (Steamworks Common Redistributables).
    private static let steamComponents: Set<String> = ["228980"]

    private static func steamRoot(in bottle: Bottle) -> URL? {
        if let l = bottle.launcher, l.launcher.id == "steam" { return l.program.deletingLastPathComponent() }
        return ["Program Files (x86)/Steam", "Program Files/Steam"]
            .map { bottle.driveC.appending(path: $0, directoryHint: .isDirectory) }
            .first { Paths.exists($0.appending(path: "steamapps")) }
    }

    /// Le cartelle `steamapps` delle librerie di Steam che stanno nel C: del container.
    private static func libraries(root: URL, bottle: Bottle) -> [URL] {
        var dirs = [root.appending(path: "steamapps", directoryHint: .isDirectory)]
        let vdf = root.appending(path: "steamapps/libraryfolders.vdf")
        if let text = try? String(contentsOf: vdf, encoding: .utf8) {
            for line in text.split(whereSeparator: \.isNewline) {
                let q = line.split(separator: "\"", omittingEmptySubsequences: false)
                guard q.count >= 5, q[1].lowercased() == "path" else { continue }
                // «C:\\Program Files (x86)\\Steam» → drive_c/Program Files (x86)/Steam
                let win = unescape(String(q[3]))
                guard win.lowercased().hasPrefix("c:\\") else { continue }
                let rel = win.dropFirst(3).replacing("\\", with: "/")
                guard !rel.contains("..") else { continue }
                let dir = bottle.driveC.appending(path: String(rel), directoryHint: .isDirectory).appending(path: "steamapps")
                if Paths.exists(dir) { dirs.append(dir) }
            }
        }
        var seen = Set<String>()
        return dirs.filter { seen.insert($0.standardizedFileURL.path.lowercased()).inserted }
    }

    private static func unescape(_ s: String) -> String {
        s.replacing("\\\\", with: "\\").replacing("\\\"", with: "\"")
    }

    // MARK: Eseguibile

    /// Cartelle che non contengono il gioco (componenti, installer, anti-cheat, motore Unreal).
    private static let skippedFolders: Set<String> = [
        "_commonredist", "commonredist", "redist", "redists", "redistributables", "directx", "dotnet", "vcredist",
        "easyanticheat", "battleye", "installer", "installers", "__installer", "prereqs", "prerequisites", "support",
        "crashreporter", "engine", "tools", "launcherprereqs",
    ]
    /// Inizi di nomi di programmi accessori.
    private static let skippedPrefixes = [
        "unins", "setup", "install", "crash", "unitycrashhandler", "vc_redist", "vcredist", "dxsetup", "dxwebsetup",
        "dotnet", "ndp", "ue4prereq", "ueprereq", "start_protected_game", "easyanticheat", "beservice", "oalinst",
        "physx", "quicksfv", "notification_helper", "cefsharp", "redist", "touchup", "cleanup", "reportissue",
    ]

    /// L'eseguibile più grande della cartella del gioco (fino a 5 livelli), saltando componenti e installer.
    /// Basta che sia nella cartella giusta: i giochi di Steam li avvia comunque Steam (vedi `SteamGames`),
    /// e per quelli Unreal è il vero eseguibile in `Binaries/Win64`, che RMG usa per capire quando il gioco è chiuso.
    static func mainExecutable(in dir: URL) -> URL? {
        func search(skipFolders: Bool) -> URL? {
            guard let walker = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: [.fileSizeKey, .isDirectoryKey],
                                                              options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return nil }
            var best: (url: URL, size: Int)?
            var visited = 0
            for case let url as URL in walker {
                visited += 1
                if visited > 40_000 { break }
                let name = url.lastPathComponent.lowercased()
                let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey])
                if values?.isDirectory == true {
                    if walker.level >= 5 || (skipFolders && skippedFolders.contains(name)) { walker.skipDescendants() }
                    continue
                }
                guard name.hasSuffix(".exe"), !skippedPrefixes.contains(where: { name.hasPrefix($0) }) else { continue }
                let size = values?.fileSize ?? 0
                if size > best?.size ?? -1 { best = (url, size) }
            }
            return best?.url
        }
        return search(skipFolders: true) ?? search(skipFolders: false)
    }

    // MARK: Immagini

    /// Copertina e sfondo dalla cache di Steam (`appcache/librarycache/<appid>/…` o, con Steam vecchi, `<appid>_…`).
    private static func cachedArt(appID: String, steamRoot: URL) -> (cover: URL?, hero: URL?) {
        let cache = steamRoot.appending(path: "appcache/librarycache", directoryHint: .isDirectory)
        var files: [String: URL] = [:]
        if let walker = FileManager.default.enumerator(at: cache.appending(path: appID), includingPropertiesForKeys: nil) {
            for case let url as URL in walker where walker.level <= 2 { files[url.lastPathComponent.lowercased()] = url }
        }
        for name in ["library_600x900_2x.jpg", "library_600x900.jpg", "library_hero.jpg"] {
            let old = cache.appending(path: "\(appID)_\(name)")
            if files[name] == nil, Paths.exists(old) { files[name] = old }
        }
        let cover = files["library_600x900_2x.jpg"] ?? files["library_600x900.jpg"] ?? files["library_capsule.jpg"]
        return (cover, files["library_hero.jpg"])
    }

    /// Copertina e sfondo di un gioco trovato: prima dal sito di Steam (si invia solo il numero del gioco),
    /// poi da SteamGridDB se c'è la API key, infine dalla cache di Steam (copertine piccole).
    static func art(for game: Found, steamGridDBKey: String) async -> (cover: Data?, hero: Data?) {
        let cdn = "https://cdn.cloudflare.steamstatic.com/steam/apps/\(game.appID)/"
        var cover = await download(cdn + "library_600x900_2x.jpg")
        var hero = game.localHero.flatMap(read)
        if hero == nil { hero = await download(cdn + "library_hero.jpg") }
        if (cover == nil || hero == nil), !steamGridDBKey.isEmpty,
           let found = try? await SteamGridDB.fetch(name: game.name, key: steamGridDBKey) {
            cover = cover ?? found.cover
            hero = hero ?? found.hero
        }
        return (cover ?? game.localCover.flatMap(read), hero)
    }

    private static func read(_ url: URL) -> Data? {
        guard let data = try? Data(contentsOf: url), data.count <= SteamGridDB.maxImageBytes, NSImage(data: data) != nil else { return nil }
        return data
    }

    private static func download(_ string: String) async -> Data? {
        guard let url = URL(string: string),
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              data.count <= SteamGridDB.maxImageBytes, NSImage(data: data) != nil else { return nil }
        return data
    }
}
