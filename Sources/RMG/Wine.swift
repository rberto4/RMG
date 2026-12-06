import Darwin
import Foundation

/// Costruisce l'ambiente di Wine replicando quello che usa Sikarugir (letto da un wrapper funzionante).
nonisolated enum WineEnvironment {
    static func make(engine: Engine, bottle: Bottle, settings s: RunSettings) -> [String: String] {
        var env = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("DYLD_") && !$0.key.hasPrefix("WINE") }
        let e = engine.url.path
        let r = engine.renderers.path
        let fw = engine.frameworks.path

        env["WINEPREFIX"] = bottle.prefix.path
        env["PATH"] = "\(e)/wine/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        env["CX_ROOT"] = "\(e)/wine"
        // I binari di Wine non hanno rpath: le dylib si trovano solo così.
        env["DYLD_FALLBACK_LIBRARY_PATH"] = ["\(e)/wine/lib", fw, "\(fw)/GStreamer.framework/Libraries",
                                             "/usr/lib", "/usr/libexec", "/usr/lib/system"].joined(separator: ":")
        env["GST_PLUGIN_PATH"] = "\(fw)/GStreamer.framework/Libraries/gstreamer-1.0"
        env["VK_DRIVER_FILES"] = engine.vulkanICD.path
        env["WINEDEBUG"] = s.diagnostic ? "err+all,warn+module" : "-all"

        // Valori fissi di Sikarugir
        env["WINEBOOT_HIDE_DIALOG"] = "1"
        env["DOTNET_EnableWriteXorExecute"] = "0"
        env["SDL_JOYSTICK_MFI"] = "0"
        // Controller configurati in Impostazioni → Controller: i giochi li vedono come controller Xbox.
        if let maps = ControllerMappings.environmentValue() { env["SDL_GAMECONTROLLERCONFIG"] = maps }
        env["QMLSCENE_DEVICE"] = "softwarecontext"
        env["CX_FWD_COMPAT_GL_CTX"] = "1"
        env["MVK_CONFIG_RESUME_LOST_DEVICE"] = "1"
        env["MVK_CONFIG_FAST_MATH_ENABLED"] = "0"
        env["SikarugirAppWine11"] = "1"
        env["DXVK_ASYNC"] = "1"
        env["DXVK_SHADER_CACHE_PATH"] = bottle.folder.appending(path: "cache/dxvk").path
        env["DXMT_ALLOW_CROSS_PROCESS_SWAPCHAIN"] = "1"
        env["WINEDLLPATH_DXMT"] = "\(r)/dxmt/wine"
        env["WINEDLLPATH_D9VK"] = "\(r)/d9vk/wine"
        env["WINEDLLPATH_CNCD"] = "\(r)/cnc_ddraw/wine"

        // Renderer: si sceglie solo con le variabili, senza toccare il prefix.
        if let folder = s.renderer.folder { env["WINEDLLPATH_PREPEND"] = "\(r)/\(folder)/wine" }
        if s.renderer == .d3dmetal {
            // Solo con D3DMetal: se il percorso c'è, il loader di Sikarugir usa la d3d11.dll di D3DMetal anche con
            // gli altri renderer, e quella non ha D3D11CoreCreateDevice (serve a Direct3D 10, es. Rockstar Launcher).
            env["WINEDLLPATH_D3DMETAL"] = "\(r)/d3dmetal/wine"
            env["CX_D3DMETALPATH"] = "\(r)/d3dmetal"
            env["CX_APPLEGPTK_LIBD3DSHARED_PATH"] = "\(r)/d3dmetal/external/libd3dshared.dylib"
            env["CX_APPLEGPT_LIBD3DSHARED_PATH"] = "\(r)/d3dmetal/external/libd3dshared.dylib"
            if s.metalFX { env["D3DM_ENABLE_METALFX"] = "1" }
        } else {
            env["CX_D3DMETALPATH"] = "\(r)/no_d3dmetal"
        }
        if s.renderer == .dxvk { env["WINEDLLPATH_DXVK"] = "\(r)/dxvk/wine" }

        if s.msync { env["WINEMSYNC"] = "1" }
        if s.esync { env["WINEESYNC"] = "1" }
        env["MTL_HUD_ENABLED"] = s.metalHUD ? "1" : "0"
        if s.advertiseAVX { env["ROSETTA_ADVERTISE_AVX"] = "1" }
        let overrides = s.dllOverrides.trimmingCharacters(in: .whitespacesAndNewlines)
        if !overrides.isEmpty { env["WINEDLLOVERRIDES"] = overrides }
        for (k, v) in s.env where !k.isEmpty { env[k] = v }
        return env
    }

    /// Parametri del wineserver di un prefix: `/tmp/.wine-<uid>/server-<dev>-<inode>/`.
    static func serverDir(prefix: URL) -> String? {
        var st = stat()
        guard stat(prefix.path, &st) == 0 else { return nil }
        let dev = String(UInt32(bitPattern: st.st_dev), radix: 16)
        let ino = String(st.st_ino, radix: 16)
        return "/tmp/.wine-\(getuid())/server-\(dev)-\(ino)"
    }

    /// PID del wineserver attivo per questo prefix, se c'è. Legge il lock fcntl senza toccare il server.
    static func serverPID(prefix: URL) -> pid_t? {
        guard let dir = serverDir(prefix: prefix) else { return nil }
        let fd = open(dir + "/lock", O_RDONLY)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var fl = flock()
        fl.l_type = Int16(F_WRLCK)
        fl.l_whence = Int16(SEEK_SET)
        guard fcntl(fd, F_GETLK, &fl) == 0, fl.l_type != Int16(F_UNLCK) else { return nil }
        return fl.l_pid
    }
}

/// Avvia e tiene traccia dei processi Wine.
@Observable
final class WineRunner {
    struct Session: Identifiable {
        let id = UUID()
        let bottleID: UUID
        let title: String
        let started: Date
        let log: URL
        var ended: Date?
        var exitCode: Int32?
        // Solo per i giochi
        var gameID: UUID?
        var windowsDir: String?
        var bottle: Bottle?
        var engine: Engine?
        var processExited = false
        var hadOrphan = false
        /// Chiuso con Ferma / Chiudi tutto: non è un crash, niente diagnostica.
        var stoppedByUser = false
        /// Gioco avviato tramite un launcher (Steam): fino a questo momento aspetto che compaia.
        var waitUntil: Date?
        /// Il gioco non è comparso in tempo: se compare più tardi (Steam lento ad aprirsi) la sessione riprende.
        var timedOut = false
        /// A fine gioco il launcher resta aperto (Steam sincronizza i salvataggi nel cloud dopo la chiusura).
        var keepsLauncher = false

        var duration: TimeInterval { (ended ?? .now).timeIntervalSince(started) }
    }

    private(set) var sessions: [Session] = []
    /// Bottiglie con un wineserver attivo (aggiornato ogni 2 secondi).
    private(set) var activeBottles: Set<UUID> = []
    /// Bottiglie il cui wineserver è stato avviato da RMG in questa esecuzione: gli altri sono "orfani".
    private var startedHere: Set<UUID> = []
    private var processes: [UUID: ProcessBox] = [:]
    private var watchedPrefixes: [UUID: URL] = [:]
    private var pollTask: Task<Void, Never>?
    private var serverPIDs: [UUID: pid_t] = [:]
    private var checkingGames = false
    /// Chiamata quando un gioco finisce: la libreria registra il tempo di gioco.
    var onGameEnded: ((Session) -> Void)?

    func runningGame(_ id: UUID) -> Session? { running.first { $0.gameID == id } }

    var running: [Session] { sessions.filter { $0.ended == nil } }
    func running(in bottle: Bottle) -> [Session] { running.filter { $0.bottleID == bottle.id } }
    func isActive(_ bottle: Bottle) -> Bool { activeBottles.contains(bottle.id) }

    func watch(_ bottles: [Bottle]) {
        watchedPrefixes = Dictionary(uniqueKeysWithValues: bottles.map { ($0.id, $0.prefix) })
        poll()
        if pollTask == nil {
            pollTask = Task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(2))
                    poll()
                }
            }
        }
    }

    private func poll() {
        var active: Set<UUID> = []
        for (id, prefix) in watchedPrefixes {
            if let pid = WineEnvironment.serverPID(prefix: prefix) {
                active.insert(id)
                serverPIDs[id] = pid
            }
        }
        if active != activeBottles { activeBottles = active }
        startedHere.formIntersection(active)
        if !checkingGames, running.contains(where: { $0.processExited }) || !late.isEmpty {
            checkingGames = true
            Task { await checkGames(); checkingGames = false }
        }
    }

    /// Un gioco è ancora in corso finché gira un processo Windows dalla sua cartella
    /// (es. PlayGTAV.exe termina ma GTA5_Enhanced.exe continua).
    /// Giochi dati per non partiti negli ultimi 15 minuti: se compaiono adesso li riprendo.
    private var late: [Session] {
        sessions.filter { $0.timedOut && ($0.ended ?? .distantPast) > .now - 900 }
    }

    private func checkGames() async {
        let commands = await Shell.capture(URL(filePath: "/bin/ps"), ["-axo", "command="])
            .split(separator: "\n").map { $0.lowercased() }
        func alive(_ s: Session) -> Bool {
            let dir = (s.windowsDir ?? "").lowercased()
            return !dir.isEmpty && commands.contains { $0.hasPrefix(dir) }
        }
        // Il gioco è partito dopo l'attesa: la sessione riprende (e Ferma torna a funzionare).
        for s in late where alive(s) && runningGame(s.gameID ?? UUID()) == nil {
            guard let i = sessions.firstIndex(where: { $0.id == s.id }) else { continue }
            sessions[i].ended = nil
            sessions[i].timedOut = false
            sessions[i].waitUntil = nil
        }
        for s in running where s.processExited {
            if alive(s) {
                // Il gioco c'è: da qui in poi la sessione finisce quando si chiude.
                if s.waitUntil != nil, let i = sessions.firstIndex(where: { $0.id == s.id }) { sessions[i].waitUntil = nil }
            } else if let wait = s.waitUntil, wait > .now {
                continue // Steam lo sta ancora avviando
            } else if s.waitUntil != nil, let i = sessions.firstIndex(where: { $0.id == s.id }) {
                // Mai comparso: niente tempo di gioco né diagnostica, ma se compare più tardi lo riprendo.
                sessions[i].ended = .now
                sessions[i].timedOut = true
            } else {
                await endGame(s.id)
            }
        }
    }

    private func endGame(_ id: UUID) async {
        guard let i = sessions.firstIndex(where: { $0.id == id }), sessions[i].ended == nil else { return }
        sessions[i].ended = .now
        let s = sessions[i]
        onGameEnded?(s)
        // Chiudo i residui (launcher, servizi) se nella bottiglia non gira nient'altro.
        if !s.keepsLauncher, let bottle = s.bottle, let engine = s.engine, running(in: bottle).isEmpty {
            await killAll(bottle, engine: engine)
        }
    }

    /// Il disco di questi container è sparito: chiudo quello che girava da lì. Restituisce se c'era qualcosa.
    @discardableResult
    func terminate(bottles gone: Set<UUID>) -> Bool {
        let ids = Set(running.filter { gone.contains($0.bottleID) }.map(\.id))
        let pids = serverPIDs.filter { gone.contains($0.key) }
        guard !ids.isEmpty || !pids.isEmpty else { return false }
        for (id, box) in processes where ids.contains(id) && box.process.isRunning { box.process.terminate() }
        for pid in pids.values { kill(pid, SIGTERM) }
        Task {
            try? await Task.sleep(for: .seconds(3))
            for (bottle, pid) in pids { kill(pid, SIGKILL); serverPIDs[bottle] = nil }
            for s in running where ids.contains(s.id) { await endGame(s.id) }
        }
        return !ids.isEmpty
    }

    // MARK: Avvio

    /// Avvia un programma Windows nella bottiglia e scrive un log per la sessione.
    @discardableResult
    func launch(_ args: [String], title: String, in bottle: Bottle, engine: Engine,
                settings: RunSettings? = nil, cwd: URL? = nil, game: Game? = nil,
                viaLauncher: (windowsDir: String, wait: TimeInterval)? = nil, keepOthers: Bool = false) async throws -> Session {
        let s = settings ?? bottle.file.settings
        let hadOrphan = try await cleanOrphans(bottle, engine: engine)

        let (log, handle) = try openLog(for: bottle, name: title)
        let env = WineEnvironment.make(engine: engine, bottle: bottle, settings: s)
        writeHeader(handle, args: args, engine: engine, settings: s, env: env)

        let box = ProcessBox()
        let p = box.process
        p.executableURL = engine.wine
        p.arguments = args
        p.environment = env
        p.currentDirectoryURL = cwd ?? bottle.driveC
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = handle
        p.standardError = handle

        var session = Session(bottleID: bottle.id, title: title, started: .now, log: log)
        session.gameID = game?.id
        session.windowsDir = viaLauncher?.windowsDir ?? game?.windowsDir
        if let via = viaLauncher {
            // Il processo avviato è il launcher, non il gioco: la sessione segue la cartella del gioco.
            session.processExited = true
            session.waitUntil = .now + via.wait
            session.keepsLauncher = true
        }
        if keepOthers { session.keepsLauncher = true }
        session.bottle = bottle
        session.engine = engine
        session.hadOrphan = hadOrphan
        let sid = session.id
        p.terminationHandler = { @Sendable p in
            let code = p.terminationStatus
            try? handle.write(contentsOf: Data("\n[RMG] Processo terminato con codice \(code)\n".utf8))
            try? handle.close()
            Task { @MainActor in self.finished(sid, code: code) }
        }
        try p.run()
        processes[sid] = box
        sessions.insert(session, at: 0)
        trimHistory()
        startedHere.insert(bottle.id)
        watchedPrefixes[bottle.id] = bottle.prefix
        return session
    }

    /// Esegue un comando Wine e ne attende la fine (e quella del wineserver). Usato da wineboot e simili.
    /// `neutral`: senza renderer esterni, come fa Sikarugir quando crea un prefix. Altrimenti `wineboot` copia in
    /// system32 le DLL del renderer scelto (es. la d3d11 di D3DMetal, che rompe Direct3D 10 con gli altri renderer).
    func runAndWait(_ args: [String], in bottle: Bottle, engine: Engine, logName: String, neutral: Bool = false) async throws {
        let (_, handle) = try openLog(for: bottle, name: logName)
        defer { try? handle.close() }
        var settings = bottle.file.settings
        if neutral { settings.renderer = .wined3d; settings.metalFX = false }
        let env = WineEnvironment.make(engine: engine, bottle: bottle, settings: settings)
        writeHeader(handle, args: args, engine: engine, settings: settings, env: env)
        startedHere.insert(bottle.id)
        let status = try await Shell.run(engine.wine, args, env: env, output: handle)
        _ = try await Shell.run(engine.wineserver, ["-w"], env: env, output: handle)
        if status != 0 { throw RMGError.message(String(localized: "«\(args.joined(separator: " "))» è terminato con codice \(status).")) }
    }

    /// Esegue un .exe, .msi o .bat scelto dall'utente. Gli installer girano con DXVK (vedi `Compatibility.plan`)
    /// e ne viene conservata una copia per «Reinstalla».
    @discardableResult
    func runFile(_ file: URL, in bottle: Bottle, engine: Engine, arguments: [String] = [],
                 forceInstaller: Bool = false) async throws -> RunPlan {
        try await startFile(file, in: bottle, engine: engine, arguments: arguments, forceInstaller: forceInstaller).plan
    }

    /// Come `runFile`, ma restituisce anche la sessione, per aspettare la fine (installazione guidata).
    func startFile(_ file: URL, in bottle: Bottle, engine: Engine, arguments: [String] = [],
                   forceInstaller: Bool = false) async throws -> (plan: RunPlan, session: Session) {
        let plan = Compatibility.plan(for: file, base: bottle.file.settings, forceInstaller: forceInstaller)
        if plan.isInstaller {
            let folder = KeptSetups.dir(for: bottle)
            Task { await KeptSetups.keep(file, in: folder) }
        }
        let args: [String]
        switch file.pathExtension.lowercased() {
        case "msi": args = ["msiexec", "/i", file.path] + arguments
        case "bat", "cmd": args = ["cmd", "/c", file.path] + arguments
        default: args = [file.path] + arguments
        }
        let session = try await launch(args, title: file.deletingPathExtension().lastPathComponent, in: bottle, engine: engine,
                                       settings: plan.settings, cwd: file.deletingLastPathComponent())
        return (plan, session)
    }

    /// Riesegue un setup conservato (per esempio un launcher rotto dopo un aggiornamento).
    /// Prima chiude i programmi della bottiglia, perché il setup deve poter sostituire i file.
    @discardableResult
    func reinstall(_ setup: URL, in bottle: Bottle, engine: Engine) async throws -> RunPlan {
        if isActive(bottle) { await killAll(bottle, engine: engine) }
        return try await runFile(setup, in: bottle, engine: engine, forceInstaller: true)
    }

    /// Avvia un gioco della libreria con le sue impostazioni (o quelle della bottiglia) e i suoi argomenti.
    func play(_ game: Game, in bottle: Bottle, engine: Engine) async throws {
        let exe = bottle.driveC.appending(path: game.exe)
        guard Paths.exists(exe) else { throw RMGError.message(String(localized: "Non trovo \(game.exe) nel C: del container «\(bottle.name)».")) }
        if let steam = SteamGames.launch(for: exe, in: bottle), let real = SteamGames.unprotectedGame(for: exe, launch: steam) {
            // Easy Anti-Cheat non funziona su Mac: il gioco parte direttamente (solo offline), con Steam già aperto.
            try await ensureSteam(steam, in: bottle, engine: engine)
            try await launch([real.path] + game.argumentList, title: game.name, in: bottle, engine: engine,
                             settings: game.settings ?? bottle.file.settings, cwd: real.deletingLastPathComponent(),
                             game: game, keepOthers: true)
            return
        }
        if let steam = SteamGames.launch(for: exe, in: bottle) {
            // Giochi di Steam: li avvia Steam (aprendolo se serve), altrimenti si chiudono subito.
            try await launch([steam.steamExe.path, "-applaunch", steam.appID] + game.argumentList, title: game.name,
                             in: bottle, engine: engine, settings: game.settings ?? bottle.file.settings,
                             cwd: steam.steamExe.deletingLastPathComponent(), game: game,
                             viaLauncher: (windowsDir(steam.installDir, in: bottle), 300))
            return
        }
        if let epic = Launchers.launcher("epic"), let launcher = Launchers.program(of: epic, in: bottle),
           let manifest = InstalledGames.epicManifests(in: bottle).first(where: { m in
               exe.standardizedFileURL.path.lowercased().hasPrefix(m.installDir.standardizedFileURL.path.lowercased() + "/")
           }) {
            // Giochi di Epic: li avvia il launcher (accesso all'account), aprendolo se serve, come fa Steam.
            try await launch([launcher.path] + epic.arguments
                             + ["com.epicgames.launcher://apps/\(manifest.appID)?action=launch&silent=true"],
                             title: game.name, in: bottle, engine: engine, settings: game.settings ?? bottle.file.settings,
                             cwd: launcher.deletingLastPathComponent(), game: game,
                             viaLauncher: (windowsDir(manifest.installDir, in: bottle), 300))
            return
        }
        try await launch([exe.path] + game.argumentList, title: game.name, in: bottle, engine: engine,
                         settings: game.settings ?? bottle.file.settings, cwd: exe.deletingLastPathComponent(), game: game)
    }

    /// Apre Steam nel container, se non è già aperto, e aspetta che sia pronto: i giochi avviati direttamente lo cercano subito.
    private func ensureSteam(_ steam: SteamGames.Launch, in bottle: Bottle, engine: Engine) async throws {
        let steamDir = windowsDir(steam.steamExe.deletingLastPathComponent(), in: bottle).lowercased()
        func steamProcesses() async -> (steam: Bool, ready: Bool) {
            guard WineEnvironment.serverPID(prefix: bottle.prefix) != nil else { return (false, false) }
            let commands = await Shell.capture(URL(filePath: "/bin/ps"), ["-axo", "command="]).lowercased()
            let running = commands.contains(steam.steamExe.path.lowercased()) || commands.contains(steamDir + "steam.exe")
            return (running, running && commands.contains("steamwebhelper.exe"))
        }
        let now = await steamProcesses()
        // Steam aperto prima di questa esecuzione di RMG non è un residuo da chiudere: il gioco ne ha bisogno.
        if now.steam { startedHere.insert(bottle.id) }
        if now.ready { return }
        if !now.steam {
            try await launch([steam.steamExe.path, "-silent"], title: "Steam", in: bottle, engine: engine,
                             cwd: steam.steamExe.deletingLastPathComponent())
        }
        for _ in 0..<120 {
            try await Task.sleep(for: .seconds(1))
            if await steamProcesses().ready {
                try await Task.sleep(for: .seconds(8)) // accesso all'account
                return
            }
        }
        throw RMGError.message(String(localized: "Steam non si è aperto: aprilo dal container «\(bottle.name)» e riprova."))
    }

    /// Percorso Windows («C:\\…\\») di una cartella del C:, come lo mostra `ps` per i processi Wine.
    private func windowsDir(_ url: URL, in bottle: Bottle) -> String {
        let c = bottle.driveC.standardizedFileURL.path + "/"
        let rel = String(url.standardizedFileURL.path.dropFirst(c.count))
        return "C:\\" + rel.replacing("/", with: "\\") + (rel.hasSuffix("/") ? "" : "\\")
    }

    /// Strumenti di Wine: cmd, winecfg, regedit, taskmgr, joy.cpl (prova dei controller).
    func runTool(_ tool: String, in bottle: Bottle, engine: Engine) async throws {
        let args = switch tool {
        case "cmd": ["start", "cmd"]
        case "joy.cpl": ["control", "joy.cpl"]
        default: [tool]
        }
        try await launch(args, title: tool, in: bottle, engine: engine)
    }

    /// Imposta la modalità Retina nel registro della bottiglia.
    func applyRetina(_ on: Bool, in bottle: Bottle, engine: Engine) async {
        let args = ["reg", "add", "HKCU\\Software\\Wine\\Mac Driver", "/v", "RetinaMode", "/t", "REG_SZ", "/d", on ? "y" : "n", "/f"]
        try? await runAndWait(args, in: bottle, engine: engine, logName: "retina")
    }

    // MARK: Chiusura e pulizia

    /// `wineserver -k`: chiude tutti i processi Windows della bottiglia.
    func killAll(_ bottle: Bottle, engine: Engine) async {
        for i in sessions.indices where sessions[i].bottleID == bottle.id && sessions[i].ended == nil {
            sessions[i].stoppedByUser = true
        }
        let env = WineEnvironment.make(engine: engine, bottle: bottle, settings: bottle.file.settings)
        _ = try? await Shell.run(engine.wineserver, ["-k"], env: env)
        for _ in 0..<20 where WineEnvironment.serverPID(prefix: bottle.prefix) != nil {
            try? await Task.sleep(for: .milliseconds(500))
        }
        // Ultima risorsa: un wineserver che non risponde.
        if let pid = WineEnvironment.serverPID(prefix: bottle.prefix) { kill(pid, SIGKILL) }
        startedHere.remove(bottle.id)
        poll()
    }

    /// Un wineserver attivo che RMG non ha avviato in questa sessione è un residuo (crash, chiusura sporca):
    /// lo chiudo prima di avviare, altrimenti il nuovo programma si aggancia a un server appeso.
    @discardableResult
    private func cleanOrphans(_ bottle: Bottle, engine: Engine) async throws -> Bool {
        guard !startedHere.contains(bottle.id), WineEnvironment.serverPID(prefix: bottle.prefix) != nil else { return false }
        await killAll(bottle, engine: engine)
        return true
    }

    /// Le sessioni finite servono solo per «Attività» e la diagnosi: ne tengo al massimo 40 (più quelle in corso).
    private func trimHistory() {
        var kept = 0
        sessions.removeAll { s in
            guard s.ended != nil else { return false }
            kept += 1
            return kept > 40
        }
    }

    private func finished(_ id: UUID, code: Int32) {
        processes[id] = nil
        if let i = sessions.firstIndex(where: { $0.id == id }) {
            sessions[i].exitCode = code
            if sessions[i].gameID != nil {
                sessions[i].processExited = true // la fine la decide checkGames()
            } else {
                sessions[i].ended = .now
            }
        }
        poll()
    }

    // MARK: Log

    private func openLog(for bottle: Bottle, name: String) throws -> (URL, FileHandle) {
        Paths.ensure(bottle.logsDir)
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd_HH-mm-ss" // ora locale
        let stamp = f.string(from: .now)
        let url = bottle.logsDir.appending(path: "\(Paths.safeName(name))-\(stamp).log")
        FileManager.default.createFile(atPath: url.path, contents: nil)
        return (url, try FileHandle(forWritingTo: url))
    }

    private func writeHeader(_ h: FileHandle, args: [String], engine: Engine, settings: RunSettings, env: [String: String]) {
        var lines = [
            "[RMG] \(Date.now.formatted(date: .abbreviated, time: .standard))",
            "[RMG] Motore: \(engine.info.name) — Renderer: \(settings.renderer.title)",
            "[RMG] Comando: wine \(args.joined(separator: " "))",
        ]
        let keys = env.keys.filter { k in ["WINE", "CX_", "DXVK", "DXMT", "MTL", "ROSETTA", "D3DM", "MVK", "VK_"].contains { k.hasPrefix($0) } }
        lines += keys.sorted().map { "[RMG]   \($0)=\(env[$0] ?? "")" }
        try? h.write(contentsOf: Data((lines.joined(separator: "\n") + "\n\n").utf8))
    }
}
