import CPTYSpawn
import Darwin
import Foundation

public struct PTYCommand: Sendable {
    public let executablePath: String
    public let arguments: [String]
    public let workingDirectory: URL?
    public let displayCommand: String
    public let passwords: [String]
    public let failOnExtraPrompt: Bool
    public let redirectStdoutToDevNull: Bool

    public init(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL? = nil,
        displayCommand: String,
        passwords: [String] = [],
        failOnExtraPrompt: Bool = true,
        redirectStdoutToDevNull: Bool = false
    ) {
        self.executablePath = executablePath
        self.arguments = arguments
        self.workingDirectory = workingDirectory
        self.displayCommand = displayCommand
        self.passwords = passwords
        self.failOnExtraPrompt = failOnExtraPrompt
        self.redirectStdoutToDevNull = redirectStdoutToDevNull
    }
}

public struct PTYRunResult: Sendable {
    public let exitCode: Int32
    public let output: String
    public let detectedWrongPassword: Bool
    public let wasCancelled: Bool
}

public struct DirectRunResult: Sendable {
    public let exitCode: Int32
    public let stdout: String
    public let stderr: String
}

private final class ProcessControlState: @unchecked Sendable {
    private let lock = NSLock()
    private var pid: pid_t = 0
    private var cancelled = false

    func setPID(_ pid: pid_t) {
        lock.lock()
        self.pid = pid
        let shouldKill = cancelled
        lock.unlock()
        if shouldKill && pid > 0 {
            cpty_kill_group(pid, SIGTERM)
        }
    }

    func markCancelled() {
        lock.lock()
        cancelled = true
        let currentPID = pid
        lock.unlock()

        if currentPID > 0 {
            cpty_kill_group(currentPID, SIGTERM)
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.35) {
                var exited: Int32 = 0
                var code: Int32 = 0
                if cpty_wait_nonblocking(currentPID, &exited, &code) == 0 && exited == 0 {
                    cpty_kill_group(currentPID, SIGKILL)
                }
            }
        }
    }

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }
}

public enum PTYProcessRunner {
    private static let wrongPasswordMarkers = [
        "password incorrect",
        "reenter:",
        "incorrect password",
        "bad password",
        "incorrect passphrase"
    ]

    private static let promptMarkers = [
        "password:",
        "passphrase:"
    ]

    public static func run(
        _ command: PTYCommand,
        onOutputLine: (@Sendable (String) -> Void)? = nil
    ) async throws -> PTYRunResult {
        let control = ProcessControlState()

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    do {
                        let result = try executeSync(command, control: control, onOutputLine: onOutputLine)
                        continuation.resume(returning: result)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
            }
        } onCancel: {
            control.markCancelled()
        }
    }

    public static func runDirect(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL? = nil
    ) async throws -> DirectRunResult {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executablePath)
                process.arguments = arguments
                if let workingDirectory {
                    process.currentDirectoryURL = workingDirectory
                }

                let stdoutPipe = Pipe()
                let stderrPipe = Pipe()
                process.standardOutput = stdoutPipe
                process.standardError = stderrPipe
                process.standardInput = FileHandle.nullDevice

                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: error)
                    return
                }

                // Read pipes concurrently before waitUntilExit to avoid deadlock on large output.
                final class DataBox: @unchecked Sendable {
                    var data = Data()
                }
                let group = DispatchGroup()
                let stdoutBox = DataBox()
                let stderrBox = DataBox()

                group.enter()
                DispatchQueue.global(qos: .utility).async {
                    stdoutBox.data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                    group.leave()
                }

                group.enter()
                DispatchQueue.global(qos: .utility).async {
                    stderrBox.data = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                    group.leave()
                }

                process.waitUntilExit()
                group.wait()

                let result = DirectRunResult(
                    exitCode: process.terminationStatus,
                    stdout: String(data: stdoutBox.data, encoding: .utf8) ?? String(decoding: stdoutBox.data, as: UTF8.self),
                    stderr: String(data: stderrBox.data, encoding: .utf8) ?? String(decoding: stderrBox.data, as: UTF8.self)
                )
                continuation.resume(returning: result)
            }
        }
    }

    private static func executeSync(
        _ command: PTYCommand,
        control: ProcessControlState,
        onOutputLine: (@Sendable (String) -> Void)?
    ) throws -> PTYRunResult {
        let allArgs = [command.executablePath] + command.arguments
        var cArgs: [UnsafeMutablePointer<CChar>?] = allArgs.map { strdup($0) }
        cArgs.append(nil)
        defer {
            for ptr in cArgs {
                if let ptr { free(ptr) }
            }
        }

        var masterFD: Int32 = -1
        var pid: pid_t = 0
        let workingPath = command.workingDirectory?.path

        let spawnStatus: Int32 = cArgs.withUnsafeMutableBufferPointer { buf in
            if let workingPath {
                return workingPath.withCString { dirPtr in
                    cpty_spawn(
                        command.executablePath,
                        buf.baseAddress,
                        dirPtr,
                        command.redirectStdoutToDevNull ? 1 : 0,
                        &masterFD,
                        &pid
                    )
                }
            } else {
                return cpty_spawn(
                    command.executablePath,
                    buf.baseAddress,
                    nil,
                    command.redirectStdoutToDevNull ? 1 : 0,
                    &masterFD,
                    &pid
                )
            }
        }

        guard spawnStatus == 0, masterFD >= 0, pid > 0 else {
            let errText = String(cString: strerror(spawnStatus))
            throw ArchiveError.processFailed(exitCode: spawnStatus, message: "Failed to spawn \(command.executablePath): \(errText)")
        }

        control.setPID(pid)
        defer {
            close(masterFD)
        }

        var fullOutput = ""
        var pendingPromptBuffer = ""
        var lineBuffer = ""
        var passwordIndex = 0
        var detectedWrongPassword = false
        var exited: Int32 = 0
        var exitCode: Int32 = 0
        var readClosed = false

        var buffer = [UInt8](repeating: 0, count: 4096)

        while !readClosed {
            if control.isCancelled {
                cpty_kill_group(pid, SIGTERM)
                break
            }

            var pfd = pollfd(fd: masterFD, events: Int16(POLLIN), revents: 0)
            let pollRes = poll(&pfd, 1, 50)

            if pollRes > 0 && (pfd.revents & Int16(POLLIN)) != 0 {
                while true {
                    let bytesRead = read(masterFD, &buffer, buffer.count)
                    if bytesRead > 0 {
                        let chunk = String(decoding: buffer[0..<bytesRead], as: UTF8.self)
                        let sanitized = sanitize(chunk, passwords: command.passwords)
                        fullOutput.append(sanitized)
                        pendingPromptBuffer.append(sanitized)

                        lineBuffer.append(sanitized)
                        emitCompleteLines(from: &lineBuffer, handler: onOutputLine)

                        let lowerPending = pendingPromptBuffer.lowercased()
                        if wrongPasswordMarkers.contains(where: { lowerPending.contains($0) }) {
                            detectedWrongPassword = true
                            cpty_kill_group(pid, SIGTERM)
                            readClosed = true
                            break
                        }

                        if promptMarkers.contains(where: { lowerPending.contains($0) }) {
                            if passwordIndex < command.passwords.count {
                                usleep(25_000)
                                let secret = command.passwords[passwordIndex] + "\n"
                                writeAll(fd: masterFD, text: secret)
                                passwordIndex += 1
                                pendingPromptBuffer = ""
                            } else if command.failOnExtraPrompt {
                                detectedWrongPassword = true
                                cpty_kill_group(pid, SIGTERM)
                                readClosed = true
                                break
                            }
                        }

                        if pendingPromptBuffer.count > 512 {
                            pendingPromptBuffer = String(pendingPromptBuffer.suffix(256))
                        }
                    } else if bytesRead == 0 {
                        readClosed = true
                        break
                    } else {
                        if errno == EAGAIN || errno == EWOULDBLOCK {
                            break
                        } else {
                            readClosed = true
                            break
                        }
                    }
                }
            } else if pollRes > 0 && (pfd.revents & (Int16(POLLHUP) | Int16(POLLERR) | Int16(POLLNVAL))) != 0 {
                // Drain remaining bytes if any before exiting loop.
                while true {
                    let bytesRead = read(masterFD, &buffer, buffer.count)
                    if bytesRead > 0 {
                        let chunk = String(decoding: buffer[0..<bytesRead], as: UTF8.self)
                        let sanitized = sanitize(chunk, passwords: command.passwords)
                        fullOutput.append(sanitized)
                        lineBuffer.append(sanitized)
                        emitCompleteLines(from: &lineBuffer, handler: onOutputLine)
                    } else {
                        break
                    }
                }
                readClosed = true
            }

            if cpty_wait_nonblocking(pid, &exited, &exitCode) == 0 && exited != 0 {
                // Drain any trailing output written right before exit.
                while true {
                    let bytesRead = read(masterFD, &buffer, buffer.count)
                    if bytesRead > 0 {
                        let chunk = String(decoding: buffer[0..<bytesRead], as: UTF8.self)
                        let sanitized = sanitize(chunk, passwords: command.passwords)
                        fullOutput.append(sanitized)
                        lineBuffer.append(sanitized)
                        emitCompleteLines(from: &lineBuffer, handler: onOutputLine)
                    } else {
                        break
                    }
                }
                break
            }
        }

        // Reap process if it hasn't been reaped yet.
        if exited == 0 {
            for _ in 0..<25 {
                if cpty_wait_nonblocking(pid, &exited, &exitCode) == 0 && exited != 0 {
                    break
                }
                usleep(20_000)
            }
            if exited == 0 {
                cpty_kill_group(pid, SIGKILL)
                for _ in 0..<15 {
                    if cpty_wait_nonblocking(pid, &exited, &exitCode) == 0 && exited != 0 {
                        break
                    }
                    usleep(10_000)
                }
            }
        }

        let remainingLine = lineBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
        if !remainingLine.isEmpty {
            onOutputLine?(remainingLine)
        }

        return PTYRunResult(
            exitCode: exitCode,
            output: fullOutput,
            detectedWrongPassword: detectedWrongPassword,
            wasCancelled: control.isCancelled
        )
    }

    private static func writeAll(fd: Int32, text: String) {
        let bytes = Array(text.utf8)
        bytes.withUnsafeBytes { rawBuffer in
            guard let base = rawBuffer.baseAddress else { return }
            var offset = 0
            while offset < bytes.count {
                let written = write(fd, base.advanced(by: offset), bytes.count - offset)
                if written > 0 {
                    offset += written
                } else if written < 0 && (errno == EAGAIN || errno == EINTR) {
                    usleep(5_000)
                } else {
                    break
                }
            }
        }
    }

    private static func emitCompleteLines(from buffer: inout String, handler: (@Sendable (String) -> Void)?) {
        let normalized = buffer.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        buffer = normalized
        while let newlineIndex = buffer.firstIndex(of: "\n") {
            let line = String(buffer[..<newlineIndex]).trimmingCharacters(in: .whitespaces)
            buffer.removeSubrange(...newlineIndex)
            if !line.isEmpty {
                handler?(line)
            }
        }
    }

    public static func sanitize(_ text: String, passwords: [String]) -> String {
        var result = text
        for secret in passwords where !secret.isEmpty {
            result = result.replacingOccurrences(of: secret, with: "••••")
        }
        return result
    }
}
