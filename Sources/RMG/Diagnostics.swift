import Foundation

/// Diagnostica rapida quando un gioco si chiude entro pochi secondi.
nonisolated struct Diagnosis: Sendable {
    var errorLines: [String]
    var hints: [String]
    /// Renderer con cui riprovare, se il log indica chiaramente quello giusto.
    var suggestedRenderer: Renderer?

    static let quickExit: TimeInterval = 20

    static func analyze(log: URL, settings: RunSettings, hadOrphan: Bool) -> Diagnosis {
        let text = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        let lines = text.split(separator: "\n").map(String.init)
        let errors = lines.filter { $0.contains("err:") || $0.contains("err:  ") }.suffix(12)
        let lower = text.lowercased()
        var hints: [String] = []
        var suggested: Renderer?

        if !Rosetta.isInstalled {
            hints.append("Rosetta 2 non è installata: i giochi Windows non possono girare. Installala da Impostazioni.")
        }
        if lower.contains("failed to create vulkan instance") {
            hints.append("Vulkan non si avvia (DXVK/MoltenVK). Prova con la grafica D3DMetal.")
        }
        if settings.renderer == .d3dmetal && (lower.contains("d3d11corecreatedevice") || (lower.contains("d3d10") && lower.contains("err"))) {
            hints.append("Il programma usa Direct3D 10, che D3DMetal non supporta (capita spesso con launcher e installer): usa DXVK.")
            suggested = .dxvk
        }
        if (settings.renderer == .dxmt || settings.renderer == .dxvk) && lower.contains("d3d12") {
            hints.append("Il programma usa DirectX 12: con \(settings.renderer.title) non funziona, usa D3DMetal.")
            suggested = .d3dmetal
        }
        if settings.metalFX && (lower.contains("newcomputepipelinestatewithdescriptor") || lower.contains("nsinvalidargumentexception")) {
            hints.append("D3DMetal è andato in crash con MetalFX attivo (su macOS 27 è instabile): spegni «MetalFX al posto di DLSS» nelle impostazioni e riprova.")
        }
        if lower.contains("battleye") || lower.contains("beservice") || lower.contains("easyanticheat") {
            hints.append("È intervenuto un anti-cheat (BattlEye o Easy Anti-Cheat): disattivalo nelle impostazioni del launcher o con l'argomento di avvio indicato dallo sviluppatore. Vedi la Guida.")
        }
        if hadOrphan {
            hints.append("Prima dell'avvio c'era un processo bloccato dello stesso container: l'ho chiuso. Riprova.")
        }
        if !settings.diagnostic {
            hints.append("Per avere più dettagli attiva «Modalità diagnostica» nelle impostazioni e riprova.")
        }
        let tail = errors.isEmpty ? Array(lines.filter { !$0.hasPrefix("[RMG]") }.suffix(8)) : Array(errors)
        return Diagnosis(errorLines: tail, hints: hints, suggestedRenderer: suggested)
    }
}
