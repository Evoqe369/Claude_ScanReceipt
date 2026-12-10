import CoreImage
import SwiftUI

/// 四隅をドラッグして切り出し範囲を手動調整する画面
struct CropEditorView: View {
    @Environment(\.dismiss) private var dismiss

    let source: CIImage
    @Binding var quad: Quad
    let detectedQuad: Quad?

    @State private var working: Quad
    @State private var preview: UIImage?
    @State private var activeCorner: Int?

    /// この距離(pt)以内の角だけドラッグ対象にする
    private let grabRadius: CGFloat = 60

    init(source: CIImage, quad: Binding<Quad>, detectedQuad: Quad?) {
        self.source = source
        self._quad = quad
        self.detectedQuad = detectedQuad
        _working = State(initialValue: quad.wrappedValue)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                GeometryReader { geo in
                    if let preview {
                        let rect = fitRect(imageSize: preview.size, in: geo.size)
                        let points = viewPoints(for: working, in: rect)
                        ZStack(alignment: .topLeading) {
                            Image(uiImage: preview)
                                .resizable()
                                .frame(width: rect.width, height: rect.height)
                                .position(x: rect.midX, y: rect.midY)

                            Path { p in
                                p.move(to: points[0])
                                for pt in points.dropFirst() { p.addLine(to: pt) }
                                p.closeSubpath()
                            }
                            .stroke(Color.green, lineWidth: 2)

                            ForEach(0..<points.count, id: \.self) { index in
                                Circle()
                                    .fill(.white)
                                    .overlay(Circle().stroke(Color.green, lineWidth: 3))
                                    .frame(width: 28, height: 28)
                                    .scaleEffect(activeCorner == index ? 1.3 : 1.0)
                                    .position(points[index])
                            }
                        }
                        .frame(width: geo.size.width, height: geo.size.height)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { value in
                                    handleDrag(at: value.location, in: rect)
                                }
                                .onEnded { _ in
                                    activeCorner = nil
                                }
                        )
                    } else {
                        ProgressView()
                            .frame(width: geo.size.width, height: geo.size.height)
                    }
                }
                .background(Color.black)

                Text("白い丸をドラッグして、レシートの四隅に合わせてください")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                HStack(spacing: 12) {
                    Button("検出結果に戻す") {
                        if let detectedQuad { working = detectedQuad }
                    }
                    .buttonStyle(.bordered)
                    .disabled(detectedQuad == nil)

                    Button("画像全体") {
                        working = .full
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.bottom)
            }
            .navigationTitle("四隅を調整")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("適用") {
                        quad = working
                        dismiss()
                    }
                }
            }
        }
        .task {
            let image = await Task.detached(priority: .userInitiated) {
                PerspectiveCorrector.previewImage(from: source)
            }.value
            preview = image
        }
    }

    // MARK: - 座標変換

    /// 画像をアスペクト比を保ったまま領域内に収めたときの矩形
    private func fitRect(imageSize: CGSize, in container: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let scale = min(container.width / imageSize.width, container.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        let origin = CGPoint(x: (container.width - size.width) / 2, y: (container.height - size.height) / 2)
        return CGRect(origin: origin, size: size)
    }

    private func viewPoints(for quad: Quad, in rect: CGRect) -> [CGPoint] {
        quad.scaled(to: rect.size).map { CGPoint(x: $0.x + rect.minX, y: $0.y + rect.minY) }
    }

    private func handleDrag(at location: CGPoint, in rect: CGRect) {
        guard rect.width > 0, rect.height > 0 else { return }

        if activeCorner == nil {
            let points = viewPoints(for: working, in: rect)
            let nearest = points.enumerated()
                .map { (index: $0.offset, distance: hypot($0.element.x - location.x, $0.element.y - location.y)) }
                .min { $0.distance < $1.distance }
            guard let nearest, nearest.distance <= grabRadius else { return }
            activeCorner = nearest.index
        }

        guard let index = activeCorner else { return }
        let normalized = CGPoint(
            x: min(max((location.x - rect.minX) / rect.width, 0), 1),
            y: min(max((location.y - rect.minY) / rect.height, 0), 1)
        )
        switch index {
        case 0: working.topLeft = normalized
        case 1: working.topRight = normalized
        case 2: working.bottomRight = normalized
        default: working.bottomLeft = normalized
        }
    }
}
