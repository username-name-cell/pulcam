//
//  ContentView.swift
//  a
//
//  Created by Tsiny Zhang on 5/8/26.
//

import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = CameraHeartRateViewModel()

    var body: some View {
        ZStack {
            if viewModel.showsCameraPreview {
                CameraPreview(session: viewModel.session)
                    .ignoresSafeArea()
            } else {
                simulatorBackdrop
            }

            LinearGradient(
                colors: [.black.opacity(0.72), .clear, .black.opacity(0.78)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                topPanel
                Spacer()
                bottomPanel
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 28)
        }
        .task {
            await viewModel.requestCameraAccess()
        }
    }

    private var simulatorBackdrop: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.06, green: 0.10, blue: 0.14),
                    Color(red: 0.03, green: 0.16, blue: 0.18),
                    Color(red: 0.10, green: 0.06, blue: 0.10)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            TimelineView(.animation) { timeline in
                Canvas { context, size in
                    let now = timeline.date.timeIntervalSinceReferenceDate
                    let center = CGPoint(x: size.width * 0.5, y: size.height * 0.42)

                    for ring in 0..<5 {
                        let progress = CGFloat((now * 0.28 + Double(ring) * 0.18).truncatingRemainder(dividingBy: 1))
                        let radius = 54 + progress * 220
                        let opacity = max(0, 0.18 - progress * 0.16)
                        let rect = CGRect(
                            x: center.x - radius,
                            y: center.y - radius,
                            width: radius * 2,
                            height: radius * 2
                        )
                        context.stroke(
                            Path(ellipseIn: rect),
                            with: .color(.mint.opacity(opacity)),
                            lineWidth: 2
                        )
                    }
                }
            }
        }
        .ignoresSafeArea()
    }

    private var topPanel: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                Text("rPPG 心率")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                Text(viewModel.statusText)
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.78))
            }

            Spacer()

            signalBadge
        }
        .foregroundStyle(.white)
    }

    private var signalBadge: some View {
        Label(viewModel.qualityLabel, systemImage: viewModel.qualityIcon)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: Capsule())
    }

    private var bottomPanel: some View {
        VStack(spacing: 18) {
            VStack(spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(viewModel.bpmText)
                        .font(.system(size: 76, weight: .black, design: .rounded))
                        .monospacedDigit()
                    Text("BPM")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white.opacity(0.72))
                }

                Text("保持脸部在画面中央，等待 10 秒左右获得稳定读数")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.72))
                    .multilineTextAlignment(.center)
            }

            PulseWaveView(samples: viewModel.waveform)
                .frame(height: 78)
                .padding(.horizontal, 4)

            HStack(spacing: 10) {
                MetricPill(title: "窗口", value: "\(Int(viewModel.windowSeconds))s", icon: "timer")
                MetricPill(title: "帧率", value: viewModel.fpsText, icon: "video")
                MetricPill(title: "算法", value: "POS", icon: "waveform.path.ecg")
            }
        }
        .foregroundStyle(.white)
    }
}

private struct MetricPill: View {
    let title: String
    let value: String
    let icon: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.headline)
            Text(value)
                .font(.subheadline.weight(.bold))
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.64))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct PulseWaveView: View {
    let samples: [Double]

    var body: some View {
        Canvas { context, size in
            guard samples.count > 1 else { return }

            let values = normalized(samples)
            var path = Path()

            for index in values.indices {
                let x = size.width * CGFloat(index) / CGFloat(max(values.count - 1, 1))
                let y = size.height * (0.5 - CGFloat(values[index]) * 0.42)
                if index == values.startIndex {
                    path.move(to: CGPoint(x: x, y: y))
                } else {
                    path.addLine(to: CGPoint(x: x, y: y))
                }
            }

            context.stroke(
                path,
                with: .linearGradient(
                    Gradient(colors: [.mint, .cyan, .white]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: size.width, y: 0)
                ),
                lineWidth: 3
            )
        }
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func normalized(_ values: [Double]) -> [Double] {
        let mean = values.reduce(0, +) / Double(values.count)
        let centered = values.map { $0 - mean }
        let peak = centered.map { abs($0) }.max() ?? 1
        guard peak > 0.000_001 else { return centered }
        return centered.map { $0 / peak }
    }
}

#Preview {
    ContentView()
}
