import Foundation
import Testing
@testable import Etoki

@MainActor
struct AppLockTests {
    private final class Device {
        var answers: [AppLock.Outcome]
        private(set) var questions = 0
        init(_ answers: [AppLock.Outcome]) { self.answers = answers }
        func ask() -> AppLock.Outcome { questions += 1; return answers.isEmpty ? .refused : answers.removeFirst() }
    }

    private func defaults(enabled: Bool) throws -> UserDefaults {
        let defaults = try #require(UserDefaults(suiteName: "AppLockTests-\(UUID().uuidString)"))
        defaults.set(enabled, forKey: AppLock.enabledKey)
        return defaults
    }

    private func lock(enabled: Bool, _ answers: AppLock.Outcome...) throws -> (AppLock, Device, UserDefaults) {
        let device = Device(answers), defaults = try defaults(enabled: enabled)
        return (AppLock(defaults: defaults) { _ in device.ask() }, device, defaults)
    }

    @Test func offNeverCoversOrAsks() async throws {
        let (lock, device, _) = try lock(enabled: false)
        lock.phaseChanged(.background)
        #expect(!lock.isCovered && !lock.isLocked)
        lock.phaseChanged(.active)
        await lock.askOnce()
        #expect(device.questions == 0)
    }

    @Test func itIsLockedFromTheFirstMomentAndAuthenticationOpensIt() async throws {
        let (lock, _, _) = try lock(enabled: true, .unlocked)
        #expect(lock.isLocked && lock.isCovered)
        await lock.askOnce()
        #expect(!lock.isLocked && !lock.isCovered)
    }

    @Test func refusingAsksOnceAndThenWaitsForTheButton() async throws {
        let (lock, device, _) = try lock(enabled: true, .refused, .unlocked)
        await lock.askOnce()
        // The prompt closing makes the app active again.
        lock.phaseChanged(.inactive)
        lock.phaseChanged(.active)
        await lock.askOnce()
        #expect(device.questions == 1)
        #expect(lock.isCovered)
        await lock.unlock()
        #expect(!lock.isCovered)
    }

    @Test func inactiveOnlyCoversAndBackgroundLocks() async throws {
        let (lock, device, _) = try lock(enabled: true, .unlocked, .unlocked)
        await lock.askOnce()
        lock.phaseChanged(.inactive)
        #expect(lock.isCovered && !lock.isLocked)
        lock.phaseChanged(.active)
        #expect(!lock.isCovered)
        lock.phaseChanged(.background)
        #expect(lock.isLocked)
        await lock.askOnce()
        #expect(device.questions == 1, "asked while in the background")
        lock.phaseChanged(.active)
        await lock.askOnce()
        #expect(!lock.isLocked)
    }

    @Test func turningItOnOrOffNeedsAuthentication() async throws {
        let (lock, _, defaults) = try lock(enabled: false, .refused, .unlocked, .refused, .unlocked)
        #expect(await lock.setEnabled(true))
        #expect(!lock.isEnabled)
        #expect(await lock.setEnabled(true))
        #expect(lock.isEnabled && !lock.isCovered && defaults.bool(forKey: AppLock.enabledKey))
        #expect(await lock.setEnabled(false))
        #expect(lock.isEnabled)
        #expect(await lock.setEnabled(false))
        #expect(!lock.isEnabled && !defaults.bool(forKey: AppLock.enabledKey))
    }

    @Test func aDeviceWithoutAPasscodeCannotLockAndIsNeverLockedOut() async throws {
        let (fresh, _, _) = try lock(enabled: false, .unavailable)
        #expect(await !fresh.setEnabled(true))
        #expect(!fresh.isEnabled)
        let (locked, _, _) = try lock(enabled: true, .unavailable)
        await locked.askOnce()
        #expect(!locked.isLocked)
    }
}

@MainActor
struct PrivateReadingTests {
    @Test func privateReadingLeavesNoTraceAndIsRemembered() throws {
        let name = "PrivateReadingTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let works = WorkStore(directory: directory)
        var completed = 0
        let history = HistoryStore(defaults: defaults, works: works, chapterCompleted: { _ in completed += 1 })
        let manga = Manga(id: "m", sourceId: "fixture", title: "T", description: "", status: "", year: nil, coverURL: nil, malId: nil)
        let chapter = Chapter(id: "c", number: "1", title: nil)
        let end = ReadingPosition(page: 2)

        history.isPrivate = true
        history.record(manga: manga, chapter: chapter, position: end, pageCount: 3)
        #expect(history.entries.isEmpty)
        #expect(works.allWorkIds().isEmpty)
        #expect(completed == 0)
        #expect(HistoryStore(defaults: defaults).isPrivate)

        history.isPrivate = false
        history.record(manga: manga, chapter: chapter, position: end, pageCount: 3)
        #expect(history.entries.count == 1)
        #expect(completed == 1)
    }
}
