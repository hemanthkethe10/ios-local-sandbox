import Foundation

@MainActor
final class GoldNewsService: ObservableObject {
    @Published private(set) var items: [GoldNewsItem] = []
    @Published private(set) var isLoading = false
    @Published private(set) var lastError: String?
    @Published private(set) var lastRefreshedAt: Date?

    private let session: URLSession
    private let feedURL = URL(
        string: "https://news.google.com/rss/search?q=gold%20price%20India%20OR%20IBJA&hl=en-IN&gl=IN&ceid=IN:en"
    )!

    init(session: URLSession = .shared) {
        self.session = session
    }

    func refresh(force: Bool = false) async {
        if isLoading { return }
        if !force, let lastRefreshedAt, Date().timeIntervalSince(lastRefreshedAt) < 15 * 60, !items.isEmpty {
            return
        }

        isLoading = true
        lastError = nil
        defer { isLoading = false }

        do {
            let (data, response) = try await session.data(from: feedURL)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw URLError(.badServerResponse)
            }
            let parsed = GoldNewsRSSParser.parse(data: data)
            items = Array(parsed.prefix(8))
            lastRefreshedAt = .now
            if items.isEmpty {
                lastError = "No gold news items found right now."
            }
        } catch {
            lastError = error.localizedDescription
        }
    }
}

enum GoldNewsRSSParser {
    static func parse(data: Data) -> [GoldNewsItem] {
        let parser = Parser()
        let xml = XMLParser(data: data)
        xml.delegate = parser
        xml.parse()
        return parser.items
    }

    private final class Parser: NSObject, XMLParserDelegate {
        private(set) var items: [GoldNewsItem] = []
        private var currentElement = ""
        private var title = ""
        private var link = ""
        private var pubDate = ""
        private var source = ""
        private var inItem = false

        private let dateFormatter: DateFormatter = {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
            return f
        }()

        func parser(
            _ parser: XMLParser,
            didStartElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?,
            attributes attributeDict: [String: String] = [:]
        ) {
            currentElement = elementName
            if elementName == "item" {
                inItem = true
                title = ""
                link = ""
                pubDate = ""
                source = ""
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            guard inItem else { return }
            switch currentElement {
            case "title": title += string
            case "link": link += string
            case "pubDate": pubDate += string
            case "source": source += string
            default: break
            }
        }

        func parser(
            _ parser: XMLParser,
            didEndElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?
        ) {
            guard elementName == "item", inItem else {
                currentElement = ""
                return
            }
            inItem = false
            currentElement = ""

            let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanLink = link.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanTitle.isEmpty, let url = URL(string: cleanLink) else { return }

            let (displayTitle, inferredSource) = splitTitleAndSource(cleanTitle)
            let published = dateFormatter.date(from: pubDate.trimmingCharacters(in: .whitespacesAndNewlines))
            let sourceName = source.trimmingCharacters(in: .whitespacesAndNewlines)
            items.append(
                GoldNewsItem(
                    id: cleanLink,
                    title: displayTitle,
                    source: sourceName.isEmpty ? inferredSource : sourceName,
                    publishedAt: published,
                    url: url
                )
            )
        }

        private func splitTitleAndSource(_ raw: String) -> (String, String) {
            if let range = raw.range(of: " - ", options: .backwards) {
                let titlePart = String(raw[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                let sourcePart = String(raw[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !titlePart.isEmpty, !sourcePart.isEmpty {
                    return (titlePart, sourcePart)
                }
            }
            return (raw, "News")
        }
    }
}
