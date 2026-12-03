import SwiftUI
import UIKit

// A single completion signal covers every screen that calls AppState.completeTask.
// No task data, counters, backups or AI provider settings are changed here.
extension Notification.Name {
    static let kompassTaskCompleted = Notification.Name("kompass.task.completed.v1")
}

struct KRewardMoment: Identifiable {
    let id = UUID()
    let taskTitle: String
}


