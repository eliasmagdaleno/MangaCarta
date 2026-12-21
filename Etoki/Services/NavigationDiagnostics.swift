//
//  NavigationDiagnostics.swift
//  Etoki
//
//  A DEBUG-only trace of the Library -> detail push, for #519: on CI, a tap on a Library
//  card twice failed to open the detail page, and no local or CI repetition has reproduced
//  it since (0/303 local taps, 0/330 CI taps, 0/272 real-suite runs). This trace is there
//  so the next natural failure says which of two things happened: the push never started
//  (no "detail body"), or the page opened and was popped ("detail appear" then
//  "detail disappear").
//
//  Nothing here exists in a Release build. CI collects these lines from the simulator's
//  unified log when a UI shard fails (`.github/workflows/ci.yml`, "Collect navigation log").
//

import os

enum NavigationDiagnostics {
    /// The subsystem CI filters on. Change it in `ci.yml` too.
    static let subsystem = "Etoki.Navigation"

    #if DEBUG
    private static let logger = Logger(subsystem: subsystem, category: "library-detail")
    #endif

    /// Records one event. The message is built only in DEBUG builds; it is public in the
    /// log because it carries a title id and title, never anything about the reader.
    static func note(_ message: @autoclosure () -> String) {
        #if DEBUG
        let text = message()
        logger.notice("\(text, privacy: .public)")
        #endif
    }
}
