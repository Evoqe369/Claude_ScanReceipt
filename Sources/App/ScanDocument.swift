import CoreImage
import Foundation

/// 撮影(または読み込み)した 1 枚分の作業データ
struct ScanDocument: Identifiable {
    let id = UUID()
    /// 向き適用済みの元画像
    let source: CIImage
    /// 自動検出した四隅。検出できなかった場合は nil
    let detectedQuad: Quad?
}
