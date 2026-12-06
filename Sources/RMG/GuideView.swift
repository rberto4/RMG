import SwiftUI

/// La Guida: testo in `Resources/<lingua>.lproj/Guida.md`, diviso in sezioni dai titoli "## ".
/// Si modifica il file, non il codice. Righe "- " = elenco puntato, il resto = paragrafi (markdown in linea).
struct GuideView: View {
    @ViewState private var query = ""
    /// Sezione selezionata con il controller.
    @ViewState private var focus: Int?

    private static let sections: [(title: String, lines: [String])] = {
        let dev = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Resources/it.lproj/Guida.md")
        let text = [Bundle.main.url(forResource: "Guida", withExtension: "md"), dev].compactMap { $0 }
            .lazy.compactMap { try? String(contentsOf: $0, encoding: .utf8) }.first ?? ""
        var out: [(String, [String])] = []
        for line in text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            if line.hasPrefix("## ") {
                out.append((String(line.dropFirst(3)), []))
            } else if !out.isEmpty, !line.trimmingCharacters(in: .whitespaces).isEmpty {
                out[out.count - 1].1.append(line)
            }
        }
        return out
    }()

    private var visible: [(title: String, lines: [String])] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return Self.sections }
        return Self.sections.filter { s in s.title.lowercased().contains(q) || s.lines.contains { $0.lowercased().contains(q) } }
    }

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if visible.isEmpty {
                    ContentUnavailableView.search(text: query).frame(maxWidth: .infinity)
                }
                ForEach(visible, id: \.title) { section in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(section.title).font(.title3.weight(.semibold))
                        ForEach(Array(section.lines.enumerated()), id: \.offset) { _, line in
                            if line.hasPrefix("- ") {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text("•").foregroundStyle(.secondary)
                                    Text(Self.inline(String(line.dropFirst(2))))
                                }
                            } else {
                                Text(Self.inline(line))
                            }
                        }
                    }
                    .font(.body)
                    .textSelection(.enabled)
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassEffect(in: .rect(cornerRadius: 18))
                    .padFocus(focus.map { visible.indices.contains($0) && visible[$0].title == section.title } == true,
                              cornerRadius: 18, scale: 1)
                    .id(section.title)
                }
            }
            .padding(24)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .onChange(of: focus) { _, new in
            guard let new, visible.indices.contains(new) else { return }
            withAnimation(.smooth(duration: 0.3)) { proxy.scrollTo(visible[new].title, anchor: .top) }
        }
        }
        .padControls(hints: [PadHint(dpad: String(localized: "Sezioni della guida"))]) { c in
            switch c {
            case .up, .down:
                guard !visible.isEmpty else { return true }
                let next = (focus ?? -1) + (c == .up ? -1 : 1)
                focus = min(max(next, 0), visible.count - 1)
                return true
            default:
                return false
            }
        }
        .rmgBackground()
        .navigationTitle("Guida")
        .searchable(text: $query, placement: .toolbar, prompt: "Cerca nella guida")
    }

    private static func inline(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }
}
