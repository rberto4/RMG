import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Impostazioni → Avanzate: stato dei componenti che fanno girare i giochi Windows e aggiornamento di D3DMetal.
/// I componenti si importano da soli al primo avvio; qui c'è solo quello che può servire raramente.
struct ComponentsSection: View {
    @Environment(EngineStore.self) private var engines
    @Environment(AppSettings.self) private var settings
    @Environment(WineRunner.self) private var runner
    @ViewState private var confirmRestore = false

    var body: some View {
        Section {
            if engines.importing != nil {
                ProgressView(value: engines.importProgress) { Text(engines.importStep) }
                Button("Annulla", role: .cancel) { engines.cancelImport() }
            } else if let engine = engines.engine(settings.defaultEngine) {
                LabeledContent("Componenti Windows") { StatusBadge(text: String(localized: "Pronti"), color: .green) }
                LabeledContent("Grafica D3DMetal", value: engine.info.d3dmetalVersion ?? "assente")
                d3dmetal(engine)
            } else {
                LabeledContent("Componenti Windows") { StatusBadge(text: String(localized: "Mancanti"), color: .orange) }
                if engines.sources.isEmpty {
                    Text("Non trovo sul Mac i componenti da importare.")
                        .font(.callout).foregroundStyle(.secondary)
                    Button("Controlla di nuovo") { engines.reload(); engines.importIfNeeded(settings: settings) }
                } else {
                    Button("Prepara i componenti") { engines.importIfNeeded(settings: settings) }
                        .buttonStyle(.glassProminent)
                }
            }
            if let error = engines.importError {
                Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
            }
            LabeledContent("Rosetta 2") {
                if Rosetta.isInstalled {
                    StatusBadge(text: String(localized: "Installata"), color: .green)
                } else {
                    Button("Installa Rosetta") { Task { _ = await Rosetta.install() } }
                }
            }
            LabeledContent("Cartelle") {
                HStack {
                    Button("Dati dell'app") { NSWorkspace.shared.activateFileViewerSelecting([Paths.appSupport]) }
                    Button("Log") {
                        Paths.ensure(Paths.logs)
                        NSWorkspace.shared.activateFileViewerSelecting([Paths.logs])
                    }
                }
            }
        } header: {
            Text("Avanzate")
        } footer: {
            Text("Per aggiornare la grafica scegli il DMG di un nuovo Game Porting Toolkit di Apple: la versione attuale resta salvata.")
        }
    }

    @ViewBuilder private func d3dmetal(_ engine: Engine) -> some View {
        let busy = engines.updatingD3DMetal != nil
        let gamesRunning = !runner.running.isEmpty
        let backup = EngineStore.d3dmetalVersion(at: engine.d3dmetalBackup) ?? ""
        HStack(spacing: 10) {
            Button("Aggiorna da Game Porting Toolkit…", systemImage: "arrow.down.circle") { pickDMG(engine) }
                .disabled(busy || gamesRunning)
            if engine.hasD3DMetalBackup {
                Button("Ripristina \(backup)", systemImage: "arrow.uturn.backward") { confirmRestore = true }
                    .disabled(busy || gamesRunning)
            }
            if busy { ProgressView().controlSize(.small); Text(engines.d3dmetalStep).font(.callout).foregroundStyle(.secondary) }
        }
        .alert("Ripristinare D3DMetal \(backup)?", isPresented: $confirmRestore) {
            Button("Ripristina") { engines.restoreD3DMetal(engine) }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("La versione attuale (\(engine.info.d3dmetalVersion ?? "?")) va nel Cestino e torna quella salvata prima dell'aggiornamento.")
        }
        if gamesRunning {
            Text("Chiudi i giochi aperti per aggiornare la grafica.").font(.caption).foregroundStyle(.secondary)
        } else if let msg = engines.d3dmetalMessage, !busy {
            Text(msg).font(.callout)
        }
    }

    private func pickDMG(_ engine: Engine) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "dmg")].compactMap { $0 }
        panel.directoryURL = Paths.home.appending(path: "Downloads")
        panel.message = String(localized: "Scegli il DMG di Game Porting Toolkit scaricato da Apple.")
        panel.prompt = String(localized: "Aggiorna")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        engines.updateD3DMetal(engine, from: url)
    }
}
