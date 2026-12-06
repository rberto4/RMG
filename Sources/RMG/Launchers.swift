import Foundation
import SwiftUI

// MARK: - Catalogo

/// Un launcher di giochi (Steam, Epic…) che RMG sa installare da solo: setup ufficiale, programma da avviare
/// e grafica per il launcher. Sono profili dei launcher, non dei giochi: i giochi seguono le regole generiche.
nonisolated struct Launcher: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let summary: String
    /// Sito del launcher, da mostrare all'utente.
    let site: String
    /// Setup ufficiale, scaricato solo via HTTPS.
    let installerURL: URL
    let installerName: String
    /// Server da cui può arrivare il setup (dopo i redirect): nome esatto oppure «.dominio».
    let trustedHosts: [String]
    /// Dove finisce il programma dentro il C:, il più probabile per primo. `*` = qualsiasi cartella
    /// (utente di Windows, numero di versione…); con più cartelle vince la più recente.
    let programs: [String]
    var arguments: [String] = []
    /// Variabili d'ambiente solo per il launcher (non per i giochi aggiunti alla libreria).
    var environment: [String: String] = [:]
    /// Grafica con cui gira il launcher; nil = quella del container (che resta D3DMetal per i giochi).
    var renderer: Renderer?
    let monogram: String
    let colors: [UInt32]
    var ink: UInt32 = 0xFFFFFF

    /// Il server finale appartiene al launcher.
    func trusts(_ host: String?) -> Bool {
        guard let host = host?.lowercased() else { return false }
        return trustedHosts.contains { $0.hasPrefix(".") ? host.hasSuffix($0) || host == String($0.dropFirst()) : host == $0 }
    }
}

nonisolated enum Launchers {
    /// I launcher con l'interfaccia web (Chromium) spesso usano Direct3D 10, che D3DMetal non ha: girano con DXVK.
    /// Steam funziona anche con D3DMetal, così i giochi avviati da Steam usano la grafica migliore.
    static let all: [Launcher] = [
        Launcher(id: "steam", name: "Steam", summary: String(localized: "Il negozio di Valve, con la libreria più grande."), site: "steampowered.com",
                 installerURL: URL(string: "https://cdn.cloudflare.steamstatic.com/client/installer/SteamSetup.exe")!,
                 installerName: "SteamSetup.exe", trustedHosts: [".steamstatic.com", ".steampowered.com"],
                 programs: ["Program Files (x86)/Steam/steam.exe"],
                 monogram: "S", colors: [0x2A475E, 0x171A21], ink: 0x66C0F4),
        Launcher(id: "epic", name: "Epic Games", summary: String(localized: "Epic Games Store e i giochi gratis ogni settimana."), site: "epicgames.com",
                 installerURL: URL(string: "https://launcher-public-service-prod06.ol.epicgames.com/launcher/api/installer/download/EpicGamesLauncherInstaller.msi")!,
                 installerName: "EpicGamesLauncherInstaller.msi", trustedHosts: [".epicgames.com", "epicgames-download1.akamaized.net"],
                 programs: ["Program Files (x86)/Epic Games/Launcher/Portal/Binaries/Win64/EpicGamesLauncher.exe",
                            "Program Files/Epic Games/Launcher/Portal/Binaries/Win64/EpicGamesLauncher.exe",
                            "Program Files/Epic Games/Launcher/Engine/Binaries/Win64/EpicGamesLauncher.exe",
                            "Program Files (x86)/Epic Games/Launcher/Portal/Binaries/Win32/EpicGamesLauncher.exe"],
                 arguments: ["-SkipBuildPatchPrereq"], renderer: .dxvk,
                 monogram: "EPIC", colors: [0x3C3C3C, 0x121212]),
        Launcher(id: "gog", name: "GOG Galaxy", summary: String(localized: "Giochi senza DRM, anche i grandi classici."), site: "gog.com",
                 installerURL: URL(string: "https://webinstallers.gog-statics.com/download/GOG_Galaxy_2.0.exe")!,
                 installerName: "GOG_Galaxy_2.0.exe", trustedHosts: [".gog-statics.com", ".gog.com"],
                 programs: ["Program Files (x86)/GOG Galaxy/GalaxyClient.exe", "Program Files/GOG Galaxy/GalaxyClient.exe"],
                 renderer: .dxvk, monogram: "GOG", colors: [0xA045C2, 0x5A1D78]),
        Launcher(id: "ea", name: "EA app", summary: String(localized: "Il launcher di Electronic Arts, al posto di Origin."), site: "ea.com",
                 installerURL: URL(string: "https://origin-a.akamaihd.net/EA-Desktop-Client-Download/installer-releases/EAappInstaller.exe")!,
                 installerName: "EAappInstaller.exe", trustedHosts: ["origin-a.akamaihd.net", ".ea.com"],
                 programs: ["Program Files/Electronic Arts/EA Desktop/EA Desktop/EALauncher.exe",
                            "Program Files/Electronic Arts/EA Desktop/*/EA Desktop/EALauncher.exe",
                            "Program Files/Electronic Arts/EA Desktop/*/EA Desktop/EADesktop.exe",
                            "Program Files/Electronic Arts/EA Desktop/EA Desktop/EADesktop.exe"],
                 // L'interfaccia (Qt WebEngine, cioè Chromium) con l'accelerazione grafica manda in crash winemetal.
                 environment: ["QTWEBENGINE_CHROMIUM_FLAGS": "--disable-gpu --disable-gpu-compositing"],
                 renderer: .dxvk, monogram: "EA", colors: [0xFF5A4E, 0xC8102E]),
        Launcher(id: "ubisoft", name: "Ubisoft Connect", summary: String(localized: "I giochi Ubisoft e i loro salvataggi online."), site: "ubisoft.com",
                 installerURL: URL(string: "https://static3.cdn.ubi.com/orbit/launcher_installer/UbisoftConnectInstaller.exe")!,
                 installerName: "UbisoftConnectInstaller.exe", trustedHosts: [".ubi.com", ".ubisoft.com"],
                 programs: ["Program Files (x86)/Ubisoft/Ubisoft Game Launcher/UbisoftConnect.exe",
                            "Program Files (x86)/Ubisoft/Ubisoft Game Launcher/upc.exe"],
                 renderer: .dxvk, monogram: "U", colors: [0x2E8BFF, 0x0040B8]),
        Launcher(id: "battlenet", name: "Battle.net", summary: String(localized: "Blizzard e Activision: Diablo, Overwatch, Call of Duty."), site: "battle.net",
                 installerURL: URL(string: "https://downloader.battle.net/download/getInstallerForGame?os=win&gameProgram=BATTLENET_APP&version=Live")!,
                 installerName: "Battle.net-Setup.exe", trustedHosts: [".battle.net", ".blizzard.com"],
                 programs: ["Program Files (x86)/Battle.net/Battle.net Launcher.exe", "Program Files (x86)/Battle.net/Battle.net.exe"],
                 renderer: .dxvk, monogram: "B", colors: [0x27A6FF, 0x0A4FB0]),
        Launcher(id: "rockstar", name: "Rockstar Games", summary: String(localized: "Il launcher di Rockstar e i suoi giochi."), site: "rockstargames.com",
                 installerURL: URL(string: "https://gamedownloads.rockstargames.com/public/installer/Rockstar-Games-Launcher.exe")!,
                 installerName: "Rockstar-Games-Launcher.exe", trustedHosts: [".rockstargames.com"],
                 programs: ["Program Files/Rockstar Games/Launcher/Launcher.exe"],
                 renderer: .dxvk, monogram: "R★", colors: [0xFFC531, 0xE58A00], ink: 0x111111),
        Launcher(id: "amazon", name: "Amazon Games", summary: String(localized: "I giochi inclusi in Prime Gaming."), site: "amazongames.com",
                 installerURL: URL(string: "https://download.amazongames.com/AmazonGamesSetup.exe")!,
                 installerName: "AmazonGamesSetup.exe", trustedHosts: [".amazongames.com"],
                 programs: ["users/*/AppData/Local/Amazon Games/App/Amazon Games.exe"],
                 renderer: .dxvk, monogram: "a", colors: [0x34475C, 0x131A22], ink: 0xFF9900),
    ]

    static func launcher(_ id: String?) -> Launcher? { all.first { $0.id == id } }

    /// Il programma del launcher nel container, se è installato. Solo controlli di esistenza: è veloce.
    static func program(of launcher: Launcher, in bottle: Bottle) -> URL? {
        for rel in launcher.programs {
            for url in expand(rel, in: bottle.driveC) where Paths.exists(url) { return url }
        }
        return nil
    }

    /// Il launcher installato nel container: quello scelto alla creazione, altrimenti il primo che trovo.
    static func installed(in bottle: Bottle) -> InstalledLauncher? {
        let candidates = launcher(bottle.file.launcher).map { [$0] } ?? all
        for l in candidates {
            if let url = program(of: l, in: bottle) { return InstalledLauncher(launcher: l, program: url) }
        }
        return nil
    }

    /// Espande i `*` del percorso con le cartelle che esistono davvero (le più recenti per prime).
    private static func expand(_ rel: String, in driveC: URL) -> [URL] {
        var bases = [driveC]
        for part in rel.split(separator: "/").map(String.init) {
            guard part == "*" else {
                bases = bases.map { $0.appending(path: part) }
                continue
            }
            bases = bases.flatMap { dir -> [URL] in
                let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
                return names.filter { $0 != "Public" && !$0.hasPrefix(".") }
                    .sorted { $0.localizedStandardCompare($1) == .orderedDescending }
                    .map { dir.appending(path: $0, directoryHint: .isDirectory) }
            }
        }
        return bases
    }
}

nonisolated struct InstalledLauncher: Hashable, Sendable {
    let launcher: Launcher
    let program: URL
}

// MARK: - Download del setup

/// Scarica il setup ufficiale di un launcher. Solo HTTPS, solo dai server del launcher, solo programmi Windows veri.
nonisolated enum InstallerDownload {
    static let maxBytes: Int64 = 1_500_000_000

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 3 * 60 * 60
        config.httpAdditionalHeaders = ["User-Agent": "RMG"]
        return URLSession(configuration: config)
    }()

    private final class TaskBox: @unchecked Sendable {
        var task: URLSessionDownloadTask?
    }

    /// Scarica in `folder/installerName` (sostituisce una copia precedente solo a download verificato).
    /// `progress` riceve byte scaricati e totali (0 se il server non lo dice).
    @concurrent
    static func fetch(_ launcher: Launcher, to folder: URL,
                      progress: @escaping @Sendable (Int64, Int64) -> Void) async throws -> URL {
        Paths.ensure(folder)
        let dest = folder.appending(path: launcher.installerName)
        let box = TaskBox()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<URL, Error>) in
                let task = session.downloadTask(with: launcher.installerURL) { tmp, response, error in
                    do {
                        if let error { throw error }
                        guard let tmp, let http = response as? HTTPURLResponse else { throw RMGError.message(String(localized: "Download non riuscito.")) }
                        guard (200..<300).contains(http.statusCode) else {
                            throw RMGError.message(String(localized: "Il sito di \(launcher.name) ha risposto con l'errore \(http.statusCode). Riprova più tardi."))
                        }
                        guard let final = http.url, final.scheme == "https", launcher.trusts(final.host) else {
                            throw RMGError.message(String(localized: "Il setup arriva da un indirizzo che non è di \(launcher.name): l'ho scartato."))
                        }
                        try verify(tmp, launcher: launcher)
                        let staged = folder.appending(path: ".\(launcher.installerName).download")
                        try? FileManager.default.removeItem(at: staged)
                        try FileManager.default.moveItem(at: tmp, to: staged)
                        if Paths.exists(dest) {
                            _ = try FileManager.default.replaceItemAt(dest, withItemAt: staged)
                        } else {
                            try FileManager.default.moveItem(at: staged, to: dest)
                        }
                        cont.resume(returning: dest)
                    } catch {
                        cont.resume(throwing: (error as? URLError)?.code == .cancelled ? CancellationError() : error)
                    }
                }
                box.task = task
                task.resume()
                Task {
                    while task.state == .running {
                        let expected = task.countOfBytesExpectedToReceive
                        if expected > maxBytes { task.cancel() }
                        progress(task.countOfBytesReceived, max(expected, 0))
                        try? await Task.sleep(for: .milliseconds(250))
                    }
                }
            }
        } onCancel: {
            box.task?.cancel()
        }
    }

    /// Deve essere un eseguibile Windows («MZ») o un pacchetto MSI, di dimensione ragionevole.
    private static func verify(_ url: URL, launcher: Launcher) throws {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        guard size > 0, size <= maxBytes else { throw RMGError.message(String(localized: "Il setup di \(launcher.name) ha una dimensione inattesa: l'ho scartato.")) }
        let h = try FileHandle(forReadingFrom: url)
        defer { try? h.close() }
        let head = [UInt8](try h.read(upToCount: 4) ?? Data())
        let isExe = head.starts(with: [0x4D, 0x5A])
        let isMSI = head.starts(with: [0xD0, 0xCF, 0x11, 0xE0])
        guard launcher.installerName.lowercased().hasSuffix(".msi") ? isMSI : isExe else {
            throw RMGError.message(String(localized: "Il file scaricato non è un setup di Windows: l'ho scartato."))
        }
    }
}

// MARK: - Installazione guidata

/// Crea il container (se serve), scarica il setup ufficiale, lo avvia e aspetta che il launcher sia installato.
@Observable
final class LauncherInstall {
    enum Phase: Equatable {
        case idle, creating, downloading, installing, done, notFound
        case failed(String)
    }

    private(set) var phase = Phase.idle
    private(set) var received: Int64 = 0
    private(set) var total: Int64 = 0
    private(set) var bottle: Bottle?
    private(set) var launcher: Launcher?
    private var task: Task<Void, Never>?

    var isWorking: Bool { [.creating, .downloading, .installing].contains(phase) }

    /// Nuovo container per il launcher, poi installazione.
    func start(_ launcher: Launcher, name: String, windows: WindowsVersion, place: ContainerPlace?, engine: Engine,
               settings: AppSettings, bottles: BottleStore, runner: WineRunner) {
        self.launcher = launcher
        phase = .creating
        bottles.create(name: name, engine: engine, windows: windows, settings: settings, runner: runner,
                       in: place, launcher: launcher.id) { [weak self] created in
            guard let self else { return }
            guard let created else {
                self.phase = .failed(bottles.createError ?? String(localized: "Creazione annullata."))
                return
            }
            self.install(launcher, into: created, engine: engine, settings: settings, bottles: bottles, runner: runner)
        }
    }

    /// Installa il launcher in un container che esiste già.
    func install(_ launcher: Launcher, into bottle: Bottle, engine: Engine,
                 settings: AppSettings, bottles: BottleStore, runner: WineRunner) {
        self.launcher = launcher
        self.bottle = bottle
        task?.cancel()
        task = Task {
            do {
                if bottle.file.launcher != launcher.id, var b = bottles.bottle(bottle.id) {
                    b.file.launcher = launcher.id
                    bottles.save(b)
                }
                phase = .downloading
                received = 0; total = 0
                let setup = try await InstallerDownload.fetch(launcher, to: KeptSetups.dir(for: bottle)) { got, all in
                    Task { @MainActor in self.received = got; self.total = all }
                }
                try Task.checkCancellation()

                phase = .installing
                let session = try await runner.startFile(setup, in: bottle, engine: engine, forceInstaller: true).session
                // Il setup è finito quando il suo processo esce; alcuni lasciano partire il launcher: va bene così.
                while runner.sessions.first(where: { $0.id == session.id })?.ended == nil {
                    try await Task.sleep(for: .seconds(1))
                }
                // Qualche setup scrive gli ultimi file subito dopo: aspetto ancora un po' prima di arrendermi.
                for _ in 0..<15 where Launchers.program(of: launcher, in: bottle) == nil {
                    try await Task.sleep(for: .seconds(1))
                }
                bottles.refreshLaunchers()
                phase = Launchers.program(of: launcher, in: bottle) == nil ? .notFound : .done
            } catch is CancellationError {
                phase = .idle
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    /// Ricontrolla dopo che l'utente ha finito un'installazione lunga.
    func recheck(bottles: BottleStore) {
        guard let launcher, let bottle else { return }
        bottles.refreshLaunchers()
        phase = Launchers.program(of: launcher, in: bottle) == nil ? .notFound : .done
    }

    func cancel(bottles: BottleStore) {
        if phase == .creating { bottles.cancelCreate() }
        task?.cancel()
    }
}

extension WineRunner {
    /// Avvia il launcher del container con la sua grafica e i suoi argomenti.
    func startLauncher(_ installed: InstalledLauncher, in bottle: Bottle, engine: Engine) async throws {
        var s = bottle.file.settings
        // Le variabili del container (scelte dall'utente) hanno la precedenza su quelle del profilo.
        s.env = installed.launcher.environment.merging(s.env) { _, user in user }
        if let r = installed.launcher.renderer, engine.info.renderers.contains(r) {
            s.renderer = r
            if r != .d3dmetal { s.metalFX = false }
        }
        try await launch([installed.program.path] + installed.launcher.arguments, title: installed.launcher.name,
                         in: bottle, engine: engine, settings: s, cwd: installed.program.deletingLastPathComponent())
    }
}

// MARK: - Icone

/// Icone originali dei launcher, lette dal loro .exe appena sono installati in un container.
/// Restano in `Cache/Launchers/<id>.png`, così si vedono anche nei container dove il launcher non c'è.
/// Non sono nel repository: sono marchi dei rispettivi proprietari.
@Observable
final class LauncherArt {
    static let shared = LauncherArt()
    static let dir = LibraryStore.cacheDir.appending(path: "Launchers", directoryHint: .isDirectory)

    private(set) var images: [String: NSImage] = [:]
    @ObservationIgnored private var tried: Set<String> = []

    private init() {
        for l in Launchers.all {
            if let img = NSImage(contentsOf: Self.dir.appending(path: "\(l.id).png")) { images[l.id] = img }
        }
    }

    /// Prende l'icona dal programma installato, se non l'ho già. La lettura avviene fuori dal thread principale.
    func learn(from installed: InstalledLauncher) {
        let id = installed.launcher.id
        guard images[id] == nil, tried.insert(id).inserted else { return }
        let program = installed.program
        Task {
            guard let png = await Self.extract(program), let img = NSImage(data: png) else { return }
            Paths.ensure(Self.dir)
            try? png.write(to: Self.dir.appending(path: "\(id).png"), options: .atomic)
            images[id] = img
        }
    }

    @concurrent
    private static func extract(_ program: URL) async -> Data? { ExeIcon.png(from: program) }
}

/// Icona di un launcher: quella originale se l'ho già letta dal suo programma,
/// altrimenti un riquadro con i colori del marchio e la sigla.
struct LauncherIcon: View {
    let launcher: Launcher
    var size: CGFloat = 44

    var body: some View {
        if let image = LauncherArt.shared.images[launcher.id] {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.3), radius: size * 0.08, y: size * 0.04)
                .accessibilityHidden(true)
        } else {
            monogram
        }
    }

    private var monogram: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
        return shape
            .fill(LinearGradient(colors: launcher.colors.map { Color(hex: $0) }, startPoint: .top, endPoint: .bottom))
            .overlay {
                Text(launcher.monogram)
                    .font(.system(size: size * scale, weight: .heavy, design: .rounded))
                    .tracking(launcher.monogram.count > 2 ? -0.5 : 0)
                    .foregroundStyle(Color(hex: launcher.ink))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .padding(.horizontal, size * 0.08)
            }
            .overlay {
                shape.fill(LinearGradient(colors: [.white.opacity(0.18), .clear], startPoint: .top, endPoint: .center))
            }
            .overlay { shape.strokeBorder(.white.opacity(0.22), lineWidth: 1) }
            .frame(width: size, height: size)
            .shadow(color: Color(hex: launcher.colors.last ?? 0).opacity(0.35), radius: size * 0.15, y: size * 0.06)
            .accessibilityHidden(true)
    }

    private var scale: CGFloat {
        switch launcher.monogram.count {
        case 1: 0.52
        case 2: 0.38
        case 3: 0.32
        default: 0.25
        }
    }
}

/// Icona di un container: quella del suo launcher, se ne ha uno, altrimenti la scatola viola.
struct ContainerIcon: View {
    let bottle: Bottle
    var size: CGFloat = 44

    var body: some View {
        if let l = bottle.launcher?.launcher ?? Launchers.launcher(bottle.file.launcher) {
            LauncherIcon(launcher: l, size: size)
        } else {
            GlyphTile(systemImage: "shippingbox.fill", size: size)
        }
    }
}

extension Color {
    nonisolated init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

// MARK: - Avanzamento dell'installazione guidata

/// Passi dell'installazione guidata, usati dal foglio «Nuovo container» e dalla presentazione iniziale.
struct LauncherInstallProgress: View {
    let install: LauncherInstall
    var onPickProgram: (() -> Void)?
    @Environment(BottleStore.self) private var bottles

    var body: some View {
        let name = install.launcher?.name ?? String(localized: "il launcher")
        VStack(alignment: .leading, spacing: 14) {
            step(.creating, String(localized: "Preparo il container"), bottles.createStep.isEmpty ? nil : bottles.createStep)
            step(.downloading, String(localized: "Scarico \(name) dal sito ufficiale"), downloadDetail)
            step(.installing, "Installo \(name)", String(localized: "Segui la finestra di installazione: quando finisce, torno qui da solo."))
            switch install.phase {
            case .notFound:
                VStack(alignment: .leading, spacing: 10) {
                    Label("Il setup si è chiuso, ma non trovo ancora \(name).", systemImage: "questionmark.circle")
                        .font(.callout.weight(.medium))
                    Text("Se l'installazione continua in un'altra finestra, aspetta che finisca e premi «Controlla di nuovo».")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("Controlla di nuovo") { install.recheck(bottles: bottles) }.buttonStyle(.soft)
                        if let onPickProgram { Button("Scegli il programma…", action: onPickProgram).buttonStyle(.soft) }
                    }
                }
                .padding(.top, 4)
            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            default:
                EmptyView()
            }
        }
        .animation(.smooth, value: install.phase)
    }

    private var downloadDetail: String? {
        guard install.phase == .downloading, install.received > 0 else { return nil }
        return install.total > 0 ? String(localized: "\(Paths.bytes(install.received)) di \(Paths.bytes(install.total))") : Paths.bytes(install.received)
    }

    private func rank(_ p: LauncherInstall.Phase) -> Int {
        switch p {
        case .idle: 0
        case .creating: 1
        case .downloading: 2
        case .installing: 3
        case .done, .notFound: 4
        case .failed: -1
        }
    }

    @ViewBuilder private func step(_ p: LauncherInstall.Phase, _ title: String, _ detail: String?) -> some View {
        let current = rank(install.phase)
        let mine = rank(p)
        let active = install.phase == p
        let done = current > mine
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                if done {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                } else if active {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "circle").foregroundStyle(.tertiary)
                }
            }
            .font(.title3)
            .frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.body.weight(active ? .semibold : .regular))
                    .foregroundStyle(done || active ? .primary : .secondary)
                if active, p == .downloading, install.total > 0 {
                    ProgressView(value: Double(install.received), total: Double(install.total)).progressViewStyle(.linear)
                }
                if active, let detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Giochi di Steam

/// I giochi della libreria di Steam partono solo tramite Steam: avviati direttamente chiedono a Steam di riavviarli
/// e si chiudono subito (codice 1). Regola generale: un eseguibile in `steamapps/common/<cartella>` di un container
/// con Steam si avvia con `steam.exe -applaunch <appid>`, con l'appid letto dall'`appmanifest` di quella cartella.
nonisolated enum SteamGames {
    struct Launch: Hashable, Sendable {
        let appID: String
        let steamExe: URL
        /// Cartella del gioco (`steamapps/common/<cartella>`): RMG lo considera aperto finché gira qualcosa da lì.
        let installDir: URL
    }

    static func launch(for exe: URL, in bottle: Bottle) -> Launch? {
        let parts = exe.standardizedFileURL.pathComponents
        guard let i = parts.indices.dropLast(2).last(where: {
            parts[$0].lowercased() == "steamapps" && parts[$0 + 1].lowercased() == "common"
        }) else { return nil }
        let steamapps = URL(filePath: NSString.path(withComponents: Array(parts[...i])), directoryHint: .isDirectory)
        let folder = parts[i + 2]
        guard let appID = appID(installedIn: folder, steamapps: steamapps), let steamExe = steamExe(in: bottle, near: steamapps)
        else { return nil }
        return Launch(appID: appID, steamExe: steamExe,
                      installDir: steamapps.appending(path: "common/\(folder)", directoryHint: .isDirectory))
    }

    /// Giochi con Easy Anti-Cheat: Steam avvia il programma dell'anti-cheat, che su Mac non funziona e blocca il gioco.
    /// Il gioco vero è indicato in `EasyAntiCheat/Settings.json` («executable»): RMG avvia quello, con Steam aperto,
    /// se è stato scelto lui o un programma nella cartella principale del gioco (dove sta l'avvio dell'anti-cheat).
    static func unprotectedGame(for exe: URL, launch: Launch) -> URL? {
        guard let real = antiCheatExecutable(in: launch.installDir) else { return nil }
        let chosen = exe.standardizedFileURL
        let sameFile = chosen.path.caseInsensitiveCompare(real.path) == .orderedSame
        let inRoot = chosen.deletingLastPathComponent().path.caseInsensitiveCompare(launch.installDir.standardizedFileURL.path) == .orderedSame
        return sameFile || inRoot ? real : nil
    }

    /// Il programma del gioco protetto da Easy Anti-Cheat, se esiste.
    static func antiCheatExecutable(in installDir: URL) -> URL? {
        guard let eac = child(installDir, "EasyAntiCheat"), let settings = child(eac, "Settings.json"),
              let data = try? Data(contentsOf: settings),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let path = json["executable"] as? String, !path.isEmpty, !path.contains("..") else { return nil }
        // Percorso in stile Windows («bin\\dbxv2.exe»): le maiuscole sul disco possono essere diverse.
        var url: URL? = installDir.standardizedFileURL
        for part in path.split(whereSeparator: { $0 == "\\" || $0 == "/" }) { url = url.flatMap { child($0, String(part)) } }
        guard let url, url.pathExtension.lowercased() == "exe" else { return nil }
        return url
    }

    /// Elemento di una cartella, senza badare alle maiuscole.
    private static func child(_ dir: URL, _ name: String) -> URL? {
        let exact = dir.appending(path: name)
        if Paths.exists(exact) { return exact }
        let items = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        return items.first { $0.lastPathComponent.caseInsensitiveCompare(name) == .orderedSame }
    }

    /// L'appid dell'`appmanifest_*.acf` la cui `installdir` è la cartella del gioco.
    private static func appID(installedIn folder: String, steamapps: URL) -> String? {
        let files = (try? FileManager.default.contentsOfDirectory(at: steamapps, includingPropertiesForKeys: nil)) ?? []
        for f in files where f.lastPathComponent.hasPrefix("appmanifest_") && f.pathExtension == "acf" {
            guard let text = try? String(contentsOf: f, encoding: .utf8) else { continue }
            let values = keyValues(text)
            if values["installdir"]?.caseInsensitiveCompare(folder) == .orderedSame,
               let id = values["appid"], !id.isEmpty, id.allSatisfy(\.isNumber) { return id }
        }
        return nil
    }

    /// Le coppie `"chiave"  "valore"` di primo livello che servono (il formato è il KeyValues di Valve).
    static func keyValues(_ text: String) -> [String: String] {
        var out: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let quoted = line.split(separator: "\"", omittingEmptySubsequences: false)
            // «	"appid"		"990080"» → ["\t", "appid", "\t\t", "990080", ""]
            guard quoted.count >= 5 else { continue }
            let key = quoted[1].lowercased()
            if out[key] == nil { out[key] = String(quoted[3]) }
        }
        return out
    }

    /// steam.exe del container: quello riconosciuto, altrimenti accanto a `steamapps` o nel percorso standard.
    private static func steamExe(in bottle: Bottle, near steamapps: URL) -> URL? {
        if let l = bottle.launcher, l.launcher.id == "steam" { return l.program }
        let candidates = [steamapps.deletingLastPathComponent().appending(path: "steam.exe"),
                          bottle.driveC.appending(path: "Program Files (x86)/Steam/steam.exe")]
        return candidates.first { Paths.exists($0) }
    }
}
