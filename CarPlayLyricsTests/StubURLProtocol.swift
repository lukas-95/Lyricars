import Foundation
import XCTest

/// Answers the app's Spotify and LRCLIB requests from the test, so no test uses the network.
/// The app calls `URLSession.shared`, which uses protocols registered with `URLProtocol`.
final class StubURLProtocol: URLProtocol {
    struct Response {
        var status: Int
        var body: String

        init(_ status: Int, _ body: String = "") {
            self.status = status
            self.body = body
        }
    }

    private static let hosts: Set<String> = ["accounts.spotify.com", "api.spotify.com", "lrclib.net", "api.lrcmux.dev"]
    private static let lock = NSLock()
    private static var handler: ((URLRequest) -> Response?)?
    private static var recorded: [URLRequest] = []

    /// Requests received since `install`, in order.
    static var requests: [URLRequest] {
        lock.withLock { recorded }
    }

    /// Returning `nil` from the handler fails the test, because the request was not expected.
    static func install(_ handler: @escaping (URLRequest) -> Response?) {
        lock.withLock {
            self.handler = handler
            recorded = []
        }
        URLProtocol.registerClass(StubURLProtocol.self)
    }

    static func uninstall() {
        URLProtocol.unregisterClass(StubURLProtocol.self)
        lock.withLock {
            handler = nil
            recorded = []
        }
    }

    override class func canInit(with request: URLRequest) -> Bool {
        hosts.contains(request.url?.host ?? "")
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        var received = request
        if received.httpBody == nil, let stream = received.httpBodyStream {
            received.httpBody = Self.read(stream)
        }
        let handler = Self.lock.withLock {
            Self.recorded.append(received)
            return Self.handler
        }

        guard let url = received.url,
              let stub = handler?(received),
              let response = HTTPURLResponse(
                url: url,
                statusCode: stub.status,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"]
              )
        else {
            XCTFail("Unexpected request: \(received.url?.absoluteString ?? "no URL")")
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(stub.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    /// URLSession hands a request body to protocols as a stream.
    private static func read(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1_024)
        while true {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { return data }
            data.append(buffer, count: count)
        }
    }
}

extension URLRequest {
    /// Query items of the URL, by name.
    var queryFields: [String: String] {
        Self.fields(url?.query(percentEncoded: true))
    }

    /// Fields of a form-encoded body, by name.
    var formFields: [String: String] {
        Self.fields(httpBody.map { String(decoding: $0, as: UTF8.self) })
    }

    private static func fields(_ encoded: String?) -> [String: String] {
        var components = URLComponents()
        components.percentEncodedQuery = encoded
        return (components.queryItems ?? []).reduce(into: [:]) { $0[$1.name] = $1.value }
    }
}
