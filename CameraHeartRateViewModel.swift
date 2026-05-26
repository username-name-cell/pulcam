import AVFoundation
import Combine
import CoreImage
import SwiftUI
import Vision

/// 主线程隔离，用于管理摄像头心率测量逻辑的 ViewModel
@MainActor
final class CameraHeartRateViewModel: NSObject, ObservableObject {
    // ========== UI 相关属性 ==========

    /// 当前检测到的心率值（bpm），可为 nil 表示未检测到
    @Published var bpm: Double?
    /// 当前信号质量（0~1），值越高表示信号越好
    @Published var quality: Double = 0
    /// 最近测得的脉搏波形（用于绘图）
    @Published var waveform: [Double] = []
    /// 状态提示文本（显示在 UI 上）
    @Published var statusText = "准备摄像头"
    /// 实测帧率（fps），用于反馈采集速率是否正常
    @Published var measuredFPS: Double = 0
    /// 是否显示摄像头预览
    @Published var showsCameraPreview = true

    // ========== 核心采集与信号处理对象 ==========

    /// 摄像头会话对象，负责采集视频数据（非隔离，线程安全）
    nonisolated let session = AVCaptureSession()
    /// 处理窗口时长，单位秒
    let windowSeconds: Double = 12

    /// rPPG 信号处理器，用于提取脉搏信号（非隔离，线程安全）
    private nonisolated let processor = RPPGProcessor(windowSeconds: 12, minBPM: 45, maxBPM: 180)
    /// 视频帧采集队列
    private nonisolated let sampleQueue = DispatchQueue(label: "camera.rppg.sample")
    /// 会话配置队列，避免主线程阻塞
    private nonisolated let sessionQueue = DispatchQueue(label: "camera.rppg.session")
    /// 视频输出对象
    private nonisolated let output = AVCaptureVideoDataOutput()
    /// 人脸检测请求
    nonisolated(unsafe) private let faceRequest = VNDetectFaceRectanglesRequest()
    /// 最近一次检测到的人脸
    nonisolated(unsafe) private var lastFaceObservation: VNFaceObservation?
    /// 已处理的帧数
    nonisolated(unsafe) private var frameCount = 0
    /// 摄像头是否已配置完成
    nonisolated(unsafe) private var isConfigured = false
    /// 模拟器 demo 任务，用于模拟心率信号
    private var demoTask: Task<Void, Never>?

    // ========== 只读属性，提供格式化文本 ==========

    /// 显示心率的文本（未测量时为“--”）
    var bpmText: String {
        guard let bpm else { return "--" }
        return "\(Int(bpm.rounded()))"
    }

    /// 显示帧率的文本（未测量时为“--”）
    var fpsText: String {
        measuredFPS > 0 ? "\(Int(measuredFPS.rounded()))" : "--"
    }

    /// 根据信号质量返回文本标签
    var qualityLabel: String {
        switch quality {
        case 0.55...:
            return "信号好"
        case 0.28..<0.55:
            return "信号一般"
        default:
            return "寻找脉搏"
        }
    }

    /// 根据信号质量显示不同 SF Symbol
    var qualityIcon: String {
        quality > 0.55 ? "checkmark.circle.fill" : "dot.radiowaves.left.and.right"
    }

    // ========== 相机权限与启动 ==========

    /// 请求摄像头权限，并在授权后启动采集
    func requestCameraAccess() async {
        #if targetEnvironment(simulator)
        // 模拟器环境下，走演示模式
        startSimulatorDemo()
        #else
        // 真机环境下判断权限
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            start()
        case .notDetermined:
            // 首次请求
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            granted ? start() : showDeniedState()
        default:
            // 拒绝或受限
            showDeniedState()
        }
        #endif
    }

    // ========== 演示模式（模拟器专用） ==========

    /// 启动模拟信号 demo（供模拟器体验 UI）
    private func startSimulatorDemo() {
        guard demoTask == nil else { return }

        showsCameraPreview = false
        bpm = 72
        quality = 0.82
        measuredFPS = 30
        statusText = "模拟器演示模式：真机运行时会开启摄像头测量"

        // 启动异步任务定期生成假心率波形
        demoTask = Task { [weak self] in
            var tick = 0.0
            while !Task.isCancelled {
                guard let self else { return }
                let pulse = (0..<160).map { index in
                    let phase = (Double(index) + tick) / 30.0
                    return sin(phase * 2 * Double.pi * 1.2) + 0.18 * sin(phase * 2 * Double.pi * 2.4)
                }

                await MainActor.run {
                    self.waveform = pulse
                    self.bpm = 72 + 2 * sin(tick / 28.0)
                }

                tick += 1
                try? await Task.sleep(for: .milliseconds(80))
            }
        }
    }

    // ========== 真机启动采集会话 ==========

    /// 启动相机采集（UI 状态提示 + 线程启动）
    private func start() {
        statusText = "把脸放在画面中央"
        // 在 sessionQueue 上异步配置和启动会话
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.configureSessionIfNeeded()
            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    /// 显示无权限状态
    private func showDeniedState() {
        statusText = "需要相机权限才能测量心率"
    }

    // ========== 会话配置 ==========

    /// 配置摄像头采集会话（仅配置一次，线程安全）
    private nonisolated func configureSessionIfNeeded() {
        guard !isConfigured else { return }

        session.beginConfiguration()
        session.sessionPreset = .high

        // 获取前置摄像头，并创建输入对象
        guard
            let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
            let input = try? AVCaptureDeviceInput(device: camera),
            session.canAddInput(input)
        else {
            // 摄像头打开失败，通知主线程显示错误
            Task { @MainActor in
                statusText = "无法打开前置摄像头"
            }
            session.commitConfiguration()
            return
        }

        session.addInput(input)

        // 配置输出（视频格式、丢弃延迟帧、设置代理）
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        output.setSampleBufferDelegate(self, queue: sampleQueue)

        // 添加输出到会话，并设置视频方向和镜像
        if session.canAddOutput(output) {
            session.addOutput(output)
            output.connection(with: .video)?.videoRotationAngle = 90
            output.connection(with: .video)?.isVideoMirrored = true
        }

        session.commitConfiguration()
        isConfigured = true
    }

    // ========== 视频帧处理回调 ==========

    /// 视频帧输出代理，处理每一帧视频
    nonisolated func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        // 获取像素缓冲区与时间戳
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let timestamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        handleFrame(pixelBuffer: pixelBuffer, timestamp: timestamp)
    }

    /// 处理视频帧：人脸检测、皮肤采样、信号处理
    private nonisolated func handleFrame(pixelBuffer: CVPixelBuffer, timestamp: Double) {
        frameCount += 1
        // 每隔 8 帧检测一次人脸，或上一次没有检测到
        if frameCount % 8 == 0 || lastFaceObservation == nil {
            lastFaceObservation = detectFace(in: pixelBuffer)
        }

        // 没检测到人脸
        guard let face = lastFaceObservation else {
            Task { @MainActor in
                statusText = "未检测到人脸"
            }
            return
        }

        // 在人脸区域采集平均 RGB 作为皮肤信号
        guard let rgb = SkinSampler.averageRGB(in: pixelBuffer, faceBoundingBox: face.boundingBox) else {
            Task { @MainActor in
                statusText = "皮肤区域太暗或太小"
            }
            return
        }

        // 添加样本，处理脉搏信号
        processor.addSample(timestamp: timestamp, rgb: rgb)
        let pulse = processor.latestPulse(maxCount: 160)
        let estimate = processor.estimate()

        // 更新 UI 状态与波形
        Task { @MainActor in
            waveform = pulse

            if let estimate {
                bpm = estimate.bpm
                quality = estimate.quality
                measuredFPS = estimate.fps
                statusText = estimate.quality > 0.28 ? "正在实时测量" : "请减少晃动并保持光线稳定"
            } else {
                statusText = "正在收集颜色信号"
            }
        }
    }

    /// 用 Vision 框架检测人脸，返回最大面积的人脸
    private nonisolated func detectFace(in pixelBuffer: CVPixelBuffer) -> VNFaceObservation? {
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .leftMirrored)
        do {
            try handler.perform([faceRequest])
            // 选择面积最大的人脸框
            return faceRequest.results?.max(by: {
                $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height
            })
        } catch {
            return nil
        }
    }
}

// ========== 视频输出代理扩展 ==========

extension CameraHeartRateViewModel: AVCaptureVideoDataOutputSampleBufferDelegate {}

