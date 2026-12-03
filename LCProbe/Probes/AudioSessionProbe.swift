import AVFoundation
import Foundation

/// N2 AVAudioSession 在播检测：只读，不改状态。
///
/// 读 isOtherAudioPlaying（别的 App 在放音吗）、currentRoute（输出 / 输入端口）、
/// secondaryAudioShouldBeSilencedHint、category。只读，不 setActive、不改 category。
/// 判据：能认「在放」、认不出歌名。
final class AudioSessionProbe {

    static let id = "N2"
    static let title = "N2 AVAudioSession 在播检测"

    static func run(log: LogStore, completion: @escaping (ProbeOutcome, String) -> Void) {
        log.log("[N2] 开始：请先在汽水音乐里放一首歌（扬声器外放），再点运行")
        let session = AVAudioSession.sharedInstance()
        let other = session.isOtherAudioPlaying
        let hint = session.secondaryAudioShouldBeSilencedHint
        let category = session.category.rawValue
        let route = session.currentRoute
        let outputs = route.outputs.map { "\($0.portType.rawValue)(\($0.portName))" }
        let inputs = route.inputs.map { "\($0.portType.rawValue)(\($0.portName))" }
        log.log("[N2] isOtherAudioPlaying=\(other)")
        log.log("[N2] secondaryAudioShouldBeSilencedHint=\(hint)")
        log.log("[N2] category=\(category)")
        log.log("[N2] 输出路由：\(outputs.isEmpty ? "无" : outputs.joined(separator: "、"))")
        log.log("[N2] 输入路由：\(inputs.isEmpty ? "无" : inputs.joined(separator: "、"))")
        let verdict = other ? "在放（别的 App 有音频在播），但认不出歌名" : "没检测到别的 App 在放音频"
        log.log("[N2] 判据：\(verdict)")
        let summary = "isOtherAudioPlaying=\(other)，输出：\(outputs.isEmpty ? "无" : outputs.joined(separator: "、"))，secondaryAudioShouldBeSilencedHint=\(hint)；\(verdict)"
        completion(.passed, summary)
    }
}
