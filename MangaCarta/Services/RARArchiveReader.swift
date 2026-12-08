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
 Source: mtgto/Unrar.swift 0.5.4, revision
 7216007a38ac122dbdeae26cfdaf7f10775c868f, Cunrar/license.txt paragraph 2
 and Cunrar/readme.txt section 4.
 */

import Cunrar
import Unrar

// Dependency visibility/typechecking probe ONLY. This is not an archive reader.
// Nothing calls these methods; do not wire them into the importer or execute them.
// Full safety preflight, budgets and PPM allocation policy remain unimplemented.
// Keep this file as the sole dependency boundary when the reviewed adapter replaces it.
enum RARDependencyBoundaryProbe {
    static let refuseCallback: UNRARCALLBACK = { _, _, _, _ in -1 }

    static func openAndReadHeader(path: UnsafeMutablePointer<CChar>) -> Int32 {
        _ = Unrar.Archive.self
        var request = RAROpenArchiveDataEx()
        request.ArcName = path
        request.OpenMode = UInt32(RAR_OM_LIST_INCSPLIT)
        request.Callback = refuseCallback
        request.UserData = 0
        guard let handle = RAROpenArchiveEx(&request) else {
            return Int32(request.OpenResult)
        }
        defer { _ = RARCloseArchive(handle) }
        RARSetCallback(handle, refuseCallback, 0)
        var header = RARHeaderDataEx()
        let result = RARReadHeaderEx(handle, &header)
        _ = header.Flags
        _ = header.HostOS
        _ = header.FileAttr
        _ = header.RedirType
        _ = UInt64(header.DictSize).multipliedReportingOverflow(by: 1024)
        return result
    }

    // Typechecks the processing symbol without calling it during the probe build.
    static func processSignatureOnly(handle: UnsafeMutableRawPointer) -> Int32 {
        RARProcessFile(handle, RAR_TEST, nil, nil)
    }
}
