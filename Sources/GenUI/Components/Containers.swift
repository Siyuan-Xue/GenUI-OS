import GenUICore
import SwiftUI

// 把几样东西摆在一起的:横排、竖排、几格、点开才看得见的。都没有底,不是卡片。

/// 横排;放不下就竖排。
struct RowView: View {
    @Environment(ScreenModel.self) private var model
    @Environment(\.isCompact) private var isCompact
    var id: String

    var body: some View {
        let children = model.state.children(of: id)
        if children.contains(where: \.kind.isWide) {
            // 有占地方的:平分宽度,窄的屏幕上一样一行。
            let layout = isCompact ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.s5)) : AnyLayout(HStackLayout(alignment: .top, spacing: Tokens.s6))
            layout { ForEach(children) { ComponentView(component: $0).frame(maxWidth: .infinity, alignment: .leading) } }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Tokens.s3) {
                    ForEach(children) { child in
                        ComponentView(component: child).fixedSize()
                        if child.id != children.last?.id { Spacer(minLength: 0) }
                    }
                }
                VStack(alignment: .leading, spacing: Tokens.s3) { ForEach(children) { ComponentView(component: $0) } }
            }
        }
    }
}

private extension Component.Kind {
    /// 要占一块地方的,不像按钮那样有多大就是多大。
    var isWide: Bool {
        switch self {
        case .button, .choice, .toggle, .stepper, .rating, .heading, .divider, .notice: false
        default: true
        }
    }
}

struct ColumnView: View {
    @Environment(ScreenModel.self) private var model
    var id: String

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.s3) {
            ForEach(model.state.children(of: id)) { ComponentView(component: $0).frame(maxWidth: .infinity, alignment: .leading).transition(.opacity) }
        }
    }
}

/// 一样大的几格。手机上最多两格。
struct GridView: View {
    @Environment(ScreenModel.self) private var model
    @Environment(\.isCompact) private var isCompact
    var id: String
    var props: GridProps

    var body: some View {
        let children = model.state.children(of: id), columns = max(1, min(props.columns ?? 2, isCompact ? 2 : 4))
        VStack(alignment: .leading, spacing: Tokens.s5) {
            ForEach(Array(stride(from: 0, to: children.count, by: columns)), id: \.self) { start in
                HStack(alignment: .top, spacing: isCompact ? Tokens.s4 : Tokens.s6) {
                    ForEach(start..<start + columns, id: \.self) { index in
                        Group { if children.indices.contains(index) { ComponentView(component: children[index]) } else { Color.clear.frame(height: 1) } }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }
}

/// 点开才看得见:答案,细节,背单词的另一面。
struct FoldView: View {
    @Environment(ScreenModel.self) private var model
    var id: String
    var props: FoldProps

    var body: some View {
        let isOpen = model.state.folds.contains(id)
        VStack(alignment: .leading, spacing: Tokens.s4) {
            Button { model.update(at: id) { $0.pick(.fold(id)) } } label: {
                HStack(spacing: Tokens.s3) {
                    Text(AttributedString(prose: props.title)).type(Tokens.tTitle).multilineTextAlignment(.leading).wrapsFully()
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down").symbol(12, .semibold).foregroundStyle(Tokens.ink).rotationEffect(.degrees(isOpen ? 180 : 0))
                        .frame(width: 30, height: 30)
                        .background(Color.well, in: Circle())
                        .overlay { Circle().strokeBorder(Tokens.ink.opacity(0.22)) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityValue(isOpen ? model.text.isOpen : model.text.isClosed)
            .spot(id)
            .appearsWhole()
            if isOpen { ColumnView(id: id).transition(.opacity) }
        }
    }
}
