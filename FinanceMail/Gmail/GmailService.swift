import Foundation

struct GmailMessageSummary: Identifiable, Hashable {
    let id: String
    let threadId: String
}

struct GmailMessageDetail {
    let id: String
    let subject: String
    let snippet: String
    let from: String
    let internalDate: Date
    let plainBody: String
}

actor GmailService {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    /// Paginates through Gmail results for the configured lookback window.
    func listSpendMessages(
        accessToken: String,
        maxResults: Int = AppConfig.gmailMaxMessages
    ) async throws -> [GmailMessageSummary] {
        try await listMessages(query: AppConfig.gmailSpendQuery, accessToken: accessToken, maxResults: maxResults)
    }

    /// Credit-card bill / due reminder mails (separate from spend alerts).
    func listBillMessages(
        accessToken: String,
        maxResults: Int = AppConfig.gmailMaxBillMessages
    ) async throws -> [GmailMessageSummary] {
        try await listMessages(query: AppConfig.gmailBillQuery, accessToken: accessToken, maxResults: maxResults)
    }

    private func listMessages(
        query: String,
        accessToken: String,
        maxResults: Int
    ) async throws -> [GmailMessageSummary] {
        var collected: [GmailMessageSummary] = []
        var pageToken: String?
        let pageSize = min(100, maxResults)

        repeat {
            var components = URLComponents(string: "https://gmail.googleapis.com/gmail/v1/users/me/messages")!
            var items = [
                URLQueryItem(name: "q", value: query),
                URLQueryItem(name: "maxResults", value: String(pageSize))
            ]
            if let pageToken {
                items.append(URLQueryItem(name: "pageToken", value: pageToken))
            }
            components.queryItems = items

            let data = try await authorizedGET(components.url!, accessToken: accessToken)
            let decoded = try JSONDecoder().decode(MessageListResponse.self, from: data)
            let page = (decoded.messages ?? []).map {
                GmailMessageSummary(id: $0.id, threadId: $0.threadId)
            }
            collected.append(contentsOf: page)
            pageToken = decoded.nextPageToken

            if collected.count >= maxResults {
                break
            }
        } while pageToken != nil

        if collected.count > maxResults {
            return Array(collected.prefix(maxResults))
        }
        return collected
    }

    func fetchMessage(id: String, accessToken: String) async throws -> GmailMessageDetail {
        var components = URLComponents(string: "https://gmail.googleapis.com/gmail/v1/users/me/messages/\(id)")!
        components.queryItems = [URLQueryItem(name: "format", value: "full")]
        let data = try await authorizedGET(components.url!, accessToken: accessToken)
        let decoded = try JSONDecoder().decode(MessageDetailResponse.self, from: data)

        let headers = decoded.payload?.headers ?? []
        let subject = headers.first(where: { $0.name.lowercased() == "subject" })?.value ?? "(no subject)"
        let from = headers.first(where: { $0.name.lowercased() == "from" })?.value ?? ""
        let millis = Double(decoded.internalDate ?? "0") ?? 0
        let date = Date(timeIntervalSince1970: millis / 1000.0)
        let body = Self.extractBodyText(from: decoded.payload)

        return GmailMessageDetail(
            id: decoded.id,
            subject: subject,
            snippet: decoded.snippet ?? "",
            from: from,
            internalDate: date,
            plainBody: body
        )
    }

    private func authorizedGET(_ url: URL, accessToken: String) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GmailError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw GmailError.httpStatus(http.statusCode, body)
        }
        return data
    }

    /// Collects text/plain and SwiftSoup-cleaned text/html.
    private static func extractBodyText(from payload: MessagePart?) -> String {
        var plainParts: [String] = []
        var htmlParts: [String] = []
        collectBodies(from: payload, plainParts: &plainParts, htmlParts: &htmlParts)

        let plain = plainParts
            .map { EmailContentCleaner.clean($0) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")

        if plain.count >= 40 {
            return plain
        }

        let html = htmlParts
            .map { EmailContentCleaner.clean($0) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")

        if !html.isEmpty {
            return [plain, html].filter { !$0.isEmpty }.joined(separator: "\n")
        }
        return plain
    }

    private static func collectBodies(
        from payload: MessagePart?,
        plainParts: inout [String],
        htmlParts: inout [String]
    ) {
        guard let payload else { return }
        let mime = (payload.mimeType ?? "").lowercased()

        if let data = payload.body?.data, !data.isEmpty {
            let decoded = decodeBase64URL(data)
            if mime.contains("text/plain") {
                plainParts.append(decoded)
            } else if mime.contains("text/html") {
                htmlParts.append(decoded)
            } else if payload.parts == nil {
                plainParts.append(decoded)
            }
        }

        for part in payload.parts ?? [] {
            collectBodies(from: part, plainParts: &plainParts, htmlParts: &htmlParts)
        }
    }

    private static func decodeBase64URL(_ value: String) -> String {
        var base64 = value
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while base64.count % 4 != 0 { base64.append("=") }
        guard let data = Data(base64Encoded: base64) else { return "" }
        return String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .isoLatin1)
            ?? ""
    }
}

enum GmailError: LocalizedError {
    case invalidResponse
    case httpStatus(Int, String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Invalid response from Gmail."
        case let .httpStatus(code, body):
            return "Gmail API error (\(code)): \(body)"
        }
    }
}

private struct MessageListResponse: Decodable {
    struct MessageRef: Decodable {
        let id: String
        let threadId: String
    }
    let messages: [MessageRef]?
    let nextPageToken: String?
}

private struct MessageDetailResponse: Decodable {
    let id: String
    let snippet: String?
    let internalDate: String?
    let payload: MessagePart?
}

private struct MessagePart: Decodable {
    let mimeType: String?
    let body: MessageBody?
    let parts: [MessagePart]?
    let headers: [MessageHeader]?
}

private struct MessageBody: Decodable {
    let data: String?
}

private struct MessageHeader: Decodable {
    let name: String
    let value: String
}
