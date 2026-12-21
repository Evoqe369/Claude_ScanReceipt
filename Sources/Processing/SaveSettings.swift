import CoreGraphics
import Foundation

/// 保存するファイルの形式
enum SaveFormat: String, CaseIterable, Identifiable {
    case jpeg
    case png

    static let defaultValue: SaveFormat = .jpeg

    var id: String { rawValue }

    var label: String {
        switch self {
        case .jpeg: return "JPEG"
        case .png: return "PNG"
        }
    }

    var detail: String {
        switch self {
        case .jpeg:
            return "ファイルサイズを小さくできます。画質は下の設定で選びます。"
        case .png:
            return "圧縮による劣化がありません。ファイルサイズは JPEG より大きくなります。"
        }
    }
}

/// 保存時にファイルサイズを確認する基準
enum SaveLimits {
    /// freee 会計の OCR(文字の読み取り)は 1 ファイル 10MB 未満が対象。
    /// 10MB の定義(1000 単位か 1024 単位か)は公開されていないため、小さい方の 10,000,000 バイトを使う。
    static let ocrMaxBytes = 10_000_000

    /// 表示用のファイルサイズ文字列(1MB = 1,000,000 バイト)
    static func sizeText(_ byteCount: Int) -> String {
        let megabytes = Double(byteCount) / 1_000_000
        return megabytes >= 1
            ? String(format: "%.1f MB", megabytes)
            : String(format: "%.0f KB", Double(byteCount) / 1_000)
    }
}

/// 保存する JPEG の画質
enum JPEGQuality: String, CaseIterable, Identifiable {
    case high
    case normal
    case low

    static let defaultValue: JPEGQuality = .high

    var id: String { rawValue }

    var label: String {
        switch self {
        case .high: return "最高"
        case .normal: return "普通"
        case .low: return "低い"
        }
    }

    /// `UIImage.jpegData(compressionQuality:)` に渡す値(1.0 が最高画質)
    var compressionQuality: CGFloat {
        switch self {
        case .high: return 1.0
        case .normal: return 0.8
        case .low: return 0.5
        }
    }

    var detail: String {
        switch self {
        case .high: return "圧縮を最小にします。ファイルサイズは最も大きくなります。"
        case .normal: return "見た目をほぼ保ったまま、ファイルサイズを小さくします。"
        case .low: return "ファイルサイズを優先します。細かい文字がにじむことがあります。"
        }
    }
}

/// 保存する画像の解像度
enum SaveResolution: String, CaseIterable, Identifiable {
    case full
    case standard
    case light

    static let defaultValue: SaveResolution = .full

    var id: String { rawValue }

    var label: String {
        switch self {
        case .full: return "最高"
        case .standard: return "標準"
        case .light: return "軽量"
        }
    }

    /// 短い辺の上限ピクセル数。nil は縮小しない。
    /// レシートは細長いので、文字の読みやすさを決める短い辺(幅)を基準にする。
    var maxShortSide: CGFloat? {
        switch self {
        case .full: return nil
        case .standard: return 1500
        case .light: return 1000
        }
    }

    var detail: String {
        switch self {
        case .full: return "撮影した大きさのまま保存します。"
        case .standard: return "短い辺が 1500 ピクセルを超える場合に縮小します。"
        case .light: return "短い辺が 1000 ピクセルを超える場合に縮小します。"
        }
    }
}

/// 撮影時のシャッター音
enum ShutterSound: String, CaseIterable, Identifiable {
    /// iPhone 標準のシャッター音が鳴る(`AVCapturePhotoOutput` で撮影)
    case system
    /// シャッター音を鳴らさない
    case silent

    static let defaultValue: ShutterSound = .system

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "あり"
        case .silent: return "なし"
        }
    }

    /// 設定画面に出す説明。「なし」の説明は、この iPhone で使える撮影方法によって変わる
    func detail(silentMethod: SilentCaptureMethod) -> String {
        switch self {
        case .system:
            return "iPhone 標準のシャッター音が鳴ります。"
        case .silent:
            return silentMethod.detail
        }
    }
}

/// シャッター音「なし」のときに、この iPhone で使う撮影方法。
/// どの方法でも写真として撮影するので、解像度は「あり」と同じ
enum SilentCaptureMethod: Equatable {
    /// カメラの準備が終わっていないので、まだ分からない
    case unknown
    /// 標準のシャッター音を止めて撮影する(iOS 18 以降で、消音が認められている地域の端末)
    case suppression
    /// Live Photos として撮影し、写真の部分だけを使う
    case livePhoto
    /// シャッター音を止める方法がない
    case unavailable

    var detail: String {
        switch self {
        case .unknown:
            return "カメラの準備が終わると、この iPhone での撮影方法をここに表示します。"
        case .suppression:
            return "この iPhone は標準のシャッター音を止められます。音だけを止めて撮影します。画質は「あり」と同じです。"
        case .livePhoto:
            return "この iPhone は標準のシャッター音を止められないため、Live Photos として撮影し、写真の部分だけを使います。画質は「あり」と同じです。機種や地域によっては、この方法でも音が鳴ることがあります。"
        case .unavailable:
            return "この iPhone では、アプリからシャッター音を止める方法がありません。「なし」を選んでも音が鳴ります。画質は「あり」と同じです。"
        }
    }
}

/// UserDefaults(@AppStorage)のキー
enum SaveSettingsKey {
    static let shutterSound = "shutterSound"
    static let format = "saveFormat"
    static let jpegQuality = "saveJPEGQuality"
    static let resolution = "saveResolution"
}
