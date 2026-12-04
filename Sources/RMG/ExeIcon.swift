import AppKit
import Foundation

/// Legge l'icona di un programma Windows (.exe) dalle sue risorse, senza eseguirlo.
/// Formato PE: directory delle risorse → primo RT_GROUP_ICON → le sue immagini RT_ICON, rimontate in un file .ico.
nonisolated enum ExeIcon {
    /// Oltre questa dimensione non leggo il file (gli eseguibili dei launcher pesano pochi MB).
    static let maxFileSize = 400_000_000

    /// L'icona come dati .ico (NSImage li legge), o nil se il programma non ne ha.
    static func icoData(from url: URL) -> Data? {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= maxFileSize,
              let data = try? Data(contentsOf: url, options: .alwaysMapped) else { return nil }
        return PE(data)?.groupIcon()
    }

    /// L'immagine più grande dell'icona, come PNG.
    static func png(from url: URL) -> Data? {
        guard let ico = icoData(from: url), let image = NSImage(data: ico) else { return nil }
        let best = image.representations.max { $0.pixelsWide * $0.pixelsHigh < $1.pixelsWide * $1.pixelsHigh }
        if let bitmap = best as? NSBitmapImageRep { return bitmap.representation(using: .png, properties: [:]) }
        return image.pngData
    }

    /// Lettura minima (e prudente: ogni accesso è controllato) di un file PE.
    private struct PE {
        let data: Data
        let sections: [(va: Int, size: Int, raw: Int, rawSize: Int)]
        let resourceRVA: Int

        init?(_ data: Data) {
            self.data = data
            func u16(_ o: Int) -> Int? { Self.read(data, o, 2) }
            func u32(_ o: Int) -> Int? { Self.read(data, o, 4) }
            guard u16(0) == 0x5A4D, let pe = u32(0x3C), u32(pe) == 0x0000_4550,
                  let count = u16(pe + 6), let optSize = u16(pe + 20), let magic = u16(pe + 24) else { return nil }
            let opt = pe + 24
            let dirs = opt + (magic == 0x20B ? 112 : 96)
            guard let rva = u32(dirs + 2 * 8), rva > 0 else { return nil }
            resourceRVA = rva
            var list: [(Int, Int, Int, Int)] = []
            let table = opt + optSize
            for i in 0..<min(count, 96) {
                let s = table + i * 40
                guard let vs = u32(s + 8), let va = u32(s + 12), let rs = u32(s + 16), let raw = u32(s + 20) else { return nil }
                list.append((va, max(vs, rs), raw, rs))
            }
            sections = list.map { (va: $0.0, size: $0.1, raw: $0.2, rawSize: $0.3) }
        }

        static func read(_ d: Data, _ offset: Int, _ n: Int) -> Int? {
            guard offset >= 0, offset + n <= d.count else { return nil }
            var v = 0
            for i in 0..<n { v |= Int(d[d.startIndex + offset + i]) << (8 * i) }
            return v
        }

        func offset(rva: Int) -> Int? {
            for s in sections where rva >= s.va && rva < s.va + s.size {
                let o = rva - s.va
                return o < s.rawSize ? s.raw + o : nil
            }
            return nil
        }

        /// Voci di una directory delle risorse: (id o nome, è una sottodirectory, offset relativo alla radice).
        func entries(_ dirRVA: Int) -> [(id: Int, isDir: Bool, target: Int)] {
            guard let o = offset(rva: resourceRVA + dirRVA),
                  let named = Self.read(data, o + 12, 2), let ids = Self.read(data, o + 14, 2) else { return [] }
            var result: [(Int, Bool, Int)] = []
            for i in 0..<min(named + ids, 4096) {
                let e = o + 16 + i * 8
                guard let name = Self.read(data, e, 4), let target = Self.read(data, e + 4, 4) else { break }
                result.append((name & 0x7FFF_FFFF, target & 0x8000_0000 != 0, target & 0x7FFF_FFFF))
            }
            return result.map { (id: $0.0, isDir: $0.1, target: $0.2) }
        }

        /// Dati della prima risorsa (prima lingua) sotto una voce di secondo livello.
        func firstData(under entry: (id: Int, isDir: Bool, target: Int)) -> Data? {
            var current = entry
            for _ in 0..<3 where current.isDir {
                guard let next = entries(current.target).first else { return nil }
                current = next
            }
            guard !current.isDir, let leaf = offset(rva: resourceRVA + current.target),
                  let rva = Self.read(data, leaf, 4), let size = Self.read(data, leaf + 4, 4),
                  size > 0, size < 20_000_000, let start = offset(rva: rva), start + size <= data.count else { return nil }
            return data.subdata(in: data.startIndex + start ..< data.startIndex + start + size)
        }

        func groupIcon() -> Data? {
            let top = entries(0)
            guard let groups = top.first(where: { $0.id == 14 && $0.isDir }),   // RT_GROUP_ICON
                  let icons = top.first(where: { $0.id == 3 && $0.isDir }),     // RT_ICON
                  let group = entries(groups.target).first, let dir = firstData(under: group),
                  let count = Self.read(dir, 4, 2), count > 0, count < 64 else { return nil }
            let iconEntries = entries(icons.target)
            var header = Data([0, 0, 1, 0, UInt8(count & 0xFF), UInt8(count >> 8)])
            var images: [Data] = []
            for i in 0..<count {
                let e = 6 + i * 14
                guard e + 14 <= dir.count, let id = Self.read(dir, e + 12, 2),
                      let entry = iconEntries.first(where: { $0.id == id }), let image = firstData(under: entry) else { return nil }
                images.append(image)
            }
            var offset = 6 + 16 * count
            for (i, image) in images.enumerated() {
                let e = dir.startIndex + 6 + i * 14
                header.append(dir.subdata(in: e ..< e + 8))            // larghezza, altezza, colori, riservato, piani, bit
                header.append(contentsOf: le32(image.count))
                header.append(contentsOf: le32(offset))
                offset += image.count
            }
            return images.reduce(header, +)
        }

        private func le32(_ v: Int) -> [UInt8] { (0..<4).map { UInt8((v >> (8 * $0)) & 0xFF) } }
    }
}
