import SwiftUI

/// クロップ・歪み補正後の結果を表示し、保存・共有・四隅の再調整を行う画面
struct ResultView: View {
    @Environment(\.dismiss) private var dismiss

    let document: ScanDocument
    private let wasDetected: Bool

    @State private var quad: Quad
    @State private var enhance = false
    @State private var rotation = 0
    @State private var corrected: UIImage?
    @State private var isProcessing = false
    @State private var showEditor = false
    @State private var showSavedToast = false
    @State private var savedInfo: PhotoSaver.SavedInfo?
    @State private var isSaving = false
    /// 10MB 以上になったため、保存するかどうかの確認待ちになっているデータ
    @State private var oversizeCandidate: PhotoSaver.Encoded?

    @AppStorage(SaveSettingsKey.format) private var saveFormat = SaveFormat.defaultValue
    @AppStorage(SaveSettingsKey.jpegQuality) private var jpegQuality = JPEGQuality.defaultValue
    @AppStorage(SaveSettingsKey.resolution) private var resolution = SaveResolution.defaultValue
    @State private var errorMessage: String?

    init(document: ScanDocument) {
        self.document = document
        self.wasDetected = document.detectedQuad != nil
        _quad = State(initialValue: document.detectedQuad ?? .defaultInset)
    }

    /// 再処理のトリガーとなるパラメータ一式
    private struct ProcessingKey: Equatable {
        var quad: Quad
        var enhance: Bool
        var rotation: Int
    }

    private var processingKey: ProcessingKey {
        ProcessingKey(quad: quad, enhance: enhance, rotation: rotation)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                // 上段: 範囲と向きの調整
                HStack(spacing: 12) {
                    Button {
                        showEditor = true
                    } label: {
                        Label("四隅を調整", systemImage: "crop")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    Button {
                        rotation = (rotation + 1) % 4
                    } label: {
                        Label("回転", systemImage: "rotate.right")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.horizontal)

                if !wasDetected {
                    Label("レシートを自動検出できませんでした。「四隅を調整」で範囲を指定してください。",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .padding(.horizontal)
                }

                ZStack {
                    Color(.secondarySystemBackground)
                    if let corrected {
                        Image(uiImage: corrected)
                            .resizable()
                            .scaledToFit()
                            .padding(12)
                            .shadow(radius: 4)
                    }
                    if isProcessing {
                        ProgressView()
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal)

                Toggle("文字をくっきり補正", isOn: $enhance)
                    .padding(.horizontal)

                // 下段: 再撮影と保存
                VStack(spacing: 8) {
                    Text(settingsSummary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 12) {
                        Button {
                            dismiss()
                        } label: {
                            Label("再撮影", systemImage: "camera")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            save()
                        } label: {
                            Label(isSaving ? "保存中…" : "保存", systemImage: "square.and.arrow.down")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(corrected == nil || isProcessing || isSaving)
                    }
                    .controlSize(.large)
                }
                .padding(.horizontal)
                .alert("ファイルサイズが 10MB 以上です",
                       isPresented: Binding(
                           get: { oversizeCandidate != nil },
                           set: { if !$0 { oversizeCandidate = nil } }
                       ),
                       presenting: oversizeCandidate) { candidate in
                    if candidate.info.format == .png {
                        Button("JPEG で保存") { save(formatOverride: .jpeg) }
                    }
                    Button("このまま保存") { commit(candidate) }
                    Button("キャンセル", role: .cancel) {}
                } message: { candidate in
                    Text(oversizeMessage(for: candidate.info))
                }
            }
            .padding(.vertical)
            .navigationTitle("補正結果")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    if let corrected {
                        ShareLink(
                            item: Image(uiImage: corrected),
                            preview: SharePreview("レシート", image: Image(uiImage: corrected))
                        ) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
        .task(id: processingKey) {
            await regenerate()
        }
        .sheet(isPresented: $showEditor) {
            CropEditorView(source: document.source, quad: $quad, detectedQuad: document.detectedQuad)
        }
        .alert("エラー", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .overlay(alignment: .bottom) {
            if showSavedToast {
                Label(savedMessage, systemImage: "checkmark.circle.fill")
                    .font(.footnote)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.bottom, 120)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut, value: showSavedToast)
    }

    // MARK: - 処理

    @MainActor
    private func regenerate() async {
        isProcessing = true
        let source = document.source
        let currentQuad = quad
        let options = PerspectiveCorrector.Options(enhance: enhance, rotationQuarterTurns: rotation)

        let image = await Task.detached(priority: .userInitiated) {
            PerspectiveCorrector.correct(image: source, quad: currentQuad, options: options)
        }.value

        guard !Task.isCancelled else { return }
        corrected = image
        isProcessing = false
        if image == nil {
            errorMessage = "画像の補正に失敗しました。四隅の位置を調整してやり直してください。"
        }
    }

    /// 画面下に表示する現在の保存設定
    private var settingsSummary: String {
        switch saveFormat {
        case .jpeg:
            return "保存設定: JPEG・画質 \(jpegQuality.label) / 解像度 \(resolution.label)"
        case .png:
            return "保存設定: PNG / 解像度 \(resolution.label)"
        }
    }

    /// 保存完了の表示文。実際に保存した形式・大きさ・ファイルサイズを添える。
    private var savedMessage: String {
        guard let info = savedInfo else { return "写真に保存しました" }
        return "写真に保存しました(\(info.format.label) \(info.pixelWidth)×\(info.pixelHeight) / \(SaveLimits.sizeText(info.byteCount)))"
    }

    private func oversizeMessage(for info: PhotoSaver.SavedInfo) -> String {
        var text = "保存するファイルは \(SaveLimits.sizeText(info.byteCount))(\(info.format.label)、\(info.pixelWidth)×\(info.pixelHeight))です。"
        text += "freee 会計の文字の読み取り(OCR)は 10MB 未満のファイルが対象です。"
        switch info.format {
        case .png:
            text += "JPEG にするか、保存の設定で解像度を下げると小さくなります。"
        case .jpeg:
            text += "保存の設定で画質か解像度を下げると小さくなります。"
        }
        return text
    }

    /// 設定に従ってファイルデータを作り、10MB 未満ならそのまま保存する。10MB 以上なら確認を出す。
    private func save(formatOverride: SaveFormat? = nil) {
        guard let corrected, !isSaving else { return }
        let format = formatOverride ?? saveFormat
        let quality = jpegQuality
        let targetResolution = resolution
        isSaving = true
        Task {
            do {
                let encoded = try await PhotoSaver.encode(corrected,
                                                          format: format,
                                                          quality: quality,
                                                          resolution: targetResolution)
                if encoded.info.byteCount >= SaveLimits.ocrMaxBytes {
                    isSaving = false
                    oversizeCandidate = encoded
                    return
                }
                try await PhotoSaver.save(encoded)
                finishSaving(encoded.info)
            } catch {
                isSaving = false
                errorMessage = error.localizedDescription
            }
        }
    }

    /// 確認済みのデータをそのまま保存する
    private func commit(_ encoded: PhotoSaver.Encoded) {
        guard !isSaving else { return }
        isSaving = true
        Task {
            do {
                try await PhotoSaver.save(encoded)
                finishSaving(encoded.info)
            } catch {
                isSaving = false
                errorMessage = error.localizedDescription
            }
        }
    }

    private func finishSaving(_ info: PhotoSaver.SavedInfo) {
        savedInfo = info
        isSaving = false
        showSavedToast = true
        Task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            showSavedToast = false
        }
    }
}
