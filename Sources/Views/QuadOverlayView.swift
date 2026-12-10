import SwiftUI

/// カメラプレビューの上に、検出したレシートの輪郭を描く。
/// プレビューは resizeAspectFill なので、同じ拡大・中央寄せで座標を合わせる。
struct QuadOverlayView: View {
    let quad: Quad?
    let frameSize: CGSize

    var body: some View {
        GeometryReader { geo in
            if let quad, frameSize.width > 0, frameSize.height > 0 {
                let points = mapped(quad, in: geo.size)
                let path = Path { p in
                    p.move(to: points[0])
                    for pt in points.dropFirst() {
                        p.addLine(to: pt)
                    }
                    p.closeSubpath()
                }
                path.fill(Color.green.opacity(0.18))
                path.stroke(Color.green, lineWidth: 3)
                ForEach(0..<points.count, id: \.self) { index in
                    Circle()
                        .fill(Color.green)
                        .frame(width: 12, height: 12)
                        .position(points[index])
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func mapped(_ quad: Quad, in viewSize: CGSize) -> [CGPoint] {
        let scale = max(viewSize.width / frameSize.width, viewSize.height / frameSize.height)
        let drawn = CGSize(width: frameSize.width * scale, height: frameSize.height * scale)
        let offset = CGPoint(x: (viewSize.width - drawn.width) / 2,
                             y: (viewSize.height - drawn.height) / 2)
        return quad.points.map {
            CGPoint(x: offset.x + $0.x * drawn.width, y: offset.y + $0.y * drawn.height)
        }
    }
}
