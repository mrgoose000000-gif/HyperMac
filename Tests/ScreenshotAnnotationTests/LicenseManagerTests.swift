import Foundation
import CryptoKit
import Testing
@testable import HyperMac

@Suite("Legacy license verification and refund receipt")
struct LicenseManagerTests {
    private func makeSignedToken(
        privateKey: Curve25519.Signing.PrivateKey,
        payload: LicenseTokenPayload
    ) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let payloadData = try encoder.encode(payload)
        let payloadB64 = payloadData.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let sig = try privateKey.signature(for: Data(payloadB64.utf8))
        let sigB64 = sig.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return "\(payloadB64).\(sigB64)"
    }

    private func makeVerifier(for key: Curve25519.Signing.PrivateKey) -> LicenseTokenVerifier {
        LicenseTokenVerifier(publicKeyBase64: key.publicKey.rawRepresentation.base64EncodedString())
    }

    @Test func validTrialUnlocksAndExpiresWithoutGrace() throws {
        let key = Curve25519.Signing.PrivateKey()
        let verifier = makeVerifier(for: key)
        let device = String(repeating: "a", count: 64)
        let now: Int64 = 1_800_000_000
        let trialExp = now + 7 * 86_400

        let payload = LicenseTokenPayload(
            v: 1,
            device_id: device,
            license_key: "HMP-AB23-CD45",
            plan: "trial",
            status: "trial",
            expires_at: trialExp,
            grace_until: trialExp,
            issued_at: now,
            server_time: now
        )
        let token = try makeSignedToken(privateKey: key, payload: payload)

        // Day 1 -> unlocked trial
        let activeRes = try verifier.evaluate(
            token: token,
            expectedDeviceId: device,
            now: Date(timeIntervalSince1970: TimeInterval(now + 100)),
            lastSeenServerTime: TimeInterval(now)
        )
        #expect(activeRes.state.isUnlocked == true)
        if case .trial(let days, _, let licKey) = activeRes.state {
            #expect(days == 7)
            #expect(licKey == "HMP-AB23-CD45")
        } else {
            Issue.record("Expected trial state, got \(activeRes.state)")
        }

        // 1 second after trial expires -> immediately hard-locked (no grace on trial)
        let expiredRes = try verifier.evaluate(
            token: token,
            expectedDeviceId: device,
            now: Date(timeIntervalSince1970: TimeInterval(trialExp + 1)),
            lastSeenServerTime: TimeInterval(now)
        )
        #expect(expiredRes.state.isUnlocked == false)
        if case .expired = expiredRes.state {
            // expected
        } else {
            Issue.record("Expected expired state, got \(expiredRes.state)")
        }
    }

    @Test func paidSubscriptionRespectsActiveGraceAndHardLock() throws {
        let key = Curve25519.Signing.PrivateKey()
        let verifier = makeVerifier(for: key)
        let device = String(repeating: "b", count: 64)
        let now: Int64 = 1_800_000_000
        let exp = now + 60 * 86_400
        let grace = exp + 3 * 86_400

        let payload = LicenseTokenPayload(
            v: 1,
            device_id: device,
            license_key: "HMP-9999-XXXX",
            plan: "bimonthly_10k",
            status: "active",
            expires_at: exp,
            grace_until: grace,
            issued_at: now,
            server_time: now
        )
        let token = try makeSignedToken(privateKey: key, payload: payload)

        // Active
        let r1 = try verifier.evaluate(token: token, expectedDeviceId: device, now: Date(timeIntervalSince1970: TimeInterval(now + 86_400)))
        #expect(r1.state.isUnlocked == true)
        if case .active(let plan, let days, _, _) = r1.state {
            #expect(plan == "bimonthly_10k")
            #expect(days == 59)
        } else {
            Issue.record("Expected active state")
        }

        // Inside 3-day grace period -> still unlocked with warning
        let r2 = try verifier.evaluate(token: token, expectedDeviceId: device, now: Date(timeIntervalSince1970: TimeInterval(exp + 86_400)))
        #expect(r2.state.isUnlocked == true)
        #expect(r2.state.isExpiringSoon == true)
        if case .grace(_, let days, _, _) = r2.state {
            #expect(days == 2)
        } else {
            Issue.record("Expected grace state")
        }

        // Past grace period -> hard locked
        let r3 = try verifier.evaluate(token: token, expectedDeviceId: device, now: Date(timeIntervalSince1970: TimeInterval(grace + 5)))
        #expect(r3.state.isUnlocked == false)
    }

    @Test func rejectsTamperedSignatureWrongDeviceAndClockRollback() throws {
        let key = Curve25519.Signing.PrivateKey()
        let otherKey = Curve25519.Signing.PrivateKey()
        let verifier = makeVerifier(for: key)
        let device = String(repeating: "c", count: 64)
        let otherDevice = String(repeating: "d", count: 64)
        let now: Int64 = 1_800_000_000

        let payload = LicenseTokenPayload(
            v: 1,
            device_id: device,
            license_key: "HMP-2345-6789",
            plan: "monthly_5k",
            status: "active",
            expires_at: now + 30 * 86_400,
            grace_until: now + 33 * 86_400,
            issued_at: now,
            server_time: now
        )

        // Forged key -> invalidSignature
        let forged = try makeSignedToken(privateKey: otherKey, payload: payload)
        #expect(throws: LicenseVerifyError.invalidSignature) {
            _ = try verifier.evaluate(token: forged, expectedDeviceId: device, now: Date(timeIntervalSince1970: TimeInterval(now)))
        }

        // Valid token copied to another Mac -> deviceMismatch
        let valid = try makeSignedToken(privateKey: key, payload: payload)
        #expect(throws: LicenseVerifyError.deviceMismatch) {
            _ = try verifier.evaluate(token: valid, expectedDeviceId: otherDevice, now: Date(timeIntervalSince1970: TimeInterval(now)))
        }

        // Clock rolled back 3 hours behind server time -> clockTampered (tight 2-hour window)
        #expect(throws: LicenseVerifyError.clockTampered) {
            _ = try verifier.evaluate(
                token: valid,
                expectedDeviceId: device,
                now: Date(timeIntervalSince1970: TimeInterval(now - 3 * 3600)),
                lastSeenServerTime: TimeInterval(now)
            )
        }
    }

    @Test func rollingOfflineLeaseForcesSyncAfterSevenDaysOffline() throws {
        let key = Curve25519.Signing.PrivateKey()
        let verifier = makeVerifier(for: key)
        let device = String(repeating: "e", count: 64)
        let now: Int64 = 1_800_000_000
        let leaseEnd = now + 7 * 86_400
        let paidEnd = now + 60 * 86_400

        let payload = LicenseTokenPayload(
            v: 1,
            device_id: device,
            license_key: "HMP-7777-8888",
            plan: "bimonthly_10k",
            status: "active",
            expires_at: paidEnd,
            grace_until: paidEnd + 3 * 86_400,
            lease_until: leaseEnd,
            issued_at: now,
            server_time: now
        )
        let token = try makeSignedToken(privateKey: key, payload: payload)

        // Day 5 offline -> still unlocked
        let okRes = try verifier.evaluate(
            token: token,
            expectedDeviceId: device,
            now: Date(timeIntervalSince1970: TimeInterval(now + 5 * 86_400))
        )
        #expect(okRes.state.isUnlocked == true)

        // Day 8 offline (firewall blocked server!) -> locked even though 60-day paid period hasn't ended
        let leaseExpired = try verifier.evaluate(
            token: token,
            expectedDeviceId: device,
            now: Date(timeIntervalSince1970: TimeInterval(leaseEnd + 10))
        )
        #expect(leaseExpired.state.isUnlocked == false)
    }

    @Test @MainActor func reconstructsProductionPublicKey() {
        #expect(LicenseTokenVerifier.productionPublicKeyBase64 == "Yb3+4vKpaHWwAaKFYBPN7koax55MT36hfZD9nQq59Vo=")
        #expect(LicenseTokenVerifier.reconstructedProductionPublicKeyData().count == 32)
    }

    @Test func revokedLicenseHardLocksWithoutRenewalBypass() throws {
        let key = Curve25519.Signing.PrivateKey()
        let verifier = makeVerifier(for: key)
        let device = String(repeating: "f", count: 64)
        let now: Int64 = 1_800_000_000

        let payload = LicenseTokenPayload(
            v: 1,
            device_id: device,
            license_key: "HMP-REV0-KED1",
            plan: "bimonthly_10k",
            status: "revoked",
            expires_at: now + 60 * 86_400,
            grace_until: now + 63 * 86_400,
            lease_until: now + 7 * 86_400,
            issued_at: now,
            server_time: now
        )
        let token = try makeSignedToken(privateKey: key, payload: payload)
        let res = try verifier.evaluate(token: token, expectedDeviceId: device, now: Date(timeIntervalSince1970: TimeInterval(now + 60)))
        #expect(res.state.isUnlocked == false)
        #expect(res.state.isRevoked == true)
        #expect(res.state.licenseKey == "HMP-REV0-KED1")
    }

    @Test func keepsExpiredReceiptAvailableForRefund() throws {
        let key = Curve25519.Signing.PrivateKey()
        let verifier = LicenseTokenVerifier(publicKeyBase64: key.publicKey.rawRepresentation.base64EncodedString())
        let payload = LicenseTokenPayload(v: 1, device_id: "test-device", license_key: "HMP-REFU-ND01",
                                          plan: "monthly_5k", status: "expired", expires_at: 20,
                                          grace_until: 20, issued_at: 1, server_time: 21)
        let token = try makeSignedToken(privateKey: key, payload: payload)

        #expect(RefundLicenseReceipt.verifiedCode(token: token, deviceID: "test-device", verifier: verifier) == "HMP-REFU-ND01")
        #expect(RefundLicenseReceipt.verifiedCode(token: token, deviceID: "other-device", verifier: verifier) == nil)
    }
}
