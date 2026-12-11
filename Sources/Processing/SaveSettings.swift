import CoreGraphics
import Foundation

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

/// UserDefaults(@AppStorage)のキー
enum SaveSettingsKey {
    static let jpegQuality = "saveJPEGQuality"
    static let resolution = "saveResolution"
}
