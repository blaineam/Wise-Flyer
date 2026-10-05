//
//  SecureStorageTests.swift
//  WiseFlyerTests
//
//  Keychain wrapper (player IDs, gcEnabled, HMAC key) and the HMAC-SHA256
//  match-data signing edge cases. Requires a signed test host (keychain).
//

import XCTest
@testable import WiseFlyer

final class SecureStorageTests: XCTestCase {

    private var prefix = ""
    private var usedKeys: [String] = []

    override func setUp() {
        super.setUp()
        prefix = "SecureStorageTests.\(UUID().uuidString)."
    }

    override func tearDown() {
        for key in usedKeys {
            SecureStorage.removeValue(forKey: key)
            UserDefaults.standard.removeObject(forKey: key)
        }
        usedKeys = []
        super.tearDown()
    }

    private func key(_ name: String) -> String {
        let k = prefix + name
        usedKeys.append(k)
        return k
    }

    func testDataRoundtripAndOverwrite() {
        let k = key("data")
        XCTAssertNil(SecureStorage.getData(forKey: k))
        XCTAssertTrue(SecureStorage.setData(Data([0, 1, 2, 255]), forKey: k))
        XCTAssertEqual(SecureStorage.getData(forKey: k), Data([0, 1, 2, 255]))
        XCTAssertTrue(SecureStorage.setData(Data([9]), forKey: k), "overwrite must not fail with errSecDuplicateItem")
        XCTAssertEqual(SecureStorage.getData(forKey: k), Data([9]))
    }

    func testStringRoundtripIncludingUnicode() {
        let k = key("string")
        XCTAssertNil(SecureStorage.getString(forKey: k))
        XCTAssertTrue(SecureStorage.setString("owl-🦉-ß", forKey: k))
        XCTAssertEqual(SecureStorage.getString(forKey: k), "owl-🦉-ß")
        XCTAssertTrue(SecureStorage.setString("", forKey: k))
        XCTAssertEqual(SecureStorage.getString(forKey: k), "")
    }

    func testBoolRoundtripAndMissingIsFalse() {
        let k = key("bool")
        XCTAssertFalse(SecureStorage.getBool(forKey: k))
        XCTAssertTrue(SecureStorage.setBool(true, forKey: k))
        XCTAssertTrue(SecureStorage.getBool(forKey: k))
        XCTAssertTrue(SecureStorage.setBool(false, forKey: k))
        XCTAssertFalse(SecureStorage.getBool(forKey: k))
        XCTAssertEqual(SecureStorage.getString(forKey: k), "0", "false is stored explicitly, distinguishable from missing")
    }

    func testRemoveValue() {
        let k = key("remove")
        XCTAssertTrue(SecureStorage.setString("x", forKey: k))
        XCTAssertTrue(SecureStorage.removeValue(forKey: k))
        XCTAssertNil(SecureStorage.getString(forKey: k))
        XCTAssertTrue(SecureStorage.removeValue(forKey: k), "removing a missing key is not an error")
    }

    func testKeysAreIndependent() {
        let a = key("a"), b = key("b")
        XCTAssertTrue(SecureStorage.setString("A", forKey: a))
        XCTAssertTrue(SecureStorage.setString("B", forKey: b))
        SecureStorage.removeValue(forKey: a)
        XCTAssertNil(SecureStorage.getString(forKey: a))
        XCTAssertEqual(SecureStorage.getString(forKey: b), "B")
    }

    func testMigrateFromUserDefaultsMovesValueAndDeletesPlaintextCopy() {
        let k = key("migrate")
        UserDefaults.standard.set("legacy-player-id", forKey: k)
        SecureStorage.migrateFromUserDefaults(key: k)
        XCTAssertEqual(SecureStorage.getString(forKey: k), "legacy-player-id")
        XCTAssertNil(UserDefaults.standard.string(forKey: k), "plaintext copy must be removed after migration")
    }

    func testMigrateDoesNotClobberExistingKeychainValue() {
        let k = key("migrate-existing")
        XCTAssertTrue(SecureStorage.setString("keychain-wins", forKey: k))
        UserDefaults.standard.set("stale", forKey: k)
        SecureStorage.migrateFromUserDefaults(key: k)
        XCTAssertEqual(SecureStorage.getString(forKey: k), "keychain-wins")
    }

    func testMigrateMissingKeyIsNoOp() {
        let k = key("migrate-missing")
        SecureStorage.migrateFromUserDefaults(key: k)
        XCTAssertNil(SecureStorage.getString(forKey: k))
        XCTAssertNil(UserDefaults.standard.object(forKey: k))
    }
}

final class MatchDataSigningTests: XCTestCase {

    private let hmacKeychainKey = "WiseFlyerHMACKey"
    private var savedKey: Data?

    override func setUp() {
        super.setUp()
        savedKey = SecureStorage.getData(forKey: hmacKeychainKey)
    }

    override func tearDown() {
        if let key = savedKey {
            _ = SecureStorage.setData(key, forKey: hmacKeychainKey)
        } else {
            SecureStorage.removeValue(forKey: hmacKeychainKey)
        }
        super.tearDown()
    }

    func testSignPrefixes32ByteHMACAndVerifyReturnsPayload() {
        let payload = Data("hello owl".utf8)
        let signed = MatchDataSigning.sign(payload)
        XCTAssertEqual(signed.count, payload.count + 32)
        XCTAssertEqual(signed.suffix(payload.count), payload)
        XCTAssertEqual(MatchDataSigning.verify(signed), payload)
    }

    func testSigningIsDeterministicForOneKeyAndPayloadSensitive() {
        let a = MatchDataSigning.sign(Data([1, 2, 3]))
        XCTAssertEqual(a, MatchDataSigning.sign(Data([1, 2, 3])))
        XCTAssertNotEqual(a.prefix(32), MatchDataSigning.sign(Data([1, 2, 4])).prefix(32))
    }

    func testVerifyRejectsInputsTooShortToCarryAPayload() {
        XCTAssertNil(MatchDataSigning.verify(Data()))
        XCTAssertNil(MatchDataSigning.verify(Data(repeating: 0, count: 31)))
        XCTAssertNil(MatchDataSigning.verify(Data(repeating: 0, count: 32)))
    }

    func testFlippingAnyHMACByteIsRejected() {
        let signed = MatchDataSigning.sign(Data("payload".utf8))
        for i in 0..<32 {
            var tampered = signed
            tampered[i] ^= 0x80
            XCTAssertNil(MatchDataSigning.verify(tampered), "HMAC byte \(i) flip accepted")
        }
    }

    func testFlippingPayloadByteIsRejected() {
        var signed = MatchDataSigning.sign(Data("payload".utf8))
        signed[signed.count - 1] ^= 0x01
        XCTAssertNil(MatchDataSigning.verify(signed))
    }

    func testSignatureFromAnotherKeyIsRejected() {
        let signed = MatchDataSigning.sign(Data("payload".utf8))
        SecureStorage.removeValue(forKey: hmacKeychainKey)  // a different device's key
        XCTAssertNil(MatchDataSigning.verify(signed))
        XCTAssertNotNil(MatchDataSigning.verify(MatchDataSigning.sign(Data("payload".utf8))))
    }

    func testKeyIsPersistedInKeychain() {
        _ = MatchDataSigning.sign(Data([1]))
        let key = SecureStorage.getData(forKey: hmacKeychainKey)
        XCTAssertEqual(key?.count, 32)
    }
}
