import Foundation

public struct BusChoice: Codable, Equatable, Identifiable {
    public let id: String
    public let provider: String
    public let line: String
    public let route: String
    public let direction: String

    public var title: String {
        [line, route, direction].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    public static func catalog() throws -> [Self] {
        guard let url = Bundle.module.url(forResource: "bus_catalog", withExtension: "tsv") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let data = try String(contentsOf: url, encoding: .utf8)
        return data.split(whereSeparator: \.isNewline).compactMap { line in
            guard !line.hasPrefix("#") else { return nil }
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard fields.count == 6 else { return nil }
            return BusChoice(id: fields[0], provider: fields[1], line: fields[3], route: fields[4], direction: fields[5])
        }
    }
}
