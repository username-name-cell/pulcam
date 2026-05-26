# pulcam
record skin color change to measure heart rate on iOS 

pulcam 是一个基于 iPhone 前置摄像头的视频心率测量 App。它通过采集面部皮肤颜色的细微变化，使用 rPPG（remote photoplethysmography，远程光电容积脉搏波）思路估算实时心率，并在界面中展示 BPM、信号质量、采样帧率和脉搏波形。

本项目用于学习、演示和实验，不应作为医疗诊断工具使用。

功能特性
前置摄像头实时预览
自动检测人脸区域
采样面部皮肤平均 RGB 信号
基于 POS 思路提取脉搏波形
实时估算心率 BPM
显示信号质量、帧率和测量窗口
模拟器下自动进入演示模式
支持 iPhone 和 iPad
运行环境
Xcode 26.1 或更高版本
iOS 17.6 或更高版本
推荐使用真机运行
摄像头采集不能在 iOS 模拟器中真实工作。本项目在模拟器中会显示模拟波形和固定心率，方便预览 UI；真实测量需要连接 iPhone 或 iPad。

权限说明
App 需要相机权限才能测量心率。项目已在生成的 Info.plist 配置中加入：

NSCameraUsageDescription = 需要使用摄像头采集面部颜色变化，用于通过 rPPG 估计心率。
首次运行时，系统会弹出相机权限请求。若用户拒绝权限，界面会提示需要相机权限。

项目结构
pulcam.xcodeproj
a/
  pulcamApp.swift                 App 入口
  ContentView.swift               主界面
  CameraHeartRateViewModel.swift  相机权限、采集会话和心率测量状态
  CameraPreview.swift             SwiftUI 相机预览封装
  RPPGProcessor.swift             rPPG 信号处理与 BPM 估算
  SkinSampler.swift               面部皮肤区域 RGB 采样
  Persistence.swift               Core Data 持久化模板
  a.xcdatamodeld                  Core Data 模型
  Assets.xcassets                 App 图标和主题色资源
核心流程
ContentView 创建并持有 CameraHeartRateViewModel。
页面出现后请求相机权限。
授权后启动 AVCaptureSession 并显示前置摄像头画面。
视频帧进入 captureOutput(_:didOutput:from:)。
使用 Vision 检测人脸区域。
SkinSampler 从人脸区域提取皮肤 RGB 平均值。
RPPGProcessor 基于最近约 12 秒的颜色信号估算心率。
UI 实时更新 BPM、信号质量、帧率和波形。
真机测量建议
使用前置摄像头。
保持脸部在画面中央。
光线尽量稳定，避免强背光。
测量时尽量减少头部和手机晃动。
等待约 10 秒，让算法积累足够信号。
构建方式
在 Xcode 中打开：

pulcam.xcodeproj
选择 pulcam scheme，并选择一台 iPhone 或 iPad 真机作为运行目标，然后点击 Run。
