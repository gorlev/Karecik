import Foundation

public enum UploadError: Error, Equatable, LocalizedError {
    case off, incomplete, insecure, badResponse
    case server(Int, String)

    public var errorDescription: String? {
        switch self {
        case .off: String(localized: "Upload is off. Turn it on in Settings.")
        case .incomplete: String(localized: "Upload settings are incomplete.")
        case .insecure: String(localized: "Upload addresses must start with https://.")
        case .badResponse: String(localized: "The server did not send back a link.")
        case let .server(code, message): String(localized: "The server answered \(code). \(message)")
        }
    }
}

public enum Upload {
    /// Only https with a host is ever contacted.
    public static func secureURL(_ text: String) throws -> URL {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw UploadError.incomplete }
        guard let url = URL(string: text), url.scheme?.lowercased() == "https", url.host()?.isEmpty == false else {
            throw UploadError.insecure
        }
        return url
    }

    /// A short random name, so links cannot be guessed from a date.
    public static func randomName(ext: String) -> String {
        let letters = "abcdefghijkmnpqrstuvwxyz23456789"
        var generator = SystemRandomNumberGenerator()
        return String((0..<14).map { _ in letters.randomElement(using: &generator)! }) + "." + ext
    }

    public static func contentType(ext: String) -> String {
        switch ext.lowercased() {
        case "png": "image/png"
        case "jpg", "jpeg": "image/jpeg"
        case "heic": "image/heic"
        case "gif": "image/gif"
        case "mp4": "video/mp4"
        default: "application/octet-stream"
        }
    }
}

/// An S3-compatible bucket owned by the user, addressed path style.
public struct S3Target: Sendable {
    /// Empty means Amazon S3 itself.
    public var endpoint: String
    public var region: String
    public var bucket: String
    public var accessKey: String
    public var secretKey: String
    /// Where the bucket is publicly readable, for the link. Empty links to the object itself.
    public var publicBaseURL: String

    public init(endpoint: String, region: String, bucket: String, accessKey: String, secretKey: String, publicBaseURL: String = "") {
        self.endpoint = endpoint
        self.region = region
        self.bucket = bucket
        self.accessKey = accessKey
        self.secretKey = secretKey
        self.publicBaseURL = publicBaseURL
    }

    /// The signed PUT and the link to share.
    public func put(_ data: Data, key: String, contentType: String, date: Date = Date()) throws -> (request: URLRequest, link: URL) {
        let bucket = bucket.trimmingCharacters(in: .whitespaces)
        guard !bucket.isEmpty, !accessKey.isEmpty, !secretKey.isEmpty else { throw UploadError.incomplete }
        var region = region.trimmingCharacters(in: .whitespaces)
        var endpoint = endpoint.trimmingCharacters(in: .whitespaces)
        if region.isEmpty || (region == "auto" && endpoint.isEmpty) { region = "us-east-1" }
        if endpoint.isEmpty { endpoint = "https://s3.\(region).amazonaws.com" }
        if !endpoint.contains("://") { endpoint = "https://" + endpoint }
        while endpoint.hasSuffix("/") { endpoint.removeLast() }
        _ = try Upload.secureURL(endpoint)

        let path = SigV4.encode(bucket) + "/" + SigV4.encode(key, keepingSlash: true)
        guard let url = URL(string: "\(endpoint)/\(path)") else { throw UploadError.incomplete }
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.httpBody = data
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        let signer = SigV4(accessKey: accessKey, secretKey: secretKey, region: region)
        return (signer.signed(request, body: data, date: date), try link(for: url, key: key))
    }

    private func link(for object: URL, key: String) throws -> URL {
        var base = publicBaseURL.trimmingCharacters(in: .whitespaces)
        guard !base.isEmpty else { return object }
        if !base.contains("://") { base = "https://" + base }
        while base.hasSuffix("/") { base.removeLast() }
        return try Upload.secureURL(base + "/" + SigV4.encode(key, keepingSlash: true))
    }
}

/// A plain multipart POST to the user's own server.
public struct CustomTarget: Sendable {
    public var url: String
    public var token: String

    public init(url: String, token: String = "") {
        self.url = url
        self.token = token
    }

    public func post(_ data: Data, filename: String, contentType: String,
                     boundary: String = "karecik-\(UUID().uuidString)") throws -> URLRequest {
        var request = URLRequest(url: try Upload.secureURL(url))
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        if !token.isEmpty { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let safe = filename.filter { !"\"\r\n".contains($0) }
        var body = Data()
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(safe)\"\r\n".utf8))
        body.append(Data("Content-Type: \(contentType)\r\n\r\n".utf8))
        body.append(data)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        request.httpBody = body
        return request
    }

    /// The link from JSON `url` or `link`, or from a body that is nothing but the link.
    public static func link(from body: Data) throws -> URL {
        let text: String?
        if let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any] {
            text = (object["url"] ?? object["link"]) as? String
        } else {
            text = String(data: body, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let text, !text.isEmpty, !text.contains(where: \.isWhitespace), let url = URL(string: text),
              ["https", "http"].contains(url.scheme?.lowercased() ?? ""), url.host()?.isEmpty == false
        else { throw UploadError.badResponse }
        return url
    }
}
