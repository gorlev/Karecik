import CryptoKit
import Foundation

/// AWS Signature Version 4 in the Authorization header, as S3 and compatible stores expect it.
public struct SigV4: Sendable {
    public var accessKey: String
    public var secretKey: String
    public var region: String
    public var service = "s3"

    public init(accessKey: String, secretKey: String, region: String, service: String = "s3") {
        self.accessKey = accessKey
        self.secretKey = secretKey
        self.region = region
        self.service = service
    }

    public static func hex(sha256 data: Data) -> String { hex(SHA256.hash(data: data)) }

    /// The request with `x-amz-date`, `x-amz-content-sha256`, and `Authorization` added.
    /// Every header already on the request is signed, plus `host`.
    public func signed(_ request: URLRequest, body: Data, date: Date) -> URLRequest {
        var request = request
        let payload = Self.hex(sha256: body)
        request.setValue(Self.timestamp(date), forHTTPHeaderField: "x-amz-date")
        request.setValue(payload, forHTTPHeaderField: "x-amz-content-sha256")
        request.setValue(authorization(for: request, payloadHash: payload, date: date), forHTTPHeaderField: "Authorization")
        return request
    }

    /// `x-amz-date` must already be among the headers.
    func authorization(for request: URLRequest, payloadHash: String, date: Date) -> String {
        guard let url = request.url, let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return "" }
        var headers: [String: String] = [:]
        for (name, value) in request.allHTTPHeaderFields ?? [:] where name.lowercased() != "authorization" {
            headers[name.lowercased()] = value.trimmingCharacters(in: .whitespaces)
        }
        if headers["host"] == nil {
            headers["host"] = (parts.percentEncodedHost ?? "") + (parts.port.map { ":\($0)" } ?? "")
        }
        let names = headers.keys.sorted()
        let signedHeaders = names.joined(separator: ";")

        // Decode once, then encode by AWS's rules, which differ from URL's.
        let path = Self.encode(parts.percentEncodedPath.removingPercentEncoding ?? "/", keepingSlash: true)
        let query = (parts.percentEncodedQueryItems ?? [])
            .map { item in
                (Self.encode(item.name.removingPercentEncoding ?? item.name),
                 Self.encode(item.value?.removingPercentEncoding ?? ""))
            }
            .sorted { $0 < $1 }
            .map { "\($0.0)=\($0.1)" }
            .joined(separator: "&")

        let canonical = [
            request.httpMethod ?? "GET",
            path.isEmpty ? "/" : path,
            query,
            names.map { "\($0):\(headers[$0]!)\n" }.joined(),
            signedHeaders,
            payloadHash,
        ].joined(separator: "\n")

        let stamp = Self.timestamp(date)
        let day = String(stamp.prefix(8))
        let scope = "\(day)/\(region)/\(service)/aws4_request"
        let toSign = ["AWS4-HMAC-SHA256", stamp, scope, Self.hex(sha256: Data(canonical.utf8))].joined(separator: "\n")

        var key = SymmetricKey(data: Data("AWS4\(secretKey)".utf8))
        for part in [day, region, service, "aws4_request"] {
            key = SymmetricKey(data: Data(HMAC<SHA256>.authenticationCode(for: Data(part.utf8), using: key)))
        }
        let signature = Self.hex(HMAC<SHA256>.authenticationCode(for: Data(toSign.utf8), using: key))
        return "AWS4-HMAC-SHA256 Credential=\(accessKey)/\(scope), SignedHeaders=\(signedHeaders), Signature=\(signature)"
    }

    /// RFC 3986 unreserved characters stay, everything else is percent encoded.
    static func encode(_ text: String, keepingSlash: Bool = false) -> String {
        var allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        if keepingSlash { allowed.insert("/") }
        return text.addingPercentEncoding(withAllowedCharacters: allowed) ?? text
    }

    static func timestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return formatter.string(from: date)
    }

    private static func hex(_ bytes: some Sequence<UInt8>) -> String {
        bytes.map { String(format: "%02x", $0) }.joined()
    }
}
