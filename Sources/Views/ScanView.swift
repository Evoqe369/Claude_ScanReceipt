import CoreImage
import PhotosUI
import SwiftUI

/// 撮影画面。カメラプレビュー + ライブ検出枠 + シャッター。
struct ScanView: View {
    @StateObject private var camera = CameraManager()

    @State private var document: ScanDocument?
    @State private var isCapturing = false
    @State private var isImporting = false
    @State private var errorMessage: String?
    @State private var pickerItem: PhotosPickerItem?
    @State private var showSettings = false

    @AppStorage(SaveSettingsKey.shutterSound) private var shutterSound = ShutterSound.defaultValue

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            switch camera.status {
            case .unauthorized:
                permissionView
            case .failed(let message):
                messageView(title: "カメラを使用できません", detail: message)
            default:
                CameraPreviewView(session: camera.session)
                    .ignoresSafeArea()
                QuadOverlayView(quad: camera.liveQuad, frameSize: camera.frameSize)
                    .ignoresSafeArea()
                controls
            }

            if isCapturing || isImporting {
                Color.black.opacity(0.4).ignoresSafeArea()
                ProgressView("処理中…")
                    .tint(.white)
                    .foregroundStyle(.white)
            }
        }
        .onAppear {
            camera.setSilentPreferred(shutterSound == .silent)
            camera.start()
        }
        .onDisappear { camera.stop() }
        .fullScreenCover(item: $document, onDismiss: { camera.start() }) { doc in
            ResultView(document: doc)
        }
        .sheet(isPresented: $showSettings) {
            SaveSettingsView(silentMethod: camera.silentCaptureMethod)
        }
        .onChange(of: shutterSound) { newValue in
            camera.setSilentPreferred(newValue == .silent)
        }
        .onChange(of: pickerItem) { item in
            guard let item else { return }
            importPhoto(item)
        }
        .alert("エラー", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: - 部品

    private var controls: some View {
        VStack {
            HStack {
                Button {
                    camera.toggleTorch()
                } label: {
                    Image(systemName: camera.isTorchOn ? "bolt.fill" : "bolt.slash")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .padding(12)
                        .background(.black.opacity(0.4), in: Circle())
                }
                Spacer()
                Text(camera.liveQuad == nil ? "レシートを枠内に入れてください" : "レシートを検出しました")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.black.opacity(0.4), in: Capsule())
            }
            .padding()

            Spacer()

            HStack {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Image(systemName: "photo.on.rectangle")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .frame(width: 56, height: 56)
                        .background(.black.opacity(0.4), in: Circle())
                }
                Spacer()
                shutterButton
                Spacer()
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .frame(width: 56, height: 56)
                        .background(.black.opacity(0.4), in: Circle())
                }
                .accessibilityLabel("設定")
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 24)
        }
    }

    private var shutterButton: some View {
        Button(action: capture) {
            ZStack {
                Circle()
                    .stroke(.white, lineWidth: 4)
                    .frame(width: 78, height: 78)
                Circle()
                    .fill(camera.liveQuad == nil ? Color.white : Color.green)
                    .frame(width: 64, height: 64)
            }
        }
        .disabled(isCapturing || camera.status != .running)
        .accessibilityLabel("撮影")
    }

    private var permissionView: some View {
        VStack(spacing: 16) {
            Image(systemName: "camera.fill")
                .font(.system(size: 48))
            Text("カメラへのアクセスが許可されていません")
                .font(.headline)
            Text("設定アプリでこのアプリのカメラ利用を許可してください。")
                .font(.subheadline)
                .multilineTextAlignment(.center)
            if let url = URL(string: UIApplication.openSettingsURLString) {
                Link("設定を開く", destination: url)
                    .buttonStyle(.borderedProminent)
            }
        }
        .foregroundStyle(.white)
        .padding(32)
    }

    private func messageView(title: String, detail: String) -> some View {
        VStack(spacing: 12) {
            Text(title).font(.headline)
            Text(detail).font(.subheadline).multilineTextAlignment(.center)
        }
        .foregroundStyle(.white)
        .padding(32)
    }

    // MARK: - 処理

    private func capture() {
        guard !isCapturing else { return }
        isCapturing = true
        let silent = shutterSound == .silent
        if silent {
            // 音が鳴らない代わりに、振動で撮影したことを伝える
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        }
        camera.capturePhoto(silent: silent) { result in
            switch result {
            case .success(let image):
                process(image)
            case .failure(let error):
                isCapturing = false
                errorMessage = error.localizedDescription
            }
        }
    }

    private func importPhoto(_ item: PhotosPickerItem) {
        isImporting = true
        Task {
            let data = try? await item.loadTransferable(type: Data.self)
            pickerItem = nil
            if let data,
               let image = CIImage(data: data, options: [.applyOrientationProperty: true]) {
                process(image)
            } else {
                isImporting = false
                errorMessage = "画像を読み込めませんでした。"
            }
        }
    }

    /// 検出をバックグラウンドで実行し、結果画面へ進む
    private func process(_ image: CIImage) {
        Task.detached(priority: .userInitiated) {
            let quad = ReceiptDetector.detect(in: image)
            await MainActor.run {
                camera.stop()
                isCapturing = false
                isImporting = false
                document = ScanDocument(source: image, detectedQuad: quad)
            }
        }
    }
}
