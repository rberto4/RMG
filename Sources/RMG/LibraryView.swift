import AppKit
import SwiftUI

struct LibraryView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(BottleStore.self) private var bottles
    @Environment(AppSettings.self) private var settings
    @Environment(EngineStore.self) private var engines
    @Environment(WineRunner.self) private var runner
    @Environment(AppNavigation.self) private var nav
    @ViewState private var path: [UUID] = []
    @ViewState private var query = ""
    @ViewState private var bottleFilter: UUID?
    @ViewState private var showAdd = false
    /// Selezione fatta con il controller.
    @ViewState private var focus: LibraryFocus?
    @ViewState private var gridWidth: CGFloat = 900
    @ViewState private var playError: String?

    private var filtered: [Game] {
        library.games
            .filter { bottleFilter == nil || $0.bottleID == bottleFilter }
            .filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
            .sorted { ($0.lastPlayed ?? $0.added) > ($1.lastPlayed ?? $1.added) }
    }

    /// Niente ricerca né filtro: si mostra la pagina completa con hero e «Continua a giocare».
    private var browsing: Bool { query.isEmpty && bottleFilter == nil }

    private var recent: [Game] {
        Array(library.games.filter { $0.lastPlayed != nil }.sorted { $0.lastPlayed! > $1.lastPlayed! }.prefix(10))
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if library.games.isEmpty {
                    ContentUnavailableView {
                        Label("La libreria è vuota", systemImage: "square.grid.2x2")
                    } description: {
                        Text("Aggiungi un gioco già installato in un container, installalo da un setup o importa la cartella copiata da un PC.")
                    } actions: {
                        Button("Aggiungi gioco", systemImage: "plus") { showAdd = true }
                            .buttonStyle(.glassProminent)
                            .disabled(engines.engines.isEmpty)
                        if engines.engines.isEmpty {
                            Text("Sto preparando i componenti Windows: un attimo.").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                } else {
                    ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 36) {
                            if browsing, let hero = library.lastPlayed {
                                HeroView(game: hero, focused: focus == .heroPlay ? 0 : focus == .heroInfo ? 1 : nil) { path = [hero.id] }
                                    .id(LibraryFocus.heroPlay)
                            }
                            if browsing, recent.count > 1 {
                                VStack(alignment: .leading, spacing: 14) {
                                    SectionHeader(title: String(localized: "Continua a giocare")).padding(.horizontal, 28)
                                    ScrollView(.horizontal) {
                                        LazyHStack(spacing: 18) {
                                            ForEach(recent) { game in
                                                WideGameCard(game: game, focused: focus == .recent(game.id)) { path = [game.id] }
                                                    .id(LibraryFocus.recent(game.id))
                                            }
                                        }
                                        .padding(.horizontal, 28)
                                        .padding(.vertical, 10)
                                    }
                                    .scrollIndicators(.never)
                                }
                            }
                            VStack(alignment: .leading, spacing: 16) {
                                SectionHeader(title: browsing ? String(localized: "Tutti i giochi") : String(localized: "Risultati"), detail: "\(filtered.count)")
                                if filtered.isEmpty {
                                    ContentUnavailableView.search(text: query).frame(maxWidth: .infinity)
                                }
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 168, maximum: 220), spacing: 24)], spacing: 30) {
                                    ForEach(filtered) { game in
                                        GameCard(game: game, focused: focus == .grid(game.id)) { path = [game.id] }
                                            .id(LibraryFocus.grid(game.id))
                                    }
                                }
                                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { gridWidth = $0 }
                            }
                            .padding(.horizontal, 28)
                            .padding(.top, browsing && library.lastPlayed != nil ? 0 : 12)
                        }
                        .padding(.bottom, 90) // spazio per la legenda del controller
                    }
                    .onChange(of: focus) { _, new in
                        guard let new else { return }
                        withAnimation(.smooth(duration: 0.3)) {
                            proxy.scrollTo(new, anchor: new == .heroPlay || new == .heroInfo ? .top : .center)
                        }
                    }
                    }
                    // Con l'hero, l'immagine passa sotto la barra degli strumenti.
                    .ignoresSafeArea(edges: browsing && library.lastPlayed != nil ? .top : [])
                    .scrollEdgeEffectHidden(browsing && library.lastPlayed != nil, for: .top)
                }
            }
            .overlay(alignment: .top) { ImportedBanner() }
            .rmgBackground()
            .navigationTitle("Libreria")
            .navigationDestination(for: UUID.self) { GameDetailView(gameID: $0) }
            .padControls(hints: padHints, handle: pad)
            .alert("Impossibile avviare", isPresented: .constant(playError != nil)) {
                Button("OK") { playError = nil }
            } message: { Text(playError ?? "") }
            .searchable(text: $query, placement: .toolbar, prompt: "Cerca un gioco")
            .toolbar {
                ToolbarSpacer(.flexible)
                ToolbarItemGroup(placement: .primaryAction) {
                    if bottles.bottles.count > 1 {
                        Picker("Container", systemImage: "line.3.horizontal.decrease.circle", selection: $bottleFilter) {
                            Text("Tutti i container").tag(UUID?.none)
                            ForEach(bottles.bottles) { Text($0.name).tag(Optional($0.id)) }
                        }
                        .pickerStyle(.menu)
                    }
                    Button("Aggiungi gioco", systemImage: "plus") { showAdd = true }
                        .disabled(engines.engines.isEmpty)
                }
                ToolbarSpacer(.fixed)
                ToolbarItem(placement: .primaryAction) {
                    Button("Big Picture", systemImage: "tv") { BigPictureMode.open(nav) }
                        .help("Big Picture: RMG a tutto schermo, da usare col controller (⇧⌘B)")
                }
            }
        }
        .sheet(isPresented: $showAdd) {
            AddGameWizard { id in path = [id] }
        }
    }
}

// MARK: - Controller

/// Cosa è selezionato con il controller nella libreria.
enum LibraryFocus: Hashable {
    case heroPlay, heroInfo
    case recent(UUID)
    case grid(UUID)
}

extension LibraryView {
    /// Le righe navigabili, dall'alto: hero, «Continua a giocare», griglia (divisa per colonne).
    private var padRows: [[LibraryFocus]] {
        var rows: [[LibraryFocus]] = []
        if browsing, library.lastPlayed != nil { rows.append([.heroPlay, .heroInfo]) }
        if browsing, recent.count > 1 { rows.append(recent.map { .recent($0.id) }) }
        // Stesso calcolo di LazyVGrid con colonne adattive (minimo 168, spaziatura 24).
        let columns = max(1, Int((gridWidth + 24) / (168 + 24)))
        let grid = filtered.map { LibraryFocus.grid($0.id) }
        rows += stride(from: 0, to: grid.count, by: columns).map { Array(grid[$0 ..< min($0 + columns, grid.count)]) }
        return rows
    }

    private func game(at f: LibraryFocus?) -> Game? {
        switch f {
        case .heroPlay, .heroInfo: library.lastPlayed
        case .recent(let id), .grid(let id): library.game(id)
        case nil: nil
        }
    }

    var padHints: [PadHint] {
        var h: [PadHint] = []
        let g = game(at: focus)
        if focus == .heroInfo {
            h.append(PadHint(.a, String(localized: "Dettagli")))
        } else if let g, runner.runningGame(g.id) == nil {
            h.append(PadHint(.a, String(localized: "Gioca")))
        }
        if g != nil, focus != .heroInfo { h.append(PadHint(.y, String(localized: "Dettagli"))) }
        if bottles.bottles.count > 1 {
            h.append(PadHint(.x, String(localized: "Container: \(bottles.bottle(bottleFilter)?.name ?? "tutti")")))
        }
        if !browsing { h.append(PadHint(.b, String(localized: "Tutti i giochi"))) }
        return h
    }

    func pad(_ c: PadCommand) -> Bool {
        let rows = padRows
        guard !rows.isEmpty else { return false }
        // Prima mossa (o selezione sparita): parto dal primo elemento.
        guard let current = focus, let r = rows.firstIndex(where: { $0.contains(current) }),
              let col = rows[r].firstIndex(of: current) else {
            if [.press(.menu), .press(.lb), .press(.rb), .press(.b), .press(.view), .press(.guide)].contains(c) { return false }
            focus = rows[0][0]
            return true
        }
        switch c {
        case .up, .down:
            let nr = r + (c == .up ? -1 : 1)
            guard rows.indices.contains(nr) else { return true }
            focus = rows[nr][min(col, rows[nr].count - 1)]
        case .left, .right:
            let nc = col + (c == .left ? -1 : 1)
            if rows[r].indices.contains(nc) { focus = rows[r][nc] }
        case .press(.a):
            if current == .heroInfo, let g = game(at: current) { path = [g.id] }
            else if let g = game(at: current) { play(g) }
        case .press(.y):
            if let g = game(at: current) { path = [g.id] }
        case .press(.x):
            guard bottles.bottles.count > 1 else { return true }
            let options: [UUID?] = [nil] + bottles.bottles.map(\.id)
            let i = options.firstIndex(of: bottleFilter) ?? 0
            bottleFilter = options[(i + 1) % options.count]
            focus = nil
            DispatchQueue.main.async { focus = padRows.first?.first }
        case .press(.b):
            guard !browsing else { return false }
            query = ""
            bottleFilter = nil
            focus = nil
        case .press(.lb), .press(.rb), .press(.menu), .press(.view), .press(.guide):
            return false
        }
        return true
    }

    private func play(_ game: Game) {
        guard runner.runningGame(game.id) == nil else { return }
        Task {
            do { try await PlayButton.start(game, bottles: bottles, engines: engines, settings: settings, runner: runner) }
            catch { playError = error.localizedDescription }
        }
    }
}

// MARK: - Hero (ultimo gioco giocato)

struct HeroView: View {
    let game: Game
    /// Pulsante selezionato con il controller: 0 Gioca, 1 Dettagli.
    var focused: Int?
    let open: () -> Void
    @Environment(LibraryStore.self) private var library
    @Environment(AppSettings.self) private var settings

    var body: some View {
        let art = ArtCache.image(library.artURL(game, .hero, settings: settings) ?? library.artURL(game, .cover, settings: settings))
        ZStack(alignment: .bottomLeading) {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: 500)
                .overlay {
                    if let art {
                        Image(nsImage: art).resizable().scaledToFill()
                    } else {
                        Placeholder(name: "")
                    }
                }
                .overlay { LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom) }
                .clipped()
                // Sfuma nello sfondo della pagina, come in Apple Games.
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.7),
                                             .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 10) {
                Label("Continua a giocare", systemImage: "gamecontroller.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
                Text(game.name)
                    .font(.system(size: 46, weight: .heavy))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
                Text("\(game.playSeconds.playTimeText) di gioco · ultima volta \(game.lastPlayed?.formatted(.relative(presentation: .named)) ?? "")")
                    .font(.callout.weight(.medium)).foregroundStyle(.white.opacity(0.8))
                HStack(spacing: 10) {
                    PlayButton(game: game, large: true)
                        .padFocus(focused == 0, cornerRadius: 20)
                    Button("Dettagli", systemImage: "info.circle", action: open)
                        .buttonStyle(.soft)
                        .controlSize(.extraLarge)
                        .padFocus(focused == 1, cornerRadius: 20)
                }
                .padding(.top, 6)
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 44)
        }
        .frame(height: 500)
    }
}

// MARK: - Scheda orizzontale («Continua a giocare»)

struct WideGameCard: View {
    let game: Game
    var focused = false
    let open: () -> Void
    @Environment(LibraryStore.self) private var library
    @Environment(AppSettings.self) private var settings
    @Environment(WineRunner.self) private var runner
    @ViewState private var hover = false

    var body: some View {
        let art = ArtCache.image(library.artURL(game, .hero, settings: settings)) ?? ArtCache.image(library.artURL(game, .cover, settings: settings))
        Button(action: open) {
            Color.clear
                .frame(width: 320, height: 180)
                .overlay {
                    if let art { Image(nsImage: art).resizable().scaledToFill() } else { Placeholder(name: game.name) }
                }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(game.name).font(.headline).lineLimit(1)
                        Text(runner.runningGame(game.id) != nil ? String(localized: "In gioco") : game.playSeconds.playTimeText)
                            .font(.caption.weight(.medium)).opacity(0.8)
                    }
                    .foregroundStyle(.white)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom))
                }
                .clipShape(.rect(cornerRadius: 18))
                .glassRim(cornerRadius: 18)
                .shadow(color: .black.opacity(hover ? 0.45 : 0.25), radius: hover ? 18 : 8, y: hover ? 10 : 4)
                .scaleEffect(hover ? 1.03 : 1)
                .animation(.spring(duration: 0.3), value: hover)
                .padFocus(focused, cornerRadius: 18)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .accessibilityLabel(game.name)
    }
}

// MARK: - Copertina nella griglia

struct GameCard: View {
    let game: Game
    var focused = false
    let open: () -> Void
    @Environment(LibraryStore.self) private var library
    @Environment(BottleStore.self) private var bottles
    @Environment(AppSettings.self) private var settings
    @Environment(WineRunner.self) private var runner
    @ViewState private var hover: CGPoint?
    @ViewState private var confirmRemove = false

    var body: some View {
        let available = bottles.bottle(game.bottleID).map(bottles.isAvailable) == true
        let running = runner.runningGame(game.id) != nil
        VStack(alignment: .leading, spacing: 10) {
            Button(action: open) {
                CoverView(game: game, dimmed: !available)
                    .overlay(alignment: .topTrailing) {
                        if running {
                            StatusBadge(text: String(localized: "In gioco"), color: .green).padding(8)
                        } else if !available {
                            StatusBadge(text: String(localized: "Disco non collegato"), color: .orange).padding(8)
                        }
                    }
                    .glassRim(cornerRadius: 16)
                    .shadow(color: .black.opacity(hover == nil ? 0.25 : 0.45), radius: hover == nil ? 8 : 18, y: hover == nil ? 4 : 10)
                    .rotation3DEffect(.degrees(tilt.x), axis: (x: 0, y: 1, z: 0))
                    .rotation3DEffect(.degrees(tilt.y), axis: (x: 1, y: 0, z: 0))
                    .scaleEffect(hover == nil ? 1 : 1.04)
                    .animation(.spring(duration: 0.35), value: hover)
                    .padFocus(focused)
            }
            .buttonStyle(.plain)
            .onContinuousHover { phase in
                switch phase {
                case .active(let p): hover = p
                case .ended: hover = nil
                }
            }
            .modifier(ArtDropModifier(gameID: game.id, kind: .cover))
            .accessibilityHint("Apre la scheda del gioco")

            VStack(alignment: .leading, spacing: 2) {
                Text(game.name).font(.headline).lineLimit(1)
                Text(game.playSeconds > 0 ? game.playSeconds.playTimeText : game.bottleName)
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 2)
        }
        .contextMenu {
            PlayButton(game: game)
            Button("Apri scheda", action: open)
            Divider()
            Button("Rimuovi dalla libreria…", role: .destructive) { confirmRemove = true }
        }
        .alert("Rimuovere «\(game.name)» dalla libreria?", isPresented: $confirmRemove) {
            Button("Rimuovi", role: .destructive) { library.remove(game, settings: settings) }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Il gioco resta installato nel container «\(game.bottleName)»: viene tolta solo la scheda.")
        }
    }

    /// Leggero effetto parallasse seguendo il puntatore (card larga circa 200 punti).
    private var tilt: (x: Double, y: Double) {
        guard let p = hover else { return (0, 0) }
        return ((p.x - 100) / 100 * 5, -(p.y - 150) / 150 * 5)
    }
}

// MARK: - Gioca / Ferma

struct PlayButton: View {
    let game: Game
    var large = false
    @Environment(LibraryStore.self) private var library
    @Environment(BottleStore.self) private var bottles
    @Environment(EngineStore.self) private var engines
    @Environment(AppSettings.self) private var settings
    @Environment(WineRunner.self) private var runner
    @ViewState private var error: String?
    @ViewState private var starting = false

    var body: some View {
        let bottle = bottles.bottle(game.bottleID)
        let engine = engines.engine(bottle?.file.engine ?? settings.defaultEngine)
        Group {
            if runner.runningGame(game.id) != nil {
                Button("Ferma", systemImage: "stop.fill") {
                    guard let bottle, let engine else { return }
                    Task { await runner.killAll(bottle, engine: engine) }
                }
                .buttonStyle(.soft)
                .tint(.red)
            } else {
                Button(starting ? "Avvio…" : "Gioca", systemImage: "play.fill") {
                    starting = true
                    Task {
                        do { try await Self.start(game, bottles: bottles, engines: engines, settings: settings, runner: runner) }
                        catch { self.error = error.localizedDescription }
                        starting = false
                    }
                }
                .buttonStyle(.glassProminent)
                .disabled(bottle.map(bottles.isAvailable) != true || engine == nil || starting)
            }
        }
        .controlSize(large ? .extraLarge : .regular)
        .alert("Impossibile avviare", isPresented: .constant(error != nil)) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }

    /// Avvia il gioco (anche dal controller). Gli errori sono già scritti per l'utente.
    static func start(_ game: Game, bottles: BottleStore, engines: EngineStore, settings: AppSettings,
                      runner: WineRunner) async throws {
        guard let bottle = bottles.bottle(game.bottleID), bottles.isAvailable(bottle) else {
            throw RMGError.message(String(localized: "Il container «\(game.bottleName)» non è disponibile: collega il suo disco."))
        }
        guard let engine = engines.engine(bottle.file.engine ?? settings.defaultEngine) else {
            throw RMGError.message(String(localized: "Servono i componenti Windows: preparali in Impostazioni → Avanzate."))
        }
        try await runner.play(game, in: bottle, engine: engine)
    }
}

/// Avviso dei giochi appena aggiunti da soli alla libreria (vedi `LibraryStore.importInstalled`). Sparisce dopo qualche secondo.
private struct ImportedBanner: View {
    @Environment(LibraryStore.self) private var library

    var body: some View {
        let names = library.justImported.compactMap { library.game($0)?.name }
        if !names.isEmpty {
            HStack(spacing: 10) {
                Image(systemName: "sparkles").foregroundStyle(.tint)
                Text(names.count == 1 ? "Aggiunto alla libreria: \(names[0])" : "Aggiunti alla libreria: \(names.formatted(.list(type: .and)))")
                    .lineLimit(2)
                Button("Chiudi", systemImage: "xmark") { library.justImported = [] }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
            .font(.callout.weight(.medium))
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .capsule)
            .padding(.top, 12)
            .transition(.move(edge: .top).combined(with: .opacity))
            .task(id: library.justImported) {
                try? await Task.sleep(for: .seconds(12))
                withAnimation(.smooth) { library.justImported = [] }
            }
        }
    }
}
