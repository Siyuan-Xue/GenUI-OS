import Foundation
@testable import GenUICore

extension Memory {
    private struct Week: Decodable {
        struct Line: Decodable { var text: String, days: Int }
        struct Thing: Decodable {
            var sample: String, words: String, days: [Int], time: String
            var understanding: [String: String]?
            var confirmed: Bool?
            /// 是哪件大事里的一步。
            var goal: Goal?
        }
        /// 工作区里记着的。
        var memory: [Line], things: [Thing]
    }

    /// 编好的一周(见 Screens/week.json):日子从 `now` 往回数。
    public static func week(now: Date, _ calendar: Calendar = .current) -> Memory {
        var memory = Memory()
        guard let data = try? Fixture.data("week"), let week = try? JSONDecoder().decode(Week.self, from: data) else { return memory }
        func date(_ days: Int, _ time: String) -> Date {
            let clock = time.split(separator: ":").compactMap { Int($0) }, day = calendar.date(byAdding: .day, value: -days, to: calendar.startOfDay(for: now)) ?? now
            return calendar.date(bySettingHour: clock.first ?? 12, minute: clock.last ?? 0, second: 0, of: day) ?? day
        }
        for item in week.things {
            guard let blueprint = try? Fixture.load(item.sample), let first = item.days.first, let last = item.days.last else { continue }
            var state = ScreenState(blueprint)
            for (id, value) in item.understanding ?? [:] { state.editUnderstanding(id, to: value) }
            var thing = Thing(id: "week/\(item.sample)", words: item.words, state: state, made: date(first, item.time))
            if item.confirmed == true, let request = state.confirmation { state.complete(request) }
            (thing.choices, thing.made, thing.touched) = (state.saved, date(last, item.time), date(last, item.time))
            thing.uses = item.days.map { date($0, item.time) }
            thing.confirmed = item.confirmed == true ? thing.touched : nil
            thing.blueprint.goal = item.goal
            memory.add(thing, calendar)
        }
        for line in week.memory { memory.workspace.put(Workspace.Line(line.text, day: Workspace.day(date(line.days, "12:00"), calendar)), on: .memory) }
        return memory
    }
}
