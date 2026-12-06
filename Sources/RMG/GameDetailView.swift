import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct GameDetailView: View {
    let gameID: UUID
    @Environment(LibraryStore.self) private var library
    @Environment(BottleStore.self) private var bottles
    @Environment(EngineStore.self) private var engines
    @Environment(AppSettings.self) private var settings
    @Environment(WineRunner.self) private var runner
    @Environment(\.dismiss) private var dismiss
    @ViewState private var confirmRemove = false
    @ViewState private var fetching = false
    @ViewState private var message: String?
    @ViewState private var logToShow: LogRef?
    @ViewState private var slowDisk: String?
    @ViewState private var antiCheat: Compatibility.AntiCheat?
    @ViewState private var playError: String?

    var body: some View {
        if let game = library.game(gameID) {
            content(game)
                .padControls(hints: padHints(game)) { padCommand($0, game) }
                .alert("Impossibile avviare", isPresented: .constant(playError != nil)) {
                    Button("OK") { playError = nil }
                } message: { Text(playError ?? "") }
        } else {
            ContentUnavailableView("Gioco non trovato", systemImage: "gamecontroller")
        }
    }

    // MARK: Controller

    private func padHints(_ game: Game) -> [PadHint] {
        var h: [PadHint] = []
        if runner.runningGame(game.id) == nil { h.append(PadHint(.a, String(localized: "Gioca"))) }
        h.append(PadHint(.b, String(localized: "Indietro")))
        return h
    }

    private func padCommand(_ c: PadCommand, _ game: Game) -> Bool {
        switch c {
        case .press(.a):
            guard runner.runningGame(game.id) == nil else { return true }
            Task {
                do { try await PlayButton.start(game, bottles: bottles, engines: engines, settings: settings, runner: runner) }
                catch { playError = error.localizedDescription }
            }
        case .press(.b):
            dismiss()
        case .press(.menu), .press(.lb), .press(.rb):
            return false
        default:
            break
        }
        return true
    }

    private func content(_ game: Game) -> some View {
        let bottle = bottles.bottle(game.bottleID)
        let engine = engines.engine(bottle?.file.engine)
        let coverURL = library.artURL(game, .cover, settings: settings)
        let cover = ArtCache.image(coverURL)
        let backdrop = ArtCache.image(library.artURL(game, .hero, settings: settings)) ?? cover
        let accent = ArtCache.accent(for: coverURL) ?? .accentColor
        let session = runner.runningGame(game.id)
        let available = settings.libraryRoot != nil && bottle.map(bottles.isAvailable) == true

        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .bottomLeading) {
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: 500)
                        .overlay {
                            if let backdrop {
                                Image(nsImage: backdrop).resizable().scaledToFill()
                            } else {
                                LinearGradient.rmg
                            }
                        }
                        .overlay { LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom) }
                        .clipped()
                        .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.7),
                                                     .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                        .allowsHitTesting(false)
                    HStack(alignment: .bottom, spacing: 28) {
                        CoverView(game: game, dimmed: !available)
                            .frame(width: 210)
                            .glassRim(cornerRadius: 16)
                            .shadow(color: .black.opacity(0.4), radius: 20, y: 10)
                            .modifier(ArtDropModifier(gameID: game.id, kind: .cover))
                            .help("Trascina qui un'immagine per cambiare la copertina")
                        VStack(alignment: .leading, spacing: 12) {
                            Text(game.name).font(.system(size: 42, weight: .heavy)).foregroundStyle(.white).lineLimit(2)
                                .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
                            statusText(game, session: session)
                                .font(.callout.weight(.medium)).foregroundStyle(.white.opacity(0.8))
                            HStack(spacing: 10) {
                                PlayButton(game: game, large: true)
                                Button("Log", systemImage: "doc.text.magnifyingglass") {
                                    if let url = latestLog(game, bottle: bottle) { logToShow = LogRef(url: url) }
                                }
                                .disabled(latestLog(game, bottle: bottle) == nil)
                                Menu("Immagini", systemImage: "photo") {
                                    Button("Scegli copertina…") { pickArt(game, .cover) }
                                    Button("Scegli sfondo…") { pickArt(game, .hero) }
                                    if !(settings.file.steamGridDBKey ?? "").isEmpty {
                                        Divider()
                                        Button("Cerca su SteamGridDB") { fetchArt(game) }
                                    }
                                }
                                .disabled(settings.libraryRoot == nil || fetching)
                                Menu("Altro", systemImage: "ellipsis.circle") {
                                    Button("Apri cartella del gioco", systemImage: "folder") {
                                        if let bottle { NSWorkspace.shared.activateFileViewerSelecting([bottle.driveC.appending(path: game.exe)]) }
                                    }
                                    .disabled(!available)
                                }
                                .labelStyle(.iconOnly)
                                .menuIndicator(.hidden)
                                .help("Altre azioni")
                            }
                            .buttonStyle(.soft)
                            .controlSize(.large)
                        }
                    }
                    .padding(.horizontal, 36)
                    .padding(.bottom, 8)
                }
                .frame(height: 500)

                VStack(alignment: .leading, spacing: 28) {
                if settings.libraryRoot == nil {
                    banner("externaldrive.badge.xmark", String(localized: "Disco non collegato: collega l'SSD della Libreria RMG per giocare."), .orange)
                } else if bottle == nil {
                    banner("shippingbox", String(localized: "Il container «\(game.bottleName)» non esiste più."), .orange)
                } else if let bottle, !bottles.isAvailable(bottle) {
                    banner("externaldrive.badge.xmark", String(localized: "Il container «\(bottle.name)» è su «\(settings.place(of: bottle)?.title ?? "un altro disco")»: collegalo per giocare."), .orange)
                }
                if let slowDisk {
                    banner("tortoise", slowDisk, .yellow) {
                        if let uuid = VolumeInfo.of(gameDisk(game) ?? Paths.home)?.uuid { settings.markSlowDiskWarned(uuid) }
                        self.slowDisk = nil
                    }
                }
                if let message { banner("info.circle", message, .secondary) { self.message = nil } }
                if let antiCheat {
                    banner(antiCheat.kernel ? "hand.raised.fill" : antiCheat.skipped ? "wifi.slash" : "exclamationmark.shield", antiCheat.message,
                           antiCheat.kernel ? .red : antiCheat.skipped ? .secondary : .orange)
                }
                diagnosis(game)

                Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 8) {
                    GridRow { Text("Container").foregroundStyle(.secondary); Text(game.bottleName) }
                    GridRow { Text("Grafica").foregroundStyle(.secondary); Text((game.settings ?? bottle?.file.settings)?.renderer.title ?? "—") }
                }
                .font(.callout)
                .rmgCard(padding: 18)

                gameSettings(game, bottle: bottle, engine: engine)
                    .disabled(session != nil)

                Button("Rimuovi dalla libreria…", systemImage: "trash", role: .destructive) { confirmRemove = true }
                    .buttonStyle(.soft)
            }
                .padding(.horizontal, 36)
                .padding(.vertical, 28)
                .frame(maxWidth: 980, alignment: .leading)
            }
        }
        .ignoresSafeArea(edges: .top)
        .scrollEdgeEffectHidden(true, for: .top)
        .background {
            ZStack {
                AppBackground()
                // Un velo del colore della copertina, sotto al banner.
                LinearGradient(colors: [accent.opacity(0.25), .clear], startPoint: .top, endPoint: .center)
                    .ignoresSafeArea()
            }
        }
        .navigationTitle(game.name)
        .floatingTabBar()
        .task(id: bottle?.folder) { slowDisk = slowDiskWarning(game) }
        .task(id: game.exe) {
            antiCheat = bottle.flatMap { b in
                let exe = b.driveC.appending(path: game.exe)
                guard let steam = SteamGames.launch(for: exe, in: b) else {
                    return Compatibility.antiCheat(inFolder: exe.deletingLastPathComponent())
                }
                // Giochi di Steam: l'anti-cheat sta nella cartella del gioco, non per forza accanto all'eseguibile scelto.
                var ac = Compatibility.antiCheat(inFolder: steam.installDir)
                if ac?.kernel == false, SteamGames.unprotectedGame(for: exe, launch: steam) != nil { ac?.skipped = true }
                return ac
            }
        }
        .sheet(item: $logToShow) { LogView(url: $0.url) }
        .alert("Rimuovere «\(game.name)» dalla libreria?", isPresented: $confirmRemove) {
            Button("Rimuovi", role: .destructive) {
                library.remove(game, settings: settings)
                dismiss()
            }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Il gioco resta installato nel container «\(game.bottleName)»: viene tolta solo la scheda.")
        }
    }

    @ViewBuilder private func statusText(_ game: Game, session: WineRunner.Session?) -> some View {
        if let session {
            Label("In esecuzione dalle \(session.started.formatted(date: .omitted, time: .shortened))", systemImage: "circle.fill")
                .foregroundStyle(.green)
        } else if game.playSeconds > 0 {
            Text("\(game.playSeconds.playTimeText) di gioco · ultima sessione \(game.lastSessionSeconds?.playTimeText ?? "—"), \(game.lastPlayed?.formatted(.relative(presentation: .named)) ?? "")")
        } else {
            Text("Mai giocato")
        }
    }

    private func banner(_ icon: String, _ text: String, _ color: Color, dismiss: (() -> Void)? = nil) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).foregroundStyle(color)
            Text(text).font(.callout).frame(maxWidth: .infinity, alignment: .leading)
            if let dismiss { Button("Ho capito", action: dismiss).buttonStyle(.soft).controlSize(.small) }
        }
        .padding(14)
        .glassEffect(in: .rect(cornerRadius: 14))
    }

    /// Se l'ultima sessione è durata pochi secondi, mostro gli errori del log e le cause più probabili.
    @ViewBuilder private func diagnosis(_ game: Game) -> some View {
        if let last = runner.sessions.first(where: { $0.gameID == game.id }), let ended = last.ended, !last.stoppedByUser,
           ended.timeIntervalSince(last.started) < Diagnosis.quickExit {
            let bottle = bottles.bottle(game.bottleID)
            let d = Diagnosis.cached(log: last.log, settings: game.settings ?? bottle?.file.settings ?? RunSettings(), hadOrphan: last.hadOrphan)
            VStack(alignment: .leading, spacing: 10) {
                Label("Il gioco si è chiuso dopo \(Int(ended.timeIntervalSince(last.started))) secondi", systemImage: "exclamationmark.triangle.fill")
                    .font(.headline).foregroundStyle(.orange)
                ForEach(d.hints, id: \.self) { Label($0, systemImage: "lightbulb").font(.callout) }
                if !d.errorLines.isEmpty {
                    Text(d.errorLines.joined(separator: "\n"))
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.black.opacity(0.2), in: .rect(cornerRadius: 8))
                }
                HStack {
                    if let r = d.suggestedRenderer {
                        Button("Usa \(r.title) per questo gioco", systemImage: "arrow.triangle.2.circlepath") {
                            var g = game
                            var custom = game.settings ?? bottle?.file.settings ?? RunSettings()
                            custom.renderer = r
                            g.settings = custom
                            library.update(g, settings: settings)
                            message = String(localized: "Ora «\(game.name)» usa \(r.title) (impostazioni personalizzate). Premi Gioca per riprovare.")
                        }
                        .buttonStyle(.glassProminent)
                    }
                    Button("Apri il log completo") { logToShow = LogRef(url: last.log) }.buttonStyle(.soft)
                }
            }
            .padding(16)
            .glassEffect(in: .rect(cornerRadius: 16))
        }
    }

    private func gameSettings(_ game: Game, bottle: Bottle?, engine: Engine?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(title: String(localized: "Impostazioni del gioco"))
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Text("Nome")
                    Spacer(minLength: 12)
                    TextField("Nome", text: field(game, \.name))
                        .textFieldStyle(.plain)
                        .multilineTextAlignment(.trailing)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: 360)
                }
                Divider()
                HStack(spacing: 12) {
                    Text("Argomenti di avvio")
                    Spacer(minLength: 12)
                    TextField("Argomenti di avvio", text: field(game, \.arguments), prompt: Text("es. -windowed"))
                        .textFieldStyle(.plain)
                        .multilineTextAlignment(.trailing)
                        .font(.body.monospaced())
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: 360)
                }
                Divider()
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Impostazioni personalizzate")
                        Text("Sovrascrivono quelle del container «\(game.bottleName)» solo per questo gioco.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 12)
                    Toggle("Impostazioni personalizzate", isOn: Binding(
                        get: { game.settings != nil },
                        set: { on in
                            var g = game
                            g.settings = on ? (bottle?.file.settings ?? RunSettings()) : nil
                            library.update(g, settings: settings)
                        }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
            }
            .rmgCard(padding: 16)
            if let custom = game.settings {
                RunSettingsSections(
                    value: Binding(
                        get: { custom },
                        set: { var g = game; g.settings = $0; library.update(g, settings: settings) }),
                    renderers: engine?.info.renderers ?? Renderer.allCases,
                    cards: true)
            }
        }
    }

    private func field(_ game: Game, _ kp: WritableKeyPath<Game, String>) -> Binding<String> {
        Binding(get: { game[keyPath: kp] }, set: { var g = game; g[keyPath: kp] = $0; library.update(g, settings: settings) })
    }

    private func latestLog(_ game: Game, bottle: Bottle?) -> URL? {
        if let s = runner.sessions.first(where: { $0.gameID == game.id }) { return s.log }
        guard let bottle else { return nil }
        let prefix = Paths.safeName(game.name) + "-"
        let files = (try? FileManager.default.contentsOfDirectory(at: bottle.logsDir, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.lastPathComponent.hasPrefix(prefix) }.max { $0.lastPathComponent < $1.lastPathComponent }
    }

    private func pickArt(_ game: Game, _ kind: LibraryStore.ArtKind) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.message = kind == .cover ? String(localized: "Scegli la copertina (verticale, 2:3)") : String(localized: "Scegli lo sfondo (orizzontale)")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        library.setArt(fromFile: url, kind: kind, for: game.id, settings: settings)
    }

    private func fetchArt(_ game: Game) {
        guard let key = settings.file.steamGridDBKey, !key.isEmpty else { return }
        fetching = true
        Task {
            do {
                let art = try await SteamGridDB.fetch(name: game.name, key: key)
                if let c = art.cover { library.setArt(c, ext: "png", kind: .cover, for: game.id, settings: settings) }
                if let h = art.hero { library.setArt(h, ext: "png", kind: .hero, for: game.id, settings: settings) }
                if art.cover == nil && art.hero == nil { message = String(localized: "SteamGridDB non ha immagini per «\(game.name)».") }
            } catch {
                message = error.localizedDescription
            }
            fetching = false
        }
    }

    /// Avviso (una volta per disco) se la libreria è su un USB lento: i caricamenti saranno più lunghi.
    /// Il disco da cui si carica il gioco: quello del suo container.
    private func gameDisk(_ game: Game) -> URL? {
        bottles.bottle(game.bottleID).map(\.folder).flatMap { Paths.exists($0) ? $0 : nil }
    }

    private func slowDiskWarning(_ game: Game) -> String? {
        guard let root = gameDisk(game), let vol = VolumeInfo.of(root), !vol.isInternal,
              let uuid = vol.uuid, !(settings.file.slowDiskWarned ?? []).contains(uuid),
              let speed = VolumeInfo.usbLinkSpeed(of: root), speed < 5_000_000_000 else { return nil }
        let mbps = speed >= 1_000_000_000 ? "\(speed / 1_000_000_000) Gb/s" : "\(speed / 1_000_000) Mb/s"
        return String(localized: "Il disco «\(vol.name)» è collegato a \(mbps): i caricamenti saranno più lenti. Per giocare meglio usa una porta USB 3.1 o Thunderbolt.")
    }
}
