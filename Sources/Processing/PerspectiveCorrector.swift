import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

/// 四隅の座標をもとにレシートを切り出し、台形歪みを補正する。
enum PerspectiveCorrector {

    /// 描画用の共有コンテキスト(生成コストが高いので使い回す)
    static let context = CIContext(options: [.useSoftwareRenderer: false])

    struct Options {
        /// 書類向けのコントラスト強調(CIDocumentEnhancer)を適用するか
        var enhance: Bool = false
        /// 時計回りの 90° 回転回数(0...3)
        var rotationQuarterTurns: Int = 0
    }

    /// - Parameters:
    ///   - image: 撮影画像(EXIF の向きを適用済み)
    ///   - quad: 左上原点・正規化座標の四隅
    static func correct(image: CIImage, quad: Quad, options: Options = Options()) -> UIImage? {
        let source = normalizedOrigin(image)
        let size = source.extent.size

        // Core Image は左下原点なので y を反転してピクセル座標へ
        func ciPoint(_ p: CGPoint) -> CGPoint {
            CGPoint(x: p.x * size.width, y: (1 - p.y) * size.height)
        }

        let correction = CIFilter.perspectiveCorrection()
        correction.inputImage = source
        correction.topLeft = ciPoint(quad.topLeft)
        correction.topRight = ciPoint(quad.topRight)
        correction.bottomRight = ciPoint(quad.bottomRight)
        correction.bottomLeft = ciPoint(quad.bottomLeft)
        correction.crop = true

        guard var output = correction.outputImage else { return nil }

        if options.enhance {
            let enhancer = CIFilter.documentEnhancer()
            enhancer.inputImage = output
            enhancer.amount = 1.0
            if let enhanced = enhancer.outputImage {
                output = enhanced
            }
        }

        switch options.rotationQuarterTurns % 4 {
        case 1: output = output.oriented(.right)
        case 2: output = output.oriented(.down)
        case 3: output = output.oriented(.left)
        default: break
        }

        return render(output)
    }

    /// 手動調整画面などの表示用に、長辺が maxDimension 以下になるよう縮小して UIImage 化する
    static func previewImage(from image: CIImage, maxDimension: CGFloat = 1600) -> UIImage? {
        let source = normalizedOrigin(image)
        let longest = max(source.extent.width, source.extent.height)
        let scale = longest > maxDimension ? maxDimension / longest : 1
        let scaled = scale < 1
            ? source.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            : source
        return render(scaled)
    }

    /// extent の原点を (0, 0) に揃える
    private static func normalizedOrigin(_ image: CIImage) -> CIImage {
        let origin = image.extent.origin
        if origin == .zero { return image }
        return image.transformed(by: CGAffineTransform(translationX: -origin.x, y: -origin.y))
    }

    private static func render(_ image: CIImage) -> UIImage? {
        let extent = image.extent.integral
        guard !extent.isEmpty, !extent.isInfinite,
              let cgImage = context.createCGImage(image, from: extent) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
}
