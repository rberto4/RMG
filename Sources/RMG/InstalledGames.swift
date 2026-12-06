import AppKit
import Foundation

/// Giochi installati dai launcher dei container (Steam, Epic Games, GOG Galaxy, Rockstar Games), che RMG aggiunge
/// da solo alla libreria. Regole generiche: i dati vengono dai file dei launcher e dal registro di Windows del container,
/// mai da elenchi di giochi.
nonisolated enum InstalledGames {
    struct Found: Sendable {
        /// Vedi `importKey`: identifica il gioco anche dopo che l'utente lo ha tolto dalla libreria.
        let key: String
        /// Cartella del gioco relativa al `drive_c`, in minuscolo: un gioco della libreria con l'eseguibile qui dentro è già lui.
        let folder: String
        let name: String
        /// Eseguibile relativo al `drive_c` (come `Game.exe`).
        let exe: String
        /// Solo per Steam: numero del gioco, per le immagini dal sito di Steam.
        var steamAppID: String?
        /// Immagini già scaricate da Steam nella sua cache, se ci sono.
        var localCover: URL?
        var localHero: URL?
    }

    /// Chiave di un gioco di Steam: container + cartella del gioco (`…/steamapps/common/<cartella>`), in minuscolo.
    /// Si ricava dal solo percorso dell'eseguibile, quindi vale anche per i giochi aggiunti a mano.
    /// Per gli altri launcher la chiave si salva nel gioco (`Game.importKey`).
    static func importKey(bottleID: UUID, exe: String) -> String? {
        let parts = exe.split(separator: "/").map(String.init)
        guard let i = parts.indices.dropLast(2).last(where: {
            parts[$0].lowercased() == "steamapps" && parts[$0 + 1].lowercased() == "common"
        }) else { return nil }
        return bottleID.uuidString + ":" + parts[...(i + 2)].joined(separator: "/").lowercased()
    }

    /// I giochi installati nel container da tutti i launcher riconosciuti, esclusi quelli con chiave in `skipping`.
    static func all(in bottle: Bottle, skipping: Set<String>) -> [Found] {
        let registry = Registry(bottle: bottle)
        return (steam(in: bottle) + epic(in: bottle) + gog(in: bottle, registry: registry) + rockstar(in: bottle, registry: registry))
            .filter { !skipping.contains($0.key) }
    }

    /// Una cartella del C: (percorso completo sul Mac) → cartella relativa in minuscolo e chiave. Nil se è fuori dal C:.
    private static func place(_ dir: URL, in bottle: Bottle) -> (folder: String, key: String)? {
        let driveC = bottle.driveC.standardizedFileURL.path + "/"
        let path = dir.standardizedFileURL.path
        guard path.hasPrefix(driveC), path.count > driveC.count else { return nil }
        let folder = String(path.dropFirst(driveC.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        return (folder, bottle.id.uuidString + ":" + folder)
    }

    private static func relative(_ url: URL, in bottle: Bottle) -> String {
        String(url.standardizedFileURL.path.dropFirst(bottle.driveC.standardizedFileURL.path.count + 1))
    }

    /// «C:\\Program Files\\Gioco» → cartella sul Mac, solo se sta nel C: del container.
    static func macPath(_ windows: String, in bottle: Bottle) -> URL? {
        let w = windows.trimmingCharacters(in: CharacterSet(charactersIn: "\"\" "))
        guard w.lowercased().hasPrefix("c:\\") else { return nil }
        let rel = w.dropFirst(3).replacing("\\", with: "/")
        guard !rel.isEmpty, !rel.split(separator: "/").contains("..") else { return nil }
        return bottle.driveC.appending(path: String(rel))
    }

    /// I giochi di Steam installati nel container.
    static func steam(in bottle: Bottle) -> [Found] {
        guard let root = steamRoot(in: bottle) else { return [] }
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
                guard let p = place(gameDir, in: bottle), let exe = mainExecutable(in: gameDir) else { continue }
                let art = cachedArt(appID: appID, steamRoot: root)
                out.append(Found(key: p.key, folder: p.folder, name: v["name"].map(unescape) ?? dir,
                                 exe: relative(exe, in: bottle), steamAppID: appID, localCover: art.cover, localHero: art.hero))
            }
        }
        return out
    }

    // MARK: Epic Games

    /// Un gioco di Epic installato (dal suo file in `ProgramData/Epic/EpicGamesLauncher/Data/Manifests`).
    struct EpicManifest: Sendable {
        let name: String
        let installDir: URL
        let exe: URL
        /// Per avviarlo tramite il launcher: `com.epicgames.launcher://apps/<appID>?action=launch&silent=true`.
        let appID: String
    }

    static func epicManifests(in bottle: Bottle) -> [EpicManifest] {
        let dir = bottle.driveC.appending(path: "ProgramData/Epic/EpicGamesLauncher/Data/Manifests", directoryHint: .isDirectory)
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension.lowercased() == "item" }.compactMap { file in
            guard let data = try? Data(contentsOf: file), data.count < 1_000_000,
                  let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  j["bIsIncompleteInstall"] as? Bool != true,
                  let name = j["DisplayName"] as? String, let location = j["InstallLocation"] as? String,
                  let launch = j["LaunchExecutable"] as? String, !launch.isEmpty,
                  let appName = j["AppName"] as? String, !appName.isEmpty,
                  let installDir = macPath(location, in: bottle) else { return nil }
            // Motori, plugin e programmi installati da Epic non sono giochi.
            if let categories = j["AppCategories"] as? [String], !categories.contains("games") { return nil }
            let rel = launch.replacing("\\", with: "/")
            guard !rel.split(separator: "/").contains("..") else { return nil }
            let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
            let parts = [j["CatalogNamespace"] as? String, j["CatalogItemId"] as? String, appName]
            let appID = parts.allSatisfy({ $0?.isEmpty == false })
                ? parts.compactMap { $0 }.joined(separator: "%3A") : appName
            guard appID.replacing("%3A", with: "").unicodeScalars.allSatisfy(allowed.contains) else { return nil }
            return EpicManifest(name: name, installDir: installDir, exe: installDir.appending(path: rel), appID: appID)
        }
    }

    private static func epic(in bottle: Bottle) -> [Found] {
        epicManifests(in: bottle).compactMap { m in
            guard Paths.exists(m.exe), let p = place(m.installDir, in: bottle) else { return nil }
            return Found(key: p.key, folder: p.folder, name: m.name, exe: relative(m.exe, in: bottle))
        }
    }

    // MARK: GOG Galaxy

    /// I giochi GOG si registrano in `HKLM\\Software\\GOG.com\\Games\\<numero>` con nome, cartella ed eseguibile.
    private static func gog(in bottle: Bottle, registry: Registry) -> [Found] {
        registry.keys(under: "software\\wow6432node\\gog.com\\games\\").compactMap { values in
            guard let name = values["gamename"], let path = values["path"].flatMap({ macPath($0, in: bottle) }),
                  let exe = values["exe"].flatMap({ macPath($0, in: bottle) }), Paths.exists(exe),
                  let p = place(path, in: bottle) else { return nil }
            return Found(key: p.key, folder: p.folder, name: name, exe: relative(exe, in: bottle))
        }
    }

    // MARK: Rockstar Games

    /// I giochi Rockstar si registrano in `HKLM\\Software\\Rockstar Games\\<gioco>` con la cartella («InstallFolder»);
    /// il nome completo è nell'elenco dei programmi installati. Si parte dal programma «Play…» se c'è (avvia il launcher).
    private static func rockstar(in bottle: Bottle, registry: Registry) -> [Found] {
        let names = registry.installedNames()
        let launcherDir = Launchers.launcher("rockstar").flatMap { Launchers.program(of: $0, in: bottle) }?
            .deletingLastPathComponent().standardizedFileURL.path.lowercased()
        return registry.keys(under: "software\\wow6432node\\rockstar games\\").compactMap { values in
            guard let folder = values["installfolder"], let dir = macPath(folder, in: bottle),
                  dir.standardizedFileURL.path.lowercased() != launcherDir,
                  let p = place(dir, in: bottle) else { return nil }
            let top = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            let play = top.first { $0.pathExtension.lowercased() == "exe" && $0.lastPathComponent.lowercased().hasPrefix("play") }
            guard let exe = play ?? mainExecutable(in: dir) else { return nil }
            let name = names[Registry.normalized(folder)] ?? dir.lastPathComponent
            return Found(key: p.key, folder: p.folder, name: name, exe: relative(exe, in: bottle))
        }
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

    /// Copertina e sfondo di un gioco trovato: per Steam prima dal sito di Steam (si invia solo il numero del gioco),
    /// poi da SteamGridDB se c'è la API key (si invia il nome), infine dalla cache di Steam (copertine piccole).
    static func art(for game: Found, steamGridDBKey: String) async -> (cover: Data?, hero: Data?) {
        var cover: Data?, hero = game.localHero.flatMap(read)
        if let appID = game.steamAppID {
            let cdn = "https://cdn.cloudflare.steamstatic.com/steam/apps/\(appID)/"
            cover = await download(cdn + "library_600x900_2x.jpg")
            if hero == nil { hero = await download(cdn + "library_hero.jpg") }
        }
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

/// Lettura del registro di Windows del container (`system.reg`, cioè HKEY_LOCAL_MACHINE), solo i valori di testo.
/// Il file si legge una volta sola, e solo se serve.
nonisolated final class Registry {
    private let file: URL
    private lazy var entries: [String: [String: String]] = Self.parse(file)

    init(bottle: Bottle) { file = bottle.prefix.appending(path: "system.reg") }

    /// I valori delle chiavi figlie dirette di `prefix` (minuscolo, separatore `\\`).
    func keys(under prefix: String) -> [[String: String]] {
        entries.filter { $0.key.hasPrefix(prefix) && !$0.key.dropFirst(prefix.count).contains("\\") }
            .sorted { $0.key < $1.key }.map(\.value)
    }

    /// Nomi dei programmi installati (elenco di «Installazione applicazioni»), per cartella normalizzata.
    func installedNames() -> [String: String] {
        var out: [String: String] = [:]
        for prefix in ["software\\wow6432node\\microsoft\\windows\\currentversion\\uninstall\\",
                       "software\\microsoft\\windows\\currentversion\\uninstall\\"] {
            for v in keys(under: prefix) {
                if let dir = v["installlocation"], let name = v["displayname"], !name.isEmpty { out[Self.normalized(dir)] = name }
            }
        }
        return out
    }

    static func normalized(_ windowsPath: String) -> String {
        windowsPath.trimmingCharacters(in: CharacterSet(charactersIn: "\"\\ ")).lowercased()
    }

    private static func parse(_ url: URL) -> [String: [String: String]] {
        guard let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size < 200_000_000,
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [:] }
        var out: [String: [String: String]] = [:]
        var current: String?
        for line in text.split(whereSeparator: \.isNewline) {
            if line.hasPrefix("[") {
                // [Software\\\\GOG.com\\\\Games\\\\1207658924] 1796342116
                guard let end = line.lastIndex(of: "]") else { current = nil; continue }
                current = unescape(line[line.index(after: line.startIndex)..<end]).lowercased()
            } else if let key = current, line.hasPrefix("\"") {
                guard let (name, value) = stringValue(line) else { continue }
                out[key, default: [:]][name.lowercased()] = value
            }
        }
        return out
    }

    /// `"Nome"="valore"` → (Nome, valore). Gli altri tipi (dword, hex) non servono.
    private static func stringValue(_ line: Substring) -> (String, String)? {
        var i = line.index(after: line.startIndex)
        var name = ""
        while i < line.endIndex {
            let c = line[i]
            if c == "\\", line.index(after: i) < line.endIndex { name.append(line[line.index(after: i)]); i = line.index(i, offsetBy: 2); continue }
            if c == "\"" { break }
            name.append(c); i = line.index(after: i)
        }
        let rest = line[min(line.index(after: i), line.endIndex)...]
        guard rest.hasPrefix("=\""), rest.hasSuffix("\""), rest.count >= 3 else { return nil }
        return (name, unescape(rest.dropFirst(2).dropLast()))
    }

    private static func unescape(_ s: Substring) -> String {
        var out = "", escaped = false
        for c in s {
            if escaped { out.append(c); escaped = false } else if c == "\\" { escaped = true } else { out.append(c) }
        }
        return out
    }
}
