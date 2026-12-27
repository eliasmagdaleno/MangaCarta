/*
 UnRAR source code may be used in any software to handle
 RAR archives without limitations free of charge, but cannot be
 used to develop RAR (WinRAR) compatible archiver and to
 re-create RAR compression algorithm, which is proprietary.
 Distribution of modified UnRAR source code in separate form
 or as a part of other software is permitted, provided that
 full text of this paragraph, starting from "UnRAR source code"
 words, is included in license, or in documentation if license
 is not available, and in source code comments of resulting package.

 The code may not be used to develop a RAR (WinRAR) compatible archiver.
 Source: Packages/Unrar, a changed copy of mtgto/Unrar.swift 0.5.4, revision
 7216007a38ac122dbdeae26cfdaf7f10775c868f, without its encryption code; Cunrar/license.txt paragraph 2
 and Cunrar/readme.txt section 4.
 */

import Cunrar
import Foundation

// The sole file importing the Unrar package (Packages/Unrar). It talks to the C
// API directly and only through `RARArchiveSession`; all policy lives in RARArchivePolicy.swift.
// C is never asked to create files: processing uses RAR_TEST (output reaches the callback) or
// RAR_SKIP, never RAR_EXTRACT.

struct CunrarArchiveDriver: RARArchiveDriver {
    func open(url: URL, mode: RAROpenMode, callback: RARCallbackState) throws -> RARArchiveSession {
        try CunrarSession(url: url, mode: mode, callback: callback)
    }
}

private func cunrarCallback(_ message: UInt32, _ userData: Int, _ p1: Int, _ p2: Int) -> Int32 {
    guard let pointer = UnsafeRawPointer(bitPattern: userData) else { return -1 }
    let state = Unmanaged<RARCallbackState>.fromOpaque(pointer).takeUnretainedValue()
    return state.handle(message: message, data: UnsafeRawPointer(bitPattern: p1), length: p2)
}

/// UnRAR keeps process-global state (its `ErrHandler`), so two handles used at once corrupt each
/// other's status: observed as `.corrupt` when two fixture tests ran in parallel. Every session
/// holds this lock from open to close, so at most one Cunrar archive is open in the process.
let cunrarSessionLock = NSLock()

private final class CunrarSession: RARArchiveSession {
    private var handle: UnsafeMutableRawPointer?
    private let callback: RARCallbackState
    let archiveFlags: UInt32

    init(url: URL, mode: RAROpenMode, callback: RARCallbackState) throws {
        Self.checkConstants()
        self.callback = callback
        cunrarSessionLock.lock()
        let userData = Int(bitPattern: Unmanaged.passUnretained(callback).toOpaque())
        var request = RAROpenArchiveDataEx()
        var opened: UnsafeMutableRawPointer?
        url.withUnsafeFileSystemRepresentation { path in
            request.ArcName = UnsafeMutablePointer(mutating: path)
            request.OpenMode = UInt32(mode == .list ? RAR_OM_LIST_INCSPLIT : RAR_OM_EXTRACT)
            request.Callback = cunrarCallback
            request.UserData = userData
            opened = RAROpenArchiveEx(&request)
        }
        guard let opened, request.OpenResult == UInt32(ERAR_SUCCESS) else {
            if let opened { _ = RARCloseArchive(opened) }
            cunrarSessionLock.unlock()
            throw RARStatusFailure(code: Int32(bitPattern: request.OpenResult == 0 ? UInt32(ERAR_UNKNOWN) : request.OpenResult))
        }
        handle = opened
        archiveFlags = request.Flags
        RARSetCallback(opened, cunrarCallback, userData)
    }

    deinit { close() }

    func nextHeader() throws -> RARRawHeader? {
        guard let handle else { throw RARStatusFailure(code: Int32(ERAR_UNKNOWN)) }
        var header = RARHeaderDataEx()
        let status = RARReadHeaderEx(handle, &header)
        if status == ERAR_END_ARCHIVE { return nil }
        guard status == ERAR_SUCCESS else { throw RARStatusFailure(code: status) }
        let path = withUnsafeBytes(of: &header.FileNameW) { raw -> String in
            let wide = raw.bindMemory(to: wchar_t.self)
            var scalars = String.UnicodeScalarView()
            for value in wide {
                if value == 0 { break }
                guard let scalar = Unicode.Scalar(UInt32(bitPattern: value)) else { scalars.append("\u{0}"); break }
                scalars.append(scalar)
            }
            return String(scalars)
        }
        return RARRawHeader(path: path, flags: header.Flags, hostOS: header.HostOS,
                            fileAttributes: header.FileAttr, redirectType: header.RedirType,
                            dictionarySizeKiB: header.DictSize,
                            packedSize: UInt64(header.PackSizeHigh) << 32 | UInt64(header.PackSize),
                            unpackedSize: UInt64(header.UnpSizeHigh) << 32 | UInt64(header.UnpSize))
    }

    func skip() throws { try process(RAR_SKIP) }
    func test() throws { try process(RAR_TEST) }

    private func process(_ operation: Int32) throws {
        guard let handle else { throw RARStatusFailure(code: Int32(ERAR_UNKNOWN)) }
        let status = RARProcessFile(handle, operation, nil, nil)
        guard status == ERAR_SUCCESS else { throw RARStatusFailure(code: status) }
    }

    func close() {
        guard let handle else { return }
        _ = RARCloseArchive(handle)
        self.handle = nil
        cunrarSessionLock.unlock()
    }

    private static func checkConstants() {
        precondition(UInt32(ROADF_VOLUME) == RARConstants.archiveVolume
            && UInt32(ROADF_ENCHEADERS) == RARConstants.archiveEncryptedHeaders
            && UInt32(ROADF_FIRSTVOLUME) == RARConstants.archiveFirstVolume
            && UInt32(RHDF_SPLITBEFORE) == RARConstants.fileSplitBefore
            && UInt32(RHDF_SPLITAFTER) == RARConstants.fileSplitAfter
            && UInt32(RHDF_ENCRYPTED) == RARConstants.fileEncrypted
            && UInt32(RHDF_SOLID) == RARConstants.fileSolid
            && UInt32(RHDF_DIRECTORY) == RARConstants.fileDirectory
            && UCM_PROCESSDATA.rawValue == RARCallbackMessage.processData.rawValue
            && UCM_CHANGEVOLUMEW.rawValue == RARCallbackMessage.changeVolumeWide.rawValue
            && UCM_NEEDPASSWORDW.rawValue == RARCallbackMessage.needPasswordWide.rawValue,
            "Pinned UnRAR constants drifted from RARConstants")
    }
}
