import EventKit
import Foundation

struct EventOut: Codable {
    let id: String
    let title: String
    let start: String
    let end: String
    let location: String?
    let notes: String?
}

let store = EKEventStore()
let semaphore = DispatchSemaphore(value: 0)
var granted = false

if #available(macOS 14.0, *) {
    store.requestFullAccessToEvents { ok, _ in
        granted = ok
        semaphore.signal()
    }
} else {
    store.requestAccess(to: .event) { ok, _ in
        granted = ok
        semaphore.signal()
    }
}
semaphore.wait()

guard granted else {
    FileHandle.standardError.write(
        "calendar permission denied. 다음 명령을 본인의 Terminal.app에서 한 번 실행해 권한을 허용하세요:\n  \(CommandLine.arguments[0])\n"
            .data(using: .utf8)!
    )
    print("[]")
    exit(1)
}

let now = Date()
let cal = Calendar.current
let endOfDay = cal.date(bySettingHour: 23, minute: 59, second: 59, of: now)!
let lookback = now.addingTimeInterval(-7200)

let predicate = store.predicateForEvents(withStart: lookback, end: endOfDay, calendars: nil)
let events = store.events(matching: predicate)

let formatter = ISO8601DateFormatter()
formatter.formatOptions = [.withInternetDateTime]

let out = events.map {
    EventOut(
        id: $0.calendarItemIdentifier,
        title: $0.title ?? "",
        start: formatter.string(from: $0.startDate),
        end: formatter.string(from: $0.endDate),
        location: $0.location,
        notes: $0.notes
    )
}

let data = try JSONEncoder().encode(out)
FileHandle.standardOutput.write(data)
