import Foundation
import Testing
@testable import KarecikKit

/// The examples AWS publishes for S3 "Authorization header" signing, with their documented
/// example credentials.
private let signer = SigV4(accessKey: "AKIAIOSFODNN7EXAMPLE", secretKey: "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY",
                           region: "us-east-1")
private let day = Date(timeIntervalSince1970: 1_369_353_600) // 2013-05-24T00:00:00Z

private func signature(_ method: String, _ url: String, headers: [String: String] = [:], body: String = "") -> String {
    var request = URLRequest(url: URL(string: url)!)
    request.httpMethod = method
    for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
    let signed = signer.signed(request, body: Data(body.utf8), date: day)
    return String(signed.value(forHTTPHeaderField: "Authorization")!.suffix(64))
}

@Test func sigV4GetObject() {
    #expect(signature("GET", "https://examplebucket.s3.amazonaws.com/test.txt", headers: ["Range": "bytes=0-9"])
        == "f0e8bdb87c964420e857bd35b5d6ed310bd44f0170aba48dd91039c6036bdb41")
}

@Test func sigV4PutObject() {
    #expect(signature("PUT", "https://examplebucket.s3.amazonaws.com/test%24file.text",
                      headers: ["Date": "Fri, 24 May 2013 00:00:00 GMT", "x-amz-storage-class": "REDUCED_REDUNDANCY"],
                      body: "Welcome to Amazon S3.")
        == "98ad721746da40c64f1a55b78f14c238d841ea1380cd77a1b5971af0ece108bd")
}

@Test func sigV4Queries() {
    #expect(signature("GET", "https://examplebucket.s3.amazonaws.com/?lifecycle")
        == "fea454ca298b7da1c68078a5d1bdbfbbe0d65c699e0f91ac7a200a0136783543")
    #expect(signature("GET", "https://examplebucket.s3.amazonaws.com/?prefix=J&max-keys=2")
        == "34b48302e7b5fa45bde8084f4b7868a86f0a534bc59db6670ed5711ef69dc6f7")
}

@Test func s3PutIsPathStyleAndLinksToThePublicBase() throws {
    let target = S3Target(endpoint: "store.example.com:9000/", region: "auto", bucket: "shots", accessKey: "a",
                          secretKey: "b", publicBaseURL: "https://cdn.example.com/p/")
    let put = try target.put(Data([1]), key: "a b.png", contentType: "image/png", date: day)
    #expect(put.request.url?.absoluteString == "https://store.example.com:9000/shots/a%20b.png")
    #expect(put.request.httpMethod == "PUT")
    #expect(put.request.value(forHTTPHeaderField: "Authorization")?.contains("/auto/s3/aws4_request") == true)
    #expect(put.link.absoluteString == "https://cdn.example.com/p/a%20b.png")
}

@Test func uploadRefusesPlainHTTP() {
    let s3 = S3Target(endpoint: "http://store.example.com", region: "auto", bucket: "b", accessKey: "a", secretKey: "s")
    #expect(throws: UploadError.insecure) { try s3.put(Data(), key: "k", contentType: "image/png") }
    #expect(throws: UploadError.insecure) {
        try CustomTarget(url: "http://example.com").post(Data(), filename: "a.png", contentType: "image/png")
    }
    #expect(throws: UploadError.incomplete) {
        try CustomTarget(url: " ").post(Data(), filename: "a.png", contentType: "image/png")
    }
}

@Test func customPostIsMultipartWithToken() throws {
    let request = try CustomTarget(url: "https://example.com/up", token: "t")
        .post(Data("PIC".utf8), filename: "a\"\r\n.png", contentType: "image/png", boundary: "XX")
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer t")
    #expect(String(data: request.httpBody!, encoding: .utf8)
        == "--XX\r\nContent-Disposition: form-data; name=\"file\"; filename=\"a.png\"\r\nContent-Type: image/png\r\n\r\nPIC\r\n--XX--\r\n")
}

@Test func customLinkFromJSONOrPlainText() throws {
    for body in [#"{"url":"https://e.com/a"}"#, #"{"link":"https://e.com/a"}"#, " https://e.com/a\n"] {
        #expect(try CustomTarget.link(from: Data(body.utf8)).absoluteString == "https://e.com/a")
    }
    for body in ["", "OK", "<html></html>", #"{"id":1}"#, "javascript:alert(1)"] {
        #expect(throws: UploadError.badResponse) { try CustomTarget.link(from: Data(body.utf8)) }
    }
}
