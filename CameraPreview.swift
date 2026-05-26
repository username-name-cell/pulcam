import AVFoundation
import SwiftUI

/// 用于 SwiftUI 显示摄像头预览的 UIViewRepresentable 封装
struct CameraPreview: UIViewRepresentable {
    /// 摄像头采集会话
    let session: AVCaptureSession

    /// 创建并配置底层 UIView（即 PreviewView）
    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        // 绑定会话到预览层
        view.videoPreviewLayer.session = session
        // 设置填充方式为裁剪填充
        view.videoPreviewLayer.videoGravity = .resizeAspectFill
        return view
    }

    /// 会话变更时更新预览层
    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.videoPreviewLayer.session = session
    }
}

/// 实际显示摄像头画面的 UIView 子类，底层为 AVCaptureVideoPreviewLayer
final class PreviewView: UIView {
    /// 指定使用 AVCaptureVideoPreviewLayer 作为底层渲染图层
    override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }

    /// 快捷访问 videoPreviewLayer 属性
    var videoPreviewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }
}
