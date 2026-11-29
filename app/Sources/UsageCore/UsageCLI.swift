import Foundation

public enum CLIError: Error, Equatable, CustomStringConvertible {
    case notFound, launch(String), timedOut, exit(Int32, String), formatChanged
    public var description: String {
        switch self {
        case .notFound: "Claude Code not found"
        case .launch(let m): "Couldn't start claude: \(m)"
        case .timedOut: "Timed out"
        case .exit(let code, let msg): "claude exited \(code): \(msg)"
        case .formatChanged: "Unexpected /usage output (format changed?)"
        }
    }
}

private final class Box<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var v: T
    init(_ v: T) { self.v = v }
    var value: T {
        get { lock.withLock { v } }
        set { lock.withLock { v = newValue } }
    }
}

private final class ProcBox: @unchecked Sendable {
    let p = Process()
}

public enum UsageCLI {
    // GUI apps don't inherit the shell PATH.
    public static func locate(override: String? = nil) -> URL? {
        candidates(override: override).first { FileManager.default.isExecutableFile(atPath: $0) }
            .map { URL(fileURLWithPath: $0) }
    }

    public static func candidates(override: String? = nil) -> [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return [override, "\(home)/.local/bin/claude", "\(home)/.claude/local/claude",
                "/opt/homebrew/bin/claude", "/usr/local/bin/claude"].compactMap { $0 }
    }

    public static func run(_ binary: URL, arguments: [String] = ["-p", "/usage"], timeout: TimeInterval = 30) async throws -> String {
        try await withCheckedThrowingContinuation { cont in
            DispatchQueue.global().async {
                do { cont.resume(returning: try runBlocking(binary, arguments, timeout)) } catch { cont.resume(throwing: error) }
            }
        }
    }

    private static func runBlocking(_ binary: URL, _ arguments: [String], _ timeout: TimeInterval) throws -> String {
        let box = ProcBox()
        let p = box.p
        p.executableURL = binary
        p.arguments = arguments
        var env = ProcessInfo.processInfo.environment
        let extra = "/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin"
        env["PATH"] = [env["PATH"], extra].compactMap { $0 }.joined(separator: ":")
        p.environment = env
        p.standardInput = FileHandle.nullDevice
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        do { try p.run() } catch { throw CLIError.launch(error.localizedDescription) }

        let timedOut = Box(false)
        let errData = Box(Data())
        let group = DispatchGroup()
        group.enter()
        let errHandle = err.fileHandleForReading
        DispatchQueue.global().async {
            errData.value = errHandle.readDataToEndOfFile()
            group.leave()
        }
        let pid = p.processIdentifier
        let killer = DispatchWorkItem {
            timedOut.value = true
            box.p.terminate()
            DispatchQueue.global().asyncAfter(deadline: .now() + 2) { if box.p.isRunning { kill(pid, SIGKILL) } }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)

        let outData = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        killer.cancel()
        group.wait()

        if timedOut.value { throw CLIError.timedOut }
        let stdout = String(decoding: outData, as: UTF8.self)
        if p.terminationStatus != 0 {
            let e = String(decoding: errData.value, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            let msg = e.isEmpty ? stdout.trimmingCharacters(in: .whitespacesAndNewlines) : e
            throw CLIError.exit(p.terminationStatus, String(msg.prefix(300)))
        }
        return stdout
    }

    // "Current session: 20% used · resets Nov 27 at 2:59pm (Asia/Colombo)"
    private static let lineRegex = try! NSRegularExpression(pattern:
        #"^Current (session|week \(all models\)): (\d+(?:\.\d+)?)% used · resets ([A-Z][a-z]{2}) (\d{1,2}) at (\d{1,2})(?::(\d{2}))?(am|pm) \(([A-Za-z_]+(?:/[A-Za-z0-9_+-]+)+)\)\s*$"#)
    private static let months = ["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"]

    public static func parse(_ text: String, now: Date) -> Snapshot? {
        var session: UsageWindow?, weekly: UsageWindow?
        for line in text.split(whereSeparator: \.isNewline).map(String.init) {
            let ns = line as NSString
            guard let m = lineRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { continue }
            func g(_ i: Int) -> String? { m.range(at: i).location == NSNotFound ? nil : ns.substring(with: m.range(at: i)) }
            guard let pct = g(2).flatMap({ Double($0) }), let mon = g(3), let day = g(4).flatMap({ Int($0) }),
                  let h = g(5).flatMap({ Int($0) }), let ampm = g(7), let tzName = g(8),
                  let tz = TimeZone(identifier: tzName),
                  let reset = resetDate(mon: mon, day: day, hour12: h, minute: g(6).flatMap({ Int($0) }) ?? 0,
                                        pm: ampm == "pm", tz: tz, now: now),
                  let w = UsageWindow.validated(percent: pct, resetsAt: reset, now: now) else { continue }
            if g(1) == "session" { session = w } else { weekly = w }
        }
        return session == nil && weekly == nil ? nil
            : Snapshot(session: session, weekly: weekly, updatedAt: now, source: .cli)
    }

    // The year isn't printed, so take the next matching date.
    static func resetDate(mon: String, day: Int, hour12: Int, minute: Int, pm: Bool, tz: TimeZone, now: Date) -> Date? {
        guard let mi = months.firstIndex(of: mon), (1...12).contains(hour12), minute < 60 else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let year = cal.component(.year, from: now)
        for y in [year, year + 1] {
            let c = DateComponents(year: y, month: mi + 1, day: day, hour: hour12 % 12 + (pm ? 12 : 0), minute: minute)
            guard let d = cal.date(from: c), cal.component(.day, from: d) == day,
                  cal.component(.month, from: d) == mi + 1 else { continue }
            if d >= now.addingTimeInterval(-300) { return d }
        }
        return nil
    }
}
