import XCTest
@testable import OpenUsage

/// Antigravity 2.40+ stopped passing `--csrf_token` on the command line and set
/// `ANTIGRAVITY_SERVER_CSRF_TOKEN` in the language server's environment instead. Without reading it,
/// discovery skipped the running server and the quota rows read "Open Antigravity to update".
final class LanguageServerDiscoveryCSRFTests: XCTestCase {
    private let lsOptions = LanguageServerDiscovery.Options(
        processName: "language_server",
        markers: ["antigravity", "antigravity-ide"],
        csrfFlag: "--csrf_token",
        portFlag: "--extension_server_port",
        csrfEnvKeys: ["ANTIGRAVITY_SERVER_CSRF_TOKEN"]
    )

    // MARK: - resolveCSRF

    func testArgvFlagWinsAndEnvironmentIsNotRead() {
        var envRead = false
        let csrf = LanguageServerDiscovery.resolveCSRF(
            command: "/x/language_server --csrf_token argv-tok",
            options: lsOptions,
            environment: { envRead = true; return ["ANTIGRAVITY_SERVER_CSRF_TOKEN": "env-tok"] }
        )
        XCTAssertEqual(csrf, "argv-tok")
        XCTAssertFalse(envRead)
    }

    func testFallsBackToEnvironmentWhenArgvHasNoToken() {
        let csrf = LanguageServerDiscovery.resolveCSRF(
            command: "/x/language_server --standalone --override_ide_name antigravity",
            options: lsOptions,
            environment: { ["ANTIGRAVITY_SERVER_CSRF_TOKEN": " env-tok\n", "OTHER": "x"] }
        )
        XCTAssertEqual(csrf, "env-tok")
    }

    func testRequiredTokenMissingEverywhereIsNil() {
        XCTAssertNil(LanguageServerDiscovery.resolveCSRF(
            command: "/x/language_server --standalone",
            options: lsOptions,
            environment: { ["ANTIGRAVITY_CSRF_TOKEN": "belongs-to-a-parent-server"] }
        ))
        XCTAssertNil(LanguageServerDiscovery.resolveCSRF(
            command: "/x/language_server --standalone",
            options: lsOptions,
            environment: { nil }
        ))
        XCTAssertNil(LanguageServerDiscovery.resolveCSRF(
            command: "/x/language_server --csrf_token=",
            options: lsOptions,
            environment: { [:] }
        ))
    }

    func testAgyUsesEnvironmentTokenAndOtherwiseSendsNone() {
        let agy = LanguageServerDiscovery.Options(
            processName: "agy", markers: [], csrfFlag: "", portFlag: nil,
            csrfEnvKeys: ["ANTIGRAVITY_SERVER_CSRF_TOKEN"]
        )
        XCTAssertEqual(LanguageServerDiscovery.resolveCSRF(command: "/u/.local/bin/agy", options: agy, environment: {
            ["ANTIGRAVITY_SERVER_CSRF_TOKEN": "agy-tok"]
        }), "agy-tok")
        XCTAssertEqual(LanguageServerDiscovery.resolveCSRF(command: "/u/.local/bin/agy", options: agy, environment: { nil }), "")
    }

    // MARK: - discover (end to end with fakes)

    func testDiscoverFindsNewStyleServerThroughItsEnvironment() {
        let ps = """
        94033 /Applications/Antigravity.app/Contents/MacOS/Antigravity
        94215 /Applications/Antigravity.app/Contents/Resources/bin/language_server --standalone --override_ide_name antigravity --subclient_type hub --https_server_port 0 --http_server_port 0 --app_data_dir antigravity
        """
        let lsof = """
        COMMAND     PID USER   FD   TYPE DEVICE SIZE/OFF NODE NAME
        language_ 94215 user    7u  IPv4 0x1      0t0  TCP 127.0.0.1:62657 (LISTEN)
        language_ 94215 user    8u  IPv4 0x2      0t0  TCP 127.0.0.1:62658 (LISTEN)
        """
        let discovery = LanguageServerDiscovery(
            processRunner: ScriptedProcessRunner(ps: ps, lsof: lsof),
            environmentReader: FakeEnvironmentReader(byPID: [94215: ["ANTIGRAVITY_SERVER_CSRF_TOKEN": "env-tok"]])
        )
        let result = discovery.discover(lsOptions)
        XCTAssertEqual(result?.pid, 94215)
        XCTAssertEqual(result?.csrf, "env-tok")
        XCTAssertEqual(result?.ports, [62657, 62658])
    }

    func testDiscoverSkipsServerWithNoTokenAnywhere() {
        let ps = "94215 /Applications/Antigravity.app/Contents/Resources/bin/language_server --standalone --app_data_dir antigravity"
        let lsof = "language_ 94215 user 7u IPv4 0x1 0t0 TCP 127.0.0.1:62657 (LISTEN)"
        let discovery = LanguageServerDiscovery(
            processRunner: ScriptedProcessRunner(ps: ps, lsof: lsof),
            environmentReader: FakeEnvironmentReader(byPID: [:])
        )
        XCTAssertNil(discovery.discover(lsOptions))
    }

    // MARK: - KERN_PROCARGS2 parsing

    func testParseProcArgs2ReadsEnvironmentAfterArguments() {
        let buffer = procArgs2(
            exec: "/Applications/Antigravity.app/Contents/Resources/bin/language_server",
            args: ["language_server", "--standalone", "--app_data_dir", "antigravity"],
            env: ["HOME=/Users/example", "ANTIGRAVITY_SERVER_CSRF_TOKEN=abc=def", "EMPTY="]
        )
        let env = SysctlProcessEnvironmentReader.parseProcArgs2(buffer)
        XCTAssertEqual(env?["ANTIGRAVITY_SERVER_CSRF_TOKEN"], "abc=def")
        XCTAssertEqual(env?["HOME"], "/Users/example")
        XCTAssertEqual(env?["EMPTY"], "")
        // Arguments that look like KEY=value must not leak into the environment.
        XCTAssertNil(env?["--app_data_dir"])
    }

    func testParseProcArgs2ToleratesArgumentsContainingEquals() {
        let buffer = procArgs2(exec: "/bin/x", args: ["x", "--flag=value"], env: ["A=1"])
        XCTAssertEqual(SysctlProcessEnvironmentReader.parseProcArgs2(buffer), ["A": "1"])
    }

    func testParseProcArgs2RejectsTruncatedBuffers() {
        XCTAssertNil(SysctlProcessEnvironmentReader.parseProcArgs2([1, 0]))
        // argc says 3 arguments but only one is present.
        var truncated = withUnsafeBytes(of: Int32(3)) { Array($0) }
        truncated += Array("/bin/x".utf8) + [0, 0] + Array("x".utf8) + [0]
        XCTAssertNil(SysctlProcessEnvironmentReader.parseProcArgs2(truncated))
    }

    func testSysctlReaderReadsThisProcessesOwnEnvironment() {
        // The real reader against the test process itself: same user, always allowed.
        let env = SysctlProcessEnvironmentReader().environment(pid: getpid())
        XCTAssertNotNil(env)
        XCTAssertEqual(env?["PATH"], ProcessInfo.processInfo.environment["PATH"])
    }

    private func procArgs2(exec: String, args: [String], env: [String]) -> [UInt8] {
        var bytes = withUnsafeBytes(of: Int32(args.count)) { Array($0) }
        bytes += Array(exec.utf8) + [0, 0, 0, 0]
        for arg in args { bytes += Array(arg.utf8) + [0] }
        for entry in env { bytes += Array(entry.utf8) + [0] }
        bytes += [0, 0]
        return bytes
    }
}

private struct ScriptedProcessRunner: ProcessRunning {
    var ps: String
    var lsof: String
    func run(executable: String, arguments: [String], environment: [String: String], timeout: TimeInterval) throws -> ProcessResult {
        ProcessResult(exitCode: 0, stdout: executable.hasSuffix("/ps") ? ps : lsof, stderr: "")
    }
}

private struct FakeEnvironmentReader: ProcessEnvironmentReading {
    var byPID: [Int32: [String: String]]
    func environment(pid: Int32) -> [String: String]? { byPID[pid] }
}
