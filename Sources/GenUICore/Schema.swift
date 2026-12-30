import Foundation

/// 格式表:图纸里允许出现什么、写成什么样。
///
/// 检查图纸和告诉模型怎么写图纸,用的是同一张表(见 `BlueprintGuide`),所以两边不会对不上。
/// 表里没有的字段一律拒绝,而不是悄悄忽略。说明用英文写,因为它们会原样进入提示词。
indirect enum Schema: Sendable {
    case text
    /// 可以写得很长的正文。
    case prose
    /// 一个数,或者一条式子(见 Formula.swift)。
    case amount
    /// 文字或者数字。
    case plain
    case numbers(ClosedRange<Int>)
    /// SF Symbols 里的名字。认不认识要看系统,画的时候认不出来就不画。
    case symbol
    case oneOf([String])
    case integer
    case number(ClosedRange<Double>? = nil)
    case flag
    case object([Field])
    case array(Schema, ClosedRange<Int> = 0...Blueprint.Limit.items)
    /// 一组"名字: 文字"。
    case texts
    case component

    struct Field: Sendable {
        var name: String
        var schema: Schema
        var isRequired: Bool
        var note: String?
        /// 写坏了就当没写,不因此退回整份图纸。
        var isForgiving = false

        static func need(_ name: String, _ schema: Schema, _ note: String? = nil) -> Field {
            Field(name: name, schema: schema, isRequired: true, note: note)
        }

        static func may(_ name: String, _ schema: Schema, _ note: String? = nil) -> Field {
            Field(name: name, schema: schema, isRequired: false, note: note)
        }

        static func extra(_ name: String, _ schema: Schema, _ note: String) -> Field {
            Field(name: name, schema: schema, isRequired: false, note: note, isForgiving: true)
        }
    }

    /// 一种组件:名字、用在哪里、有哪些字段。
    struct Part: Sendable {
        var type: String
        var note: String
        var fields: [Field]
    }

    private static func oneOf<T: CaseIterable & RawRepresentable>(_ type: T.Type) -> Schema where T.RawValue == String {
        .oneOf(T.allCases.map(\.rawValue))
    }

    // MARK: 表

    static let option = Schema.object([.need("value", .text), .need("label", .text)])
    static let filter = Schema.object([
        .need("list", .text, "id of the list to filter"),
        .need("facet", .text, "facet name used in that list's items"),
    ])
    static let money = Schema.object([
        .need("amount", .number(0...10_000_000)),
        .need("currency", .oneOf(Money.symbols.keys.sorted())),
    ])

    /// 在眼前的界面上点几下(见 Touch.swift)。
    static let touch = Schema.object([
        .may("kind", .oneOf(["touch"]), "always \"touch\""),
        .need("touches", .array(.object([
            .need("id", .text, "id of a component or an understanding item on the screen, or /screen"),
            .may("to", .text, "list: item id; choice or understanding: value of an option, or the fact itself when it has no options; calendar: a day; toggle or fold: on or off; stepper or slider: a number; timer: start, pause or reset; /screen: back, away or forget; button: leave out"),
            .may("off", .flag, "true to unpick an item or undo sorting"),
            .may("words", .text, "for an understanding item: their exact words"),
        ]), 1...12)),
        .extra("notes", .array(note, 1...Blueprint.Limit.extras), "what you write into your workspace; see Your workspace"),
    ])

    /// 往工作区里记的一笔(见 Workspace.swift)。
    static let note = Schema.object([
        .need("file", oneOf(Workspace.Page.self)),
        .may("line", .text, "the line to write; leave it out to remove the one in replaces"),
        .may("words", .text, "the person's exact words it comes from"),
        .may("replaces", .text, "an existing line, copied letter by letter"),
    ])

    static let blueprint = Schema.object([
        .may("kind", .oneOf(["change", "new"]), "only when a screen is in front"),
        .need("version", .integer, "always 1"),
        .need("id", .text, "short id in English"),
        .need("name", .text, "2 to 6 characters, shown in menus"),
        .need("locale", .oneOf(["zh-Hans", "en"])),
        .need("title", .text, "large heading, at most 14 characters in Chinese or 5 words in English"),
        .need("understanding", .array(.object([
            .need("id", .text),
            .may("label", .text, "what the fact is, 1 to 3 words, such as From"),
            .need("value", .text, "at most 5 words or 12 Chinese characters, clear by itself, such as From Boston, or the value of one option; never empty"),
            .may("words", .text, "the exact words that say so, copied letter by letter; leave out for a guess"),
            .may("options", .array(option, 2...14), "only together with filter, or when the title or a calendar uses this item"),
            .may("filter", filter),
            .may("changed", .flag, "leave out"),
            .may("uncertain", .flag, "leave out"),
        ]), 0...Blueprint.Limit.understanding), "what this screen stands on, one fact each; [] when it depends on nothing about them"),
        .may("values", .array(.object([.need("id", .text), .need("formula", .text)]), 1...Blueprint.Limit.values), "numbers that several formulas need, worked out once, each from the controls and the values before it; then use the id"),
        .need("components", .array(.component, 0...Blueprint.Limit.components)),
        .extra("notes", .array(note, 1...Blueprint.Limit.extras), "same as in Touch"),
        .extra("goal", .object([
            .need("name", .text, "2 to 10 characters in Chinese or 1 to 4 words in English; copied from GOALS when it is there"),
            .may("about", .text, "what they want, in one sentence, from what they said; days as dates"),
            .need("steps", .array(.object([
                .need("title", .text, "a few words, what to do"), .may("detail", .text, "what is settled about it"), .need("state", oneOf(StepsProps.Step.State.self)),
            ]), 1...Goal.mostSteps), "the whole plan as it stands now"),
        ]), "the bigger thing this screen is one step of; see Your workspace"),
        .extra("next", .array(.object([
            .need("label", .text, "2 to 8 characters in Chinese or 1 to 3 words in English"),
            .need("ask", .text, "the whole request, in the person's words"),
        ]), 1...Blueprint.Limit.extras), "what this person will probably need after this screen; leave out for health, legal or safety questions"),
    ])

    /// 组件自己的字段之外,每个组件都有的几项。
    static func component(_ props: [Field]) -> Schema {
        let isBare = !props.contains(where: \.isRequired)
        return .object([
            .need("id", .text, "unique"),
            .need("type", .text),
            .may("parent", .text, "id of the card or row it sits in"),
            .may("region", oneOf(Region.self), "only for components without a parent; main is the default"),
            .may("when", .text, "formula; the component shows only while it holds"),
            Field(name: "props", schema: .object(props), isRequired: !isBare),
        ])
    }

    /// 组件库。顺序就是提示词里的顺序。
    /// `hasPhoto`:用户给看了照片。没有网上的图片可用,只能放用户自己的那一张。
    static func parts(hasPhoto: Bool) -> [Part] { hasPhoto ? library + [image] : library }

    private static let image = Part(type: "image", note: "the attached photo", fields: [
        .need("asset", oneOf(ImageProps.Asset.self)),
        .need("alt", .text, "what the photo shows"),
        .may("marker", .object([.need("x", .number(0...1)), .need("y", .number(0...1))]), "point at one spot, as a fraction of width and height"),
    ])

    private static let library: [Part] = [
        Part(type: "card", note: "groups the components that name it as parent", fields: [.may("title", .text)]),
        Part(type: "row", note: "side by side; below each other where it is too narrow", fields: []),
        Part(type: "column", note: "below each other, inside a row or grid", fields: []),
        Part(type: "grid", note: "equal cells", fields: [.may("columns", .integer, "2 to 4")]),
        Part(type: "fold", note: "opens on a tap: an answer, a detail, a card to learn from", fields: [.need("title", .text), .may("open", .flag)]),
        Part(type: "text", note: "any words of yours; **bold**, *italic*, `code`, and lines starting with - or 1. or #", fields: [
            .may("style", oneOf(TextProps.Style.self), "body is the default; lead for an opening line, big for an answer of a few characters, formula for maths in Unicode"),
            .need("text", .prose), .may("tone", oneOf(TextProps.Tone.self)),
        ]),
        Part(type: "document", note: "a whole piece they take away, with a copy button: a letter, a post, a poem, code", fields: [
            .may("style", oneOf(DocumentProps.Style.self)), .may("title", .text), .need("text", .prose, "never cut short"),
        ]),
        Part(type: "facts", note: "numbers or facts that matter, each with its name; a single one is shown large", fields: [
            .need("items", .array(.object([
                .need("label", .text), .need("value", .text, "short"), .may("detail", .text), .may("symbol", .symbol),
            ]), 1...12)),
        ]),
        Part(type: "table", note: "several things compared side by side", fields: [
            .need("columns", .array(.text, 2...7), "the first one names the rows; it may be empty"),
            .need("rows", .array(.array(.text, 1...7), 1...40), "one text per column, a few words each"),
            .may("strong", .integer, "column to stress, counted from 0"),
        ]),
        Part(type: "plot", note: "a chart", fields: [
            .need("mark", oneOf(PlotProps.Mark.self), "ring for shares of a whole, surface for a 3D formula of x and y"),
            .need("series", .array(.object([
                .may("name", .text, "needed when there are several"),
                .may("points", .array(.object([
                    .need("x", .plain, "a name, a number or YYYY-MM-DD"), .need("y", .amount), .may("to", .number(), "y to here is a range, such as low to high"),
                ]), 1...120)),
                .may("formula", .text, "in place of points: a formula of x"),
            ]), 1...6)),
            .may("from", .number(), "with a formula: where x starts"), .may("until", .number(), "and ends"),
            .may("unit", .text), .may("xLabel", .text), .may("yLabel", .text),
            .may("line", .object([.need("value", .amount), .may("label", .text)]), "a level to compare with, such as a goal"),
        ]),
        Part(type: "gauge", note: "how far along or how full", fields: [
            .need("label", .text), .need("value", .amount), .may("min", .number(), "0 when left out"), .may("max", .number(), "100 when left out"),
            .may("unit", .text), .may("detail", .text), .may("style", oneOf(GaugeProps.Style.self)),
        ]),
        Part(type: "slider", note: "a number to drag; what depends on it follows at once", fields: [
            .need("label", .text), .need("value", .number()), .need("min", .number()), .need("max", .number()), .may("step", .number()), .may("unit", .text),
        ]),
        Part(type: "timer", note: "a real timer with a sound at the end", fields: [
            .may("label", .text),
            .need("phases", .array(.object([.may("title", .text), .need("seconds", .integer)]), 0...20), "one after the other; [] counts up"),
            .may("rounds", .integer),
        ]),
        Part(type: "diagram", note: "what leads to what; the app arranges it from top to bottom", fields: [
            .need("nodes", .array(.object([.need("id", .text), .need("title", .text, "a few words"), .may("detail", .text)]), 2...24)),
            .need("links", .array(.object([.need("from", .text), .need("to", .text), .may("label", .text)]), 1...40)),
        ]),
        Part(type: "drawing", note: "anything the other parts can't show: geometry, a sketch, a board, a floor plan", fields: [
            .need("width", .number(10...2000)), .need("height", .number(10...2000)), .need("alt", .text, "what it shows"),
            .need("shapes", .array(.object([
                .may("path", .prose, "SVG path data"), .may("line", .numbers(4...4), "x1, y1, x2, y2"), .may("rect", .numbers(4...5), "x, y, width, height, corner"),
                .may("circle", .numbers(3...3), "x, y, radius"), .may("text", .text), .may("at", .numbers(2...2), "middle of the text"), .may("size", .number(4...400), "of the text"),
                .may("fill", .text, "ink, soft, faint, white or none tell parts apart; #RRGGBB only when the thing itself has that colour, and then muted"), .may("stroke", .text, "same"), .may("width", .number(0...100)),
                .may("dash", .flag), .may("arrow", .flag, "at the end of a line or path"),
            ]), 1...150), "each is one of path, line, rect, circle or text; later ones lie on top"),
        ]),
        Part(type: "schedule", note: "what happens when, over one or more days", fields: [
            .need("items", .array(.object([
                .may("day", .text, "YYYY-MM-DD"), .need("time", .text, "such as 09:30"), .may("end", .text), .need("title", .text), .may("detail", .text), .may("symbol", .symbol),
                .may("isNew", .flag, "true for what you add to what was there"),
            ]), 1...40)),
        ]),
        Part(type: "month", note: "a month with marked days", fields: [
            .need("month", .text, "YYYY-MM"), .need("marks", .array(.object([.need("day", .text, "YYYY-MM-DD"), .may("label", .text)]), 0...31)),
        ]),
        Part(type: "messages", note: "words between people: one that came in, a reply you drafted, a dialogue", fields: [
            .need("items", .array(.object([
                .need("from", .text), .need("text", .prose), .may("time", .text), .may("isMe", .flag, "written by this person"),
            ]), 1...30)),
        ]),
        Part(type: "colors", note: "a palette", fields: [.need("items", .array(.object([.need("name", .text), .need("hex", .text, "#RRGGBB"), .may("share", .number(0...100), "how much of the whole; for all or none")]), 1...12))]),
        Part(type: "list", note: "things to look through, tick off or pick from", fields: [
            .need("selection", oneOf(ListProps.Selection.self), "single to pick one, multiple to pick several, none to only read; a tick reads as chosen or done, so what is still to do has none"),
            .need("items", .array(.object([
                .need("id", .text),
                .need("title", .text),
                .may("symbol", .symbol),
                .may("detail", .text, "one short line"),
                .may("label", .text, "very short name for the button"),
                .may("note", .text, "your own short advice to this person, on one or two items at most"),
                .may("avoid", .flag, "true for an item you advise against"),
                .may("price", money),
                .may("priceSuffix", .text, "such as 起 or /night"),
                .may("rating", .number(0...5)),
                .may("provider", .text, "who gets paid or does the job; an invented name"),
                .may("reference", .text, "flight or order number"),
                .may("facets", .texts, "values that filters match, such as {\"kind\": \"soup\"}"),
            ]))),
            .may("selected", .array(.text), "ids of items picked at the start"),
            .may("lowestBadge", .text, "short label the app puts on the cheapest item"),
            .may("empty", .text, "shown when no item matches the filters"),
        ]),
        Part(type: "choice", note: "one pick out of a few: filter tabs for a list, a setting, an answer to a quiz, or tabs when other components use it in when", fields: [
            .may("label", .text),
            .need("options", .array(option, 2...6), "for a filter, start with the value \"any\""),
            .may("selected", .text, "the value of one option; leave out to start with none"),
            .may("filter", filter),
        ]),
        Part(type: "button", note: "primary: the one main action of the screen; secondary: sorts a list, or goes on to another screen", fields: [
            .need("label", .text),
            .need("style", oneOf(ButtonProps.Style.self)),
            .need("action", .object([
                .need("type", oneOf(ButtonProps.Action.Kind.self), "confirm for primary, sortByPrice or ask for secondary"),
                .may("purpose", oneOf(Purpose.self), "required with confirm"),
                .may("target", .text, "id of a list with selection single or multiple; for send, id of a people component; for do, any component; not with ask"),
                .may("now", .flag, "only with do: true when they asked for exactly this, so it is done as soon as the screen is there"),
                .may("say", .text, "with ask: what the person says to you by pressing it"),
            ])),
        ]),
        Part(type: "steps", note: "things to do in order", fields: [
            .need("items", .array(.object([
                .need("title", .text),
                .may("symbol", .symbol),
                .may("detail", .text),
                .need("state", oneOf(StepsProps.Step.State.self), "current for the first one, todo for the rest"),
            ]), 1...20)),
        ]),
        Part(type: "calendar", note: "a strip of days", fields: [
            .need("days", .array(.text, 2...14), "YYYY-MM-DD, in order"),
            .need("selected", .text, "one of days"),
            .may("understanding", .text, "id of the understanding item that holds the date; its options must cover every day"),
        ]),
        Part(type: "chart", note: "a ring with the total per kind; the list already shows the single prices", fields: [
            .need("list", .text, "id of a list whose items have prices"),
            .need("groupBy", .text, "facet to add up by; every item needs it; its values are shown, so write them in the screen language"),
            .may("totalLabel", .text),
        ]),
        Part(type: "priceSummary", note: "picked items and their total, added up by the app", fields: [
            .need("list", .text), .need("totalLabel", .text),
        ]),
        Part(type: "people", note: "people and one value each, such as what they owe", fields: [
            .need("items", .array(.object([
                .need("id", .text), .need("name", .text), .may("detail", .text), .may("value", .text), .may("isMe", .flag),
            ]), 1...20)),
        ]),
        Part(type: "map", note: "Apple's real map, to look around in; at least one of points, here and find", fields: [
            .may("points", .array(.object([
                .need("id", .text), .need("name", .text), .need("latitude", .number(-90...90)), .need("longitude", .number(-180...180)),
            ]), 0...12), "real places, from start to end"),
            .may("here", .flag, "true to show where they are now, as the start when there are points"),
            .may("find", .text, "what to look for around them, or around the last point: the app finds real places, shows them on the map and lists them, such as coffee"),
            .may("style", oneOf(MapProps.Style.self), "the way between the places: route is a line, such as a flight; streets is the real way there. Leave out when there is no way to go"),
        ]),
        Part(type: "toggle", note: "an on or off wish", fields: [.need("label", .text), .may("detail", .text), .need("on", .flag)]),
        Part(type: "stepper", note: "a small count", fields: [
            .need("label", .text), .need("value", .integer), .need("min", .integer), .need("max", .integer),
        ]),
        Part(type: "rating", note: "one score out of 5", fields: [.need("value", .number(0...5)), .may("detail", .text)]),
        Part(type: "notice", note: "one thing worth knowing", fields: [.need("text", .text), .may("tone", oneOf(NoticeProps.Tone.self))]),
        Part(type: "heading", note: "a small heading inside a card", fields: [.need("text", .text)]),
        Part(type: "divider", note: "a thin line inside a card", fields: []),
    ]

    /// 系统固定层:由应用自己画,图纸不能描述,也不能改。
    static let system: Set<String> = ["confirmation", "confirm", "payment", "topCapsule", "inputBar", "understanding"]

    // MARK: 对照检查

    func check(_ json: Any, at path: String, hasPhoto: Bool) throws {
        func fail(_ reason: String) -> BlueprintError { .badValue(path: path, reason: reason) }
        switch self {
        case .text:
            guard let text = json as? String else { throw fail("应该是文字") }
            guard text.count <= Blueprint.Limit.text else { throw fail("文字超过 \(Blueprint.Limit.text) 个字") }
        case .prose:
            guard let text = json as? String else { throw fail("应该是文字") }
            guard text.count <= Blueprint.Limit.prose else { throw fail("文字超过 \(Blueprint.Limit.prose) 个字") }
        case .symbol:
            guard let text = json as? String, text.count <= Blueprint.Limit.text else { throw fail("应该是 SF Symbols 里的名字") }
        case .amount:
            guard Self.number(json)?.isFinite == true || (json as? String).map({ Double($0) != nil || Formula($0) != nil }) == true else { throw fail("应该是数字,或者一条能算的式子") }
        case .plain:
            guard Self.number(json)?.isFinite == true || (json as? String).map({ $0.count <= Blueprint.Limit.text }) == true else { throw fail("应该是文字或者数字") }
        case .numbers(let count):
            guard let array = json as? [Any], count.contains(array.count), array.allSatisfy({ Self.number($0)?.isFinite == true }) else { throw fail("应该是 \(count.upperBound) 个数") }
        case .oneOf(let values):
            guard let text = json as? String, values.contains(text) else {
                throw fail("只能是 \(values.joined(separator: "、")) 之一")
            }
        case .integer:
            guard let number = Self.number(json), number == number.rounded(), abs(number) < 1_000_000_000 else { throw fail("应该是整数") }
        case .number(let range):
            guard let number = Self.number(json), number.isFinite else { throw fail("应该是数字") }
            if let range, !range.contains(number) {
                throw fail("要在 \(range.lowerBound.formatted()) 到 \(range.upperBound.formatted(.number.grouping(.never))) 之间")
            }
        case .flag:
            guard Self.isFlag(json) else { throw fail("应该是 true 或 false") }
        case .object(let fields):
            guard let object = json as? [String: Any] else { throw fail("应该是一组字段") }
            let known = Set(fields.map(\.name))
            if let extra = object.keys.sorted().first(where: { !known.contains($0) }) { throw BlueprintError.unknownField(path: path, field: extra) }
            for field in fields {
                guard let value = object[field.name], !(value is NSNull) else {
                    if field.isRequired { throw BlueprintError.missingField(path: path, field: field.name) }
                    continue
                }
                if !field.isForgiving { try field.schema.check(value, at: "\(path) › \(field.name)", hasPhoto: hasPhoto) }
            }
        case .array(let element, let count):
            guard let array = json as? [Any] else { throw fail("应该是一个列表") }
            guard count.contains(array.count) else { throw fail("要有 \(count.lowerBound) 到 \(count.upperBound) 项,现在有 \(array.count) 项") }
            for (index, item) in array.enumerated() { try element.check(item, at: "\(path) › 第 \(index + 1) 项", hasPhoto: hasPhoto) }
        case .texts:
            guard let object = json as? [String: Any], object.values.allSatisfy({ $0 is String }) else { throw fail("应该是一组文字") }
        case .component:
            guard let object = json as? [String: Any] else { throw fail("应该是一个组件") }
            let id = object["id"] as? String ?? path
            guard let type = object["type"] as? String else { throw BlueprintError.missingField(path: id, field: "type") }
            if Self.system.contains(type) { throw BlueprintError.systemComponent(id: id, type: type) }
            guard let part = Self.parts(hasPhoto: hasPhoto).first(where: { $0.type == type }) else {
                throw BlueprintError.unknownComponent(id: id, type: type)
            }
            try Self.component(part.fields).check(json, at: id, hasPhoto: hasPhoto)
        }
    }

    // JSON 里的 true 读出来也是 NSNumber,要和 1 分开。
    private static func isFlag(_ json: Any) -> Bool {
        (json as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() } ?? false
    }

    private static func number(_ json: Any) -> Double? {
        isFlag(json) ? nil : (json as? NSNumber)?.doubleValue
    }
}

/// 把格式表写成给模型看的说明。
public enum BlueprintGuide {
    public static func text(hasPhoto: Bool) -> String {
        var lines = ["Answer = Screen, or Touch when a screen is in front; fields in this order"]
        lines.append("\nTouch = " + describe(.touch, indent: ""))
        lines.append("\nScreen = " + describe(.blueprint, indent: ""))
        lines.append("\nComponent = { id: text, type: text, parent?: text /* id of the card or row it sits in */, "
            + "region?: \(describe(.oneOf(Region.allCases.map(\.rawValue)), indent: "")) /* only without a parent; main is the default */, "
            + "when?: formula /* it shows only while this holds */, props: by type }")
        lines.append(formulas)
        lines.append("\nprops by type:")
        for part in Schema.parts(hasPhoto: hasPhoto) {
            let props = part.fields.isEmpty ? "no props" : describe(.object(part.fields), indent: "")
            lines.append("\(part.type) /* \(part.note) */ \(props)")
        }
        lines.append("\ntext is at most \(Blueprint.Limit.text) characters, prose at most \(Blueprint.Limit.prose), with \\n between paragraphs. symbol is the name of an SF Symbol. Fields marked ? are optional; leave them out when not needed. Any other field or type is rejected.")
        return lines.joined(separator: "\n")
    }

    /// 组件之间怎么连起来。
    static let formulas = """

        formula: a calculation the app keeps up to date, with + - * / % ^ ( ) == != < > <= >= && || and min max round(x, digits) floor ceil abs sqrt exp ln log sin cos tan pow if(test, a, b), pi. \
        Names in it are ids of a slider, stepper, toggle (1 or 0), choice (the picked value, compared like tab == 'a'), understanding item or one of values, and listID.count or listID.total; so give those ids letters and digits only. \
        Inside any text, {=formula} shows the result and {=formula|2} shows it with 2 decimals.
        """

    private static func describe(_ schema: Schema, indent: String) -> String {
        switch schema {
        case .prose: return "prose"
        case .amount: return "number|formula"
        case .plain: return "text|number"
        case .numbers: return "[numbers]"
        case .symbol: return "symbol"
        case .text: return "text"
        case .oneOf(let values): return values.map { "\"\($0)\"" }.joined(separator: "|")
        case .integer: return "integer"
        case .number(let range): return range.map { "number \($0.lowerBound.formatted(.number.grouping(.never)))–\($0.upperBound.formatted(.number.grouping(.never)))" } ?? "number"
        case .flag: return "true|false"
        case .texts: return "{ [facet]: text }"
        case .component: return "Component"
        case .array(let element, let count):
            let size = count.lowerBound == 0 ? "" : " /* \(count.lowerBound) to \(count.upperBound) */"
            return "[\(describe(element, indent: indent))]\(size)"
        case .object(let fields):
            let inner = fields.map { field in
                "\(field.name)\(field.isRequired ? "" : "?"): \(describe(field.schema, indent: indent))" + (field.note.map { " /* \($0) */" } ?? "")
            }
            return "{ " + inner.joined(separator: ", ") + " }"
        }
    }
}
