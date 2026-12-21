import AVFoundation
import CoreImage
import Combine
import UIKit

/// AVFoundation のセッション管理。
/// - プレビュー用の映像フレームからレシートの四隅をリアルタイム検出して `liveQuad` に流す
/// - シャッターで静止画を撮影し、EXIF の向きを適用済みの CIImage として返す
/// - シャッター音なしの設定では、音を止めて撮影するか、Live Photos として撮影する。どちらも写真として撮影するので解像度は変わらない
final class CameraManager: NSObject, ObservableObject {

    enum Status: Equatable {
        case idle
        case running
        case unauthorized
        case failed(String)
    }

    @Published private(set) var status: Status = .idle
    /// ライブ検出した四隅(左上原点・正規化)。検出なしの場合は nil
    @Published private(set) var liveQuad: Quad?
    /// 映像フレームのピクセルサイズ(縦向き補正後)。オーバーレイの座標変換に使う
    @Published private(set) var frameSize: CGSize = .zero
    @Published private(set) var isTorchOn = false
    /// シャッター音「なし」のときに、この端末で使う撮影方法。カメラの準備が終わるまでは .unknown
    @Published private(set) var silentCaptureMethod: SilentCaptureMethod = .unknown

    let session = AVCaptureSession()

    private let sessionQueue = DispatchQueue(label: "ReceiptScanner.camera.session")
    private let videoQueue = DispatchQueue(label: "ReceiptScanner.camera.video")
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private var device: AVCaptureDevice?
    private var isConfigured = false

    private var frameCounter = 0
    /// 何フレームごとに検出を走らせるか(負荷軽減)
    private let detectionInterval = 3
    private var smoothedQuad: Quad?
    private var missCount = 0

    private var photoCompletion: ((Result<CIImage, Error>) -> Void)?

    /// 設定でシャッター音「なし」が選ばれているか。sessionQueue 上でのみ読み書きする
    private var silentPreferred = false
    /// Live Photos の動画部分を書き出す一時ファイルの名前の先頭。動画は使わないので、書き出しが終わったら消す
    private static let livePhotoMoviePrefix = "ReceiptScanner-livephoto-"

    // MARK: - 開始 / 停止

    func start() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.requestAuthorizationIfNeeded { granted in
                guard granted else {
                    DispatchQueue.main.async { self.status = .unauthorized }
                    return
                }
                self.sessionQueue.async {
                    if !self.isConfigured {
                        self.configureSession()
                        if self.isConfigured {
                            CameraManager.removeLivePhotoMovies()
                            self.publishSilentCaptureMethod()
                        }
                    }
                    guard self.isConfigured else { return }
                    // Live Photos 撮影の切り替えは時間がかかるので、セッションを動かす前に済ませる
                    self.applyLivePhotoConfiguration()
                    if !self.session.isRunning {
                        self.session.startRunning()
                    }
                    DispatchQueue.main.async { self.status = .running }
                }
            }
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning {
                self.session.stopRunning()
            }
            DispatchQueue.main.async {
                self.status = .idle
                self.liveQuad = nil
            }
        }
    }

    private func requestAuthorizationIfNeeded(completion: @escaping (Bool) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            completion(true)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                completion(granted)
            }
        default:
            completion(false)
        }
    }

    // MARK: - セッション構成

    private func configureSession() {
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        session.sessionPreset = .photo

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            DispatchQueue.main.async { self.status = .failed("背面カメラを初期化できませんでした。") }
            return
        }
        session.addInput(input)
        self.device = device

        // 連続オートフォーカス(近距離の紙面向き)
        if (try? device.lockForConfiguration()) != nil {
            if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            if device.isAutoFocusRangeRestrictionSupported {
                device.autoFocusRangeRestriction = .near
            }
            device.unlockForConfiguration()
        }

        guard session.canAddOutput(photoOutput) else {
            DispatchQueue.main.async { self.status = .failed("写真出力を追加できませんでした。") }
            return
        }
        session.addOutput(photoOutput)
        photoOutput.maxPhotoQualityPrioritization = .quality

        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
        if session.canAddOutput(videoOutput) {
            session.addOutput(videoOutput)
        }

        // アプリは縦向き固定なので、両方の出力を縦向きに揃える
        CameraManager.applyPortraitRotation(to: videoOutput.connection(with: .video))
        CameraManager.applyPortraitRotation(to: photoOutput.connection(with: .video))

        isConfigured = true
    }

    /// 接続を縦向き(90°)にする。iOS 17 以降は videoRotationAngle、それ以前は videoOrientation を使う
    static func applyPortraitRotation(to connection: AVCaptureConnection?) {
        guard let connection else { return }
        if #available(iOS 17.0, *) {
            if connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
            }
        } else {
            if connection.isVideoOrientationSupported {
                connection.videoOrientation = .portrait
            }
        }
    }

    // MARK: - ライト

    func toggleTorch() {
        sessionQueue.async { [weak self] in
            guard let self, let device = self.device, device.hasTorch else { return }
            do {
                try device.lockForConfiguration()
                let newMode: AVCaptureDevice.TorchMode = device.torchMode == .on ? .off : .on
                if device.isTorchModeSupported(newMode) {
                    device.torchMode = newMode
                }
                device.unlockForConfiguration()
                let isOn = device.torchMode == .on
                DispatchQueue.main.async { self.isTorchOn = isOn }
            } catch {
                // ライト切り替えの失敗は致命的ではないので無視する
            }
        }
    }

    // MARK: - 撮影

    /// 静止画を撮影する。結果は EXIF の向きを適用済みの CIImage。
    ///
    /// `silent` が true のときは、シャッター音を鳴らさない方法で撮影する。どの方法でも写真として撮影するので解像度は同じ。
    /// - 標準のシャッター音を消せる端末(iOS 18 以降で、消音が認められている地域)では、音だけを止めて撮影する
    /// - 消せない端末では Live Photos として撮影し、写真の部分だけを使う(Live Photos の撮影ではシャッター音が鳴らない)
    /// - どちらも使えない端末では、通常どおり撮影する(音は鳴る)
    func capturePhoto(silent: Bool = false, completion: @escaping (Result<CIImage, Error>) -> Void) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            guard self.session.isRunning else {
                DispatchQueue.main.async {
                    completion(.failure(CameraError.sessionNotRunning))
                }
                return
            }
            self.photoCompletion = completion
            let settings = AVCapturePhotoSettings()
            settings.photoQualityPrioritization = .quality
            settings.flashMode = .off
            if silent {
                if self.canSuppressShutterSound {
                    // 消音に対応していない端末で有効にすると例外になるので、対応を確認してから指定する
                    if #available(iOS 18.0, *) {
                        settings.isShutterSoundSuppressionEnabled = true
                    }
                } else if self.photoOutput.isLivePhotoCaptureEnabled {
                    // 動画の書き出し先を指定すると Live Photos としての撮影になる
                    settings.livePhotoMovieFileURL = CameraManager.makeLivePhotoMovieURL()
                }
            }
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    /// 標準のシャッター音を止められるか。iOS 18 以降で、消音が認められている地域の端末だけ true になる
    private var canSuppressShutterSound: Bool {
        if #available(iOS 18.0, *) {
            return photoOutput.isShutterSoundSuppressionSupported
        }
        return false
    }

    // MARK: - シャッター音なしの撮影方法

    /// 設定のシャッター音「なし」が選ばれているかを伝える。
    /// 標準のシャッター音を消せない端末では、「なし」の間だけ Live Photos 撮影を有効にする。
    /// 「あり」のときは無効に戻すので、撮影の構成は v004 までと同じになる
    func setSilentPreferred(_ silent: Bool) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.silentPreferred = silent
            guard self.isConfigured else { return }
            self.applyLivePhotoConfiguration()
        }
    }

    /// Live Photos 撮影の有効 / 無効を、現在の設定に合わせる。sessionQueue 上で呼ぶ
    private func applyLivePhotoConfiguration() {
        let wanted = silentPreferred
            && !canSuppressShutterSound
            && photoOutput.isLivePhotoCaptureSupported
        guard photoOutput.isLivePhotoCaptureEnabled != wanted else { return }
        session.beginConfiguration()
        photoOutput.isLivePhotoCaptureEnabled = wanted
        session.commitConfiguration()
    }

    /// この端末で使えるシャッター音なしの撮影方法を調べて公開する。sessionQueue 上で呼ぶ
    private func publishSilentCaptureMethod() {
        let method: SilentCaptureMethod
        if canSuppressShutterSound {
            method = .suppression
        } else if photoOutput.isLivePhotoCaptureSupported {
            method = .livePhoto
        } else {
            method = .unavailable
        }
        DispatchQueue.main.async { self.silentCaptureMethod = method }
    }

    private static func makeLivePhotoMovieURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(livePhotoMoviePrefix + UUID().uuidString + ".mov")
    }

    /// 前回までに残った Live Photos の動画ファイルを消す
    private static func removeLivePhotoMovies() {
        let fileManager = FileManager.default
        let directory = fileManager.temporaryDirectory
        guard let names = try? fileManager.contentsOfDirectory(atPath: directory.path) else { return }
        for name in names where name.hasPrefix(livePhotoMoviePrefix) {
            try? fileManager.removeItem(at: directory.appendingPathComponent(name))
        }
    }

    enum CameraError: LocalizedError {
        case sessionNotRunning
        case noImageData

        var errorDescription: String? {
            switch self {
            case .sessionNotRunning: return "カメラが起動していません。"
            case .noImageData: return "撮影データを取得できませんでした。"
            }
        }
    }
}

// MARK: - ライブ検出

extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput,
                       didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        frameCounter += 1
        guard frameCounter % detectionInterval == 0,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        let size = CGSize(width: CVPixelBufferGetWidth(pixelBuffer),
                          height: CVPixelBufferGetHeight(pixelBuffer))
        let detected = ReceiptDetector.detect(in: pixelBuffer)

        // 検出のぶれを抑えるため、前回値と補間する。数フレーム連続で外れたら消す。
        if let detected {
            missCount = 0
            if let previous = smoothedQuad {
                smoothedQuad = previous.interpolated(to: detected, amount: 0.35)
            } else {
                smoothedQuad = detected
            }
        } else {
            missCount += 1
            if missCount >= 3 {
                smoothedQuad = nil
            }
        }

        let quadToPublish = smoothedQuad
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if self.frameSize != size { self.frameSize = size }
            self.liveQuad = quadToPublish
        }
    }
}

// MARK: - 撮影結果

extension CameraManager: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingPhoto photo: AVCapturePhoto,
                     error: Error?) {
        let completion = photoCompletion
        photoCompletion = nil

        if let error {
            DispatchQueue.main.async { completion?(.failure(error)) }
            return
        }
        guard let data = photo.fileDataRepresentation(),
              let image = CIImage(data: data, options: [.applyOrientationProperty: true]) else {
            DispatchQueue.main.async { completion?(.failure(CameraError.noImageData)) }
            return
        }
        DispatchQueue.main.async { completion?(.success(image)) }
    }

    /// Live Photos として撮影したときに、動画部分の書き出しが終わると呼ばれる。
    /// このアプリは写真の部分だけを使うので、動画ファイルはすぐに消す
    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingLivePhotoToMovieFileAt outputFileURL: URL,
                     duration: CMTime,
                     photoDisplayTime: CMTime,
                     resolvedSettings: AVCaptureResolvedPhotoSettings,
                     error: Error?) {
        try? FileManager.default.removeItem(at: outputFileURL)
    }
}
