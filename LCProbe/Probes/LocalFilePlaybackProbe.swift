import AVFoundation
import Foundation
import UIKit
import UniformTypeIdentifiers

/// N7 本地文件放歌：UIDocumentPicker 选一个本地音频文件（public.audio），AVPlayer 播。
///
/// 记 picker 能不能打开、播起来没有、duration、currentTime 走不走。
/// 判据：能播＝「让用户在 LCLyrics 里自己放歌」这条路通（歌是 LCLyrics 自己放的，自然知道在放什么）。
/// 注意：只读用户亲手选的文件，不碰别的 App 的文件。
final class LocalFilePlaybackProbe {

    static let id = "N7"
    static let title = "N7 本地文件放歌"

    /// 正在进行的选文件：run() 返回后仍需有人持有 LocalFilePlaybackRunState
    ///（picker delegate 与 AVPlayer 都挂在它身上，释放就全哑火；与 T6 同病根）。
    fileprivate static var activeRun: LocalFilePlaybackRunState?

    static func run(log: LogStore, completion: @escaping (ProbeOutcome, String) -> Void) {
        log.log("[N7] 开始：即将打开文件选择器，请选一个本地音频文件（mp3 / m4a 等）")
        if activeRun != nil {
            completion(.notTestable("已有一次选文件在进行"), "已有一次选文件在进行")
            return
        }
        let state = LocalFilePlaybackRunState(log: log, completion: completion)
        activeRun = state
        state.start()
    }
}

/// N7 的一次选文件＋播放全过程：持有 picker delegate 与 AVPlayer，直到采样完才释放。
/// completion 只调一次。
private final class LocalFilePlaybackRunState: NSObject, UIDocumentPickerDelegate {

    private let log: LogStore
    private let completion: (ProbeOutcome, String) -> Void
    private let startTime = Date()

    private var finished = false
    private var player: AVPlayer?
    private var pickedURL: URL?
    private var accessGranted = false
    private var times: [TimeInterval] = []

    init(log: LogStore, completion: @escaping (ProbeOutcome, String) -> Void) {
        self.log = log
        self.completion = completion
    }

    deinit {
        log.log("[N7] 选文件状态已释放")
        if accessGranted, let url = pickedURL {
            url.stopAccessingSecurityScopedResource()
        }
    }

    func start() {
        guard let presenter = Self.topViewController() else {
            finish(.notTestable("找不到可弹出文件选择器的界面"), summary: "找不到可弹出文件选择器的界面")
            return
        }
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.audio])
        picker.delegate = self
        picker.allowsMultipleSelection = false
        log.log("[N7] 文件选择器已打开，请选一个音频文件")
        presenter.present(picker, animated: true)
    }

    /// 最顶上的 view controller：从 key window 的 root 开始，沿 presented 链走到头。
    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap { $0.windows }
        guard let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first else { return nil }
        var top = window.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }

    // MARK: - UIDocumentPickerDelegate

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else {
            finish(.notTestable("未选到文件"), summary: "未选到文件")
            return
        }
        pickedURL = url
        accessGranted = url.startAccessingSecurityScopedResource()
        log.log("[N7] 选到文件：\(url.lastPathComponent)（security-scoped 访问：\(accessGranted ? "已取得" : "未取得，仍尝试直接播")）")
        play(url: url)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        finish(.notTestable("用户取消了文件选择"), summary: "用户取消了文件选择")
    }

    private func play(url: URL) {
        let player = AVPlayer(url: url)
        self.player = player
        player.play()
        log.log("[N7] AVPlayer 已 play，开始采样 currentTime（1 秒 / 3 秒 / 5 秒）")
        for delay in [1.0, 3.0, 5.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.sample(at: delay)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.5) { [weak self] in
            self?.finishPlayback()
        }
    }

    private func sample(at delay: TimeInterval) {
        guard !finished, let player else { return }
        let time = player.currentTime().seconds
        let rate = player.rate
        times.append(time)
        log.log("[N7] 采样 \(Int(delay)) 秒：currentTime=\(String(format: "%.2f", time)) rate=\(rate)")
    }

    private func finishPlayback() {
        guard !finished, let player else { return }
        let duration = player.currentItem?.duration.seconds ?? Double.nan
        let durationText = duration.isNaN ? "未知" : String(format: "%.1f 秒", duration)
        let timeAdvanced = (times.max() ?? 0) > (times.min() ?? 0)
        let rate = player.rate
        player.pause()
        let verdict: String
        if timeAdvanced && rate > 0 {
            verdict = "能播（currentTime 在走，rate>0）＝「让用户在 LCLyrics 里自己放歌」这条路通"
        } else {
            verdict = "播不起来（currentTime 没走或 rate=0）＝这条路不通"
        }
        let summary = "duration=\(durationText)，currentTime 采样：\(times.map { String(format: "%.1f", $0) }.joined(separator: " → "))，rate=\(rate)；\(verdict)"
        log.log("[N7] \(summary)")
        finish(.passed, summary: summary)
    }

    private func finish(_ outcome: ProbeOutcome, summary: String) {
        guard !finished else { return }
        finished = true
        player?.pause()
        player = nil
        log.log("[N7] 结束：\(summary)")
        LocalFilePlaybackProbe.activeRun = nil
        completion(outcome, summary)
    }
}
