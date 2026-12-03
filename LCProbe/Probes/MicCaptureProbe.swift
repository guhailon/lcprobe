import AVFoundation
import Foundation

/// N3 麦克风拾音质量：汽水音乐扬声器外放时，采 10 秒麦克风，只测能不能采到够响的样。
///
/// 不调任何识别服务、不建账号。判据：采得到够响的样＝麦克风→识别服务这条路物理上通。
/// 够响标准（本次探针自定，只看数字）：峰值 ≥ 0.05 且非静音 buffer 占比 ≥ 30%。
/// 注意：.playAndRecord + setActive 可能压低汽水音乐音量（与 T6 同），以日志为准。
final class MicCaptureProbe {

    static let id = "N3"
    static let title = "N3 麦克风拾音质量"

    static let captureSeconds: TimeInterval = 10.0

    /// 非静音阈值：buffer RMS 高于它算非静音。
    static let silenceThreshold: Float = 0.005

    /// 正在进行的采样：run() 返回后仍需有人持有 MicCaptureRunState。
    /// 与 T6 同病根：局部变量一释放，tap 与超时 workItem 全哑火。
    fileprivate static var activeRun: MicCaptureRunState?

    static func run(log: LogStore, completion: @escaping (ProbeOutcome, String) -> Void) {
        log.log("[N3] 开始：请先在汽水音乐里放一首歌（扬声器外放），再点运行；采 10 秒麦克风")
        if activeRun != nil {
            completion(.notTestable("已有一次采样在进行"), "已有一次采样在进行")
            return
        }
        let state = MicCaptureRunState(log: log, completion: completion)
        activeRun = state
        state.start()
    }
}

/// N3 的一次采样全过程：持有 engine 直到 10 秒采完才释放。completion 只调一次。
private final class MicCaptureRunState {

    private let log: LogStore
    private let completion: (ProbeOutcome, String) -> Void
    private let engine = AVAudioEngine()
    private let startTime = Date()

    private var finished = false
    private var timeoutWorkItem: DispatchWorkItem?
    private var bufferCount = 0
    private var nonSilentCount = 0
    private var maxPeak: Float = 0
    private var sumRMS: Float = 0
    private var lastSecondLogged = 0

    init(log: LogStore, completion: @escaping (ProbeOutcome, String) -> Void) {
        self.log = log
        self.completion = completion
    }

    deinit {
        log.log("[N3] 采样状态已释放")
    }

    func start() {
        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.playAndRecord, mode: .default, options: [])
            try audioSession.setActive(true)
        } catch {
            finish(.notTestable("AVAudioSession 设 .playAndRecord 失败：\(error.localizedDescription)"),
                   summary: "AVAudioSession 设 .playAndRecord 失败：\(error.localizedDescription)")
            return
        }

        audioSession.requestRecordPermission { [weak self] granted in
            guard let self else { return }
            DispatchQueue.main.async {
                if !granted {
                    self.finish(.notTestable("麦克风权限被拒，无法采音"),
                                summary: "麦克风权限被拒，无法采音")
                    return
                }
                self.beginCapture()
            }
        }
    }

    private func beginCapture() {
        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        log.log("[N3] 麦克风输入格式：\(format)")

        inputNode.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
            guard let self else { return }
            guard let channelData = buffer.floatChannelData else { return }
            let channel = channelData[0]
            let frames = Int(buffer.frameLength)
            guard frames > 0 else { return }
            var peak: Float = 0
            var sumSquares: Float = 0
            for i in 0..<frames {
                let value = channel[i]
                let absValue = abs(value)
                if absValue > peak { peak = absValue }
                sumSquares += value * value
            }
            let rms = sqrt(sumSquares / Float(frames))
            bufferCount += 1
            sumRMS += rms
            if rms > MicCaptureProbe.silenceThreshold { nonSilentCount += 1 }
            if peak > maxPeak { maxPeak = peak }

            let elapsed = Date().timeIntervalSince(startTime)
            let second = Int(elapsed)
            if second > lastSecondLogged {
                lastSecondLogged = second
                let pct = bufferCount > 0 ? Double(nonSilentCount) / Double(bufferCount) * 100 : 0
                log.log("[N3] 第 \(second) 秒：已采 \(bufferCount) 个 buffer，非静音 \(String(format: "%.0f", pct))%，峰值 \(String(format: "%.3f", maxPeak))")
            }
        }

        do {
            engine.prepare()
            try engine.start()
        } catch {
            finish(.notTestable("AVAudioEngine 启动失败：\(error.localizedDescription)"),
                   summary: "AVAudioEngine 启动失败：\(error.localizedDescription)")
            return
        }
        log.log("[N3] 已开始采麦克风，采 \(Int(MicCaptureProbe.captureSeconds)) 秒…")

        let workItem = DispatchWorkItem { [weak self] in
            self?.finishCapture()
        }
        timeoutWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + MicCaptureProbe.captureSeconds, execute: workItem)
    }

    private func finishCapture() {
        guard !finished else { return }
        let elapsed = Date().timeIntervalSince(startTime)
        let meanRMS: Float = bufferCount > 0 ? sumRMS / Float(bufferCount) : 0
        let nonSilentPct = bufferCount > 0 ? Double(nonSilentCount) / Double(bufferCount) * 100 : 0
        let loudEnough = maxPeak >= 0.05 && nonSilentPct >= 30
        let verdict = loudEnough
            ? "够响（峰值 ≥ 0.05 且非静音占比 ≥ 30%）＝麦克风→识别服务这条路物理上通"
            : "不够响（峰值或非静音占比未达标准）＝麦克风采到的样太弱，识别服务这条路物理上不通"
        let summary = "采 \(String(format: "%.1f", elapsed)) 秒，共 \(bufferCount) 个 buffer，非静音 \(nonSilentCount) 个（\(String(format: "%.0f", nonSilentPct))%），平均 RMS \(String(format: "%.4f", meanRMS))，峰值 \(String(format: "%.3f", maxPeak))；\(verdict)"
        log.log("[N3] \(summary)")
        finish(.passed, summary: summary)
    }

    private func finish(_ outcome: ProbeOutcome, summary: String) {
        guard !finished else { return }
        finished = true
        timeoutWorkItem?.cancel()
        timeoutWorkItem = nil
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false)
        log.log("[N3] 结束：\(summary)")
        MicCaptureProbe.activeRun = nil
        completion(outcome, summary)
    }
}
