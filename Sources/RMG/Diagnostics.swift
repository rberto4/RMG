import Foundation

/// Lettura dei log di Wine, che con la modalità diagnostica arrivano a centinaia di MB: si legge solo la coda.
nonisolated enum LogFile {
    /// Ultimi `maxBytes` del file e se è stato tagliato.
    static func tail(_ url: URL, maxBytes: Int) -> (text: String, truncated: Bool) {
        guard let h = try? FileHandle(forReadingFrom: url) else { return ("", false) }
        defer { try? h.close() }
        let end = (try? h.seekToEnd()) ?? 0
        let start = end > UInt64(maxBytes) ? end - UInt64(maxBytes) : 0
        try? h.seek(toOffset: start)
        let data = (try? h.readToEnd()) ?? Data()
        return (String(decoding: data, as: UTF8.self), start > 0)
    }

    static func size(_ url: URL) -> Int {
        (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
    }
}

/// Diagnostica rapida quando un gioco si chiude entro pochi secondi.
nonisolated struct Diagnosis: Sendable {
    var errorLines: [String]
    var hints: [String]
    /// Renderer con cui riprovare, se il log indica chiaramente quello giusto.
    var suggestedRenderer: Renderer?

    static let quickExit: TimeInterval = 20

    /// La diagnosi la chiedono le viste a ogni aggiornamento: la calcolo una volta per log (e dimensione) e impostazioni.
    @MainActor private static var cache: [String: Diagnosis] = [:]

    @MainActor
    static func cached(log: URL, settings: RunSettings, hadOrphan: Bool) -> Diagnosis {
        let key = "\(log.path)|\(LogFile.size(log))|\(settings.renderer.rawValue)|\(settings.metalFX)|\(settings.diagnostic)|\(hadOrphan)"
        if let d = cache[key] { return d }
        let d = analyze(log: log, settings: settings, hadOrphan: hadOrphan)
        if cache.count > 50 { cache.removeAll() }
        cache[key] = d
        return d
    }

    static func analyze(log: URL, settings: RunSettings, hadOrphan: Bool) -> Diagnosis {
        let text = LogFile.tail(log, maxBytes: 4_000_000).text
        let lines = text.split(separator: "\n").map(String.init)
        let errors = lines.filter { $0.contains("err:") || $0.contains("err:  ") }.suffix(12)
        let lower = text.lowercased()
        var hints: [String] = []
        var suggested: Renderer?

        if !Rosetta.isInstalled {
            hints.append(String(localized: "Rosetta 2 non è installata: i giochi Windows non possono girare. Installala da Impostazioni."))
        }
        if lower.contains("failed to create vulkan instance") {
            hints.append(String(localized: "Vulkan non si avvia (DXVK/MoltenVK). Prova con la grafica D3DMetal."))
        }
        if settings.renderer == .d3dmetal && (lower.contains("d3d11corecreatedevice") || (lower.contains("d3d10") && lower.contains("err"))) {
            hints.append(String(localized: "Il programma usa Direct3D 10, che D3DMetal non supporta (capita spesso con launcher e installer): usa DXVK."))
            suggested = .dxvk
        }
        if (settings.renderer == .dxmt || settings.renderer == .dxvk) && lower.contains("d3d12") {
            hints.append(String(localized: "Il programma usa DirectX 12: con \(settings.renderer.title) non funziona, usa D3DMetal."))
            suggested = .d3dmetal
        }
        if settings.metalFX && (lower.contains("newcomputepipelinestatewithdescriptor") || lower.contains("nsinvalidargumentexception")) {
            hints.append(String(localized: "D3DMetal è andato in crash con MetalFX attivo (su macOS 27 è instabile): spegni «MetalFX al posto di DLSS» nelle impostazioni e riprova."))
        }
        if lower.contains("battleye") || lower.contains("beservice") || lower.contains("easyanticheat") {
            hints.append(String(localized: "È intervenuto un anti-cheat (BattlEye o Easy Anti-Cheat): disattivalo nelle impostazioni del launcher o con l'argomento di avvio indicato dallo sviluppatore. Vedi la Guida."))
        }
        if hadOrphan {
            hints.append(String(localized: "Prima dell'avvio c'era un processo bloccato dello stesso container: l'ho chiuso. Riprova."))
        }
        if !settings.diagnostic {
            hints.append(String(localized: "Per avere più dettagli attiva «Modalità diagnostica» nelle impostazioni e riprova."))
        }
        let tail = errors.isEmpty ? Array(lines.filter { !$0.hasPrefix("[RMG]") }.suffix(8)) : Array(errors)
        return Diagnosis(errorLines: tail, hints: hints, suggestedRenderer: suggested)
    }
}
