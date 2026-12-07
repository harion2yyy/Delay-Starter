import SwiftUI

@main
struct DelayStarterApp: App {
    var body: some Scene {
        Window("延迟启动", id: "main") {
            ContentView()
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .newItem) { }

            CommandMenu("控制") {
                Button("开始倒数") {
                    NotificationCenter.default.post(name: .delayStartTriggerStart, object: nil)
                }
                Button("取消启动") {
                    NotificationCenter.default.post(name: .delayStartTriggerCancel, object: nil)
                }
                Button("测试启动") {
                    NotificationCenter.default.post(name: .delayStartTriggerTest, object: nil)
                }
            }
        }
    }
}

extension Notification.Name {
    static let delayStartTriggerStart = Notification.Name("delayStartTriggerStart")
    static let delayStartTriggerCancel = Notification.Name("delayStartTriggerCancel")
    static let delayStartTriggerTest = Notification.Name("delayStartTriggerTest")
}
