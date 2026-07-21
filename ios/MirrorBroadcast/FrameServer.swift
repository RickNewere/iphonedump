import Network
import Foundation
import os

/// Listens on a fixed local TCP port and accepts a single connection.
/// The Windows app reaches this port through an iproxy/usbmuxd tunnel
/// over the Lightning cable, so from this side it just looks like a
/// normal loopback-style listener.
final class FrameServer {
    static let port: UInt16 = 12777

    private var listener: NWListener?
    private var connection: NWConnection?
    private var isReady = false
    private let queue = DispatchQueue(label: "com.rickneware.iphonedump.frameserver")

    // Logs go to the device syslog; capture from the PC with idevicesyslog.exe.
    private func log(_ msg: String) {
        NSLog("IPHONEDUMP FrameServer: \(msg)")
    }

    func start() {
        guard let port = NWEndpoint.Port(rawValue: Self.port) else {
            log("invalid port")
            return
        }
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true

        do {
            let listener = try NWListener(using: params, on: port)
            listener.stateUpdateHandler = { [weak self] state in
                self?.log("listener state: \(state)")
            }
            listener.newConnectionHandler = { [weak self] newConnection in
                guard let self else { return }
                self.log("incoming connection from Windows app accepted")
                // Only one viewer at a time: drop any previous connection.
                self.connection?.cancel()
                self.connection = newConnection
                newConnection.stateUpdateHandler = { [weak self] state in
                    self?.log("connection state: \(state)")
                    if case .ready = state { self?.isReady = true }
                }
                newConnection.start(queue: self.queue)
            }
            listener.start(queue: queue)
            self.listener = listener
            log("listener started on port \(Self.port)")
        } catch {
            log("failed to create listener: \(error)")
        }
    }

    func stop() {
        connection?.cancel()
        connection = nil
        listener?.cancel()
        listener = nil
        isReady = false
    }

    /// Sends one encoded access unit as:
    /// [4-byte length][4-byte width][4-byte height][4-byte orientation][payload], big-endian.
    /// Width/height size the decode buffer across rotation; orientation is the
    /// ReplayKit CGImagePropertyOrientation, since ReplayKit keeps portrait-sized
    /// buffers and signals landscape via this value instead of swapping dimensions,
    /// so the receiver rotates the content upright itself.
    func send(_ data: Data, width: Int32, height: Int32, orientation: UInt32) {
        guard let connection, isReady else { return }
        var length = UInt32(data.count).bigEndian
        var w = UInt32(width).bigEndian
        var h = UInt32(height).bigEndian
        var o = orientation.bigEndian

        var framed = Data(bytes: &length, count: 4)
        framed.append(Data(bytes: &w, count: 4))
        framed.append(Data(bytes: &h, count: 4))
        framed.append(Data(bytes: &o, count: 4))
        framed.append(data)
        connection.send(content: framed, completion: .contentProcessed { [weak self] error in
            if let error { self?.log("send error: \(error)") }
        })
    }
}
