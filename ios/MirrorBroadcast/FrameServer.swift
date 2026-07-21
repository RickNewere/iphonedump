import Network
import Foundation

/// Listens on a fixed local TCP port and accepts a single connection.
/// The Windows app reaches this port through an iproxy/usbmuxd tunnel
/// over the Lightning cable, so from this side it just looks like a
/// normal loopback-style listener.
final class FrameServer {
    static let port: UInt16 = 12777

    private var listener: NWListener?
    private var connection: NWConnection?
    private let queue = DispatchQueue(label: "com.rickneware.iphonedump.frameserver")

    func start() {
        guard let port = NWEndpoint.Port(rawValue: Self.port) else { return }
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true

        let listener = try? NWListener(using: params, on: port)
        listener?.newConnectionHandler = { [weak self] newConnection in
            guard let self else { return }
            // Only one viewer at a time: drop any previous connection.
            self.connection?.cancel()
            self.connection = newConnection
            newConnection.start(queue: self.queue)
        }
        listener?.start(queue: queue)
        self.listener = listener
    }

    func stop() {
        connection?.cancel()
        connection = nil
        listener?.cancel()
        listener = nil
    }

    /// Sends one encoded access unit as:
    /// [4-byte length][4-byte width][4-byte height][payload], all big-endian.
    /// Width/height travel with every frame so the receiver can size its
    /// decode buffer correctly across rotation changes without guessing.
    func send(_ data: Data, width: Int32, height: Int32) {
        guard let connection else { return }
        var length = UInt32(data.count).bigEndian
        var w = UInt32(width).bigEndian
        var h = UInt32(height).bigEndian

        var framed = Data(bytes: &length, count: 4)
        framed.append(Data(bytes: &w, count: 4))
        framed.append(Data(bytes: &h, count: 4))
        framed.append(data)
        connection.send(content: framed, completion: .contentProcessed { _ in })
    }
}
