import Photos
import UIKit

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
                return "JPEG への変換に失敗しました。"
            }
        }
    }

    /// 実際に保存した画像の情報
    struct SavedInfo {
        let pixelWidth: Int
        let pixelHeight: Int
        let byteCount: Int
    }

    private struct Encoded {
        let data: Data
        let info: SavedInfo
    }

    /// 指定の画質・解像度で JPEG にして写真アプリへ保存する
    static func save(_ image: UIImage,
                     quality: JPEGQuality,
                     resolution: SaveResolution) async throws -> SavedInfo {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw SaveError.notAuthorized
        }

        let encoded = await Task.detached(priority: .userInitiated) {
            PhotoSaver.encode(image, quality: quality, resolution: resolution)
        }.value
        guard let encoded else {
            throw SaveError.encodingFailed
        }

        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: .photo, data: encoded.data, options: nil)
        }
        return encoded.info
    }

    private static func encode(_ image: UIImage,
                               quality: JPEGQuality,
                               resolution: SaveResolution) -> Encoded? {
        let resized = resize(image, maxShortSide: resolution.maxShortSide)
        guard let data = resized.jpegData(compressionQuality: quality.compressionQuality) else {
            return nil
        }
        let info = SavedInfo(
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
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
