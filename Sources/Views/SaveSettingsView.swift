import SwiftUI

/// シャッター音と、保存するファイルの設定(形式、JPEG の画質、解像度)。撮影画面の歯車ボタンから開く。
struct SaveSettingsView: View {
    @Environment(\.dismiss) private var dismiss

    /// シャッター音「なし」のときに、この iPhone で使う撮影方法(撮影画面のカメラから受け取る)
    let silentMethod: SilentCaptureMethod

    @AppStorage(SaveSettingsKey.shutterSound) private var shutterSound = ShutterSound.defaultValue
    @AppStorage(SaveSettingsKey.format) private var format = SaveFormat.defaultValue
    @AppStorage(SaveSettingsKey.jpegQuality) private var jpegQuality = JPEGQuality.defaultValue
    @AppStorage(SaveSettingsKey.resolution) private var resolution = SaveResolution.defaultValue

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("シャッター音", selection: $shutterSound) {
                        ForEach(ShutterSound.allCases) { item in
                            Text(item.label).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("シャッター音")
                } footer: {
                    Text(shutterSound.detail(silentMethod: silentMethod) + "\n標準のシャッター音の音量は、アプリからは変えられません。")
                }

                Section {
                    Picker("ファイル形式", selection: $format) {
                        ForEach(SaveFormat.allCases) { item in
                            Text(item.label).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("ファイル形式")
                } footer: {
                    Text(format.detail)
                }

                if format == .jpeg {
                    Section {
                        Picker("JPEG の画質", selection: $jpegQuality) {
                            ForEach(JPEGQuality.allCases) { item in
                                Text(item.label).tag(item)
                            }
                        }
                        .pickerStyle(.segmented)
                    } header: {
                        Text("JPEG の画質")
                    } footer: {
                        Text(jpegQuality.detail)
                    }
                }

                Section {
                    Picker("解像度", selection: $resolution) {
                        ForEach(SaveResolution.allCases) { item in
                            Text(item.label).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("解像度")
                } footer: {
                    Text(resolution.detail)
                }

                Section {
                    Text("保存するファイルが \(SaveLimits.sizeText(SaveLimits.ocrMaxBytes)) 以上になる場合は、保存の前に確認を表示します。freee 会計の文字の読み取り(OCR)は 10MB 未満のファイルが対象のためです。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完了") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
