import Foundation
import Network
import UIKit

@MainActor
final class LocalClashConfigServer {
    private let queue = DispatchQueue(label: "org.pinlock.clash-config-http")
    private var listener: NWListener?
    private var shutdownTask: Task<Void, Never>?
    private var bgTask: UIBackgroundTaskIdentifier = .invalid

    deinit {
        shutdownTask?.cancel()
        listener?.cancel()
    }

    func serve(yaml: String, duration: Duration = .seconds(45)) async -> URL? {
        stop()

        bgTask = UIApplication.shared.beginBackgroundTask(withName: "PinLockClashConfig") { [weak self] in
            Task { @MainActor in
                self?.stop()
            }
        }

        let params = NWParameters.tcp
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: .any)
        params.allowLocalEndpointReuse = true

        guard let listener = try? NWListener(using: params) else {
            stop()
            return nil
        }
        self.listener = listener

        let serverQueue = queue
        listener.newConnectionHandler = { connection in
            Self.handleConnection(connection, yaml: yaml, queue: serverQueue)
        }

        let port: UInt16? = await withCheckedContinuation { continuation in
            final class ResumeGate: @unchecked Sendable {
                var didResume = false
            }
            let gate = ResumeGate()
            listener.stateUpdateHandler = { state in
                guard !gate.didResume else { return }
                switch state {
                case .ready:
                    gate.didResume = true
                    continuation.resume(returning: listener.port?.rawValue)
                case .failed, .cancelled:
                    gate.didResume = true
                    continuation.resume(returning: nil)
                default:
                    break
                }
            }
            listener.start(queue: serverQueue)
        }

        guard let port, port > 0 else {
            stop()
            return nil
        }

        shutdownTask = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            self?.stop()
        }

        return URL(string: "http://127.0.0.1:\(port)/PinLock-ClashMi.yaml")
    }

    func stop() {
        shutdownTask?.cancel()
        shutdownTask = nil
        listener?.cancel()
        listener = nil
        if bgTask != .invalid {
            UIApplication.shared.endBackgroundTask(bgTask)
            bgTask = .invalid
        }
    }

    private nonisolated static func handleConnection(
        _ connection: NWConnection,
        yaml: String,
        queue: DispatchQueue
    ) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { data, _, _, _ in
            let requestLine = data
                .flatMap { String(data: $0, encoding: .utf8) }?
                .split(separator: "\r\n", maxSplits: 1)
                .first?
                .uppercased() ?? "GET /"
            let isHead = requestLine.hasPrefix("HEAD ")

            let body = Data(yaml.utf8)
            let headers = [
                "HTTP/1.1 200 OK",
                "Content-Type: text/yaml; charset=utf-8",
                "Content-Disposition: attachment; filename=\"PinLock-ClashMi.yaml\"",
                "Content-Length: \(body.count)",
                "Cache-Control: no-store",
                "Connection: close",
                "",
                ""
            ].joined(separator: "\r\n")

            var payload = Data(headers.utf8)
            if !isHead {
                payload.append(body)
            }

            connection.send(
                content: payload,
                contentContext: .finalMessage,
                isComplete: true,
                completion: .contentProcessed { _ in
                    connection.cancel()
                }
            )
        }
    }
}
