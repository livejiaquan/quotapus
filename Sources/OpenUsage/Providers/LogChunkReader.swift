import Foundation
import libzstd

/// Reads a local log file in chunks. Files ending in `.zst` (Codex compresses sessions older than
/// about a week to `.jsonl.zst`) are decompressed on the fly, so callers always see the JSONL bytes.
final class LogChunkReader {
    enum Failure: Error, CustomStringConvertible {
        case seekIntoCompressedFile
        case decoderUnavailable
        case corrupt(String)
        case truncated

        var description: String {
            switch self {
            case .seekIntoCompressedFile: "a compressed log can only be read from the start"
            case .decoderUnavailable: "the zstd decoder could not be created"
            case .corrupt(let reason): "the compressed log is damaged (\(reason))"
            case .truncated: "the compressed log ends mid-frame"
            }
        }
    }

    private let handle: FileHandle
    private let decoder: ZstdStreamDecoder?

    static func isCompressed(_ path: String) -> Bool {
        path.hasSuffix(".zst")
    }

    init(path: String, startingAt offset: Int = 0) throws {
        handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
        if Self.isCompressed(path) {
            guard offset == 0 else {
                try? handle.close()
                throw Failure.seekIntoCompressedFile
            }
            do {
                decoder = try ZstdStreamDecoder()
            } catch {
                try? handle.close()
                throw error
            }
        } else {
            decoder = nil
            if offset > 0 { try handle.seek(toOffset: UInt64(offset)) }
        }
    }

    deinit {
        try? handle.close()
    }

    /// Up to `count` bytes of (decompressed) content, or `nil` at the end of the file.
    func read(upToCount count: Int) throws -> Data? {
        guard let decoder else { return try handle.read(upToCount: count) }
        return try decoder.read(from: handle, upToCount: count)
    }
}

/// Streaming zstd decompression over a file handle, one bounded output chunk at a time.
private final class ZstdStreamDecoder {
    private let stream: OpaquePointer
    private var input = Data()
    private var inputPosition = 0
    private var reachedEndOfFile = false
    private var lastOutputFilledBuffer = false
    /// `ZSTD_decompressStream` returns 0 once a frame is complete; anything else at EOF is truncation.
    private var frameComplete = true

    init() throws {
        guard let stream = ZSTD_createDStream() else { throw LogChunkReader.Failure.decoderUnavailable }
        let initResult = ZSTD_initDStream(stream)
        guard ZSTD_isError(initResult) == 0 else {
            ZSTD_freeDStream(stream)
            throw LogChunkReader.Failure.corrupt(String(cString: ZSTD_getErrorName(initResult)))
        }
        self.stream = stream
    }

    deinit {
        ZSTD_freeDStream(stream)
    }

    func read(from handle: FileHandle, upToCount count: Int) throws -> Data? {
        precondition(count > 0)
        var output = Data(count: count)
        while true {
            // A full output buffer may leave decoded bytes inside zstd, so drain before reading more.
            if inputPosition >= input.count, !lastOutputFilledBuffer {
                if reachedEndOfFile {
                    guard frameComplete else { throw LogChunkReader.Failure.truncated }
                    return nil
                }
                let chunk = try handle.read(upToCount: ZSTD_DStreamInSize()) ?? Data()
                if chunk.isEmpty {
                    reachedEndOfFile = true
                    continue
                }
                input = chunk
                inputPosition = 0
            }

            var produced = 0
            try input.withUnsafeBytes { inputBytes in
                try output.withUnsafeMutableBytes { outputBytes in
                    var inBuffer = ZSTD_inBuffer(
                        src: inputBytes.baseAddress, size: inputBytes.count, pos: inputPosition
                    )
                    var outBuffer = ZSTD_outBuffer(dst: outputBytes.baseAddress, size: outputBytes.count, pos: 0)
                    let result = ZSTD_decompressStream(stream, &outBuffer, &inBuffer)
                    guard ZSTD_isError(result) == 0 else {
                        throw LogChunkReader.Failure.corrupt(String(cString: ZSTD_getErrorName(result)))
                    }
                    frameComplete = result == 0
                    inputPosition = inBuffer.pos
                    produced = outBuffer.pos
                    lastOutputFilledBuffer = outBuffer.pos == outBuffer.size
                }
            }
            if produced > 0 {
                output.count = produced
                return output
            }
        }
    }
}
