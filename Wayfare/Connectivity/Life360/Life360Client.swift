import Foundation

struct Life360Client {
    static let baseURL = URL(string: "https://api-cloudfront.life360.com")!

    let token: String
    private let session: URLSession

    init(token: String, session: URLSession = .shared) {
        self.token = token
        self.session = session
    }

    private func request(_ path: String) -> URLRequest {
        var req = URLRequest(url: Self.baseURL.appendingPathComponent(path))
        req.httpMethod = "GET"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("LIFE360_AUTH_TOKEN=\(token)", forHTTPHeaderField: "Cookie")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("Life360/24.3.0 (iPhone; iOS 17.0; Scale/3.00)", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 30
        return req
    }

    func circles() async throws -> [Life360Circle] {
        let (data, resp) = try await session.data(for: request("/v4/circles"))
        try Self.check(resp, data: data)
        return try JSONDecoder().decode(Life360CirclesResponse.self, from: data).circles
    }

    func members(circleID: String) async throws -> [Life360Member] {
        let (data, resp) = try await session.data(for: request("/v4/circles/\(circleID)/members"))
        try Self.check(resp, data: data)
        return try JSONDecoder().decode(Life360MembersResponse.self, from: data).members
    }

    private static func check(_ resp: URLResponse, data: Data) throws {
        guard let http = resp as? HTTPURLResponse else { throw Life360Error.badResponse }
        if http.statusCode == 429 {
            let retry = http.value(forHTTPHeaderField: "Retry-After").flatMap(Int.init) ?? 60
            throw Life360Error.rateLimited(retryAfter: retry)
        }
        guard (200..<300).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw Life360Error.http(status: http.statusCode, body: body)
        }
    }
}

enum Life360Error: Error, LocalizedError {
    case badResponse
    case http(status: Int, body: String)
    case rateLimited(retryAfter: Int)

    var errorDescription: String? {
        switch self {
        case .badResponse: return "Bad HTTP response"
        case .http(let s, let b): return "HTTP \(s): \(b.prefix(200))"
        case .rateLimited(let r): return "Rate limited — retry after \(r)s"
        }
    }
}
