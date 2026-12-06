import SwiftUI

/// Impostazioni di un container.
struct BottleSettingsForm: View {
    let bottle: Bottle
    @Environment(BottleStore.self) private var bottles
    @Environment(EngineStore.self) private var engines
    @Environment(WineRunner.self) private var runner

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(title: String(localized: "Impostazioni"))
            RunSettingsSections(
                value: Binding(
                    get: { bottle.file.settings },
                    set: { new in
                        var b = bottle
                        let retinaChanged = new.retina != b.file.settings.retina
                        b.file.settings = new
                        bottles.save(b)
                        // Retina vive nel registro di Windows: al cambio lo scrivo subito.
                        if retinaChanged, let engine = engines.engine(b.file.engine) {
                            Task { await runner.applyRetina(new.retina, in: b, engine: engine) }
                        }
                    }),
                renderers: engines.engine(bottle.file.engine)?.info.renderers ?? Renderer.allCases,
                showRetina: true,
                cards: true)
            .disabled(runner.isActive(bottle))
            if runner.isActive(bottle) {
                Text("Chiudi i programmi del container per cambiare le impostazioni.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// Grafica e opzioni essenziali; il resto sta in «Avanzate» (chiusa per default). Usata da container e giochi.
struct RunSettingsSections: View {
    @Binding var value: RunSettings
    let renderers: [Renderer]
    var showRetina = false
    /// true: schede come il resto della pagina del container; false: sezioni di un `Form` raggruppato.
    var cards = false
    @ViewState private var showAdvanced = false
    @ViewState private var envText = ""

    var body: some View {
        Group {
            if cards {
                VStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 12) { essentials }
                        .rmgCard(padding: 16)
                    advanced.rmgCard(padding: 16)
                }
            } else {
                Section { essentials }
                Section { advanced }
            }
        }
        .onAppear {
            envText = value.env.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "\n")
        }
    }

    @ViewBuilder private var essentials: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Grafica")
                Text(value.renderer.summary).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Picker("Grafica", selection: $value.renderer) {
                ForEach(renderers) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        }
        if cards { Divider() }
        toggle(String(localized: "Mostra FPS"), $value.metalHUD, String(localized: "Mostra FPS e uso della GPU sopra il gioco."))
        if showRetina {
            if cards { Divider() }
            toggle(String(localized: "Modalità Retina"), $value.retina, String(localized: "Risoluzione piena dello schermo: più nitido, ma più pesante."))
        }
    }

    private var advanced: some View {
        DisclosureGroup(isExpanded: $showAdvanced) {
            VStack(alignment: .leading, spacing: 12) {
                toggle("ESync", $value.esync, String(localized: "Sincronizzazione veloce tra i thread: meno carico sulla CPU."))
                toggle("MSync", $value.msync, String(localized: "Come ESync ma basato sulle porte Mach di macOS: di solito il più veloce."))
                toggle(String(localized: "Advertise AVX"), $value.advertiseAVX, String(localized: "Fa credere ai giochi che la CPU abbia AVX: serve a molti titoli recenti."))
                if value.renderer == .d3dmetal {
                    toggle(String(localized: "MetalFX al posto di DLSS (sperimentale)"), $value.metalFX, String(localized: "MetalFX presentato ai giochi come se fosse DLSS. Su macOS 27 può far chiudere subito il gioco: lascialo spento se non sai che serve."))
                }
                toggle(String(localized: "Modalità diagnostica"), $value.diagnostic, String(localized: "Log più dettagliati. Lascialo spento per giocare."))
                Divider()
                Text("Variabili d'ambiente, una per riga: NOME=valore").font(.caption).foregroundStyle(.secondary)
                TextEditor(text: $envText)
                    .font(.body.monospaced())
                    .frame(minHeight: 80)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
                    .onChange(of: envText) { saveEnv() }
                Text("DLL override (formato WINEDLLOVERRIDES), per esempio: dxgi=n,b;d3d11=n,b")
                    .font(.caption).foregroundStyle(.secondary)
                TextField("DLL override", text: $value.dllOverrides)
                    .font(.body.monospaced())
            }
            .padding(.top, 12)
        } label: {
            Text("Avanzate")
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
                .onTapGesture { withAnimation(.smooth) { showAdvanced.toggle() } }
        }
    }

    private func toggle(_ title: String, _ binding: Binding<Bool>, _ help: String) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(help).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Toggle(title, isOn: binding)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }

    private func saveEnv() {
        var dict: [String: String] = [:]
        for line in envText.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "=", maxSplits: 1)
            guard let key = parts.first?.trimmingCharacters(in: .whitespaces), !key.isEmpty else { continue }
            dict[key] = parts.count > 1 ? String(parts[1]) : ""
        }
        if dict != value.env { value.env = dict }
    }
}
