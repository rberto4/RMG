import AppKit
import SwiftUI

/// Visualizzatore di log: ricerca, righe `err:` evidenziate, aggiornamento automatico.
struct LogView: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @ViewState private var lines: [Substring] = []
    @ViewState private var query = ""
    @ViewState private var onlyErrors = false
    @ViewState private var truncated = false

    private static let maxBytes = 4_000_000

    var filtered: [(Int, Substring)] {
        lines.enumerated().filter { _, line in
            (!onlyErrors || line.contains("err:") || line.contains("[RMG]"))
                && (query.isEmpty || line.localizedCaseInsensitiveContains(query))
        }.map { ($0.offset, $0.element) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(url.lastPathComponent).font(.headline).lineLimit(1).truncationMode(.middle)
                Spacer()
                Toggle("Solo errori", isOn: $onlyErrors).toggleStyle(.button)
                Button("Copia", systemImage: "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(filtered.map { String($0.1) }.joined(separator: "\n"), forType: .string)
                }
                Button("Mostra nel Finder", systemImage: "folder") {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
                Button("Chiudi") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .buttonStyle(.glass)
            .padding(12)
            TextField("Cerca nel log", text: $query)
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            if truncated {
                Text("Il log è grande: mostro solo la parte finale.").font(.caption).foregroundStyle(.secondary)
            }
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(filtered, id: \.0) { index, line in
                            Text(line)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(color(line))
                                .textSelection(.enabled)
                                .padding(.horizontal, 12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(line.contains("err:") ? Color.red.opacity(0.08) : .clear)
                                .id(index)
                        }
                    }
                    .padding(.vertical, 8)
                }
                .onChange(of: lines.count) { if query.isEmpty && !onlyErrors { proxy.scrollTo(lines.count - 1, anchor: .bottom) } }
            }
        }
        .frame(minWidth: 820, minHeight: 520)
        .task {
            var lastSize = -1
            while !Task.isCancelled {
                let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                if size != lastSize {
                    lastSize = size
                    load()
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func color(_ line: Substring) -> Color {
        if line.contains("err:") { return .red }
        if line.hasPrefix("[RMG]") { return .accentColor }
        if line.contains("warn:") { return .orange }
        return .primary
    }

    private func load() {
        guard let h = try? FileHandle(forReadingFrom: url) else { return }
        defer { try? h.close() }
        let end = (try? h.seekToEnd()) ?? 0
        let start = end > UInt64(Self.maxBytes) ? end - UInt64(Self.maxBytes) : 0
        try? h.seek(toOffset: start)
        let data = (try? h.readToEnd()) ?? Data()
        truncated = start > 0
        let text = String(decoding: data, as: UTF8.self)
        lines = text.split(separator: "\n", omittingEmptySubsequences: false)
    }
}
