import Foundation
import KarecikKit

/// The only place in Karecik that talks to a network. tools/check-network.sh keeps it that way.
enum UploadConnection {
    static func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request, delegate: SecureRedirects())
        guard let status = (response as? HTTPURLResponse)?.statusCode else { throw UploadError.badResponse }
        guard (200..<300).contains(status) else {
            throw UploadError.server(status, String(decoding: data.prefix(200), as: UTF8.self))
        }
        return data
    }
}

private final class SecureRedirects: NSObject, URLSessionTaskDelegate {
    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                                newRequest request: URLRequest) async -> URLRequest? {
        request.url?.scheme == "https" ? request : nil
    }
}
