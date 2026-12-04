import AppKit
import SwiftUI

struct LibraryView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(BottleStore.self) private var bottles
    @Environment(AppSettings.self) private var settings
    @Environment(EngineStore.self) private var engines
    @ViewState private var path: [UUID] = []
    @ViewState private var query = ""
    @ViewState private var bottleFilter: UUID?
    @ViewState private var showAdd = false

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
                            .disabled(engines.engines.isEmpty || settings.libraryRoot == nil)
                        if engines.engines.isEmpty {
                            Text("Sto preparando i componenti Windows: un attimo.").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 36) {
                            if browsing, let hero = library.lastPlayed {
                                HeroView(game: hero) { path = [hero.id] }
                            }
                            if browsing, recent.count > 1 {
                                VStack(alignment: .leading, spacing: 14) {
                                    SectionHeader(title: "Continua a giocare").padding(.horizontal, 28)
                                    ScrollView(.horizontal) {
                                        LazyHStack(spacing: 18) {
                                            ForEach(recent) { game in
                                                WideGameCard(game: game) { path = [game.id] }
                                            }
                                        }
                                        .padding(.horizontal, 28)
                                        .padding(.vertical, 10)
                                    }
                                    .scrollIndicators(.never)
                                }
                            }
                            VStack(alignment: .leading, spacing: 16) {
                                SectionHeader(title: browsing ? "Tutti i giochi" : "Risultati", detail: "\(filtered.count)")
                                if filtered.isEmpty {
                                    ContentUnavailableView.search(text: query).frame(maxWidth: .infinity)
                                }
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 168, maximum: 220), spacing: 24)], spacing: 30) {
                                    ForEach(filtered) { game in
                                        GameCard(game: game) { path = [game.id] }
                                    }
                                }
                            }
                            .padding(.horizontal, 28)
                            .padding(.top, browsing && library.lastPlayed != nil ? 0 : 12)
                        }
                        .padding(.bottom, 36)
                    }
                    // Con l'hero, l'immagine passa sotto la barra degli strumenti.
                    .ignoresSafeArea(edges: browsing && library.lastPlayed != nil ? .top : [])
                    .scrollEdgeEffectHidden(browsing && library.lastPlayed != nil, for: .top)
                }
            }
            .rmgBackground()
            .navigationTitle("Libreria")
            .navigationDestination(for: UUID.self) { GameDetailView(gameID: $0) }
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
                        .disabled(engines.engines.isEmpty || settings.libraryRoot == nil)
                }
            }
        }
        .sheet(isPresented: $showAdd) {
            AddGameWizard { id in path = [id] }
        }
    }
}

// MARK: - Hero (ultimo gioco giocato)

struct HeroView: View {
    let game: Game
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
                    Button("Dettagli", systemImage: "info.circle", action: open)
                        .buttonStyle(.soft)
                        .controlSize(.extraLarge)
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
                        Text(runner.runningGame(game.id) != nil ? "In gioco" : game.playSeconds.playTimeText)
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
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .accessibilityLabel(game.name)
    }
}

// MARK: - Copertina nella griglia

struct GameCard: View {
    let game: Game
    let open: () -> Void
    @Environment(LibraryStore.self) private var library
    @Environment(BottleStore.self) private var bottles
    @Environment(AppSettings.self) private var settings
    @Environment(WineRunner.self) private var runner
    @ViewState private var hover: CGPoint?
    @ViewState private var confirmRemove = false

    var body: some View {
        let available = settings.libraryRoot != nil && bottles.bottle(game.bottleID).map(bottles.isAvailable) == true
        let running = runner.runningGame(game.id) != nil
        VStack(alignment: .leading, spacing: 10) {
            Button(action: open) {
                CoverView(game: game, dimmed: !available)
                    .overlay(alignment: .topTrailing) {
                        if running {
                            StatusBadge(text: "In gioco", color: .green).padding(8)
                        } else if !available {
                            StatusBadge(text: "Disco non collegato", color: .orange).padding(8)
                        }
                    }
                    .glassRim(cornerRadius: 16)
                    .shadow(color: .black.opacity(hover == nil ? 0.25 : 0.45), radius: hover == nil ? 8 : 18, y: hover == nil ? 4 : 10)
                    .rotation3DEffect(.degrees(tilt.x), axis: (x: 0, y: 1, z: 0))
                    .rotation3DEffect(.degrees(tilt.y), axis: (x: 1, y: 0, z: 0))
                    .scaleEffect(hover == nil ? 1 : 1.04)
                    .animation(.spring(duration: 0.35), value: hover)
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
                    guard let bottle, let engine else { return }
                    starting = true
                    Task {
                        do { try await runner.play(game, in: bottle, engine: engine) } catch { self.error = error.localizedDescription }
                        starting = false
                    }
                }
                .buttonStyle(.glassProminent)
                .disabled(bottle.map(bottles.isAvailable) != true || engine == nil || settings.libraryRoot == nil || starting)
            }
        }
        .controlSize(large ? .extraLarge : .regular)
        .alert("Impossibile avviare", isPresented: .constant(error != nil)) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }
}
