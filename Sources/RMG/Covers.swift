import AppKit
import CoreImage
import SwiftUI
import UniformTypeIdentifiers

// MARK: - SteamGridDB (opzionale, serve una API key)

nonisolated enum SteamGridDB {
    struct Item: Decodable { let id: Int?; let url: String? }
    struct Response: Decodable { let success: Bool; let data: [Item]? }

    /// Cerca il gioco per nome e scarica copertina verticale e sfondo. Invia a SteamGridDB solo il nome del gioco.
    @concurrent
    static func fetch(name: String, key: String) async throws -> (cover: Data?, hero: Data?) {
        let term = name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? name
        let search = try await get("search/autocomplete/\(term)", key: key)
        guard let id = search.first?.id else { throw RMGError.message("SteamGridDB non conosce «\(name)».") }
        let grids = try await get("grids/game/\(id)?dimensions=600x900,660x930,342x482", key: key)
        let heroes = (try? await get("heroes/game/\(id)", key: key)) ?? []
        return (try await download(grids.first?.url), try await download(heroes.first?.url))
    }

    private static func get(_ path: String, key: String) async throws -> [Item] {
        guard let url = URL(string: "https://www.steamgriddb.com/api/v2/\(path)") else { return [] }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: req)
        if (response as? HTTPURLResponse)?.statusCode == 401 { throw RMGError.message("API key di SteamGridDB non valida.") }
        return (try? JSONDecoder().decode(Response.self, from: data).data) ?? []
    }

    private static func download(_ string: String?) async throws -> Data? {
        guard let string, let url = URL(string: string) else { return nil }
        return try await URLSession.shared.data(from: url).0
    }
}

// MARK: - Immagini

enum ArtCache {
    private static var images: [URL: NSImage] = [:]

    static func image(_ url: URL?) -> NSImage? {
        guard let url else { return nil }
        if let img = images[url] { return img }
        let img = NSImage(contentsOf: url)
        images[url] = img
        return img
    }

    /// Colore medio dell'immagine, un po' più saturo: è il colore d'accento della scheda gioco.
    static func accent(_ image: NSImage?) -> Color? {
        guard let image, let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let ci = CIImage(cgImage: cg)
        guard let filter = CIFilter(name: "CIAreaAverage", parameters: [kCIInputImageKey: ci, kCIInputExtentKey: CIVector(cgRect: ci.extent)]),
              let out = filter.outputImage else { return nil }
        var px = [UInt8](repeating: 0, count: 4)
        CIContext().render(out, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
        let ns = NSColor(red: CGFloat(px[0]) / 255, green: CGFloat(px[1]) / 255, blue: CGFloat(px[2]) / 255, alpha: 1)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ns.usingColorSpace(.deviceRGB)?.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return Color(hue: h, saturation: min(1, s * 1.4 + 0.1), brightness: max(0.45, min(0.85, b * 1.2)))
    }
}

/// Copertina 2:3 con segnaposto elegante quando manca l'immagine.
struct CoverView: View {
    let game: Game
    var dimmed = false
    @Environment(LibraryStore.self) private var library
    @Environment(AppSettings.self) private var settings

    var body: some View {
        let image = ArtCache.image(library.artURL(game, .cover, settings: settings))
        // La misura la decide il riquadro 2:3 vuoto; l'immagine lo riempie da sopra ed è ritagliata.
        // Se fosse l'immagine (scaledToFill) a dare la misura, una copertina non 2:3 sborderebbe dalla colonna.
        Color.clear
            .aspectRatio(2 / 3, contentMode: .fit)
            .overlay {
                if let image {
                    Image(nsImage: image).resizable().scaledToFill()
                } else {
                    Placeholder(name: game.name)
                }
            }
            .clipShape(.rect(cornerRadius: 16))
        .saturation(dimmed ? 0 : 1)
        .opacity(dimmed ? 0.55 : 1)
        .accessibilityLabel(game.name)
    }
}

struct Placeholder: View {
    let name: String

    var body: some View {
        let hue = Double(abs(name.hashValueStable) % 360) / 360
        LinearGradient(colors: [Color(hue: hue, saturation: 0.55, brightness: 0.55),
                                Color(hue: (hue + 0.12).truncatingRemainder(dividingBy: 1), saturation: 0.7, brightness: 0.25)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: "gamecontroller.fill").font(.title2).opacity(0.6)
                    Text(name).font(.title2.weight(.bold)).lineLimit(3).minimumScaleFactor(0.6)
                }
                .foregroundStyle(.white)
                .padding(16)
            }
    }
}

extension String {
    /// Hash stabile tra un avvio e l'altro (hashValue cambia a ogni esecuzione).
    nonisolated var hashValueStable: Int {
        unicodeScalars.reduce(5381) { ($0 &* 33) &+ Int($1.value) }
    }
}

/// Accetta un'immagine trascinata (file o dati) e la salva come copertina o sfondo.
struct ArtDropModifier: ViewModifier {
    let gameID: UUID
    let kind: LibraryStore.ArtKind
    @Environment(LibraryStore.self) private var library
    @Environment(AppSettings.self) private var settings
    @ViewState private var targeted = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if targeted {
                    RoundedRectangle(cornerRadius: 16).strokeBorder(.tint, lineWidth: 3)
                }
            }
            .onDrop(of: [.fileURL, .image], isTargeted: $targeted) { providers in
                guard let p = providers.first else { return false }
                if p.canLoadObject(ofClass: URL.self) {
                    _ = p.loadObject(ofClass: URL.self) { url, _ in
                        guard let url else { return }
                        Task { @MainActor in library.setArt(fromFile: url, kind: kind, for: gameID, settings: settings) }
                    }
                } else {
                    p.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                        guard let data, let png = NSImage(data: data)?.pngData else { return }
                        Task { @MainActor in library.setArt(png, ext: "png", kind: kind, for: gameID, settings: settings) }
                    }
                }
                return true
            }
    }
}

extension NSImage {
    nonisolated var pngData: Data? {
        guard let tiff = tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }
}
