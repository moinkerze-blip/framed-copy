import CameraKit
import Foundation

/// Rating from a local image aesthetics model. Generic scene geometry is still
/// evaluated separately, so a high rating cannot justify cutting the subject.
public struct ShotRating: Sendable, Equatable {
    public var score: Double
    public var isUtility: Bool

    public init(score: Double, isUtility: Bool) {
        self.score = score
        self.isUtility = isUtility
    }
}

public enum ShotRanking {
    /// A model result can replace the primary candidate only when it has a clear
    /// advantage. Missing or invalid ratings always keep the primary candidate.
    public static func preferredIndex(ratings: [ShotRating], minimumGain: Double = 0.12) -> Int {
        guard let first = ratings.first, first.score.isFinite, (-1...1).contains(first.score) else { return 0 }
        var best = 0
        for index in ratings.indices.dropFirst() {
            let rating = ratings[index]
            guard rating.score.isFinite, (-1...1).contains(rating.score), !rating.isUtility else { continue }
            let gain = rating.score - ratings[best].score
            if (ratings[best].isUtility && gain >= 0) || gain >= minimumGain { best = index }
        }
        return best
    }
}
