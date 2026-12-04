import SwiftUI

/// La Guida: testo in `Resources/Guida.md`, diviso in sezioni dai titoli "## ".
/// Si modifica il file, non il codice. Righe "- " = elenco puntato, il resto = paragrafi (markdown in linea).
struct GuideView: View {
    @ViewState private var query = ""

    private static let sections: [(title: String, lines: [String])] = {
        let dev = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Resources/Guida.md")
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
                }
            }
            .padding(24)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .rmgBackground()
        .navigationTitle("Guida")
        .searchable(text: $query, placement: .toolbar, prompt: "Cerca nella guida")
    }

    private static func inline(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }
}
