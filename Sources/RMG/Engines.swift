import Foundation

nonisolated enum Renderer: String, Codable, CaseIterable, Identifiable, Sendable {
    case d3dmetal, dxvk, dxmt, wined3d

    var id: String { rawValue }

    var title: String {
        switch self {
        case .d3dmetal: "D3DMetal"
        case .dxvk: "DXVK"
        case .dxmt: "DXMT"
        case .wined3d: "WineD3D"
        }
    }

    var summary: String {
        switch self {
        case .d3dmetal: String(localized: "Traduttore di Apple (GPTK) per DirectX 11 e 12: il migliore per i giochi recenti.")
        case .dxvk: String(localized: "DirectX 9–11 tramite Vulkan. Utile per i giochi vecchi e per gli installer D3D10.")
        case .dxmt: String(localized: "DirectX 10–11 direttamente su Metal. Alternativa sperimentale a D3DMetal.")
        case .wined3d: String(localized: "Lento ma compatibile con quasi tutto: ultima spiaggia.")
        }
    }

    /// Cartella dentro `renderer/` del motore che contiene le DLL di questo renderer.
    var folder: String? {
        switch self {
        case .d3dmetal: "d3dmetal"
        case .dxvk: "dxvk"
        case .dxmt: "dxmt"
        case .wined3d: nil
        }
    }
}

/// Contenuto di `engine.json`.
nonisolated struct EngineInfo: Codable, Hashable, Sendable {
    var name: String
    var wineVersion: String
    var d3dmetalVersion: String?
    var renderers: [Renderer]
    var source: String
    var importedAt: Date
}

/// Un motore in `~/Library/Application Support/RMG/Engines/<cartella>/`:
/// `wine/` (bin, lib, share), `Frameworks/` (dylib), `renderer/` (d3dmetal, dxvk, dxmt…), `Resources/vulkan/icd.d/`.
/// I JSON dei driver Vulkan puntano a `../../../Frameworks`: la struttura va tenuta identica a quella di Sikarugir.
nonisolated struct Engine: Identifiable, Hashable, Sendable {
    var folder: String
    var info: EngineInfo
    var id: String { folder }
    var url: URL { Paths.engines.appending(path: folder, directoryHint: .isDirectory) }

    var wine: URL { url.appending(path: "wine/bin/wine") }
    var wineserver: URL { url.appending(path: "wine/bin/wineserver") }
    var frameworks: URL { url.appending(path: "Frameworks", directoryHint: .isDirectory) }
    var renderers: URL { url.appending(path: "renderer", directoryHint: .isDirectory) }
    var d3dmetal: URL { renderers.appending(path: "d3dmetal", directoryHint: .isDirectory) }
    /// Copia di D3DMetal com'era prima del primo aggiornamento da GPTK.
    var d3dmetalBackup: URL { renderers.appending(path: "d3dmetal-originale", directoryHint: .isDirectory) }
    var hasD3DMetalBackup: Bool { Paths.exists(d3dmetalBackup) }
    var vulkanICD: URL {
        let icd = url.appending(path: "Resources/vulkan/icd.d", directoryHint: .isDirectory)
        let kosmic = icd.appending(path: "kosmickrisp_mesa_icd.json")
        return Paths.exists(kosmic) ? kosmic : icd.appending(path: "MoltenVK_icd.json")
    }
}

/// Un motore di Sikarugir trovato sul Mac: archivio con Wine + template con librerie e renderer.
nonisolated struct SikarugirSource: Identifiable, Hashable, Sendable {
    var archive: URL
    var template: URL
    var id: String { archive.path }
    var folder: String { archive.lastPathComponent.replacing(".tar.xz", with: "") }
}

@Observable
final class EngineStore {
    private(set) var engines: [Engine] = []
    private(set) var sources: [SikarugirSource] = []

    // Stato dell'import in corso
    private(set) var importing: SikarugirSource?
    private(set) var importStep = ""
    private(set) var importProgress = 0.0
    var importError: String?
    private var importTask: Task<Void, Never>?

    init() { reload() }

    func reload() {
        Paths.ensure(Paths.engines)
        let fm = FileManager.default
        let dirs = (try? fm.contentsOfDirectory(at: Paths.engines, includingPropertiesForKeys: nil)) ?? []
        engines = dirs.compactMap { dir in
            guard let data = try? Data(contentsOf: dir.appending(path: "engine.json")),
                  let info = try? Self.decoder.decode(EngineInfo.self, from: data) else { return nil }
            return Engine(folder: dir.lastPathComponent, info: info)
        }.sorted { $0.info.name < $1.info.name }
        sources = Self.findSikarugir()
    }

    /// Il motore indicato o, se manca, il primo disponibile: l'utente non sceglie il motore, RMG usa quello che c'è.
    func engine(_ folder: String?) -> Engine? {
        engines.first { $0.folder == folder } ?? engines.first
    }

    /// Primo avvio: se non c'è ancora un motore ma i componenti sono sul Mac, li importa da solo.
    func importIfNeeded(settings: AppSettings) {
        guard engines.isEmpty, importing == nil, let source = sources.first else { return }
        startImport(source, settings: settings)
    }

    func isImported(_ s: SikarugirSource) -> Bool {
        engines.contains { $0.folder == s.folder }
    }

    static func findSikarugir() -> [SikarugirSource] {
        let fm = FileManager.default
        let engineDir = Paths.sikarugir.appending(path: "Engines")
        let templateDir = Paths.sikarugir.appending(path: "Template")
        let templates = ((try? fm.contentsOfDirectory(at: templateDir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "app" }
            .sorted { $0.lastPathComponent.compare($1.lastPathComponent, options: .numeric) == .orderedAscending }
        guard let template = templates.last else { return [] }
        let archives = ((try? fm.contentsOfDirectory(at: engineDir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasSuffix(".tar.xz") }
        return archives.map { SikarugirSource(archive: $0, template: template) }
    }

    // MARK: Import

    func startImport(_ source: SikarugirSource, settings: AppSettings) {
        guard importTask == nil else { return }
        importing = source
        importError = nil
        importTask = Task {
            do {
                try await Self.performImport(source) { step, progress in
                    self.importStep = step
                    self.importProgress = progress
                }
                reload()
                if settings.defaultEngine == nil || engine(settings.defaultEngine) == nil {
                    settings.defaultEngine = source.folder
                }
            } catch is CancellationError {
                importError = nil
            } catch {
                importError = error.localizedDescription
            }
            importing = nil
            importTask = nil
        }
    }

    func cancelImport() { importTask?.cancel() }

    // MARK: Aggiornamento di D3DMetal da Game Porting Toolkit

    private(set) var updatingD3DMetal: String?   // cartella del motore in aggiornamento
    private(set) var d3dmetalStep = ""
    var d3dmetalMessage: String?

    /// Monta il DMG di GPTK, trova `redist/lib` (anche dentro il DMG annidato "Evaluation environment…"),
    /// salva una copia di D3DMetal com'è ora (solo la prima volta) e copia le librerie nuove nel motore.
    func updateD3DMetal(_ engine: Engine, from dmg: URL) {
        guard updatingD3DMetal == nil else { return }
        updatingD3DMetal = engine.folder
        d3dmetalMessage = nil
        Task {
            do {
                let version = try await Self.installGPTK(dmg, into: engine) { self.d3dmetalStep = $0 }
                try Self.writeD3DMetalVersion(engine)
                reload()
                d3dmetalMessage = String(localized: "D3DMetal aggiornato alla versione \(version). La versione precedente è salvata: puoi ripristinarla quando vuoi.")
            } catch {
                d3dmetalMessage = error.localizedDescription
            }
            updatingD3DMetal = nil
        }
    }

    /// Rimette la copia salvata. La versione aggiornata va nel Cestino (recuperabile).
    func restoreD3DMetal(_ engine: Engine) {
        let fm = FileManager.default
        do {
            guard engine.hasD3DMetalBackup else { throw RMGError.message(String(localized: "Non c'è una copia di D3DMetal da ripristinare.")) }
            if Paths.exists(engine.d3dmetal) { try fm.trashItem(at: engine.d3dmetal, resultingItemURL: nil) }
            try fm.moveItem(at: engine.d3dmetalBackup, to: engine.d3dmetal)
            try Self.writeD3DMetalVersion(engine)
            reload()
            d3dmetalMessage = String(localized: "Ho ripristinato D3DMetal \(Self.d3dmetalVersion(at: engine.d3dmetal) ?? ""). La versione aggiornata è nel Cestino.")
        } catch {
            d3dmetalMessage = error.localizedDescription
        }
    }

    static func d3dmetalVersion(at dir: URL) -> String? {
        let plist = dir.appending(path: "external/D3DMetal.framework/Resources/Info.plist")
        return NSDictionary(contentsOf: plist)?["CFBundleShortVersionString"] as? String
    }

    private static func writeD3DMetalVersion(_ engine: Engine) throws {
        var info = engine.info
        info.d3dmetalVersion = d3dmetalVersion(at: engine.d3dmetal)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        try enc.encode(info).write(to: engine.url.appending(path: "engine.json"), options: .atomic)
    }

    private static func installGPTK(_ dmg: URL, into engine: Engine, step: @escaping (String) -> Void) async throws -> String {
        var mounts: [URL] = []
        defer {
            for m in mounts.reversed() {
                let p = Process()
                p.executableURL = URL(filePath: "/usr/bin/hdiutil")
                p.arguments = ["detach", m.path]
                try? p.run()
                p.waitUntilExit()
            }
        }
        step(String(localized: "Monto \(dmg.lastPathComponent)…"))
        var lib: URL?
        var image: URL? = dmg
        // Al massimo due livelli: DMG di GPTK → DMG "Evaluation environment for Windows games".
        while lib == nil, let current = image {
            let mount = try await attach(current)
            mounts.append(mount)
            lib = findRedistLib(in: mount)
            image = lib == nil && mounts.count < 2 ? findDMG(in: mount) : nil
            if image != nil { step(String(localized: "Monto \(image!.lastPathComponent)…")) }
        }
        guard let lib, let version = d3dmetalVersion(at: lib) else {
            throw RMGError.message(String(localized: "In questo DMG non trovo redist/lib con D3DMetal.framework. Serve il DMG di Game Porting Toolkit di Apple."))
        }
        let ditto = URL(filePath: "/usr/bin/ditto")
        if !engine.hasD3DMetalBackup {
            step(String(localized: "Salvo una copia di D3DMetal \(d3dmetalVersion(at: engine.d3dmetal) ?? "")…"))
            let status = try await Shell.run(ditto, [engine.d3dmetal.path, engine.d3dmetalBackup.path])
            guard status == 0 else { throw RMGError.message(String(localized: "Non riesco a salvare la copia di D3DMetal (ditto, codice \(status)).")) }
        }
        step(String(localized: "Installo D3DMetal \(version)…"))
        let status = try await Shell.run(ditto, [lib.path, engine.d3dmetal.path])
        guard status == 0 else {
            throw RMGError.message(String(localized: "Copia non riuscita (ditto, codice \(status)). Usa «Ripristina» per tornare alla versione precedente."))
        }
        _ = try? await Shell.run(URL(filePath: "/usr/bin/xattr"), ["-dr", "com.apple.quarantine", engine.d3dmetal.path])
        return version
    }

    private static func attach(_ dmg: URL) async throws -> URL {
        let mount = FileManager.default.temporaryDirectory.appending(path: "rmg-gptk-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
        Paths.ensure(mount)
        let status = try await Shell.run(URL(filePath: "/usr/bin/hdiutil"),
                                         ["attach", dmg.path, "-readonly", "-nobrowse", "-noautoopen", "-mountpoint", mount.path])
        guard status == 0 else { throw RMGError.message(String(localized: "Non riesco a montare \(dmg.lastPathComponent) (hdiutil, codice \(status)).")) }
        return mount
    }

    /// La cartella che contiene `external/D3DMetal.framework` (in GPTK è `redist/lib`).
    private static func findRedistLib(in root: URL) -> URL? {
        let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil, options: [.skipsPackageDescendants])
        while let url = e?.nextObject() as? URL {
            if e!.level > 5 { e!.skipDescendants(); continue }
            if url.lastPathComponent == "D3DMetal.framework", url.deletingLastPathComponent().lastPathComponent == "external" {
                return url.deletingLastPathComponent().deletingLastPathComponent()
            }
        }
        return nil
    }

    private static func findDMG(in root: URL) -> URL? {
        let items = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        return items.first { $0.pathExtension.lowercased() == "dmg" }
    }

    /// Copia (non collega) il motore: così RMG continua a funzionare anche se Sikarugir viene disinstallato.
    private static func performImport(_ s: SikarugirSource,
                                      progress: @escaping (String, Double) -> Void) async throws {
        let fm = FileManager.default
        let final = Paths.engines.appending(path: s.folder, directoryHint: .isDirectory)
        if Paths.exists(final) { throw RMGError.message(String(localized: "I componenti Windows sono già pronti.")) }
        // Cartella temporanea creata da RMG: si può rimuovere se l'import fallisce.
        let tmp = Paths.engines.appending(path: ".import-\(s.folder)", directoryHint: .isDirectory)
        try? fm.removeItem(at: tmp)
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)

        do {
            let contents = s.template.appending(path: "Contents")
            let ditto = URL(filePath: "/usr/bin/ditto")

            progress(String(localized: "Preparo Windows…"), 0.05)
            try await check(Shell.run(URL(filePath: "/usr/bin/tar"), ["-xJf", s.archive.path, "-C", tmp.path]), String(localized: "estrazione dei componenti"))
            try fm.moveItem(at: tmp.appending(path: "wswine.bundle"), to: tmp.appending(path: "wine"))

            progress(String(localized: "Copio le librerie…"), 0.55)
            try await check(Shell.run(ditto, [contents.appending(path: "Frameworks").path, tmp.appending(path: "Frameworks").path]), String(localized: "copia di Frameworks"))

            progress(String(localized: "Copio la grafica (D3DMetal, DXVK)…"), 0.75)
            try await check(Shell.run(ditto, [contents.appending(path: "SharedSupport/renderer").path, tmp.appending(path: "renderer").path]), "copia dei renderer")

            progress(String(localized: "Copio i driver grafici…"), 0.9)
            try await check(Shell.run(ditto, [contents.appending(path: "Resources/vulkan").path, tmp.appending(path: "Resources/vulkan").path]), String(localized: "copia di Vulkan"))

            progress(String(localized: "Verifico…"), 0.95)
            _ = try? await Shell.run(URL(filePath: "/usr/bin/xattr"), ["-dr", "com.apple.quarantine", tmp.path])
            guard Paths.exists(tmp.appending(path: "wine/bin/wine")), Paths.exists(tmp.appending(path: "wine/bin/wineserver")) else {
                throw RMGError.message(String(localized: "L'archivio dei componenti è incompleto."))
            }
            let info = describe(tmp, source: s.archive.path)
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            enc.dateEncodingStrategy = .iso8601
            try enc.encode(info).write(to: tmp.appending(path: "engine.json"))
            try fm.moveItem(at: tmp, to: final)
            progress(String(localized: "Fatto"), 1)
        } catch {
            try? fm.removeItem(at: tmp)
            throw error
        }
    }

    private static func check(_ status: Int32, _ what: String) throws {
        try Task.checkCancellation()
        if status != 0 { throw RMGError.message(String(localized: "Errore durante \(what) (codice \(status)).")) }
    }

    /// Legge versioni e renderer disponibili da una cartella motore.
    private static func describe(_ dir: URL, source: String) -> EngineInfo {
        let raw = (try? String(contentsOf: dir.appending(path: "wine/version"), encoding: .utf8)) ?? ""
        // "wine sikarugir 11.0 (revision 1)" → "Wine Sikarugir 11.0 (rev. 1)"
        var name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacing("(revision ", with: "(rev. ")
            .split(separator: " ").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
        if name.isEmpty { name = dir.lastPathComponent }
        let version = raw.firstMatch(of: /\d+\.\d+/).map { String($0.output) } ?? "?"

        let plist = dir.appending(path: "renderer/d3dmetal/external/D3DMetal.framework/Resources/Info.plist")
        let d3dm = (NSDictionary(contentsOf: plist)?["CFBundleShortVersionString"] as? String)

        let renderers = Renderer.allCases.filter { r in
            guard let f = r.folder else { return true }
            return Paths.exists(dir.appending(path: "renderer/\(f)/wine"))
        }
        return EngineInfo(name: name, wineVersion: version, d3dmetalVersion: d3dm, renderers: renderers,
                          source: source, importedAt: .now)
    }

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
