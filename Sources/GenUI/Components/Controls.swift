import GenUICore
import SwiftUI

// GenUI 自己的控件:胶囊、圆和墨黑,和日子那一排是一家。系统的分段、开关、加减是 Mac 的样子,不放在设备上。
// 旁白读到的还是系统控件的说法。

/// 几个里选一个。点了必然没有内容的选项不出现。
struct ChoiceView: View {
    @Environment(ScreenModel.self) private var model
    var id: String
    var props: ChoiceProps

    var body: some View {
        let options = model.state.availableOptions(id)
        if options.filter({ $0.value != GenUICore.Option.any }).count > 1 || props.filter == nil {
            VStack(alignment: .leading, spacing: Tokens.s2) {
                if let label = props.label { Text(label).type(Tokens.tLabel).accessibilityHidden(true) }
                FlowLayout(spacing: Tokens.s2) {
                    ForEach(options) { option in
                        CardButton(title: option.label, isOn: model.state.choices[id] == option.value) { model.update(at: id) { $0.choose(option.value, in: id) } }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(props.label ?? "")
            }
        }
    }
}

struct ToggleView: View {
    @Environment(ScreenModel.self) private var model
    var id: String
    var props: ToggleProps

    var body: some View {
        Toggle(isOn: Binding(get: { model.state.toggles[id] ?? props.on }, set: { isOn in model.update(at: id) { $0.toggles[id] = isOn } })) {
            VStack(alignment: .leading, spacing: 3) {
                Text(props.label).type(Tokens.tBody).wrapsFully()
                if let detail = props.detail { Text(detail).type(Tokens.tCaption).wrapsFully() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(InkSwitch())
    }
}

/// 开关:关着是一圈墨黑,打开是一整块墨黑。不靠颜色也分得清。
private struct InkSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        let isOn = configuration.isOn, shape = Capsule(style: .continuous)
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: Tokens.s4) {
                configuration.label
                shape.fill(isOn ? Tokens.ink : .well)
                    .overlay { shape.strokeBorder(Tokens.ink, lineWidth: 1.5) }
                    .overlay(alignment: isOn ? .trailing : .leading) { Circle().fill(isOn ? Tokens.textOnInk : Tokens.ink).padding(isOn ? 4 : 6.5) }
                    .frame(width: 48, height: 28)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.micro, value: isOn)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

struct StepperView: View {
    @Environment(ScreenModel.self) private var model
    var id: String
    var props: StepperProps

    var body: some View {
        let value = model.state.steppers[id] ?? props.value
        HStack(spacing: Tokens.s2) {
            Text(props.label).type(Tokens.tBody).wrapsFully()
            Spacer(minLength: Tokens.s2)
            button("minus", to: value - 1)
            Text(String(value)).type(Tokens.tTitle).monospacedDigit().contentTransition(.numericText()).frame(minWidth: 26)
            button("plus", to: value + 1)
        }
        .animation(.micro, value: value)
        .accessibilityRepresentation { Stepper(props.label, value: Binding(get: { value }, set: set), in: props.min...props.max).accessibilityValue(String(value)) }
    }

    private func button(_ symbol: String, to value: Int) -> some View {
        let isOn = (props.min...props.max).contains(value)
        return Button { set(value) } label: {
            Image(systemName: symbol).symbol(14, .semibold).foregroundStyle(Tokens.ink.opacity(isOn ? 1 : 0.3))
                .frame(width: 34, height: 34)
                .background(Color.well, in: Circle())
                .overlay { Circle().strokeBorder(Tokens.ink.opacity(0.22)) }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!isOn)
    }

    private func set(_ value: Int) {
        guard (props.min...props.max).contains(value) else { return }
        model.update(at: id) { $0.steppers[id] = value }
    }
}

/// 拖着改的一个数。写着它的地方马上跟着变;松了手才算动了一步。
struct SliderView: View {
    @Environment(ScreenModel.self) private var model
    @State private var isHeld = false
    var id: String
    var props: SliderProps
    private static let knob: CGFloat = 26

    var body: some View {
        let value = model.state.sliders[id] ?? props.value, words = ScreenState.written(value, digits: props.digits, unit: props.unit)
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.s3) {
                Text(props.label).type(Tokens.tBody).wrapsFully()
                Spacer(minLength: 0)
                Text.figure(words, 22).inked(Tokens.text1).lineLimit(1)
            }
            // 名字和滑道各算一行:滑道还放不下时先看到名字,不留一条空白。
            .appearsWhole()
            GeometryReader { proxy in
                let room = max(1, proxy.size.width - Self.knob), place = room * (value - props.min) / max(.ulpOfOne, props.max - props.min)
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous).fill(Tokens.ink.opacity(0.14)).frame(height: 8)
                    Capsule(style: .continuous).fill(Tokens.ink).frame(width: place + Self.knob / 2, height: 8)
                    Circle().fill(.white).overlay { Circle().strokeBorder(Tokens.ink, lineWidth: 2) }
                        .shadow(color: Tokens.ink.opacity(isHeld ? 0.3 : 0.16), radius: isHeld ? 8 : 4, y: 2)
                        .frame(width: Self.knob, height: Self.knob)
                        .scaleEffect(isHeld ? 1.12 : 1)
                        .offset(x: place)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                    isHeld = true
                    model.slide(id, to: number(at: drag.location.x, room), isDone: false)
                }.onEnded { drag in
                    isHeld = false
                    model.slide(id, to: number(at: drag.location.x, room), isDone: true)
                })
            }
            .frame(height: 34)
            .animation(.micro, value: isHeld)
            .appearsWhole()
        }
        .accessibilityRepresentation { Slider(value: Binding(get: { value }, set: { model.slide(id, to: $0, isDone: true) }), in: props.min...props.max) { Text(props.label) }.accessibilityValue(words) }
    }

    private func number(at x: CGFloat, _ room: CGFloat) -> Double { props.min + (props.max - props.min) * min(1, max(0, (x - Self.knob / 2) / room)) }
}

/// 一排日子。选一天,理解条目里的日期跟着变。
struct CalendarStrip: View {
    @Environment(ScreenModel.self) private var model
    @Environment(\.locale) private var locale
    var props: CalendarProps

    var body: some View {
        let selected = props.understanding.flatMap { model.state.understanding[$0]?.value } ?? props.selected
        HStack(spacing: 0) {
            ForEach(props.days, id: \.self) { day in
                let isSelected = day == selected
                Button {
                    if let item = model.state.blueprint.understanding.first(where: { $0.id == props.understanding }) { model.correct(item, to: day) }
                } label: {
                    VStack(spacing: 2) {
                        Text(format(day, .dateTime.weekday(.abbreviated))).type(Tokens.tCaption, isSelected ? Tokens.textOnInk : Tokens.text1)
                        Text(format(day, .dateTime.day())).type(Tokens.tTitle, isSelected ? Tokens.textOnInk : Tokens.text1).monospacedDigit()
                    }
                    .frame(maxWidth: 76)
                    .padding(.vertical, Tokens.s2)
                    .background { if isSelected { SoftRect.inset.fill(Tokens.ink) } }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(format(day, .dateTime.month().day().weekday()))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private func format(_ day: String, _ style: Date.FormatStyle) -> String {
        guard let date = CalendarProps.date(day) else { return day }
        var style = style.locale(locale)
        style.timeZone = .gmt
        let text = date.formatted(style)
        // 中文的"17日"只留数字。
        return text.hasSuffix("日") && !text.contains("月") && !text.hasPrefix("周") ? String(text.dropLast()) : text
    }
}
