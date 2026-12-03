import Foundation

/// N6 分享链接转发：接收端。
///
/// App 入口（LCProbeApp）用 .onOpenURL 把收到的 URL 全串＋时间戳写进日志；
/// 本探针只汇报「收到过没有、收到的是什么」，不主动拉取、不跳转。
/// 判据（靠 Lee 手动测）：从汽水音乐分享一首歌、走 LC 分享菜单选 LCProbe，
/// 日志里出现该 URL＝LC 会把分享链接经 openURL 转给客体（分享路线通）；没出现＝死。
final class ReceivedURLStore: ObservableObject {

    static let shared = ReceivedURLStore()

    @Published private(set) var lastURL: String?
    @Published private(set) var lastReceivedAt: Date?

    func record(_ urlString: String, at date: Date) {
        DispatchQueue.main.async {
            self.lastURL = urlString
            self.lastReceivedAt = date
        }
    }
}

final class ShareLinkProbe {

    static let id = "N6"
    static let title = "N6 分享链接转发"

    /// App 入口收到 openURL 时调：只记全串＋时间戳，不跳转、不处理。
    static func record(url: URL) {
        let now = Date()
        LogStore.shared.log("[N6] 收到 openURL：\(url.absoluteString)")
        ReceivedURLStore.shared.record(url.absoluteString, at: now)
    }

    static func run(log: LogStore, completion: @escaping (ProbeOutcome, String) -> Void) {
        log.log("[N6] 手动测试：在汽水音乐里分享一首歌 → 分享菜单选 LCProbe → 再点本项，看日志里有没有该 URL")
        if let url = ReceivedURLStore.shared.lastURL,
           let at = ReceivedURLStore.shared.lastReceivedAt {
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm:ss"
            formatter.locale = Locale(identifier: "en_US_POSIX")
            let summary = "已收到分享链接：\(url)（\(formatter.string(from: at)) 收到）"
            log.log("[N6] \(summary)")
            completion(.passed, summary)
        } else {
            let summary = "尚未收到任何分享链接（先在汽水音乐分享一首歌选 LCProbe，再点本项）"
            log.log("[N6] \(summary)")
            completion(.notTestable(summary), summary)
        }
    }
}
