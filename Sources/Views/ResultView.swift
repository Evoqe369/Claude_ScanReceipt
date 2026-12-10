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
            }
            .padding(.vertical)
            .navigationTitle("補正結果")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("再撮影") { dismiss() }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    if let corrected {
                        ShareLink(
                            item: Image(uiImage: corrected),
                            preview: SharePreview("レシート", image: Image(uiImage: corrected))
                        ) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                    Button("保存", action: save)
                        .disabled(corrected == nil || isProcessing)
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
                Label("写真に保存しました", systemImage: "checkmark.circle.fill")
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.bottom, 32)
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

    private func save() {
        guard let corrected else { return }
        Task {
            do {
                try await PhotoSaver.save(corrected)
                showSavedToast = true
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                showSavedToast = false
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
