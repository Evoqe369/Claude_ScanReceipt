import CoreImage
import CoreVideo
import Vision

/// Vision フレームワークでレシート(紙片)の四隅を検出する。
///
/// 1. `VNDetectDocumentSegmentationRequest`(書類セグメンテーション。iOS 15 以降)を優先
/// 2. 見つからなければ `VNDetectRectanglesRequest`(矩形検出)で補う。
///    レシートは縦長なので、アスペクト比の下限を緩めている。
enum ReceiptDetector {

    /// 画像全体に対する最小面積。これより小さい検出はノイズとして捨てる
    private static let minimumAreaRatio: CGFloat = 0.03

    /// 撮影済みの静止画(向き適用済み)から検出する
    static func detect(in image: CIImage) -> Quad? {
        let handler = VNImageRequestHandler(ciImage: image, options: [:])
        return detect(using: handler)
    }

    /// プレビューの映像フレームから検出する(縦向きに回転済みのバッファを想定)
    static func detect(in pixelBuffer: CVPixelBuffer) -> Quad? {
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up, options: [:])
        return detect(using: handler)
    }

    private static func detect(using handler: VNImageRequestHandler) -> Quad? {
        if let quad = detectDocument(using: handler) {
            return quad
        }
        return detectRectangle(using: handler)
    }

    // MARK: - 書類セグメンテーション

    private static func detectDocument(using handler: VNImageRequestHandler) -> Quad? {
        let request = VNDetectDocumentSegmentationRequest()
        do {
            try handler.perform([request])
        } catch {
            return nil
        }
        guard let observation = request.results?
                .max(by: { $0.confidence < $1.confidence }) else {
            return nil
        }
        let quad = Quad(observation: observation).clamped()
        return quad.area >= minimumAreaRatio ? quad : nil
    }

    // MARK: - 矩形検出(フォールバック)

    private static func detectRectangle(using handler: VNImageRequestHandler) -> Quad? {
        let request = VNDetectRectanglesRequest()
        // レシートは細長いので 1:10 まで許容する
        request.minimumAspectRatio = 0.1
        request.maximumAspectRatio = 1.0
        request.minimumSize = 0.15
        request.maximumObservations = 8
        request.minimumConfidence = 0.5
        request.quadratureTolerance = 25
        do {
            try handler.perform([request])
        } catch {
            return nil
        }
        guard let results = request.results, !results.isEmpty else { return nil }

        // 一番大きい矩形をレシートとみなす
        let quads = results.map { Quad(observation: $0).clamped() }
        guard let largest = quads.max(by: { $0.area < $1.area }),
              largest.area >= minimumAreaRatio else {
            return nil
        }
        return largest
    }
}
