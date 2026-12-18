#if canImport(ImageIO)
import Foundation
import ImageIO
import UniformTypeIdentifiers

public extension SavedFileType {
    init(imageData: Data) throws {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              CGImageSourceGetStatus(source) == .statusComplete,
              let type = CGImageSourceGetType(source) as String? else {
            throw PhotoLibrarySaveError.failed("Invalid image")
        }
        switch type {
        case UTType.heic.identifier: self = .heic
        case UTType.jpeg.identifier: self = .jpeg
        default: throw PhotoLibrarySaveError.failed("Unsupported format")
        }
    }

    var identifier: String {
        self == .heic ? UTType.heic.identifier : UTType.jpeg.identifier
    }
}

public extension PhotoLibrarySaving {
    /// Call only after an explicit save action. Detect the actual encoder fallback.
    func saveExport(_ data: Data) async throws {
        try Task.checkCancellation()
        let type = try SavedFileType(imageData: data)
        var permission = await authorization()
        if permission == .notDetermined {
            try Task.checkCancellation()
            permission = await requestAuthorization()
        }
        guard permission == .authorized else { throw PhotoLibrarySaveError.notAuthorized }
        try Task.checkCancellation()
        try await save(data, as: type)
    }
}

#if os(iOS)
import Photos

public struct SystemPhotoLibrary: PhotoLibrarySaving {
    public init() {}

    private func map(_ status: PHAuthorizationStatus) -> PhotoLibraryAuthorization {
        switch status {
        case .authorized, .limited: return .authorized
        case .notDetermined: return .notDetermined
        default: return .denied
        }
    }

    public func authorization() async -> PhotoLibraryAuthorization {
        map(PHPhotoLibrary.authorizationStatus(for: .addOnly))
    }

    public func requestAuthorization() async -> PhotoLibraryAuthorization {
        map(await PHPhotoLibrary.requestAuthorization(for: .addOnly))
    }

    public func save(_ data: Data, as fileType: SavedFileType) async throws {
        guard await authorization() == .authorized else { throw PhotoLibrarySaveError.notAuthorized }
        guard try SavedFileType(imageData: data) == fileType else {
            throw PhotoLibrarySaveError.failed("Mismatched format")
        }
        try Task.checkCancellation()
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let options = PHAssetResourceCreationOptions()
                options.uniformTypeIdentifier = fileType.identifier
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: options)
            }
        } catch {
            throw PhotoLibrarySaveError.failed("PhotoKit")
        }
    }
}
#endif
#endif
