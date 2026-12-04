import Foundation

private enum AppLogStore {
    static let queue = DispatchQueue(label: "com.opensource.hypermac.logger", qos: .utility)
    static let logURL = URL(fileURLWithPath: "/tmp/displaycontrol.log")
    static let maxFileBytes: UInt64 = 2 * 1024 * 1024       // Rotate when log exceeds 2 MB
    static let keepTailBytes: UInt64 = 512 * 1024           // Keep most recent 512 KB after rotation

    static func append(_ line: String) {
        guard let data = line.data(using: .utf8) else { return }
        queue.async {
            if let handle = try? FileHandle(forWritingTo: logURL) {
                defer { try? handle.close() }
                let endOffset = (try? handle.seekToEnd()) ?? 0
                if endOffset + UInt64(data.count) > maxFileBytes {
                    rotateKeepingTail(appending: data)
                    return
                }
                try? handle.write(contentsOf: data)
            } else {
                try? data.write(to: logURL, options: .atomic)
            }
        }
    }

    private static func rotateKeepingTail(appending newData: Data) {
        var tail = Data()
        if let reader = try? FileHandle(forReadingFrom: logURL) {
            defer { try? reader.close() }
            let total = (try? reader.seekToEnd()) ?? 0
            let start = total > keepTailBytes ? total - keepTailBytes : 0
            try? reader.seek(toOffset: start)
            if let chunk = try? reader.readToEnd() {
                // Trim partial first line for clean UTF-8 boundary
                if let nl = chunk.firstIndex(of: 0x0A), nl + 1 < chunk.endIndex {
                    tail = Data(chunk[(nl + 1)...])
                } else {
                    tail = chunk
                }
            }
        }
        tail.append(newData)
        try? tail.write(to: logURL, options: .atomic)
    }
}

public func appLog(_ message: String) {
    let line = "[\(Date())] \(message)\n"
    #if DEBUG
    print(line, terminator: "")
    #endif
    AppLogStore.append(line)
}
