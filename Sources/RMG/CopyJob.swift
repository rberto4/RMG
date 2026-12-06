import Foundation
import SwiftUI

/// Copia (o sposta) una cartella grande con avanzamento, stima del tempo, annullamento e verifica finale.
/// Usata per importare la cartella di un gioco e per spostare la Libreria RMG o un container.
@Observable
final class CopyJob {
    enum State: Equatable {
        case idle, measuring, copying, verifying, done
        case failed(String)
    }

    let source: URL
    let destination: URL
    /// Stesso volume: basta rinominare (istantaneo). Altrimenti si copia e l'originale resta dov'è.
    let move: Bool

    private(set) var state = State.idle
    private(set) var totalBytes: Int64 = 0
    private(set) var copiedBytes: Int64 = 0
    private(set) var started = Date.now
    private var task: Task<Void, Never>?

    init(source: URL, destination: URL, move: Bool) {
        self.source = source
        self.destination = destination
        self.move = move
    }

    var progress: Double { totalBytes > 0 ? min(1, Double(copiedBytes) / Double(totalBytes)) : 0 }
    var isRunning: Bool { [.measuring, .copying, .verifying].contains(state) }

    var remainingText: String? {
        guard state == .copying, copiedBytes > 50_000_000 else { return nil }
        let elapsed = Date.now.timeIntervalSince(started)
        let rate = Double(copiedBytes) / max(elapsed, 1)
        let left = Double(totalBytes - copiedBytes) / max(rate, 1)
        let f = DateComponentsFormatter()
        f.allowedUnits = left > 3600 ? [.hour, .minute] : [.minute, .second]
        f.unitsStyle = .short
        return String(localized: "circa \(f.string(from: left) ?? "?") · \(Paths.bytes(Int64(rate)))/s")
    }

    static func sameVolume(_ a: URL, _ b: URL) -> Bool {
        let ua = VolumeInfo.of(a)?.uuid, ub = VolumeInfo.of(b.deletingLastPathComponent())?.uuid ?? VolumeInfo.of(b)?.uuid
        return ua != nil && ua == ub
    }

    func start(completion: @escaping (Bool) -> Void) {
        guard task == nil else { return }
        task = Task {
            let ok = await run()
            task = nil
            completion(ok)
        }
    }

    func cancel() { task?.cancel() }

    private func run() async -> Bool {
        let fm = FileManager.default
        // Destinazione: deve non esistere oppure essere una cartella vuota (es. creata nel Finder).
        var createdDestination = true
        if Paths.exists(destination) {
            let items = (try? fm.contentsOfDirectory(atPath: destination.path).filter { $0 != ".DS_Store" }) ?? ["?"]
            guard items.isEmpty else {
                state = .failed(String(localized: "«\(destination.lastPathComponent)» esiste già nella destinazione e non è vuota."))
                return false
            }
            createdDestination = false
            if move { try? fm.removeItem(at: destination.appending(path: ".DS_Store")); rmdir(destination.path) } // rmdir: solo se vuota
        }
        if destination.standardizedFileURL.path.hasPrefix(source.standardizedFileURL.path + "/") {
            state = .failed(String(localized: "La destinazione è dentro la cartella da copiare."))
            return false
        }
        Paths.ensure(destination.deletingLastPathComponent())

        if move {
            do {
                try fm.moveItem(at: source, to: destination)
                state = .done
                return true
            } catch {
                state = .failed(error.localizedDescription)
                return false
            }
        }

        state = .measuring
        let sourceStats = await Self.measure(source)
        totalBytes = sourceStats.bytes
        let free = VolumeInfo.of(destination.deletingLastPathComponent())?.freeBytes ?? 0
        if free < totalBytes + 1_000_000_000 {
            state = .failed(String(localized: "Spazio insufficiente: servono \(Paths.bytes(totalBytes)), liberi \(Paths.bytes(free))."))
            return false
        }

        state = .copying
        started = .now
        // Avanzamento dallo spazio libero del disco di destinazione: una sola lettura, invece di `du` su tutta
        // la copia ogni due secondi (su 100 GB di file è lavoro di disco che rallenta la copia stessa).
        // Se nel frattempo altro scrive sullo stesso disco l'avanzamento è approssimato, ma la verifica finale no.
        let volume = destination.deletingLastPathComponent()
        let baseline = Self.availableBytes(volume)
        let poller = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                copiedBytes = min(totalBytes, max(0, baseline - Self.availableBytes(volume)))
            }
        }
        defer { poller.cancel() }
        let status: Int32
        do {
            status = try await Shell.run(URL(filePath: "/usr/bin/ditto"), [source.path, destination.path])
        } catch {
            // Annullato: rimuovo la copia parziale creata da questa operazione (non la cartella vuota scelta dall'utente).
            if createdDestination {
                try? fm.removeItem(at: destination)
            } else {
                for item in (try? fm.contentsOfDirectory(at: destination, includingPropertiesForKeys: nil)) ?? [] {
                    try? fm.removeItem(at: item)
                }
            }
            state = .failed(String(localized: "Copia annullata."))
            return false
        }
        guard status == 0 else {
            state = .failed(String(localized: "Copia non riuscita (ditto, codice \(status)). La copia parziale è in \(destination.path)."))
            return false
        }

        state = .verifying
        let destStats = await Self.measure(destination)
        guard destStats.files == sourceStats.files, destStats.bytes == sourceStats.bytes else {
            state = .failed(String(localized: "Verifica fallita: \(destStats.files)/\(sourceStats.files) file, \(Paths.bytes(destStats.bytes)) su \(Paths.bytes(sourceStats.bytes)). L'originale non è stato toccato."))
            return false
        }
        copiedBytes = totalBytes
        state = .done
        return true
    }

    /// Spazio disponibile sul volume (senza la parte "eliminabile" di APFS, che cambierebbe da sola).
    nonisolated static func availableBytes(_ url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity) ?? 0)
    }

    /// Numero di file e byte totali (dimensione logica), per confrontare origine e copia.
    @concurrent
    static func measure(_ url: URL) async -> (files: Int, bytes: Int64) {
        measureSync(url)
    }

    nonisolated private static func measureSync(_ url: URL) -> (files: Int, bytes: Int64) {
        var files = 0, bytes: Int64 = 0
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey]
        guard let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: keys) else { return (0, 0) }
        for case let f as URL in e {
            // File di servizio di macOS (AppleDouble su exFAT, .DS_Store del Finder): non contano.
            let name = f.lastPathComponent
            if name.hasPrefix("._") || name == ".DS_Store" { continue }
            guard let v = try? f.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
            files += 1
            bytes += Int64(v.fileSize ?? 0)
        }
        return (files, bytes)
    }
}

/// Stato di una copia: misura, avanzamento con tempo stimato, verifica, esito. Usata da tutte le finestre di copia.
struct CopyProgressView: View {
    let job: CopyJob
    let doneText: String

    var body: some View {
        switch job.state {
        case .measuring: ProgressView { Text("Calcolo la dimensione…") }
        case .copying:
            ProgressView(value: job.progress) {
                Text("\(Paths.bytes(job.copiedBytes)) di \(Paths.bytes(job.totalBytes))")
            } currentValueLabel: { Text(job.remainingText ?? "") }
        case .verifying: ProgressView { Text("Verifico la copia file per file…") }
        case .done: Label(doneText, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .failed(let msg): Label(msg, systemImage: "xmark.octagon.fill").foregroundStyle(.red)
        case .idle: EmptyView()
        }
    }
}
