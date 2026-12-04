import Foundation
import XCTest
import libzstd
@testable import OpenUsage

/// Codex compresses sessions older than about a week to `.jsonl.zst`; their usage must still count.
final class CompressedCodexLogTests: XCTestCase {
    private func rates() -> ModelPricing {
        ModelPricing(
            supplement: PricingSupplement(),
            primary: PricingCatalog(entries: ["gpt-5.2": ModelRates(
                inputPerMillion: 1000, outputPerMillion: 3000,
                cacheWritePerMillion: 1000, cacheReadPerMillion: 100
            )]),
            secondary: PricingCatalog(entries: [:])
        )
    }

    private func compress(_ data: Data, level: Int32 = 3) throws -> Data {
        var output = Data(count: ZSTD_compressBound(data.count))
        let written = data.withUnsafeBytes { source in
            output.withUnsafeMutableBytes { destination in
                ZSTD_compress(destination.baseAddress, destination.count, source.baseAddress, source.count, level)
            }
        }
        XCTAssertEqual(ZSTD_isError(written), 0)
        output.count = written
        return output
    }

    private func temporaryFile(_ name: String, contents: Data) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("openusage-zstd-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent(name)
        try contents.write(to: url)
        return url
    }

    private func readAll(_ path: String, chunk: Int) throws -> Data {
        let reader = try LogChunkReader(path: path)
        var result = Data()
        while let piece = try reader.read(upToCount: chunk) {
            XCTAssertLessThanOrEqual(piece.count, chunk)
            result.append(piece)
        }
        return result
    }

    func testReaderDecompressesLargeMultiFrameFilesInBoundedChunks() throws {
        let lines = (0..<20_000).map { #"{"n":\#($0),"pad":"\#(String(repeating: "x", count: $0 % 97))"}"# }
        let first = Data(lines[..<12_000].joined(separator: "\n").appending("\n").utf8)
        let second = Data(lines[12_000...].joined(separator: "\n").appending("\n").utf8)
        // Two concatenated frames, as `zstd` produces when appending; both must be read.
        let url = try temporaryFile("rollout.jsonl.zst", contents: try compress(first) + compress(second, level: 19))

        XCTAssertEqual(try readAll(url.path, chunk: 4096), first + second)
        XCTAssertEqual(try readAll(url.path, chunk: 7), first + second)
    }

    func testReaderReportsTruncatedAndDamagedFiles() throws {
        let original = Data(String(repeating: #"{"type":"event_msg"}"# + "\n", count: 5_000).utf8)
        let compressed = try compress(original)
        let truncated = try temporaryFile("cut.jsonl.zst", contents: compressed.prefix(compressed.count / 2))
        XCTAssertThrowsError(try readAll(truncated.path, chunk: 65_536))

        let damaged = try temporaryFile("bad.jsonl.zst", contents: Data("not zstd at all\n".utf8))
        XCTAssertThrowsError(try readAll(damaged.path, chunk: 65_536))
    }

    func testReaderRefusesToResumeInsideACompressedFile() throws {
        let url = try temporaryFile("a.jsonl.zst", contents: try compress(Data("{}\n".utf8)))
        XCTAssertThrowsError(try LogChunkReader(path: url.path, startingAt: 2))
        let plain = try temporaryFile("a.jsonl", contents: Data("{}\n{}\n".utf8))
        XCTAssertEqual(try LogChunkReader(path: plain.path, startingAt: 3).read(upToCount: 10), Data("{}\n".utf8))
    }

    func testScanCountsCompressedSessionsOnceAlongsidePlainCopies() async throws {
        let day = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-3600))
        func rollout(input: Int, output: Int) -> String {
            [
                CodexLogFixture.turnContext(timestamp: day, model: "gpt-5.2"),
                CodexLogFixture.tokenCount(timestamp: day, last: CodexLogFixture.usage(input: input, output: output))
            ].joined(separator: "\n") + "\n"
        }
        let home = try CodexLogFixture.makeHome(files: [
            "sessions/2026/11/rollout-plain.jsonl": rollout(input: 100, output: 50),
            // Mid-compression both copies can exist; the plain one wins.
            "sessions/2026/11/rollout-both.jsonl": rollout(input: 10, output: 5)
        ])
        defer { try? FileManager.default.removeItem(at: home) }
        let files: [(String, String)] = [
            ("sessions/2026/11/rollout-old.jsonl.zst", rollout(input: 1_000, output: 500)),
            // Different numbers than the plain copy, so counting it too would show.
            ("sessions/2026/11/rollout-both.jsonl.zst", rollout(input: 20, output: 5)),
            ("archived_sessions/rollout-archived.jsonl.zst", rollout(input: 3, output: 2))
        ]
        for (path, content) in files {
            let url = home.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try compress(Data(content.utf8)).write(to: url)
        }
        let scanner = CodexLogFixture.scanner(home: home)

        let scan = await scanner.scan(pricing: rates())

        XCTAssertEqual(scan?.series.daily.reduce(0) { $0 + $1.totalTokens }, 150 + 15 + 1_500 + 5)
        // A second scan hits the parse cache and still counts the same events.
        let rescan = await scanner.scan(pricing: rates())
        XCTAssertEqual(rescan?.series.daily.reduce(0) { $0 + $1.totalTokens }, 150 + 15 + 1_500 + 5)

        let live = await scanner.liveCandidateFiles(modifiedSince: .distantPast).map(\.lastPathComponent)
        XCTAssertEqual(Set(live), ["rollout-plain.jsonl", "rollout-both.jsonl"])
    }
}
