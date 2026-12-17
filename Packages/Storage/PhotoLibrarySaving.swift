import Foundation

public enum SavedFileType: String, Sendable, Equatable {
    case heic
    case jpeg
}

public enum PhotoLibraryAuthorization: Sendable, Equatable {
    case notDetermined
    case authorized
    case denied
}

public enum PhotoLibrarySaveError: Error, Sendable, Equatable {
    case notAuthorized
    case failed(String)
}

/// Speichert fertige Bilder in der Fotomediathek (D5). Nur Recht „Hinzufügen“.
public protocol PhotoLibrarySaving: Sendable {
    func authorization() async -> PhotoLibraryAuthorization
    func requestAuthorization() async -> PhotoLibraryAuthorization
    func save(_ data: Data, as fileType: SavedFileType) async throws
}

/// Attrappe: merkt sich gespeicherte Bilder.
public actor FakePhotoLibrary: PhotoLibrarySaving {
    public private(set) var saved: [(data: Data, fileType: SavedFileType)] = []
    public var authorizationState: PhotoLibraryAuthorization
    public var failure: PhotoLibrarySaveError?

    public init(
        authorization: PhotoLibraryAuthorization = .authorized,
        failure: PhotoLibrarySaveError? = nil
    ) {
        self.authorizationState = authorization
        self.failure = failure
    }

    public func authorization() async -> PhotoLibraryAuthorization { authorizationState }

    public func requestAuthorization() async -> PhotoLibraryAuthorization {
        if authorizationState == .notDetermined { authorizationState = .authorized }
        return authorizationState
    }

    public func save(_ data: Data, as fileType: SavedFileType) async throws {
        guard authorizationState == .authorized else { throw PhotoLibrarySaveError.notAuthorized }
        if let failure { throw failure }
        saved.append((data, fileType))
    }
}
