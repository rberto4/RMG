import AppKit
import SwiftUI

/// Stile di RMG: accento viola, sfondo scuro con bagliori viola, superfici in Liquid Glass.
extension Color {
    /// Il viola di sistema di iOS (systemPurple): #AF52DE in chiaro, #BF5AF2 in scuro.
    nonisolated static let rmgPurple = Color(nsColor: .systemPurple)
    nonisolated static let rmgPurpleDeep = Color(red: 0.43, green: 0.17, blue: 0.62)
    nonisolated static let rmgPurpleLight = Color(red: 0.87, green: 0.63, blue: 0.98)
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
            RadialGradient(colors: [Color.rmgPurple.opacity(0.22), .clear], center: .topLeading, startRadius: 0, endRadius: 760)
            RadialGradient(colors: [Color.rmgPurpleDeep.opacity(0.26), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 900)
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
                Text("Roberto Mac Gaming").font(.caption2).foregroundStyle(.secondary)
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
