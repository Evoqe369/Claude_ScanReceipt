# ReceiptScanner v002

iPhone 用レシートスキャンアプリ(SwiftUI)。
カメラでレシートを撮影すると、レシート部分だけを検出して切り出し、台形歪みを補正します。

## 機能

- **ライブ検出**: カメラプレビュー上で、レシートの輪郭を緑枠でリアルタイム表示
- **自動検出**: Vision の書類セグメンテーション(`VNDetectDocumentSegmentationRequest`)で四隅を検出。
  見つからない場合は矩形検出(`VNDetectRectanglesRequest`、細長い比率を許容)で補完
- **クロップ + 歪み補正**: Core Image の `CIPerspectiveCorrection` で四隅を基準に台形補正して切り出し
- **手動調整**: 自動検出に失敗した場合や微調整したい場合は、四隅をドラッグして範囲を指定
- **補正オプション**: 文字をくっきりさせる書類向け強調(`CIDocumentEnhancer`)、90° 回転
- **保存 / 共有**: 写真アプリへ保存(追加のみの権限)、共有シート
- **写真ライブラリから読み込み**: 既存の写真に対しても同じ処理を実行
- ライト(トーチ)の ON/OFF

## 動作要件

- iOS 16.0 以降 / iPhone
- Xcode 15 以降(【未確認】Xcode 14 でもビルドできる可能性がありますが確認していません)
- 実機必須(シミュレータにはカメラがないため、撮影機能は動作しません。写真ライブラリからの読み込みはシミュレータでも試せます)

## フォルダ構成

```
ReceiptScanner_v002/
├── .github/workflows/
│   └── build-ios.yml           GitHub Actions で署名なし .ipa をビルド(v002 で追加)
├── .gitignore                  生成物を Git に含めない設定(v002 で追加)
├── project.yml                 XcodeGen 用のプロジェクト定義
├── Info.plist                  カメラ・写真の権限文言、縦向き固定など
├── README.md
├── Resources/
│   └── Assets.xcassets/        AppIcon / AccentColor(空のプレースホルダ)
└── Sources/
    ├── App/
    │   ├── ReceiptScannerApp.swift   エントリポイント
    │   └── ScanDocument.swift        撮影 1 枚分のデータ(元画像 + 検出した四隅)
    ├── Camera/
    │   ├── CameraManager.swift       AVFoundation セッション、ライブ検出、静止画撮影
    │   └── CameraPreviewView.swift   プレビューレイヤーの SwiftUI ラッパー
    ├── Processing/
    │   ├── Quad.swift                四隅(正規化座標・左上原点)と座標変換
    │   ├── ReceiptDetector.swift     Vision によるレシート検出
    │   ├── PerspectiveCorrector.swift Core Image による切り出し・歪み補正・強調
    │   └── PhotoSaver.swift          写真アプリへの保存
    └── Views/
        ├── ScanView.swift            撮影画面
        ├── QuadOverlayView.swift     プレビュー上の検出枠
        ├── ResultView.swift          補正結果の表示・保存・共有
        └── CropEditorView.swift      四隅の手動調整
```

## ビルド手順(Mac 上で実行)

### 方法 A: XcodeGen を使う

1. XcodeGen をインストール(Homebrew の例)

   ```
   brew install xcodegen
   ```

2. このフォルダで Xcode プロジェクトを生成

   ```
   cd ReceiptScanner_v002
   xcodegen generate
   ```

3. 生成された `ReceiptScanner.xcodeproj` を Xcode で開く
4. ターゲット `ReceiptScanner` の Signing で自分の Team を選び、必要なら Bundle Identifier(初期値 `com.example.ReceiptScanner`)を変更する
5. iPhone を接続して実行

### 方法 B: Xcode で新規プロジェクトを作って取り込む

1. Xcode で iOS の App テンプレートから新規プロジェクトを作成(Interface: SwiftUI、Language: Swift、製品名は任意)
2. テンプレートが生成した `App.swift` / `ContentView.swift` を削除する
3. `Sources` フォルダ内の全 `.swift` ファイルをプロジェクトへ追加する(「Copy items if needed」を有効)
4. Info.plist に以下のキーを追加する(このフォルダの `Info.plist` を参照)
   - `NSCameraUsageDescription`(カメラの使用目的)
   - `NSPhotoLibraryAddUsageDescription`(写真への追加目的)
   - `UISupportedInterfaceOrientations` を Portrait のみにする
5. Deployment Target を iOS 16.0 以上にする
6. 実機で実行

【未確認】方法 B の Xcode 上のメニュー名・設定名は、お使いの Xcode バージョンで名称が異なる可能性があります。

## Windows からビルドして iPhone に入れる(GitHub Actions + Sideloadly)

Windows では Xcode が動かないため、GitHub が用意する macOS 環境でビルドします。
ビルドは署名なしで行い、iPhone に入れるときに Sideloadly が無料の Apple ID で署名します。

### 1. GitHub にリポジトリを作ってアップロード

- この `ReceiptScanner_v002` フォルダの**中身**を、リポジトリの一番上の階層に置きます。
  `.github` フォルダがリポジトリ直下にないと、ビルドは動きません。
- ブランチ名は `main` にします。`main` への push で自動的にビルドが始まります。
- 公開リポジトリならビルドは無料です。非公開リポジトリでは毎月の無料枠を消費します。

### 2. ビルド結果を取得

1. GitHub のリポジトリページで Actions タブを開きます。
2. 「Build iOS (unsigned)」の実行結果を開きます。手動で動かす場合は同じ画面の Run workflow から実行します。
3. 成功したら、ページ下部の Artifacts から `ReceiptScanner-unsigned-ipa` をダウンロードします。
4. ダウンロードした zip を展開すると `ReceiptScanner-unsigned.ipa` が入っています。

成果物の保存期間は 14 日です。

### 3. Sideloadly で iPhone に入れる

1. Windows に Apple 公式サイト版の iTunes を入れます。Microsoft Store 版では動きません。
2. Sideloadly を公式サイト(https://sideloadly.io)から入手してインストールします。
3. iPhone を USB で接続し、Sideloadly に `.ipa` をドラッグします。
4. Apple ID を入力して Start を押します。普段使いとは別の Apple ID の利用を推奨します。
5. iPhone の 設定 > 一般 > VPNとデバイス管理 で、自分の Apple ID を信頼します。

無料の Apple ID で署名したアプリは 7 日で起動できなくなります。その場合は同じ手順で入れ直します。

### ビルドが失敗したとき

Actions の実行結果ページで、失敗したステップ(赤い×)のログを開き、`error:` を含む行をそのまま共有してください。

## 処理の流れ

1. `CameraManager` が映像フレームを 3 フレームごとに `ReceiptDetector` へ渡し、四隅を `liveQuad` として公開。
   `QuadOverlayView` が resizeAspectFill の表示倍率に合わせて枠を描く
2. シャッターで `AVCapturePhotoOutput` から静止画を取得し、EXIF の向きを適用した `CIImage` にする
3. その静止画に対して再度 `ReceiptDetector.detect` を実行し、`ScanDocument` として `ResultView` へ渡す
4. `PerspectiveCorrector.correct` が四隅(左上原点・正規化)を Core Image 座標(左下原点・ピクセル)へ変換して
   `CIPerspectiveCorrection` を適用。オプションで `CIDocumentEnhancer` と回転を適用
5. 四隅の手動調整は `CropEditorView` で行い、適用すると 4 を再実行する

座標系の約束: アプリ内の `Quad` は常に「左上原点・0〜1 正規化」。Vision(左下原点)からの変換と、
Core Image(左下原点)への変換は、それぞれ `Quad.init(observation:)` と `PerspectiveCorrector` の中だけで行う。

## 状態

- **未検証**: コンパイル、GitHub Actions でのビルド、実機での動作は、いずれもまだ確認していません。
- 確認済みなのは、Swift ファイルの括弧の対応と、YAML・Info.plist の書式が正しく読み込めることだけです。

## 既知の制限 / 今後の候補

- レシートが大きくカールしている場合、四隅ベースの台形補正では紙面の湾曲は直せません
- 複数枚のレシートを同時に撮影した場合は 1 枚(最大のもの)だけを対象にします
- OCR(文字認識)、金額の抽出、履歴の保存は未実装です

## バージョン

| 版 | 状態 | 内容 |
|---|---|---|
| v001 | 未検証 | 初版。撮影・検出・クロップ・歪み補正・手動調整・保存・共有 |
| v002 | 未検証 | GitHub Actions のビルド定義と .gitignore を追加。Swift バージョン指定と端末要件を修正 |

### v002 の変更内容

- `.github/workflows/build-ios.yml` を追加。macOS 26 ランナーで XcodeGen → 署名なしビルド → .ipa 作成 → 成果物アップロード
- `.gitignore` を追加
- `project.yml` の `SWIFT_VERSION` を `5.9` から `5.0` に変更。Xcode のこの設定はメジャー版(4.0 / 4.2 / 5.0 / 6.0)を指定するため 【推測:5.9 のままだとビルドエラーになる可能性】
- `Info.plist` の `UIRequiredDeviceCapabilities` を `armv7` から `arm64` に変更。iOS 16 対応の iPhone はすべて 64 ビットのため
- アプリのソースコード(`Sources/` 以下)は v001 から変更なし

ロールバック先: `ReceiptScanner_v001`
