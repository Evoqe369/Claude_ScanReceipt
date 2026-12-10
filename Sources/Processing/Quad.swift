import CoreGraphics
import Vision

/// レシートの四隅を表す四角形。
/// 座標は 0...1 に正規化し、原点は左上(UIKit / SwiftUI と同じ向き)とする。
/// Vision は左下原点なので、変換時に y を反転する。
struct Quad: Equatable {
    var topLeft: CGPoint
    var topRight: CGPoint
    var bottomRight: CGPoint
    var bottomLeft: CGPoint

    /// 画像全体
    static let full = Quad(
        topLeft: CGPoint(x: 0, y: 0),
        topRight: CGPoint(x: 1, y: 0),
        bottomRight: CGPoint(x: 1, y: 1),
        bottomLeft: CGPoint(x: 0, y: 1)
    )

    /// 検出できなかったときに手動調整の初期値として使う、少し内側の矩形
    static let defaultInset = Quad(
        topLeft: CGPoint(x: 0.15, y: 0.1),
        topRight: CGPoint(x: 0.85, y: 0.1),
        bottomRight: CGPoint(x: 0.85, y: 0.9),
        bottomLeft: CGPoint(x: 0.15, y: 0.9)
    )

    init(topLeft: CGPoint, topRight: CGPoint, bottomRight: CGPoint, bottomLeft: CGPoint) {
        self.topLeft = topLeft
        self.topRight = topRight
        self.bottomRight = bottomRight
        self.bottomLeft = bottomLeft
    }

    /// Vision の観測結果(左下原点)から生成する
    init(observation: VNRectangleObservation) {
        topLeft = Quad.flipY(observation.topLeft)
        topRight = Quad.flipY(observation.topRight)
        bottomRight = Quad.flipY(observation.bottomRight)
        bottomLeft = Quad.flipY(observation.bottomLeft)
    }

    private static func flipY(_ p: CGPoint) -> CGPoint {
        CGPoint(x: p.x, y: 1 - p.y)
    }

    /// 左上 → 右上 → 右下 → 左下 の順
    var points: [CGPoint] {
        [topLeft, topRight, bottomRight, bottomLeft]
    }

    /// 正規化座標での面積(靴ひも公式)。画像全体なら 1.0。
    var area: CGFloat {
        let p = points
        var sum: CGFloat = 0
        for i in 0..<p.count {
            let a = p[i]
            let b = p[(i + 1) % p.count]
            sum += a.x * b.y - b.x * a.y
        }
        return abs(sum) / 2
    }

    /// 指定サイズのピクセル座標へ変換した点列(左上原点)
    func scaled(to size: CGSize) -> [CGPoint] {
        points.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
    }

    /// 各点を 0...1 に収める
    func clamped() -> Quad {
        func c(_ p: CGPoint) -> CGPoint {
            CGPoint(x: min(max(p.x, 0), 1), y: min(max(p.y, 0), 1))
        }
        return Quad(topLeft: c(topLeft), topRight: c(topRight), bottomRight: c(bottomRight), bottomLeft: c(bottomLeft))
    }

    /// 2つの四角形を線形補間する(ライブ表示のぶれ軽減用)
    func interpolated(to other: Quad, amount: CGFloat) -> Quad {
        func lerp(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
            CGPoint(x: a.x + (b.x - a.x) * amount, y: a.y + (b.y - a.y) * amount)
        }
        return Quad(
            topLeft: lerp(topLeft, other.topLeft),
            topRight: lerp(topRight, other.topRight),
            bottomRight: lerp(bottomRight, other.bottomRight),
            bottomLeft: lerp(bottomLeft, other.bottomLeft)
        )
    }
}
