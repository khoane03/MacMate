import Foundation

struct GitHubRelease: Decodable, Equatable {
    let tag: String
    let url: URL

    private enum CodingKeys: String, CodingKey {
        case tag = "tag_name"
        case url = "html_url"
    }

    static func latest() async throws -> GitHubRelease {
        let endpoint = URL(string: "https://api.github.com/repos/khoane03/MacMate/releases/latest")!
        var request = URLRequest(url: endpoint, timeoutInterval: 10)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(Self.self, from: data)
    }

    func isNewer(than installed: String) throws -> Bool {
        let latest = try Self.versionComponents(tag)
        let current = try Self.versionComponents(installed)
        for (left, right) in zip(latest, current) where left != right {
            return left > right
        }
        return false
    }

    private static func versionComponents(_ tag: String) throws -> [Int] {
        let version = tag.lowercased().hasPrefix("v") ? tag.dropFirst() : tag[...]
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { Int($0) }.filter { $0 >= 0 }
        guard (1...3).contains(parts.count), numbers.count == parts.count else {
            throw URLError(.cannotParseResponse)
        }
        return numbers + Array(repeating: 0, count: 3 - numbers.count)
    }
}
