import Foundation

/// Regole generiche, valide per qualsiasi programma Windows: nessun caso speciale per singoli giochi.
/// I consigli per configurare un gioco stanno nella Guida (`Resources/Guida.md`).

/// Come eseguire un file scelto dall'utente.
nonisolated struct RunPlan: Sendable {
    var settings: RunSettings
    var isInstaller: Bool
    var note: String?
}

nonisolated enum Compatibility {
    /// Renderer per gli installer: molti usano Direct3D 9 o 10, che D3DMetal non supporta.
    static let installRenderer: Renderer = .dxvk

    /// Un setup? Lo dicono l'estensione .msi o il nome ("setup", "install", "installer").
    static func looksLikeInstaller(_ url: URL) -> Bool {
        let name = url.deletingPathExtension().lastPathComponent.lowercased()
        return url.pathExtension.lowercased() == "msi" || name.contains("setup") || name.contains("install")
    }

    /// Gli installer girano con DXVK. La bottiglia non viene modificata: finita l'installazione,
    /// tutto torna al renderer della bottiglia.
    static func plan(for url: URL, base: RunSettings, forceInstaller: Bool = false) -> RunPlan {
        guard forceInstaller || looksLikeInstaller(url) else {
            return RunPlan(settings: base, isInstaller: false, note: nil)
        }
        var s = base
        var note: String?
        if s.renderer == .d3dmetal {
            s.renderer = installRenderer
            s.metalFX = false
            note = String(localized: "Installazione con \(s.renderer.title): molti installer usano Direct3D 10, che D3DMetal non supporta. Finita l'installazione il container torna a D3DMetal.")
        }
        return RunPlan(settings: s, isInstaller: true, note: note)
    }

    // MARK: Anti-cheat

    /// Un anti-cheat riconosciuto dai suoi componenti (file o cartelle), non dal nome del gioco.
    struct AntiCheat: Sendable {
        var name: String
        var markers: [String]   // nomi di file o cartelle, minuscoli
        /// A livello kernel: non può funzionare su Mac. Gli altri bloccano di solito solo l'online.
        var kernel: Bool
        /// Gioco di Steam che RMG avvia senza l'anti-cheat (vedi `SteamGames.unprotectedGame`).
        var skipped = false

        var message: String {
            if skipped {
                return String(localized: "Contiene \(name), che su Mac non funziona: RMG prova ad avviare il gioco senza (solo offline). Alcuni giochi però lo pretendono e, invece di partire, riaprono l'anti-cheat con un errore.")
            }
            return kernel
                ? String(localized: "Contiene \(name), un anti-cheat a livello kernel: il gioco non può funzionare su Mac.")
                : String(localized: "Contiene \(name): l'online di solito è bloccato, il gioco in single player funziona se l'anti-cheat si può disattivare (vedi la Guida).")
        }
    }

    static let antiCheats: [AntiCheat] = [
        AntiCheat(name: "Riot Vanguard", markers: ["vgc.exe", "vgk.sys", "riot vanguard"], kernel: true),
        AntiCheat(name: "Ricochet", markers: ["randgrid.sys"], kernel: true),
        AntiCheat(name: "EA Javelin", markers: ["eaanticheat.gameservice.exe", "eaanticheat.installer.exe", "eaanticheat"], kernel: true),
        AntiCheat(name: "FACEIT", markers: ["faceit.sys", "faceitclient.exe"], kernel: true),
        AntiCheat(name: "nProtect GameGuard", markers: ["gameguard"], kernel: true),
        AntiCheat(name: "XIGNCODE3", markers: ["xigncode", "xigncode3"], kernel: true),
        AntiCheat(name: "BattlEye", markers: ["battleye", "beservice.exe", "beservice_x64.exe"], kernel: false),
        AntiCheat(name: "Easy Anti-Cheat", markers: ["easyanticheat", "easyanticheat_eos", "start_protected_game.exe"], kernel: false),
    ]

    static func antiCheat(named name: String) -> AntiCheat? {
        let n = name.lowercased()
        return antiCheats.first { $0.markers.contains(n) }
    }

    /// Cerca i componenti di un anti-cheat nella cartella (fino a due livelli). I kernel hanno la precedenza.
    static func antiCheat(inFolder folder: URL) -> AntiCheat? {
        let fm = FileManager.default
        var found: [AntiCheat] = []
        var level: [URL] = [folder]
        for _ in 0..<2 {
            var next: [URL] = []
            for dir in level {
                for item in (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey])) ?? [] {
                    if let ac = antiCheat(named: item.lastPathComponent) { found.append(ac) }
                    if (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true, next.count < 200 { next.append(item) }
                }
            }
            level = next
        }
        return found.first { $0.kernel } ?? found.first
    }
}

// MARK: - Setup conservati (per "Reinstalla")

/// Copia dei setup eseguiti in una bottiglia, in `Installers/<id bottiglia>/`: servono a reinstallare
/// un launcher che si è rotto dopo un aggiornamento. I setup molto grandi (giochi interi) non vengono copiati.
nonisolated enum KeptSetups {
    static let maxSize: Int64 = 2_000_000_000

    static func dir(for bottle: Bottle) -> URL {
        Paths.installers.appending(path: bottle.id.uuidString, directoryHint: .isDirectory)
    }

    static func list(for bottle: Bottle) -> [URL] {
        let items = (try? FileManager.default.contentsOfDirectory(at: dir(for: bottle), includingPropertiesForKeys: nil)) ?? []
        return items.filter { !$0.lastPathComponent.hasPrefix(".") }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Copia il setup (sostituisce una copia precedente con lo stesso nome, fatta da RMG).
    /// Fuori dal main thread: un setup può pesare fino a 2 GB e l'interfaccia non deve bloccarsi.
    @concurrent
    static func keep(_ url: URL, in folder: URL) async {
        guard url.deletingLastPathComponent().standardizedFileURL != folder.standardizedFileURL,
              let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, Int64(size) < maxSize else { return }
        Paths.ensure(folder)
        let dest = folder.appending(path: url.lastPathComponent)
        let tmp = folder.appending(path: ".\(url.lastPathComponent).tmp")
        try? FileManager.default.removeItem(at: tmp)
        guard (try? FileManager.default.copyItem(at: url, to: tmp)) != nil else { return }
        if Paths.exists(dest) {
            _ = try? FileManager.default.replaceItemAt(dest, withItemAt: tmp)
        } else {
            try? FileManager.default.moveItem(at: tmp, to: dest)
        }
    }
}
