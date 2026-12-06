import AppKit
import Foundation
import IOKit

/// Percorsi fissi sul Mac. Tutto ciò che sta nella Libreria RMG passa da `AppSettings.libraryRoot`.
nonisolated enum Paths {
    static let home = FileManager.default.homeDirectoryForCurrentUser
    static let appSupport = home.appending(path: "Library/Application Support/RMG", directoryHint: .isDirectory)
    static let engines = appSupport.appending(path: "Engines", directoryHint: .isDirectory)
    static let installers = appSupport.appending(path: "Installers", directoryHint: .isDirectory)
    static let settingsFile = appSupport.appending(path: "settings.json")
    static let defaultLibrary = appSupport.appending(path: "Library", directoryHint: .isDirectory)
    static let logs = home.appending(path: "Library/Logs/RMG", directoryHint: .isDirectory)
    static let sikarugir = home.appending(path: "Library/Application Support/Sikarugir", directoryHint: .isDirectory)

    static func ensure(_ url: URL) {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    static func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    /// Un semplice nome di file (niente cartelle, "..", o percorsi): per i nomi letti da JSON modificabili a mano.
    static func isPlainFileName(_ s: String) -> Bool {
        !s.isEmpty && s != "." && s != ".." && !s.contains("/") && !s.contains("\\") && !s.contains("\0")
    }

    /// Nome di file sicuro (niente "/" o ":").
    static func safeName(_ s: String) -> String {
        let cleaned = s.replacing(/[\/:\\]/, with: "-").trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? String(localized: "Senza nome") : cleaned
    }

    static func bytes(_ n: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: n, countStyle: .file)
    }
}

// MARK: - Volumi

nonisolated struct VolumeInfo: Sendable {
    enum Verdict: Equatable, Sendable {
        case ok
        case caseSensitive
        case blocked(String)
    }

    var name: String
    var typeName: String          // apfs, hfs, exfat, msdos, ntfs…
    var formatDescription: String // "APFS (Encrypted)", "ExFAT"…
    var uuid: String?
    var mountPoint: URL
    var freeBytes: Int64
    var caseSensitive: Bool
    var isInternal: Bool

    static func of(_ url: URL) -> VolumeInfo? {
        let keys: Set<URLResourceKey> = [
            .volumeTypeNameKey, .volumeLocalizedFormatDescriptionKey, .volumeUUIDStringKey,
            .volumeSupportsCaseSensitiveNamesKey, .volumeIsInternalKey, .volumeURLKey,
            .volumeLocalizedNameKey, .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey,
        ]
        guard let v = try? url.resourceValues(forKeys: keys), let mount = v.volume else { return nil }
        let important = v.volumeAvailableCapacityForImportantUsage ?? 0
        return VolumeInfo(
            name: v.volumeLocalizedName ?? mount.lastPathComponent,
            typeName: (v.volumeTypeName ?? "").lowercased(),
            formatDescription: v.volumeLocalizedFormatDescription ?? "?",
            uuid: v.volumeUUIDString,
            mountPoint: mount,
            freeBytes: important > 0 ? important : Int64(v.volumeAvailableCapacity ?? 0),
            caseSensitive: v.volumeSupportsCaseSensitiveNames ?? false,
            isInternal: v.volumeIsInternal ?? false
        )
    }

    /// Un prefix Wine ha bisogno di link simbolici e permessi POSIX veri.
    var verdict: Verdict {
        switch typeName {
        case "apfs", "hfs":
            return caseSensitive ? .caseSensitive : .ok
        default:
            return .blocked(String(localized: "Il disco «\(name)» è formattato \(formatDescription): i giochi Windows hanno bisogno di link simbolici e permessi POSIX, che funzionano solo con APFS o Mac OS esteso."))
        }
    }

    /// Velocità del collegamento USB del disco in bit/s (nil se non è USB o non si riesce a leggerla).
    static func usbLinkSpeed(of url: URL) -> Int64? {
        var fs = statfs()
        guard statfs(url.path, &fs) == 0 else { return nil }
        let device = withUnsafeBytes(of: fs.f_mntfromname) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        let bsd = device.replacing("/dev/", with: "")
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOBSDNameMatching(kIOMainPortDefault, 0, bsd))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        let options = IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
        let value = IORegistryEntrySearchCFProperty(service, kIOServicePlane, "UsbLinkSpeed" as CFString, kCFAllocatorDefault, options)
        return (value as? NSNumber)?.int64Value
    }

    static func mounted(uuid: String) -> URL? {
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeUUIDStringKey], options: [.skipHiddenVolumes]) ?? []
        return urls.first { (try? $0.resourceValues(forKeys: [.volumeUUIDStringKey]).volumeUUIDString) == uuid }
    }
}

// MARK: - Impostazioni (settings.json sul Mac)

nonisolated struct SettingsFile: Codable, Sendable {
    var libraryPath: String
    var libraryVolumeUUID: String?
    /// Percorso della libreria relativo al punto di montaggio del volume, per ritrovarla se il disco cambia nome.
    var libraryPathInVolume: String?
    var defaultEngine: String?
    var steamGridDBKey: String?
    /// Dischi (UUID) per cui ho già mostrato l'avviso "USB lento".
    var slowDiskWarned: [String]?
    /// Presentazione del primo avvio completata (o saltata).
    var onboardingDone: Bool?
    /// Altri dischi (o cartelle) dove tenere dei container, oltre alla Libreria RMG.
    var extraLocations: [StorageLocation]?
    /// Aggiungere da soli alla libreria i giochi installati con Steam (nil = sì).
    var autoImport: Bool?

    static let standard = SettingsFile(libraryPath: Paths.defaultLibrary.path)
}

/// Una cartella su un disco, ritrovabile anche se il disco viene montato con un altro nome (tramite UUID del volume).
nonisolated struct StorageLocation: Codable, Hashable, Sendable {
    var path: String
    var volumeUUID: String?
    var pathInVolume: String?

    init(path: String, volumeUUID: String?, pathInVolume: String?) {
        self.path = path
        self.volumeUUID = volumeUUID
        self.pathInVolume = pathInVolume
    }

    init(_ url: URL) {
        path = url.standardizedFileURL.path
        if let vol = VolumeInfo.of(url) {
            volumeUUID = vol.uuid
            let mount = vol.mountPoint.standardizedFileURL.path
            pathInVolume = path.hasPrefix(mount) ? String(path.dropFirst(mount.count).trimmingPrefix("/")) : nil
        }
    }

    /// La cartella se il disco è collegato, altrimenti nil.
    var resolved: URL? {
        let url = URL(filePath: path, directoryHint: .isDirectory)
        if Paths.exists(url) { return url }
        if let volumeUUID, let pathInVolume, let mount = VolumeInfo.mounted(uuid: volumeUUID) {
            let moved = mount.appending(path: pathInVolume, directoryHint: .isDirectory)
            if Paths.exists(moved) { return moved }
        }
        return nil
    }
}

/// Un posto dove stanno dei container: la Libreria RMG oppure un disco aggiunto in Impostazioni.
nonisolated struct ContainerPlace: Identifiable, Hashable, Sendable {
    /// "main" per la Libreria RMG, altrimenti il percorso salvato.
    var id: String
    var isMain: Bool
    /// Percorso salvato (anche se il disco non è collegato).
    var storedPath: String
    /// Cartella `Bottles` se il disco è collegato.
    var bottlesDir: URL?
    var volume: VolumeInfo?

    var isAvailable: Bool { bottlesDir != nil }
    /// Nome per l'interfaccia: il nome del disco.
    var title: String {
        if let volume { return volume.isInternal ? String(localized: "Questo Mac") : volume.name }
        return URL(filePath: storedPath).lastPathComponent
    }

    static func == (a: ContainerPlace, b: ContainerPlace) -> Bool { a.id == b.id && a.storedPath == b.storedPath && a.bottlesDir == b.bottlesDir }
    func hash(into h: inout Hasher) { h.combine(id) }

    func contains(_ folder: URL) -> Bool {
        let f = folder.standardizedFileURL.path
        if let dir = bottlesDir, f.hasPrefix(dir.standardizedFileURL.path + "/") { return true }
        return f.hasPrefix(storedPath + "/")
    }
}

@Observable
final class AppSettings {
    private(set) var file: SettingsFile
    /// Cartella della Libreria RMG, oppure nil se il disco non è collegato.
    private(set) var libraryRoot: URL?
    /// Tutti i posti dei container: prima la Libreria RMG, poi i dischi aggiunti.
    /// Ricalcolati solo da `refresh()` (montaggio/smontaggio dischi) e quando cambiano: le viste li leggono spesso.
    private(set) var containerPlaces: [ContainerPlace] = []

    init() {
        if let data = try? Data(contentsOf: Paths.settingsFile),
           let f = try? JSONDecoder().decode(SettingsFile.self, from: data) {
            file = f
            // Versioni precedenti lo scrivevano leggibile da tutti (contiene la API key di SteamGridDB).
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: Paths.settingsFile.path)
        } else {
            file = .standard
        }
        refresh()
    }

    var libraryURL: URL { URL(filePath: file.libraryPath, directoryHint: .isDirectory) }
    var isDefaultLibrary: Bool { libraryURL.standardizedFileURL == Paths.defaultLibrary.standardizedFileURL }
    var bottlesDir: URL? { libraryRoot?.appending(path: "Bottles", directoryHint: .isDirectory) }
    var coversDir: URL? { libraryRoot?.appending(path: "Covers", directoryHint: .isDirectory) }

    var defaultEngine: String? {
        get { file.defaultEngine }
        set { file.defaultEngine = newValue; save() }
    }

    var autoImport: Bool {
        get { file.autoImport ?? true }
        set { file.autoImport = newValue; save() }
    }

    var steamGridDBKey: String {
        get { file.steamGridDBKey ?? "" }
        set { file.steamGridDBKey = newValue.trimmingCharacters(in: .whitespacesAndNewlines); save() }
    }

    private func refreshPlaces() {
        var places = [ContainerPlace(id: "main", isMain: true, storedPath: libraryURL.standardizedFileURL.path,
                                     bottlesDir: bottlesDir, volume: libraryRoot.flatMap(VolumeInfo.of))]
        for loc in file.extraLocations ?? [] {
            let root = loc.resolved
            places.append(ContainerPlace(id: loc.path, isMain: false, storedPath: loc.path,
                                         bottlesDir: root?.appending(path: "Bottles", directoryHint: .isDirectory),
                                         volume: root.flatMap(VolumeInfo.of)))
        }
        containerPlaces = places
    }

    func place(of bottle: Bottle) -> ContainerPlace? {
        containerPlaces.first { $0.contains(bottle.folder) }
    }

    /// Aggiunge un disco per i container. Restituisce un messaggio se non va bene.
    func addContainerLocation(_ url: URL) -> String? {
        guard let vol = VolumeInfo.of(url) else { return String(localized: "Non riesco a leggere questo disco.") }
        if containerPlaces.contains(where: { $0.volume?.uuid != nil && $0.volume?.uuid == vol.uuid }) {
            return String(localized: "Su «\(vol.name)» c'è già una cartella per i container.")
        }
        Paths.ensure(url.appending(path: "Bottles"))
        file.extraLocations = (file.extraLocations ?? []) + [StorageLocation(url)]
        save()
        refreshPlaces()
        return nil
    }

    /// Dimentica un disco aggiunto. Non cancella niente: i file restano dove sono.
    func removeContainerLocation(_ id: String) {
        file.extraLocations = (file.extraLocations ?? []).filter { $0.path != id }
        save()
        refreshPlaces()
    }

    var onboardingDone: Bool {
        get { file.onboardingDone ?? false }
        set { file.onboardingDone = newValue; save() }
    }

    func markSlowDiskWarned(_ uuid: String) {
        file.slowDiskWarned = (file.slowDiskWarned ?? []) + [uuid]
        save()
    }

    /// Ricalcola dove si trova la libreria (da chiamare quando si monta/smonta un disco).
    func refresh() {
        if isDefaultLibrary { Paths.ensure(libraryURL) }
        libraryRoot = StorageLocation(path: file.libraryPath, volumeUUID: file.libraryVolumeUUID,
                                      pathInVolume: file.libraryPathInVolume).resolved
        if let root = libraryRoot {
            Paths.ensure(root.appending(path: "Bottles"))
            Paths.ensure(root.appending(path: "Covers"))
        }
        refreshPlaces()
    }

    func setLibrary(_ url: URL) {
        Paths.ensure(url)
        let loc = StorageLocation(url)
        file.libraryPath = url.path
        if loc.volumeUUID != nil {
            file.libraryVolumeUUID = loc.volumeUUID
            file.libraryPathInVolume = loc.pathInVolume
        }
        save()
        refresh()
    }

    /// `settings.json` contiene la API key di SteamGridDB: lo rendo leggibile solo dall'utente (0600).
    func save() {
        Paths.ensure(Paths.appSupport)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? enc.encode(file) else { return }
        try? data.write(to: Paths.settingsFile, options: [.atomic])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: Paths.settingsFile.path)
    }
}

// MARK: - Rosetta

nonisolated enum Rosetta {
    static var isInstalled: Bool {
        FileManager.default.fileExists(atPath: "/Library/Apple/usr/libexec/oah/libRosettaRuntime")
    }

    /// Chiede la password di amministratore tramite la finestra di sistema.
    static func install() async -> Bool {
        let script = "do shell script \"/usr/sbin/softwareupdate --install-rosetta --agree-to-license\" with administrator privileges"
        let status = try? await Shell.run(URL(filePath: "/usr/bin/osascript"), ["-e", script])
        return status == 0 && isInstalled
    }
}
