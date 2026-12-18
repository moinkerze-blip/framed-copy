import Foundation

enum PhotoResult {
    static func resolve(_ data: Data?, error: Error?) -> Result<Data, Error> {
        if let error { return .failure(error) }
        guard let data, !data.isEmpty else { return .failure(CameraError.captureFailed("HEIC")) }
        return .success(data)
    }
}
