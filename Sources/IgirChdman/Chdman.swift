import CIgirChdman
import Foundation

public enum CHDType: String, Sendable {
    case cdRom = "CD_ROM"
    case dvdRom = "DVD_ROM"
    case gdRom = "GD_ROM"
    case hardDisk = "HARD_DISK"
    case raw = "RAW"
}

public struct CHDInfo: Sendable {
    public let inputFile: String
    public let type: CHDType
    public let fileVersion: UInt32
    public let logicalSize: UInt64
    public let hunkSize: UInt32
    public let totalHunks: UInt32
    public let unitSize: UInt32
    public let totalUnits: UInt64
    public let compression: [String]
    public let chdSize: UInt64
    public let sha1: String?
    public let dataSha1: String?
}

public struct TrackDescriptor: Sendable {
    public let index: Int
    public let filename: String
    public let type: String
    public let size: UInt64
}

public struct TrackListing: Sendable {
    public let tocText: String
    public let tracks: [TrackDescriptor]
}

public enum TrackReaderMode: Sendable {
    case cueBin
    case gdi

    fileprivate var cMode: Int32 {
        switch self {
        case .cueBin: Int32(IGIR_CHDMAN_MODE_CUEBIN)
        case .gdi: Int32(IGIR_CHDMAN_MODE_GDI)
        }
    }
}

public enum ChdmanError: Error, Sendable {
    case nativeError(String)
    case unexpectedType(String)
    case readAfterClose
}

public final class ChdReader: @unchecked Sendable {
    private var handle: OpaquePointer?
    private var closed = false

    fileprivate init(handle: OpaquePointer) {
        self.handle = handle
    }

    deinit { close() }

    public func read(maxBytes: Int) throws -> Data? {
        guard let handle, !closed else { throw ChdmanError.readAfterClose }
        var buffer = [UInt8](repeating: 0, count: maxBytes)
        var errorMsg: UnsafeMutablePointer<CChar>?
        let n = igir_chd_reader_read(handle, &buffer, maxBytes, &errorMsg)
        if n < 0 {
            defer { if let errorMsg { igir_chdman_free_string(errorMsg) } }
            throw ChdmanError.nativeError(cStringOrDefault(errorMsg, default: "read failed"))
        }
        if n == 0 { return nil }
        return Data(buffer.prefix(Int(n)))
    }

    public func close() {
        guard let handle, !closed else { return }
        closed = true
        igir_chd_reader_close(handle)
        self.handle = nil
    }
}

public enum Chdman {
    public static func info(inputFilename: String) throws -> CHDInfo {
        var errorMsg: UnsafeMutablePointer<CChar>?
        guard let raw = inputFilename.withCString({ igir_chdman_info($0, &errorMsg) }) else {
            defer { if let errorMsg { igir_chdman_free_string(errorMsg) } }
            throw ChdmanError.nativeError(cStringOrDefault(errorMsg, default: "info failed"))
        }
        defer { igir_chd_info_destroy(raw) }

        let typeStr = String(cString: igir_chd_info_type(raw))
        guard let type = CHDType(rawValue: typeStr) else {
            throw ChdmanError.unexpectedType(typeStr)
        }

        var compression: [String] = []
        let count = igir_chd_info_compression_count(raw)
        for i in 0..<count {
            compression.append(String(cString: igir_chd_info_compression_at(raw, i)))
        }

        return CHDInfo(
            inputFile: String(cString: igir_chd_info_input_file(raw)),
            type: type,
            fileVersion: igir_chd_info_file_version(raw),
            logicalSize: igir_chd_info_logical_size(raw),
            hunkSize: igir_chd_info_hunk_size(raw),
            totalHunks: igir_chd_info_total_hunks(raw),
            unitSize: igir_chd_info_unit_size(raw),
            totalUnits: igir_chd_info_total_units(raw),
            compression: compression,
            chdSize: igir_chd_info_chd_size(raw),
            sha1: igir_chd_info_sha1(raw).map { String(cString: $0) },
            dataSha1: igir_chd_info_data_sha1(raw).map { String(cString: $0) }
        )
    }

    public static func listCdBinCueTracks(
        inputFilename: String,
        binNamePattern: String,
        cueName: String
    ) throws -> TrackListing {
        try listTracks(inputFilename: inputFilename, mode: .cueBin, pattern: binNamePattern, tocName: cueName)
    }

    public static func listGdRomTracks(
        inputFilename: String,
        trackBaseName: String,
        gdiName: String
    ) throws -> TrackListing {
        try listTracks(inputFilename: inputFilename, mode: .gdi, pattern: trackBaseName, tocName: gdiName)
    }

    private static func listTracks(
        inputFilename: String,
        mode: TrackReaderMode,
        pattern: String,
        tocName: String
    ) throws -> TrackListing {
        var errorMsg: UnsafeMutablePointer<CChar>?
        let listing = inputFilename.withCString { input in
            pattern.withCString { pat in
                tocName.withCString { toc in
                    igir_chdman_list_tracks(input, mode.cMode, pat, toc, &errorMsg)
                }
            }
        }
        guard let listing else {
            defer { if let errorMsg { igir_chdman_free_string(errorMsg) } }
            throw ChdmanError.nativeError(cStringOrDefault(errorMsg, default: "list tracks failed"))
        }
        defer { igir_chd_track_listing_destroy(listing) }

        let count = igir_chd_track_listing_track_count(listing)
        var tracks: [TrackDescriptor] = []
        tracks.reserveCapacity(count)
        for i in 0..<count {
            tracks.append(TrackDescriptor(
                index: Int(igir_chd_track_listing_track_index(listing, i)),
                filename: String(cString: igir_chd_track_listing_track_filename(listing, i)),
                type: String(cString: igir_chd_track_listing_track_type(listing, i)),
                size: igir_chd_track_listing_track_size(listing, i)
            ))
        }
        return TrackListing(
            tocText: String(cString: igir_chd_track_listing_toc_text(listing)),
            tracks: tracks
        )
    }

    public static func openTrackReader(
        inputFilename: String,
        mode: TrackReaderMode,
        trackIndex: Int
    ) throws -> ChdReader {
        var errorMsg: UnsafeMutablePointer<CChar>?
        let reader = inputFilename.withCString { input in
            igir_chdman_open_track_reader(input, mode.cMode, Int32(trackIndex), &errorMsg)
        }
        guard let reader else {
            defer { if let errorMsg { igir_chdman_free_string(errorMsg) } }
            throw ChdmanError.nativeError(cStringOrDefault(errorMsg, default: "open track reader failed"))
        }
        return ChdReader(handle: reader)
    }

    public static func openRawReader(inputFilename: String) throws -> ChdReader {
        var errorMsg: UnsafeMutablePointer<CChar>?
        let reader = inputFilename.withCString { igir_chdman_open_raw_reader($0, &errorMsg) }
        guard let reader else {
            defer { if let errorMsg { igir_chdman_free_string(errorMsg) } }
            throw ChdmanError.nativeError(cStringOrDefault(errorMsg, default: "open raw reader failed"))
        }
        return ChdReader(handle: reader)
    }
}

private func cStringOrDefault(_ ptr: UnsafeMutablePointer<CChar>?, default defaultValue: String) -> String {
    guard let ptr else { return defaultValue }
    return String(cString: ptr)
}
