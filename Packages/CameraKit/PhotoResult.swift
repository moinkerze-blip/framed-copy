import Foundation

enum PhotoResult {
    // Completion takes precedence. A successful completion cannot undo a processing failure.
    static func resolve(_ data: Data?, processingError: Error? = nil, error: Error?) -> Result<Data, Error> {
        if let error = error ?? processingError { return .failure(error) }
        guard let data, !data.isEmpty else { return .failure(CameraError.captureFailed("HEIC")) }
        return .success(data)
    }
}


/// Confined to the session queue. A delayed callback must never consume a newer reply.
struct PendingPhoto<Value> {
    private var entry: (id: Int64, value: Value)?
    init() {}
    var isEmpty: Bool { entry == nil }

    mutating func begin(id: Int64, value: Value) {
        precondition(isEmpty)
        entry = (id, value)
    }

    mutating func take(id: Int64) -> Value? {
        guard entry?.id == id else { return nil }
        return cancel()
    }

    mutating func cancel() -> Value? {
        defer { entry = nil }
        return entry?.value
    }
}
