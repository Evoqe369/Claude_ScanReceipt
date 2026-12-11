import Photos
import UIKit
import UniformTypeIdentifiers

/// 写真アプリへの保存(追加のみの権限で動作する)
enum PhotoSaver {

    enum SaveError: LocalizedError {
        case notAuthorized
        case encodingFailed

        var errorDescription: String? {
            switch self {
            case .notAuthorized:
                return "写真への追加が許可されていません。設定アプリで「写真」の権限を確認してください。"
            case .encodingFailed:
                return "画像ファイルへの変換に失敗しました。"
            }
        }
    }

    /// 保存する(保存した)画像の情報
    struct SavedInfo {
        let format: SaveFormat
        let pixelWidth: Int
        let pixelHeight: Int
        let byteCount: Int
    }

    /// 保存用に変換済みのデータ。保存前にファイルサイズを確認できるよう、変換と保存を分けている。
    struct Encoded {
        let data: Data
        let info: SavedInfo
    }

    /// 指定の形式・画質・解像度のファイルデータに変換する(まだ保存しない)
    static func encode(_ image: UIImage,
                       format: SaveFormat,
                       quality: JPEGQuality,
                       resolution: SaveResolution) async throws -> Encoded {
        let encoded = await Task.detached(priority: .userInitiated) {
            PhotoSaver.makeData(image, format: format, quality: quality, resolution: resolution)
        }.value
        guard let encoded else {
            throw SaveError.encodingFailed
        }
        return encoded
    }

    /// 変換済みのデータを写真アプリへ保存する
    static func save(_ encoded: Encoded) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw SaveError.notAuthorized
        }

        let typeIdentifier: String
        switch encoded.info.format {
        case .jpeg: typeIdentifier = UTType.jpeg.identifier
        case .png: typeIdentifier = UTType.png.identifier
        }

        try await PHPhotoLibrary.shared().performChanges {
            let options = PHAssetResourceCreationOptions()
            options.uniformTypeIdentifier = typeIdentifier
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: .photo, data: encoded.data, options: options)
        }
    }

    private static func makeData(_ image: UIImage,
                                 format: SaveFormat,
                                 quality: JPEGQuality,
                                 resolution: SaveResolution) -> Encoded? {
        let resized = resize(image, maxShortSide: resolution.maxShortSide)

        let data: Data?
        switch format {
        case .jpeg:
            data = resized.jpegData(compressionQuality: quality.compressionQuality)
        case .png:
            // 透明部分は無いので、アルファ無しにしてからPNGにする(ファイルサイズを抑えるため)
            data = opaque(resized).pngData()
        }
        guard let data else { return nil }

        let info = SavedInfo(
            format: format,
            pixelWidth: Int((resized.size.width * resized.scale).rounded()),
            pixelHeight: Int((resized.size.height * resized.scale).rounded()),
            byteCount: data.count
        )
        return Encoded(data: data, info: info)
    }

    /// 短い辺が上限を超える場合だけ、縦横比を保って縮小する(拡大はしない)
    private static func resize(_ image: UIImage, maxShortSide: CGFloat?) -> UIImage {
        guard let maxShortSide else { return image }
        let pixelWidth = image.size.width * image.scale
        let pixelHeight = image.size.height * image.scale
        let shortSide = min(pixelWidth, pixelHeight)
        guard shortSide > maxShortSide else { return image }

        let ratio = maxShortSide / shortSide
        let target = CGSize(width: (pixelWidth * ratio).rounded(),
                            height: (pixelHeight * ratio).rounded())
        return redraw(image, pixelSize: target)
    }

    /// アルファ付きの画像をアルファ無しに描き直す。すでにアルファ無しならそのまま返す。
    private static func opaque(_ image: UIImage) -> UIImage {
        guard let cgImage = image.cgImage else { return image }
        switch cgImage.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast:
            return image
        default:
            let pixelSize = CGSize(width: image.size.width * image.scale,
                                   height: image.size.height * image.scale)
            return redraw(image, pixelSize: pixelSize)
        }
    }

    /// 指定のピクセル数で、アルファ無し・8 ビット(標準色域)の画像として描き直す
    private static func redraw(_ image: UIImage, pixelSize: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: pixelSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: pixelSize))
        }
    }
}
