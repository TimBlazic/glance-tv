import Foundation

/// Runs a command line tool that has a sign-in of its own.
enum Command {
    typealias Result = (status: Int32, output: Data)

    static func find(_ places: [String]) -> String? { places.first { FileManager.default.isExecutableFile(atPath: $0) } }

    /// Nil when it did not start. It gets half a minute.
    static func run(_ path: String, _ arguments: [String], in folder: URL = .temporaryDirectory, environment: [String: String] = [:]) async -> Result? {
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .utility).async {
                let process = Process(), output = Pipe()
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                process.executableURL = URL(filePath: path)
                process.arguments = arguments
                process.currentDirectoryURL = folder
                process.environment = ["HOME": URL.homeDirectory.path, "USER": NSUserName(), "PATH": "/usr/bin:/bin:/opt/homebrew/bin:/usr/local/bin"].merging(environment) { $1 }
                process.standardInput = FileHandle.nullDevice
                process.standardOutput = output
                process.standardError = FileHandle.nullDevice
                guard (try? process.run()) != nil else { return done.resume(returning: nil) }
                let timeout = DispatchWorkItem { process.terminate() }
                DispatchQueue.global().asyncAfter(deadline: .now() + 30, execute: timeout)
                let data = try? output.fileHandleForReading.readToEnd()
                process.waitUntilExit()
                timeout.cancel()
                done.resume(returning: (process.terminationStatus, data ?? Data()))
            }
        }
    }
}
