import SwiftUI

/// LCProbe 入口：只显示诊断页，无其他功能。
/// N6：.onOpenURL 只记录收到的 URL 全串＋时间戳（ShareLinkProbe.record），不跳转、不处理。
@main
struct LCProbeApp: App {
    var body: some Scene {
        WindowGroup {
            DiagnosticsView()
                .onOpenURL { url in
                    ShareLinkProbe.record(url: url)
                }
        }
    }
}
