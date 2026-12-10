//
//  SingleSourceTests.swift
//  WiseFlyerTests
//
//  The match model and engine live ONLY in Shared/. A second copy (the old
//  WiseFlyerCore/) once drifted: fixes landed in one place and not the other.
//

import XCTest

final class SingleSourceTests: XCTestCase {
    private var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // WiseFlyerTests
            .deletingLastPathComponent()   // repo root
    }

    func testNoSecondCopyOfSharedModels() throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: repoRoot.appendingPathComponent("Shared/Models/PortableAttackMatch.swift").path) else {
            throw XCTSkip("source tree not available to the test host")
        }
        XCTAssertFalse(fm.fileExists(atPath: repoRoot.appendingPathComponent("WiseFlyerCore").path),
                       "WiseFlyerCore/ was consolidated into Shared/")
        let names = ["PortableAttackMatch.swift", "GhostReplayData.swift", "AttackLetter.swift",
                     "AttackMatchStatus.swift", "GamePhysics.swift", "PipeGenerator.swift", "SeededRandom.swift"]
        var copies: [String: [String]] = [:]
        let skip: Set<String> = ["build", "build 2", ".git", "DerivedData", ".build"]
        guard let e = fm.enumerator(at: repoRoot, includingPropertiesForKeys: nil) else { return }
        for case let url as URL in e {
            if skip.contains(url.lastPathComponent) { e.skipDescendants(); continue }
            if names.contains(url.lastPathComponent) { copies[url.lastPathComponent, default: []].append(url.path) }
        }
        for (name, paths) in copies {
            XCTAssertEqual(paths.count, 1, "\(name) defined more than once: \(paths)")
        }
    }
}
