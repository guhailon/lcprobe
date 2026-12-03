import Foundation
import UIKit

/// N1 URL Scheme 查询：qishui / qqmusic / orpheus 三个 scheme 只做 canOpenURL 查询，绝不 openURL。
///
/// 前提：Info.plist 已声明 LSApplicationQueriesSchemes，否则未声明的 scheme 查询恒为 false。
/// 判据：true 只证明装了且 scheme 存在，不能证明能查在播；false 可能是没装，也可能是未声明。
final class URLSchemeProbe {

    static let id = "N1"
    static let title = "N1 URL Scheme 查询"

    private static let schemes = ["qishui", "qqmusic", "orpheus"]

    static func run(log: LogStore, completion: @escaping (ProbeOutcome, String) -> Void) {
        log.log("[N1] 开始：只查询 canOpenURL，绝不 openURL")
        var lines: [String] = []
        for scheme in schemes {
            guard let url = URL(string: scheme + "://") else {
                lines.append("\(scheme):// 构造 URL 失败")
                log.log("[N1] \(scheme):// 构造 URL 失败")
                continue
            }
            let canOpen = UIApplication.shared.canOpenURL(url)
            let line = "\(scheme):// canOpenURL=\(canOpen)"
            lines.append(line)
            log.log("[N1] \(line)（只查询，未 openURL）")
        }
        log.log("[N1] 判据：true 只证明装了且 scheme 存在，不能证明能查在播；未在 LSApplicationQueriesSchemes 声明的 scheme 查询恒为 false")
        let summary = "scheme 查询：" + lines.joined(separator: "；")
        completion(.passed, summary)
    }
}
