import AppKit
import SwiftUI

/// Stile di RMG: accento viola, sfondo scuro con bagliori viola, superfici in Liquid Glass.
extension Color {
    /// Viola indaco (non magenta): #6B54ED in chiaro, #9480FF in scuro. Si usa solo per le azioni principali e le selezioni.
    nonisolated static let rmgPurple = Color(nsColor: NSColor(name: "rmgPurple") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.58, green: 0.50, blue: 1.00, alpha: 1)
            : NSColor(srgbRed: 0.42, green: 0.33, blue: 0.93, alpha: 1)
    })
    nonisolated static let rmgPurpleDeep = Color(red: 0.25, green: 0.19, blue: 0.62)
    nonisolated static let rmgPurpleLight = Color(red: 0.72, green: 0.66, blue: 1.00)
}

extension LinearGradient {
    /// Il gradiente dell'icona dell'app.
    nonisolated static let rmg = LinearGradient(colors: [.rmgPurpleLight, .rmgPurple, .rmgPurpleDeep],
                                    startPoint: .topLeading, endPoint: .bottomTrailing)
}

/// Sfondo delle pagine: base della finestra con due bagliori viola morbidi.
struct AppBackground: View {
    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            RadialGradient(colors: [Color.rmgPurple.opacity(0.12), .clear], center: .topLeading, startRadius: 0, endRadius: 760)
            RadialGradient(colors: [Color.rmgPurpleDeep.opacity(0.18), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 900)
        }
        .ignoresSafeArea()
    }
}

extension View {
    func rmgBackground() -> some View { background { AppBackground() } }

    /// Bordo sottile e luminoso delle copertine, come il vetro.
    func glassRim(cornerRadius: CGFloat) -> some View {
        overlay {
            RoundedRectangle(cornerRadius: cornerRadius)
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
        }
    }
}

/// Titolo di sezione stile Apple Games: grande e in grassetto, con un dettaglio opzionale a destra.
struct SectionHeader: View {
    let title: String
    var detail: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title2.weight(.bold))
            if let detail { Text(detail).font(.title3).foregroundStyle(.secondary) }
            Spacer()
        }
    }
}

/// Riquadro con angoli continui e gradiente viola, con un simbolo bianco: icona di container e simili.
struct GlyphTile: View {
    let systemImage: String
    var size: CGFloat = 44

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            .fill(LinearGradient.rmg)
            .overlay {
                Image(systemName: systemImage)
                    .font(.system(size: size * 0.46, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
            }
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                    .strokeBorder(.white.opacity(0.3), lineWidth: 1)
            }
            .frame(width: size, height: size)
            .shadow(color: Color.rmgPurpleDeep.opacity(0.35), radius: size * 0.15, y: size * 0.06)
    }
}

/// Marchio in cima alla barra laterale.
struct BrandHeader: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 0) {
                Text("RMG").font(.headline.weight(.heavy))
                Text("Roberto Mac Gaming").font(.caption2).foregroundStyle(.secondary).lineLimit(1).fixedSize()
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}

/// Voce della barra laterale con selezione viola (iOS) e icona viola quando non è selezionata.
struct SidebarRow: View {
    let title: String
    let icon: String
    let item: SidebarItem
    @Binding var selection: SidebarItem?
    @ViewState private var hover = false

    var body: some View {
        let selected = (selection ?? .library) == item
        Button { selection = item } label: {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.body.weight(.medium))
                    .foregroundStyle(selected ? Color.white : Color.rmgPurple)
                    .frame(width: 20)
                Text(title)
                    .foregroundStyle(selected ? Color.white : Color.primary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(selected ? AnyShapeStyle(Color.rmgPurple) : AnyShapeStyle(Color.primary.opacity(hover ? 0.07 : 0)))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .listRowInsets(EdgeInsets(top: 1, leading: 8, bottom: 1, trailing: 8))
        .listRowSeparator(.hidden)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Pulsanti e superfici

/// Pulsante secondario neutro in vetro: testo normale, icona colorata solo se il ruolo è distruttivo.
/// Il viola resta per l'azione principale (`.glassProminent`).
struct SoftButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SoftButton(configuration: configuration)
    }

    private struct SoftButton: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var enabled
        @Environment(\.controlSize) private var size
        @ViewState private var hover = false

        var body: some View {
            let destructive = configuration.role == .destructive
            configuration.label
                .font(size == .small ? .callout : .body)
                .lineLimit(1)
                .foregroundStyle(destructive ? AnyShapeStyle(Color.red) : AnyShapeStyle(.primary))
                .padding(.horizontal, size == .small ? 10 : 14)
                .padding(.vertical, size == .small ? 4 : (size == .large ? 8 : 6))
                .background {
                    Capsule().fill(Color.primary.opacity(configuration.isPressed ? 0.16 : (hover ? 0.11 : 0.07)))
                }
                .overlay { Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 1) }
                .contentShape(.capsule)
                .opacity(enabled ? 1 : 0.4)
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
                .onHover { hover = $0 }
        }
    }
}

extension ButtonStyle where Self == SoftButtonStyle {
    static var soft: SoftButtonStyle { SoftButtonStyle() }
}

extension View {
    /// Superficie di una sezione: vetro con angoli continui.
    func rmgCard(padding: CGFloat = 18) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(in: .rect(cornerRadius: 20, style: .continuous))
    }
}

/// Titolo di una sezione dentro una pagina (più piccolo di `SectionHeader`).
struct SectionLabel: View {
    let title: String
    var detail: String?
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.title3.weight(.semibold))
            if let detail { Text(detail).font(.callout).foregroundStyle(.secondary) }
            Spacer(minLength: 0)
        }
    }
}

/// Piccola etichetta informativa con icona (sistema, spazio, disco…).
struct InfoPill: View {
    let icon: String
    let text: String
    var body: some View {
        Label(text, systemImage: icon)
            .font(.callout)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Capsule().fill(Color.primary.opacity(0.06)))
    }
}

/// Riquadro quadrato con icona e titolo: azioni rapide come «Disco C:» o «Prompt dei comandi».
struct ActionTile: View {
    let title: String
    let icon: String
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    @ViewState private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(Color.rmgPurple)
                    .frame(height: 24)
                Text(title)
                    .font(.callout)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 84)
            .padding(.horizontal, 6)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.primary.opacity(hover ? 0.10 : 0.05))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
            }
            .contentShape(.rect(cornerRadius: 14))
            .opacity(enabled ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// Riga di una scheda: icona, titolo, descrizione e un controllo a destra.
struct CardRow<Trailing: View>: View {
    let icon: String
    let title: String
    var subtitle: String?
    var iconColor: Color = .secondary
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(iconColor)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let subtitle { Text(subtitle).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 12)
            trailing
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Barra di navigazione mobile

extension View {
    /// Mette la barra mobile al centro della barra degli strumenti quando la barra laterale è nascosta.
    /// Va applicata anche alle pagine aperte dentro un `NavigationStack` (scheda gioco, container):
    /// lì la voce centrale della pagina principale non viene mostrata.
    func floatingTabBar() -> some View { modifier(FloatingTabBarToolbar()) }
}

private struct FloatingTabBarToolbar: ViewModifier {
    @Environment(AppNavigation.self) private var nav

    func body(content: Content) -> some View {
        @Bindable var nav = nav
        content.toolbar {
            if nav.showsTabs {
                ToolbarItem(placement: .principal) {
                    FloatingTabBar(selection: $nav.selection)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
    }
}

/// Barra a capsula in vetro in cima alla finestra (come Apple Games): si usa al posto della barra laterale
/// a tutto schermo o con la finestra stretta. La pillola della sezione scelta scorre con un'animazione.
struct FloatingTabBar: View {
    @Binding var selection: SidebarItem?
    @Namespace private var pill

    static let items: [(SidebarItem, LocalizedStringResource, String)] = [
        (.library, "Libreria", "square.grid.2x2"),
        (.bottles, LocalizedStringResource("sezione.container", defaultValue: "Container"), "shippingbox"),
        (.guide, "Guida", "questionmark.circle"),
        (.settings, "Impostazioni", "gearshape"),
    ]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Self.items, id: \.0) { item, title, _ in
                tab(item, title)
            }
        }
        .padding(4)
        .glassEffect(.regular, in: .capsule)
        .animation(.spring(response: 0.35, dampingFraction: 0.82), value: selection)
        // Nella barra degli strumenti le voci prenderebbero tutte il nome della prima: le tengo separate.
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sezioni")
    }

    private func tab(_ item: SidebarItem, _ title: LocalizedStringResource) -> some View {
        let selected = (selection ?? .library) == item
        return Button { selection = item } label: {
            Text(title)
                .font(.system(size: 14, weight: selected ? .semibold : .medium))
                .foregroundStyle(selected ? Color.primary : Color.secondary)
                .padding(.horizontal, 18)
                .padding(.vertical, 7)
                .background {
                    if selected {
                        Capsule()
                            .fill(Color.primary.opacity(0.12))
                            .matchedGeometryEffect(id: "pill", in: pill)
                    }
                }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityIdentifier("tab-\(title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
