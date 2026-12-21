# ReceiptScanner v006

iPhone 用レシートスキャンアプリ(SwiftUI)。ホーム画面での表示名は「ScanReceipt」です。
カメラでレシートを撮影すると、レシート部分だけを検出して切り出し、台形歪みを補正します。

## 機能

- **ライブ検出**: カメラプレビュー上で、レシートの輪郭を緑枠でリアルタイム表示
- **自動検出**: Vision の書類セグメンテーション(`VNDetectDocumentSegmentationRequest`)で四隅を検出。
  見つからない場合は矩形検出(`VNDetectRectanglesRequest`、細長い比率を許容)で補完
- **クロップ + 歪み補正**: Core Image の `CIPerspectiveCorrection` で四隅を基準に台形補正して切り出し
- **手動調整**: 自動検出に失敗した場合や微調整したい場合は、四隅をドラッグして範囲を指定
- **補正オプション**: 文字をくっきりさせる書類向け強調(`CIDocumentEnhancer`)、90° 回転
- **保存 / 共有**: 写真アプリへ JPEG または PNG で保存(追加のみの権限)、共有シート
- **シャッター音の設定**: 撮影画面の歯車ボタンから、シャッター音の「あり / なし」を選択(初期値は「あり」)。どちらも写真として撮影するので、解像度は同じ
- **保存の設定**: 撮影画面の歯車ボタンから、ファイル形式(JPEG / PNG)、JPEG の画質(最高 / 普通 / 低い)、解像度(最高 / 標準 / 軽量)を選択。設定は次回起動後も保持
- **10MB の確認**: 保存するファイルが 10MB 以上になる場合は、保存の前に確認を表示(freee 会計の OCR が 10MB 未満を対象としているため)
- **写真ライブラリから読み込み**: 既存の写真に対しても同じ処理を実行
- ライト(トーチ)の ON/OFF

## 動作要件

- iOS 16.0 以降 / iPhone
- Xcode 15 以降(【未確認】Xcode 14 でもビルドできる可能性がありますが確認していません)
- 実機必須(シミュレータにはカメラがないため、撮影機能は動作しません。写真ライブラリからの読み込みはシミュレータでも試せます)

## フォルダ構成

```
ReceiptScanner_v006/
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
    │   ├── PhotoSaver.swift          指定の形式・画質・解像度のファイルにして写真アプリへ保存
    │   └── SaveSettings.swift        シャッター音と保存の設定(形式・画質・解像度)、10MB の基準(v003 で追加)
    └── Views/
        ├── ScanView.swift            撮影画面
        ├── SaveSettingsView.swift    設定画面(v003 で追加)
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
   cd ReceiptScanner_v006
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

- この `ReceiptScanner_v006` フォルダの**中身**を、リポジトリの一番上の階層に置きます。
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

1. Windows に Apple 公式サイト版の iTunes と iCloud を入れます。Microsoft Store 版が入っている場合は先にアンインストールします(Sideloadly 公式サイトの案内)。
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
2. シャッターで `AVCapturePhotoOutput` から静止画を取得し、EXIF の向きを適用した `CIImage` にする。
   シャッター音「なし」のときは、標準のシャッター音を止めて撮影するか、Live Photos として撮影して写真の部分だけを使う
3. その静止画に対して再度 `ReceiptDetector.detect` を実行し、`ScanDocument` として `ResultView` へ渡す
4. `PerspectiveCorrector.correct` が四隅(左上原点・正規化)を Core Image 座標(左下原点・ピクセル)へ変換して
   `CIPerspectiveCorrection` を適用。オプションで `CIDocumentEnhancer` と回転を適用
5. 四隅の手動調整は `CropEditorView` で行い、適用すると 4 を再実行する

座標系の約束: アプリ内の `Quad` は常に「左上原点・0〜1 正規化」。Vision(左下原点)からの変換と、
Core Image(左下原点)への変換は、それぞれ `Quad.init(observation:)` と `PerspectiveCorrector` の中だけで行う。

## 状態

- **v002**: GitHub Actions でのビルド成功と、実機(iPhone)へのインストール・起動を確認済み(2026-12-11)。
- **v003 以降**: 下の「バージョン」の表を参照してください。

## 既知の制限 / 今後の候補

- レシートが大きくカールしている場合、四隅ベースの台形補正では紙面の湾曲は直せません
- 複数枚のレシートを同時に撮影した場合は 1 枚(最大のもの)だけを対象にします
- OCR(文字認識)、金額の抽出、履歴の保存は未実装です

## バージョン

| 版 | 状態 | 内容 |
|---|---|---|
| v001 | 未検証 | 初版。撮影・検出・クロップ・歪み補正・手動調整・保存・共有 |
| v002 | 実機で起動確認済み | GitHub Actions のビルド定義と .gitignore を追加 |
| v003 | ビルド成功(2026-12-11)、実機は未確認 | 表示名の変更、補正結果画面のボタン配置変更、保存の設定を追加 |
| v004 | ビルド成功(2026-12-19)、実機は未確認 | PNG 保存と、10MB 以上のときの確認を追加 |
| v005 | 却下(2026-12-21)。ビルドは成功 | シャッター音の「あり / なし」を追加。映像から画像を取り出す方式の解像度が低いため不採用 |
| v006 | ビルド結果は GitHub Actions を参照、実機は未確認 | 映像から画像を取り出す方式を削除し、Live Photos として撮影する方式に変更 |

### v006 の変更内容

- v005 の「映像フレームを 1 枚取り出して静止画の代わりにする」動作を削除。解像度が低すぎるため
- シャッター音「なし」のときの撮影方法を、次の順で選ぶように変更。どれも写真として撮影するので、解像度は「あり」と同じ
  1. 標準のシャッター音を消せる端末: 音だけを止めて撮影(v005 と同じ。iOS 18 以降)
  2. 消せない端末で、Live Photos の撮影に対応している場合: Live Photos として撮影し、写真の部分だけを使う。
     動画の部分は一時ファイルに書き出されたあと、すぐに削除する
  3. どちらも使えない端末: 通常どおり撮影する(音は鳴る)
- 設定画面の「シャッター音」の説明に、この iPhone がどの方法になるかを表示
- Live Photos の撮影は、設定が「なし」で、かつ 2 の方法になる端末のときだけ有効にする。
  「あり」のときの撮影の構成は v004 と同じ
- 根拠(Apple Developer Documentation):
  - `photoOutput(_:willCapturePhotoFor:)`: "Live Photo capture disables the shutter sound."
  - `isLivePhotoCaptureEnabled`: 有効にしたあとも、Live Photos と通常の写真の両方を撮影できる。
    セッションの動作中に切り替えると、プレビューが一時的に止まる
  - `livePhotoMovieFileURL`: 動画の書き出し先を指定すると Live Photos の撮影になる
- 根拠(Apple サポート「iPhoneのカメラでシャッター音の音量を調整する」):
  "Live Photos がオンのときは、シャッター音はしません（一部の国や地域を除きます）"
- 【未確認】日本で販売された iPhone で 2 の方法を使ったときに、音が消えるか、小さくなるか、変わらないかは、実機で確認していない
- 【未確認】音声の入力を接続しない Live Photos 撮影、画質優先の指定との組み合わせは、実機で確認していない

ロールバック先: `ReceiptScanner_v004`(実機で確認済みの版は `ReceiptScanner_v002`)

### v005 の変更内容(却下)

- 設定画面に「シャッター音」(あり / なし)を追加。初期値は「あり」で、v004 までと同じ動作
- 「なし」を選んだときの撮影方法は、端末によって次のどちらかになる
  - 標準のシャッター音を消せる端末: 音だけを止めて、これまでと同じ画質で撮影
    (`AVCapturePhotoOutput.isShutterSoundSuppressionSupported` が true の場合。iOS 18 以降)
  - 消せない端末: 写真の撮影を行わず、プレビュー用の映像フレームを 1 枚取り出して使う。
    解像度は「あり」より下がる。実際の大きさは、保存完了の表示で確認できる
- 「なし」のときは、撮影の合図として本体を短く振動させる
- 標準のシャッター音の**音量**を変える設定は付けていない。アプリから音量を指定する公開 API が見つからなかったため
- 設定画面の題名を「保存の設定」から「設定」に変更
- 根拠(Apple Developer Documentation):
  - `isShutterSoundSuppressionSupported`: iOS では、シャッター音を無効にできない法域を除いて true
  - `isShutterSoundSuppressionEnabled`: 対応していない状態で true にして撮影すると例外になる
- 【未確認】日本で販売された iPhone でどちらの撮影方法になるか、映像フレームの解像度が何ピクセルかは、実機で確認していない

v005 は、映像から取り出した画像の解像度が低すぎるため不採用(2026-12-21)。v006 でこの動作を削除した

### v004 の変更内容

- 保存の設定に「ファイル形式」(JPEG / PNG)を追加。初期値は JPEG
  - PNG を選んだときは「JPEG の画質」の項目を表示しない
  - PNG はアルファ無し・8 ビットで書き出す
- 保存の前にファイルサイズを確認。10,000,000 バイト以上のときは確認を表示
  - 選択肢: 「JPEG で保存」(PNG のときだけ)/「このまま保存」/「キャンセル」
  - 根拠: freee ヘルプセンター「レシートや請求書の書類データを取り込む」(更新日 2026-08-19)に、OCR の対象は JPEG・PNG・PDF で 1 ファイル 10MB 未満と記載
  - 10MB が 1000 単位か 1024 単位かは記載がないため、小さい方(10,000,000 バイト)を基準にした
- ファイルサイズの表示を 1MB = 1,000,000 バイトに統一
- 保存完了の表示にファイル形式を追加。保存中はボタンを「保存中…」と表示
- 縮小するときの描画を 8 ビット(標準色域)に固定

ロールバック先: `ReceiptScanner_v003`(実機で確認済みの版は `ReceiptScanner_v002`)

### v003 の変更内容

- ホーム画面の表示名を「レシートスキャン」から「ScanReceipt」に変更(`Info.plist` の `CFBundleDisplayName`)
- 補正結果画面のボタン配置を変更
  - 上: 「四隅を調整」「回転」
  - 下: 「文字をくっきり補正」、その下に「再撮影」「保存」
  - 共有ボタンは右上のまま
- 保存の設定を追加(撮影画面の右下の歯車ボタン)
  - JPEG の画質: 最高(1.0)/ 普通(0.8)/ 低い(0.5)。数値は `UIImage.jpegData(compressionQuality:)` に渡す値
  - 解像度: 最高(縮小なし)/ 標準(短い辺 1500 ピクセルまで)/ 軽量(短い辺 1000 ピクセルまで)
  - 初期値は画質・解像度とも「最高」
  - 補正結果画面の下に現在の設定を表示。保存後の表示に、保存した大きさとファイルサイズを表示
- 保存処理を変更。指定の画質の JPEG データを作り、`PHAssetCreationRequest` で写真アプリに追加
- 共有ボタンから渡す画像には、保存の設定は適用されません(v002 と同じ動作)
- README の Sideloadly 手順に、iCloud も必要なことを追記

ロールバック先: `ReceiptScanner_v002`

### v002 の変更内容

- `.github/workflows/build-ios.yml` を追加。macOS 26 ランナーで XcodeGen → 署名なしビルド → .ipa 作成 → 成果物アップロード
- `.gitignore` を追加
- `project.yml` の `SWIFT_VERSION` を `5.9` から `5.0` に変更
- `Info.plist` の `UIRequiredDeviceCapabilities` を `armv7` から `arm64` に変更。iOS 16 対応の iPhone はすべて 64 ビットのため
- アプリのソースコード(`Sources/` 以下)は v001 から変更なし
