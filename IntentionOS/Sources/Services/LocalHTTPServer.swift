import Foundation
import Network

/// Minimal HTTP server on localhost:9999.
/// Only purpose: receive URL reports from the Chrome extension.
class LocalHTTPServer {
    static let shared = LocalHTTPServer()

    private var listener: NWListener?
    private let port: UInt16 = 9999
    private let queue = DispatchQueue(label: "com.intention-os.http-server")

    var onURLReport: ((String, String, String) -> Void)? // (url, title, event)
    var onEngage: (() -> Void)?

    private init() {}

    func start() {
        do {
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true

            listener = try NWListener(using: params, on: NWEndpoint.Port(rawValue: port)!)
            listener?.stateUpdateHandler = { state in
                if case .ready = state {
                    print("HTTP server listening on port \(self.port)")
                }
            }

            listener?.newConnectionHandler = { [weak self] connection in
                self?.handleConnection(connection)
            }

            listener?.start(queue: queue)
        } catch {
            print("Failed to start HTTP server: \(error)")
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func handleConnection(_ connection: NWConnection) {
        connection.start(queue: queue)

        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, _, error in
            if let error = error {
                connection.cancel()
                return
            }

            guard let data = data, let request = String(data: data, encoding: .utf8) else {
                connection.cancel()
                return
            }

            self?.handleRequest(request, connection: connection)
        }
    }

    private func handleRequest(_ request: String, connection: NWConnection) {
        let lines = request.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            sendResponse(connection: connection, status: 400, body: "{\"error\":\"Invalid request\"}")
            return
        }

        let parts = requestLine.components(separatedBy: " ")
        guard parts.count >= 2 else {
            sendResponse(connection: connection, status: 400, body: "{\"error\":\"Invalid request\"}")
            return
        }

        let method = parts[0]
        let path = parts[1]

        switch (method, path) {
        case ("POST", "/report-url"):
            handleReportURL(request: request, connection: connection)
        case ("GET", "/engage"):
            DispatchQueue.main.async { [weak self] in
                self?.onEngage?()
            }
            sendResponse(connection: connection, status: 200, body: "{\"ok\":true}")
        case ("GET", "/status"):
            sendResponse(connection: connection, status: 200, body: "{\"status\":\"ok\"}")
        case ("OPTIONS", _):
            sendCORSResponse(connection: connection)
        default:
            sendResponse(connection: connection, status: 404, body: "{\"error\":\"Not found\"}")
        }
    }

    private func handleReportURL(request: String, connection: NWConnection) {
        guard let bodyStart = request.range(of: "\r\n\r\n"),
              let bodyData = String(request[bodyStart.upperBound...]).data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: bodyData) as? [String: Any],
              let url = json["url"] as? String else {
            sendResponse(connection: connection, status: 400, body: "{\"error\":\"Missing url\"}")
            return
        }

        let title = json["title"] as? String ?? ""
        let event = json["event"] as? String ?? "navigation"

        DispatchQueue.main.async { [weak self] in
            self?.onURLReport?(url, title, event)
        }

        sendResponse(connection: connection, status: 200, body: "{\"ok\":true}")
    }

    private func sendResponse(connection: NWConnection, status: Int, body: String) {
        let statusText: String
        switch status {
        case 200: statusText = "OK"
        case 400: statusText = "Bad Request"
        case 404: statusText = "Not Found"
        default: statusText = "Error"
        }

        let response = "HTTP/1.1 \(status) \(statusText)\r\nContent-Type: application/json\r\nContent-Length: \(body.utf8.count)\r\nAccess-Control-Allow-Origin: *\r\nAccess-Control-Allow-Methods: GET, POST, OPTIONS\r\nAccess-Control-Allow-Headers: Content-Type\r\nConnection: close\r\n\r\n\(body)"

        connection.send(content: response.data(using: .utf8), completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private func sendCORSResponse(connection: NWConnection) {
        let response = "HTTP/1.1 204 No Content\r\nAccess-Control-Allow-Origin: *\r\nAccess-Control-Allow-Methods: GET, POST, OPTIONS\r\nAccess-Control-Allow-Headers: Content-Type\r\nConnection: close\r\n\r\n"

        connection.send(content: response.data(using: .utf8), completion: .contentProcessed { _ in
            connection.cancel()
        })
    }
}
