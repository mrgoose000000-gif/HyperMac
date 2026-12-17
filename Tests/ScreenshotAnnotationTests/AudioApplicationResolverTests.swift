import Darwin
import Testing
@testable import HyperMac

struct AudioApplicationResolverTests {
    private func resolve(_ pid: pid_t, regularApps: Set<pid_t>, parents: [pid_t: pid_t], responsible: [pid_t: pid_t] = [:]) -> pid_t? {
        AudioApplicationResolver.owningApplicationPID(
            for: pid,
            isRegularApplication: { regularApps.contains($0) },
            parentPID: { parents[$0] ?? 1 },
            responsiblePID: { responsible[$0] ?? 0 }
        )
    }

    @Test func safariGPUOwnedByLaunchdResolvesToSafari() {
        #expect(resolve(200, regularApps: [100], parents: [200: 1], responsible: [200: 100]) == 100)
    }

    @Test func webKitHostsKeepSeparateOwners() {
        let apps: Set<pid_t> = [100, 300]
        let responsibility: [pid_t: pid_t] = [200: 100, 400: 300]
        #expect(resolve(200, regularApps: apps, parents: [:], responsible: responsibility) == 100)
        #expect(resolve(400, regularApps: apps, parents: [:], responsible: responsibility) == 300)
        // An unknown WebKit helper must not be assigned to Safari by name.
        #expect(resolve(500, regularApps: apps, parents: [:], responsible: responsibility) == nil)
    }

    @Test func browserChildProcessesStillResolveWithoutResponsibilityAPI() {
        #expect(resolve(220, regularApps: [100], parents: [220: 210, 210: 100]) == 100)
    }

    @Test func mainApplicationKeepsItsIdentityInsteadOfItsLauncher() {
        #expect(resolve(100, regularApps: [100, 900], parents: [100: 900], responsible: [100: 900]) == 100)
    }

    @Test func actualHostTakesPriorityOverDifferentParentApplication() {
        #expect(resolve(200, regularApps: [100, 900], parents: [200: 900], responsible: [200: 100]) == 100)
    }

    @Test func exitedResponsibleProcessFallsBackToValidParent() {
        #expect(resolve(200, regularApps: [100], parents: [200: 100], responsible: [200: 300]) == 100)
    }

    @Test func invalidAndCyclicProcessTreesAreBounded() {
        #expect(resolve(0, regularApps: [], parents: [:]) == nil)
        #expect(resolve(1, regularApps: [], parents: [:]) == nil)
        #expect(resolve(200, regularApps: [], parents: [200: 210, 210: 200], responsible: [200: 200]) == nil)
    }
}
