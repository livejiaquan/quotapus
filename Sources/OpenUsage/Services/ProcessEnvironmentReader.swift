import Darwin
import Foundation

/// Reads another process's launch environment. Newer Antigravity builds (2.40+) hand the language
/// server its CSRF token through `ANTIGRAVITY_SERVER_CSRF_TOKEN` instead of a `--csrf_token` argument.
protocol ProcessEnvironmentReading: Sendable {
    /// The environment the process started with, or nil when macOS won't hand it over (another user's
    /// process, the process already exited).
    func environment(pid: Int32) -> [String: String]?
}

/// Uses `sysctl(KERN_PROCARGS2)`, the same call `ps eww` uses. macOS only answers it for processes owned
/// by the calling user, which is the case for the user's own Antigravity app and `agy`.
struct SysctlProcessEnvironmentReader: ProcessEnvironmentReading {
    func environment(pid: Int32) -> [String: String]? {
        var argMax: Int32 = 0
        var argMaxSize = MemoryLayout<Int32>.size
        var argMaxMib: [Int32] = [CTL_KERN, KERN_ARGMAX]
        guard sysctl(&argMaxMib, 2, &argMax, &argMaxSize, nil, 0) == 0, argMax > 0 else { return nil }

        var buffer = [UInt8](repeating: 0, count: Int(argMax))
        var size = buffer.count
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        let status = buffer.withUnsafeMutableBytes { raw in
            sysctl(&mib, 3, raw.baseAddress, &size, nil, 0)
        }
        guard status == 0 else { return nil }
        return Self.parseProcArgs2(Array(buffer.prefix(size)))
    }

    /// Parse a `KERN_PROCARGS2` buffer: a native-endian Int32 argc, the executable path, NUL padding,
    /// argc NUL-terminated arguments, then NUL-terminated `KEY=value` environment strings (ending at an
    /// empty string or the end of the buffer).
    static func parseProcArgs2(_ bytes: [UInt8]) -> [String: String]? {
        let argcSize = MemoryLayout<Int32>.size
        guard bytes.count > argcSize else { return nil }
        let argc = bytes.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }
        guard argc >= 0 else { return nil }

        var index = argcSize
        // Executable path.
        while index < bytes.count, bytes[index] != 0 { index += 1 }
        // Padding before argv[0].
        while index < bytes.count, bytes[index] == 0 { index += 1 }

        func nextString() -> String? {
            guard index < bytes.count else { return nil }
            let start = index
            while index < bytes.count, bytes[index] != 0 { index += 1 }
            let value = String(decoding: bytes[start..<index], as: UTF8.self)
            index += 1
            return value
        }

        for _ in 0..<argc {
            guard nextString() != nil else { return nil }
        }

        var environment: [String: String] = [:]
        while let entry = nextString(), !entry.isEmpty {
            guard let equals = entry.firstIndex(of: "="), equals != entry.startIndex else { continue }
            let key = String(entry[..<equals])
            if environment[key] == nil {
                environment[key] = String(entry[entry.index(after: equals)...])
            }
        }
        return environment
    }
}
