import Darwin

/// Resolves audio helpers to their actual host without assuming all WebKit
/// processes belong to Safari (other apps embed WebKit too).
enum AudioApplicationResolver {
    private typealias ResponsiblePIDFunction = @convention(c) (pid_t) -> pid_t

    // libSystem's responsibility lookup is not public API. Resolve it once at
    // runtime and retain parent-tree discovery if it is unavailable on a system.
    private static let responsiblePIDFunction: ResponsiblePIDFunction? = {
        guard let library = dlopen("/usr/lib/libSystem.B.dylib", RTLD_LAZY),
              let symbol = dlsym(library, "responsibility_get_pid_responsible_for_pid") else {
            return nil
        }
        return unsafeBitCast(symbol, to: ResponsiblePIDFunction.self)
    }()

    static func systemResponsiblePID(_ pid: pid_t) -> pid_t {
        guard pid > 1 else { return 0 }
        return responsiblePIDFunction?(pid) ?? 0
    }

    static func owningApplicationPID(
        for pid: pid_t,
        isRegularApplication: (pid_t) -> Bool,
        parentPID: (pid_t) -> pid_t,
        responsiblePID: (pid_t) -> pid_t
    ) -> pid_t? {
        guard pid > 1 else { return nil }
        if isRegularApplication(pid) { return pid }

        func regularAncestor(of start: pid_t) -> pid_t? {
            var current = start
            var visited = Set<pid_t>()
            for _ in 0..<5 {
                guard current > 1, visited.insert(current).inserted else { return nil }
                if isRegularApplication(current) { return current }
                current = parentPID(current)
            }
            return nil
        }

        let responsible = responsiblePID(pid)
        if responsible > 1, responsible != pid,
           let appPID = regularAncestor(of: responsible) {
            return appPID
        }
        return regularAncestor(of: pid)
    }
}
