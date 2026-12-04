import Foundation

/// `Process` non è Sendable: questa scatola permette di terminarlo da un handler di annullamento.
nonisolated final class ProcessBox: @unchecked Sendable {
    let process = Process()
}

nonisolated enum Shell {
    /// Esegue un comando e ne attende la fine. Se il Task viene annullato, termina il processo.
    @concurrent
    static func run(_ exe: URL, _ args: [String], env: [String: String]? = nil, cwd: URL? = nil,
                    output: FileHandle? = nil) async throws -> Int32 {
        let box = ProcessBox()
        let p = box.process
        p.executableURL = exe
        p.arguments = args
        if let env { p.environment = env }
        if let cwd { p.currentDirectoryURL = cwd }
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = output ?? FileHandle.nullDevice
        p.standardError = output ?? FileHandle.nullDevice

        let status = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Int32, Error>) in
                box.process.terminationHandler = { @Sendable p in c.resume(returning: p.terminationStatus) }
                do {
                    try box.process.run()
                } catch {
                    box.process.terminationHandler = nil
                    c.resume(throwing: error)
                }
            }
        } onCancel: {
            if box.process.isRunning { box.process.terminate() }
        }
        try Task.checkCancellation()
        return status
    }

    /// Esegue un comando breve e restituisce lo standard output.
    @concurrent
    static func capture(_ exe: URL, _ args: [String]) async -> String {
        let p = Process()
        let pipe = Pipe()
        p.executableURL = exe
        p.arguments = args
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return "" }
        let data = (try? pipe.fileHandleForReading.readToEnd()) ?? Data()
        p.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }

    /// Dimensione su disco di una cartella (du -sk).
    static func diskUsage(_ url: URL) async -> Int64 {
        let out = await capture(URL(filePath: "/usr/bin/du"), ["-sk", url.path])
        let kb = Int64(out.split(separator: "\t").first ?? "") ?? 0
        return kb * 1024
    }
}

nonisolated enum RMGError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self { case .message(let m): m }
    }
}
