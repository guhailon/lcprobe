import Foundation
import MediaPlayer
import MusicKit

/// N5 MusicKit + systemMusicPlayer 并排对照：汽水音乐（或任何 Apple Music 换皮，如 Layao／Livio）
/// 播放时，同一轮采样里同时采两边——
/// (a) systemMusicPlayer（LC 药丸认的唯一口子）与 (b) ApplicationMusicPlayer.shared（应用内播放器），
/// 各记 title／artist／playbackState，另读 MusicAuthorization.currentStatus。
/// 只读，不弹窗要授权（绝不调 request()）。
/// 判据：system 有歌＝走系统播放器（药丸跟得上）；只有 application 有歌＝走应用内播放器（药丸跟不上）。
final class MusicKitProbe {

    static let id = "N5"
    static let title = "N5 MusicKit 在播读取"

    static func run(log: LogStore, completion: @escaping (ProbeOutcome, String) -> Void) {
        log.log("[N5] 开始：请先在汽水音乐（或 Layao／Livio 等 Apple Music 换皮）里放一首歌，再点运行；只读，不弹窗要授权")

        let authStatus: String
        switch MusicAuthorization.currentStatus {
        case .authorized: authStatus = "authorized"
        case .denied: authStatus = "denied"
        case .restricted: authStatus = "restricted"
        case .notDetermined: authStatus = "notDetermined"
        @unknown default: authStatus = "unknown"
        }
        log.log("[N5] MusicAuthorization.currentStatus=\(authStatus)（只读，未弹窗要授权）")

        // ---------- (a) systemMusicPlayer：LC 药丸认的唯一口子 ----------
        let systemPlayer = MPMusicPlayerController.systemMusicPlayer
        let systemItem = systemPlayer.nowPlayingItem
        let systemTitle = systemItem?.title ?? "nil"
        let systemArtist = systemItem?.artist ?? "nil"
        let systemState: String
        switch systemPlayer.playbackState {
        case .playing: systemState = "playing"
        case .paused: systemState = "paused"
        case .stopped: systemState = "stopped"
        case .interrupted: systemState = "interrupted"
        case .seekingForward: systemState = "seekingForward"
        case .seekingBackward: systemState = "seekingBackward"
        @unknown default: systemState = "unknown"
        }
        log.log("[N5] (a) systemMusicPlayer：title=\(systemTitle) artist=\(systemArtist) playbackState=\(systemState) time=\(systemPlayer.currentPlaybackTime)")

        // ---------- (b) ApplicationMusicPlayer.shared：应用内播放器 ----------
        // WWDC26（Xcode 26.6 SDK 实测）：播放状态在 player.state.playbackStatus；
        // 当前曲目直接读 queue.currentEntry.title（歌名）与 .subtitle（歌手名），
        // entry.item 是个 enum（.song(Song) 等），不是 MusicItem，上面没有 .title。
        let appPlayer = ApplicationMusicPlayer.shared
        let appStatus: String
        switch appPlayer.state.playbackStatus {
        case .playing: appStatus = "playing"
        case .paused: appStatus = "paused"
        case .stopped: appStatus = "stopped"
        case .interrupted: appStatus = "interrupted"
        @unknown default: appStatus = "unknown"
        }
        let entry = appPlayer.queue.currentEntry
        let appTitle = entry?.title ?? "nil"
        let appArtist = entry?.subtitle ?? "nil"
        log.log("[N5] (b) ApplicationMusicPlayer：title=\(appTitle) artist=\(appArtist) playbackStatus=\(appStatus)")

        // ---------- 并排判据 ----------
        let verdict: String
        if systemTitle != "nil" {
            verdict = "system 有歌＝走系统播放器（药丸跟得上）"
        } else if appTitle != "nil" {
            verdict = "只有 application 有歌＝走应用内播放器（药丸跟不上，哪怕控制中心能显示）"
        } else {
            verdict = "两边都没读到歌（notPlaying／nil＝MusicKit 只看得到 Apple Music；或当前没在放）"
        }
        log.log("[N5] 判据：\(verdict)")
        let summary = "授权状态=\(authStatus)；(a) system：title=\(systemTitle)，state=\(systemState)；(b) application：title=\(appTitle)，status=\(appStatus)；\(verdict)"
        completion(.passed, summary)
    }
}
