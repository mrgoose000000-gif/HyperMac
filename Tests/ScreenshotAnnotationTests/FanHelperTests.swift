import Testing
import Foundation
@testable import HyperMac

struct FanHelperTests {
    private func run(_ args: [String], environment: [String: String] = [:]) throws -> (Int32, String, String, [String]) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("HyperMacFanHelper-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        var script = try String(contentsOf: root.appendingPathComponent("Resources/displaycontrol-power"))
        let guardStart = try #require(script.range(of: "if [ ! -x \"$SMC\" ]"))
        let guardEnd = try #require(script.range(of: "# Ngưỡng sạc hợp lệ"))
        script.removeSubrange(guardStart.lowerBound..<guardEnd.lowerBound)
        script = script.replacingOccurrences(of: "SMC=\"/Library/PrivilegedHelperTools/com.opensource.hypermac.smc\"", with: "SMC=\"\(dir.path)/smc\"")
        let helper = dir.appendingPathComponent("helper.sh")
        try script.write(to: helper, atomically: true, encoding: .utf8)
        let mock = dir.appendingPathComponent("smc")
        let mockScript = #"""
        #!/bin/bash
        K="$2"
        if [ "$3" = "-r" ]; then
            TYPE='ui8 '; VALUE=0
            case "$K" in
              FNum) VALUE=2;;
              F0Mn|F1Mn) TYPE='flt '; VALUE=1000;;
              F0Mx) TYPE='flt '; VALUE=6000;;
              F1Mx) TYPE='flt '; VALUE=7000;;
              F0Tg|F1Tg) TYPE="${TARGET_TYPE:-flt }"; VALUE=3000;;
              Ftst) [ -f "$FAN_TEST_DIR/Ftst" ] || { echo "$K [no data]"; exit 1; }; VALUE=$(cat "$FAN_TEST_DIR/$K");;
              F0Md|F1Md)
                if [ -f "$FAN_TEST_DIR/$K.pending" ]; then
                    rm "$FAN_TEST_DIR/$K.pending"
                    echo "$K [no data]"; exit 1
                fi
                if [ -f "$FAN_TEST_DIR/$K.failed" ]; then echo "$K [no data]"; exit 1; fi
                VALUE=$(cat "$FAN_TEST_DIR/$K");;
              *) echo "$K no data"; exit 1;;
            esac
            printf '  %s  [%s]  %s (bytes 00)\n' "$K" "$TYPE" "$VALUE"
            exit 0
        fi
        if [ "$3" = "-w" ]; then
            echo "$K:$4" >> "$FAN_TEST_DIR/writes"
            [ "${FAIL_ALL_WRITES:-0}" = 0 ] || exit 1
            if [ "$4" = 00 ] && [ "$K" = "${FAIL_AUTO:-none}" ]; then exit 1; fi
            if [ "$K" = "${FAIL_TARGET:-none}" ]; then exit 1; fi
            if [ "$K" = "$DELAY_KEY" ] && [ "$4" = 01 ]; then
                count=$(grep -c "^$K:01$" "$FAN_TEST_DIR/writes")
                if [ "$count" -le "$DELAY_WRITES" ]; then
                    case "$BEHAVIOR" in
                        ignored) exit 0;;
                        rejected) exit 1;;
                        delayed_read) touch "$FAN_TEST_DIR/$K.pending";;
                        unreadable) touch "$FAN_TEST_DIR/$K.failed";;
                    esac
                fi
            fi
            if [ "$4" = 00 ] && [ "$KEEP_UNREADABLE" != 1 ]; then rm -f "$FAN_TEST_DIR/$K.failed"; fi
            case "$K" in Ftst|F0Md|F1Md) echo "$((16#$4))" > "$FAN_TEST_DIR/$K";; esac
            exit 0
        fi
        exit 1
        """#
        try mockScript.write(to: mock, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: mock.path)
        for key in ["F0Md", "F1Md"] {
            let initial = args.first == "fan-auto" ? "1" : "0"
            try initial.write(to: dir.appendingPathComponent(key), atomically: true, encoding: .utf8)
        }
        if environment["HAS_FTST"] == "1" {
            try "0".write(to: dir.appendingPathComponent("Ftst"), atomically: true, encoding: .utf8)
        }
        let task = Process(), pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/bin/bash")
        task.arguments = [helper.path] + args
        var env = ProcessInfo.processInfo.environment
        env["FAN_TEST_DIR"] = dir.path
        environment.forEach { env[$0.key] = $0.value }
        task.environment = env
        task.standardOutput = pipe; task.standardError = pipe
        try task.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        let modes = ["F0Md", "F1Md"].map { try! String(contentsOf: dir.appendingPathComponent($0)).trimmingCharacters(in: .whitespacesAndNewlines) }
        let writes = (try? String(contentsOf: dir.appendingPathComponent("writes"))) ?? ""
        return (task.terminationStatus, String(decoding: data, as: UTF8.self), writes, modes)
    }
    @Test func helperVersionAndInvalidInputNeverWritesSMC() throws {
        let version = try run(["version"])
        #expect(version.0 == 0 && version.1.contains("HELPER_VERSION:\(PrivilegedHelper.requiredFanVersion)"))
        for args in [["fan-set", "0", "-1"], ["fan-set", "0", "999999999999999"], ["fan-set", "2", "3000"], ["fan-auto", "bad"]] {
            let result = try run(args)
            #expect(result.0 != 0)
            #expect(result.2.isEmpty)
        }
    }
    @Test func failedAutoNeverReportsSuccessAndStillAttemptsOtherFans() throws {
        let result = try run(["fan-auto", "all"], environment: ["FAIL_AUTO": "F0Md"])
        #expect(result.0 != 0)
        #expect(!result.1.contains("FAN_AUTO_OK"))
        #expect(result.2.contains("F1Md:00"))
        #expect(result.3 == ["1", "0"])
        let allFailed = try run(["fan-auto", "0"], environment: ["FAIL_ALL_WRITES": "1"])
        #expect(allFailed.0 != 0 && !allFailed.1.contains("FAN_AUTO_OK"))
    }
    @Test func failedTargetWriteRollsBackBothFansAndReturnsError() throws {
        let result = try run(["fan-set", "all", "3000"], environment: ["FAIL_TARGET": "F1Tg"])
        #expect(result.0 != 0)
        #expect(!result.1.contains("FAN_SET_OK"))
        #expect(result.3 == ["0", "0"])
        #expect(result.1.contains("automatic control restored"))
        let failedRollback = try run(["fan-set", "0", "3000"], environment: ["FAIL_TARGET": "F0Tg", "FAIL_AUTO": "F0Md"])
        #expect(failedRollback.0 != 0)
        #expect(failedRollback.1.contains("NOT confirmed"))
    }
    @Test func supportedWritesAndAutoAreVerifiedAndUnsupportedEncodingIsRejected() throws {
        let set = try run(["fan-set", "all", "3000"])
        #expect(set.0 == 0 && set.1.contains("FAN_SET_OK"))
        #expect(set.3 == ["1", "1"])
        let auto = try run(["fan-auto", "all"])
        #expect(auto.0 == 0 && auto.1.contains("FAN_AUTO_OK"))
        #expect(auto.3 == ["0", "0"])
        let intelFpe2 = try run(["fan-set", "0", "3000"], environment: ["TARGET_TYPE": "fpe2"])
        #expect(intelFpe2.0 == 0 && intelFpe2.1.contains("FAN_SET_OK"))
        #expect(intelFpe2.2.contains("F0Tg:2ee0"))
        let unsupported = try run(["fan-set", "0", "3000"], environment: ["TARGET_TYPE": "ui8 "])
        #expect(unsupported.0 != 0)
        #expect(!unsupported.2.contains("F0Tg:"))
        #expect(unsupported.3 == ["0", "0"])
    }

    @Test func modeWriteMayBeIgnoredOrRejectedWithoutFtst() throws {
        for behavior in ["ignored", "rejected"] {
            let result = try run(["fan-set", "0", "3500"], environment: [
                "DELAY_KEY": "F0Md", "DELAY_WRITES": "2", "BEHAVIOR": behavior
            ])
            #expect(result.0 == 0)
            #expect(result.2.split(separator: "\n") == ["F0Md:01", "F0Md:01", "F0Md:01", "F0Tg:00c05a45"])
            #expect(result.3 == ["1", "0"])
        }
    }

    @Test func delayedModeReadDoesNotRequireAnotherWrite() throws {
        let result = try run(["fan-set", "all", "3500"], environment: [
            "DELAY_KEY": "F1Md", "DELAY_WRITES": "1", "BEHAVIOR": "delayed_read", "HAS_FTST": "1"
        ])
        #expect(result.0 == 0)
        #expect(result.2.split(separator: "\n") == ["Ftst:01", "F0Md:01", "F0Tg:00c05a45", "F1Md:01", "F1Tg:00c05a45"])
        #expect(result.3 == ["1", "1"])
    }

    @Test func persistentFailureDoesNotWriteTargetAndRestoresBothFans() throws {
        for (behavior, expected) in [("ignored", FanWriteFailure.modeIgnored), ("rejected", .modeWrite)] {
            let result = try run(["fan-set", "all", "3500"], environment: [
                "DELAY_KEY": "F1Md", "DELAY_WRITES": "999", "BEHAVIOR": behavior
            ])
            #expect(result.0 == 4)
            #expect(result.2.contains("F0Tg:00c05a45"))
            #expect(result.2.split(separator: "\n").filter { $0 == "F1Md:01" }.count == 8)
            #expect(!result.2.contains("F1Tg:"))
            #expect(result.3 == ["0", "0"])
            #expect(result.1.contains("automatic control restored"))
            let decoded = SMCFanHardware.setResult((result.1, false), fan: 1)
            guard case .failure(let reason) = decoded else { Issue.record("Unexpected success"); return }
            #expect(reason == expected)
        }
    }
    @Test func failedReadMustNotUseIntelFallbackOnFloatFans() throws {
        for persistent in [false, true] {
            let result = try run(["fan-set", "0", "3500"], environment: [
                "DELAY_KEY": "F0Md", "DELAY_WRITES": "999", "BEHAVIOR": "unreadable",
                "KEEP_UNREADABLE": persistent ? "1" : "0"
            ])
            #expect(result.0 == 4)
            #expect(result.1.contains("FAN_SET_ERROR 0 mode_read"))
            #expect(result.1.contains(persistent ? "NOT confirmed" : "automatic control restored"))
            #expect(result.2.split(separator: "\n") == ["F0Md:01", "F0Md:00", "F1Md:00"])
            #expect(result.3 == ["0", "0"])
        }
    }
}
