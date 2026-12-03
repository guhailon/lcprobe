import Foundation
import MusicKit

/// N5 MusicKit 在播读取：汽水音乐播放时读 ApplicationMusicPlayer.shared 的
/// playbackStatus 与 queue.currentEntry（歌名 / 歌手），另读 MusicAuthorization.currentStatus。
///
/// 只读，不弹窗要授权（绝不调 request()）。判据：notPlaying／nil＝MusicKit 只看得到 Apple Music。
final class MusicKitProbe {

    static let id = "N5"
    static let title = "N5 MusicKit 在播读取"

    static func run(log: LogStore, completion: @escaping (ProbeOutcome, String) -> Void) {
        log.log("[N5] 开始：请先在汽水音乐里放一首歌，再点运行；只读，不弹窗要授权")

        let authStatus: String
        switch MusicAuthorization.currentStatus {
        case .authorized: authStatus = "authorized"
        case .denied: authStatus = "denied"
        case .restricted: authStatus = "restricted"
        case .notDetermined: authStatus = "notDetermined"
        @unknown default: authStatus = "unknown"
        }
        log.log("[N5] MusicAuthorization.currentStatus=\(authStatus)（只读，未弹窗要授权）")

        let player = ApplicationMusicPlayer.shared
        let status: String
        switch player.playbackStatus {
        case .playing: status = "playing"
        case .paused: status = "paused"
        case .stopped: status = "stopped"
        case .interrupted: status = "interrupted"
        @unknown default: status = "unknown"
        }
        let entry = player.queue.currentEntry
        let title = entry?.item?.title ?? "nil"
        let artist = (entry?.item as? Song)?.artist ?? "nil"
        log.log("[N5] ApplicationMusicPlayer playbackStatus=\(status)")
        log.log("[N5] queue.currentEntry title=\(title) artist=\(artist)")

        let verdict: String
        if status == "playing" || title != "nil" {
            verdict = "MusicKit 读到了在播信息（见上两行），需对照看是不是汽水音乐的歌"
        } else {
            verdict = "notPlaying／nil＝MusicKit 只看得到 Apple Music（判据）"
        }
        log.log("[N5] 判据：\(verdict)")
        let summary = "授权状态=\(authStatus)，playbackStatus=\(status)，title=\(title)，artist=\(artist)；\(verdict)"
        completion(.passed, summary)
    }
}
