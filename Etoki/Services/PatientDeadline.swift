//
//  PatientDeadline.swift
//  Etoki
//
//  A time limit for one request to a Source. Time spent on a site check the reader is answering does not count.
//

import Foundation

enum PatientDeadline {
    struct Passed: Error {}

    static func run<Value: Sendable>(
        seconds: TimeInterval, challengeActive: @escaping @Sendable () async -> Bool = MALHubChallenge.isActive,
        _ operation: @escaping @Sendable () async throws -> Value
    ) async throws -> Value {
        try await withThrowingTaskGroup(of: Value.self) { group in
            group.addTask { try await operation() }
            group.addTask {
                var elapsed = 0.0
                while elapsed < seconds {
                    try await Task.sleep(nanoseconds: 250_000_000)
                    if !(await challengeActive()) { elapsed += 0.25 }
                }
                throw Passed()
            }
            defer { group.cancelAll() }
            guard let result = try await group.next() else { throw CancellationError() }
            return result
        }
    }
}
