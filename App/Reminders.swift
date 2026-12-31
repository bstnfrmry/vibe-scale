import ScaleCore
import UserNotifications

/// One notification per day, since a repeating one can't skip a day you've already weighed yourself.
@MainActor enum Reminders {
    private static var plan: Task<Void, Never>?

    static func plan(on: Bool, minutes: Int, weighed: Bool) async {
        let before = plan
        let task = Task {
            await before?.value
            let center = UNUserNotificationCenter.current()
            center.removeAllPendingNotificationRequests()
            if weighed || !on { center.removeAllDeliveredNotifications() }
            guard on, (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
            for day in Reminder.days(from: .now, minutes: minutes, weighed: weighed) {
                let c = UNMutableNotificationContent()
                c.title = "Time to weigh in"
                c.body = "Step on the scale and point your iPhone at the number."
                c.sound = .default
                let at = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: day.time(minutes: minutes))
                try? await center.add(UNNotificationRequest(identifier: "day-\(day.number)", content: c, trigger: UNCalendarNotificationTrigger(dateMatching: at, repeats: false)))
            }
        }
        plan = task
        await task.value
    }
    static func refused() async -> Bool { await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied }
}
