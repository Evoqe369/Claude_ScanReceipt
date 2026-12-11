import SwiftUI

/// 保存するファイルの設定(JPEG の画質と解像度)。撮影画面の歯車ボタンから開く。
struct SaveSettingsView: View {
    @Environment(\.dismiss) private var dismiss

    @AppStorage(SaveSettingsKey.jpegQuality) private var jpegQuality = JPEGQuality.defaultValue
    @AppStorage(SaveSettingsKey.resolution) private var resolution = SaveResolution.defaultValue

    var body: some View {
        NavigationStack {
            Form {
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
            }
            .navigationTitle("保存の設定")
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
