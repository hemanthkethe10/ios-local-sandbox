import Foundation

enum AgentDebugLog {
    static let sessionId = "7d0e55"
    private static let path = "/Users/hemanthk/Repos/ios-local-sandbox/.cursor/debug-7d0e55.log"
    private static let endpoint = URL(string: "http://127.0.0.1:7500/ingest/e57dbdc5-20a6-45c0-911f-28ee5ccd04d0")!

    static func log(
        _ message: String,
        hypothesisId: String,
        location: String,
        data: [String: Any] = [:],
        runId: String = "repro1"
    ) {
        // #region agent log
        var payload: [String: Any] = [
            "sessionId": sessionId,
            "runId": runId,
            "hypothesisId": hypothesisId,
            "location": location,
            "message": message,
            "timestamp": Int(Date().timeIntervalSince1970 * 1000)
        ]
        if !data.isEmpty {
            payload["data"] = data
        }
        guard JSONSerialization.isValidJSONObject(payload),
              let json = try? JSONSerialization.data(withJSONObject: payload),
              let line = String(data: json, encoding: .utf8) else { return }

        print("AGENT_DEBUG \(line)")

        // File write (works when process can see the Mac path).
        let url = URL(fileURLWithPath: path)
        if FileManager.default.fileExists(atPath: path),
           let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data((line + "\n").utf8))
        } else {
            FileManager.default.createFile(atPath: path, contents: Data((line + "\n").utf8))
        }

        // Also POST to debug ingest (Simulator shares host localhost).
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(sessionId, forHTTPHeaderField: "X-Debug-Session-Id")
        request.httpBody = json
        URLSession.shared.dataTask(with: request).resume()
        // #endregion
    }
}
