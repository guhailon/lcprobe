import Foundation

/// N4 汽水音乐容器扫描：T8(b) 的做法，bundle 特征加 "soda"、"qishui"（com.soda.music），
/// QQ 音乐顺带重扫一次。只列 Documents／Library/Preferences 下的文件名，
/// 找含播放状态特征的文件名，绝不读内容。
///
/// 用法：先在 LC 内放汽水音乐 → 跑一次；再放 QQ 音乐 → 再跑一次；两次日志对照。
final class SodaContainerProbe {

    static let id = "N4"
    static let title = "N4 汽水音乐容器扫描"

    /// bundle ID 特征：用于在容器目录里认出汽水音乐与 QQ 音乐。
    private static let targetBundleHints = ["soda", "qishui", "qqmusic"]

    /// 文件名特征：只记文件名，不读内容。
    private static let playbackFileHints = ["play", "nowplaying", "player", "state", "recent", "history"]

    static func run(log: LogStore, completion: @escaping (ProbeOutcome, String) -> Void) {
        log.log("[N4] 开始：汽水音乐（com.soda.music）容器扫描，QQ 音乐顺带重扫；只列文件名，不读内容")
        log.log("[N4] 注意：一次 run 只采当前正在播的一个 App；汽水音乐与 QQ 音乐各跑一次")

        let (containerRoot, containerNote) = resolveContainerRoot(log: log)
        guard let root = containerRoot else {
            let summary = "容器根目录推断不出来，做不了：\(containerNote)"
            log.log("[N4] \(summary)")
            completion(.notTestable(summary), summary)
            return
        }
        let summary = inspectGuestContainers(root: root, log: log)
        log.log("[N4] 结论：passed（只记文件名，未读内容）")
        completion(.passed, summary)
    }

    // MARK: - 容器根目录推断（与 T8(b) 同法）

    /// 按报告 §3.4：数据容器在 Documents/Data/Application/<UUID>/，
    /// 或 App Group 下 LiveContainer/Data/Application/<UUID>/；
    /// 原 HOME 保存在 LC_HOME_PATH 环境变量（LiveContainerMain L1070）。
    private static func resolveContainerRoot(log: LogStore) -> (URL?, String) {
        if let lcHome = ProcessInfo.processInfo.environment["LC_HOME_PATH"], !lcHome.isEmpty {
            let dataRoot = URL(fileURLWithPath: lcHome)
                .appendingPathComponent("Documents")
                .appendingPathComponent("Data")
                .appendingPathComponent("Application")
            if FileManager.default.fileExists(atPath: dataRoot.path) {
                log.log("[N4] 容器根目录：\(dataRoot.path)（由 LC_HOME_PATH 推断）")
                return (dataRoot, "")
            }
            log.log("[N4] LC_HOME_PATH=\(lcHome)，但其下 Documents/Data/Application/ 不存在")
        } else {
            log.log("[N4] 环境变量 LC_HOME_PATH 不存在或为空")
        }

        let home = URL(fileURLWithPath: NSHomeDirectory())
        let groupContainers = home
            .appendingPathComponent("Library")
            .appendingPathComponent("Group Containers")
        if let subdirs = try? FileManager.default.contentsOfDirectory(
            at: groupContainers, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            for dir in subdirs where dir.lastPathComponent.contains("LiveContainer") {
                let dataRoot = dir
                    .appendingPathComponent("LiveContainer")
                    .appendingPathComponent("Data")
                    .appendingPathComponent("Application")
                if FileManager.default.fileExists(atPath: dataRoot.path) {
                    log.log("[N4] 容器根目录：\(dataRoot.path)（由 App Group 枚举推断）")
                    return (dataRoot, "")
                }
            }
            log.log("[N4] Group Containers 下未找到可用的 LiveContainer/Data/Application/")
        } else {
            log.log("[N4] 读不到 Library/Group Containers/ 目录")
        }

        return (nil, "LC_HOME_PATH 无对应目录，且 App Group 下未找到 LiveContainer/Data/Application/")
    }

    // MARK: - 只读枚举容器

    /// 只读列出目标 App 容器下可能含播放状态的文件名；不读内容里的账号、token 等敏感字段。
    /// 读不到目录或无权限 → 记“无”，这是有效结果，不是失败。
    private static func inspectGuestContainers(root: URL, log: LogStore) -> String {
        let fm = FileManager.default
        guard let containerDirs = try? fm.contentsOfDirectory(
            at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            let line = "容器根目录存在但列不出子目录：\(root.path)"
            log.log("[N4] \(line)")
            return line
        }

        var foundApps: [String] = []
        var foundFiles: [String] = []
        for dir in containerDirs {
            var bundleID = ""
            let infoPlist = dir.appendingPathComponent("LCContainerInfo.plist")
            if let dict = NSDictionary(contentsOf: infoPlist),
               let bid = dict["CFBundleIdentifier"] as? String {
                bundleID = bid
            }
            let lowerName = dir.lastPathComponent.lowercased()
            let lowerBid = bundleID.lowercased()
            let isTarget = targetBundleHints.contains { lowerName.contains($0) || lowerBid.contains($0) }
            guard isTarget else { continue }

            let label = bundleID.isEmpty ? dir.lastPathComponent : bundleID
            foundApps.append(label)
            log.log("[N4] 找到目标 App 容器：\(label)（目录 \(dir.lastPathComponent)）")

            for sub in ["Documents", "Library/Preferences"] {
                let subURL = dir.appendingPathComponent(sub)
                guard let files = try? fm.contentsOfDirectory(
                    at: subURL, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
                    log.log("[N4] \(label)/\(sub)：读不到目录或无权限，记“无”")
                    continue
                }
                let names = files.map { $0.lastPathComponent }
                log.log("[N4] \(label)/\(sub)：文件名：\(names.joined(separator: ", "))")
                for name in names where playbackFileHints.contains(where: { name.lowercased().contains($0) }) {
                    foundFiles.append("\(label)/\(sub)/\(name)")
                }
            }
        }

        if foundApps.isEmpty {
            let line = "容器根目录可枚举，但未找到汽水音乐 / QQ 音乐的容器（按 bundle ID 特征匹配无命中），记“无”"
            log.log("[N4] \(line)")
            return line
        }
        if foundFiles.isEmpty {
            let line = "找到容器：\(foundApps.joined(separator: "、"))；其 Documents/ 与 Library/Preferences/ 下未见含播放状态特征的文件名，记“无”（只记文件名，未读内容）"
            log.log("[N4] \(line)")
            return line
        }
        let line = "找到容器：\(foundApps.joined(separator: "、"))；可能含播放状态的文件名：\(foundFiles.joined(separator: "、"))（只记文件名，未读内容）"
        log.log("[N4] \(line)")
        return line
    }
}
