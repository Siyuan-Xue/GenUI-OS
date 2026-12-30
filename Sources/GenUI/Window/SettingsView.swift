import GenUIAgent
import GenUICore
import SwiftUI

/// 设置:模型的密钥,和 GenUI 记得什么。
struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            KeySection()
            MemorySection()
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .frame(minHeight: 320, maxHeight: 640)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear(perform: model.readWorkspace)
        // 可能刚在编辑器里改过工作区的文件。
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.readWorkspace() }
    }
}

/// 密钥存在这台 Mac 的钥匙串里,存好以后不再显示。
private struct KeySection: View {
    @Environment(AppModel.self) private var model
    @State private var draft = ""
    @State private var isReplacing = false
    @State private var problem: String?
    private let text = SystemText.mac

    var body: some View {
        let label = text.pick("\(Service.current.name) 密钥", "\(Service.current.name) key")
        Section {
            if model.hasKey, !isReplacing {
                LabeledContent(label) { Text(text.pick("已存在钥匙串里", "Saved in your keychain")) }
                HStack {
                    Spacer()
                    Button(text.pick("删除", "Remove"), role: .destructive, action: remove)
                    Button(text.pick("换一个", "Replace")) { isReplacing = true }
                }
            } else {
                SecureField(label, text: $draft, prompt: Text(verbatim: "sk-…")).onSubmit(save)
                HStack {
                    Spacer()
                    if isReplacing { Button(text.cancel, role: .cancel) { (isReplacing, draft, problem) = (false, "", nil) } }
                    Button(text.pick("存储", "Save"), action: save).disabled(draft.isEmpty)
                }
            }
            if let problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
        } footer: {
            Text(text.requestsGo(to: .current))
        }
        .onAppear(perform: model.refreshKey)
        .onDisappear { draft = "" }
    }

    private func save() {
        guard let key = cleanedKey(draft) else { return problem = text.pick("这不像一个密钥，请重新粘贴", "That doesn’t look like a key. Paste it again") }
        attempt(text.pick("没能存进钥匙串", "It couldn’t be saved in your keychain")) { try model.keys.save(key) }
    }

    private func remove() {
        attempt(text.pick("没能删除，请在“钥匙串访问”里删除“\(Keychain.label)”", "It couldn’t be removed. Delete “\(Keychain.label)” in Keychain Access")) { try model.keys.remove() }
    }

    private func attempt(_ failure: String, _ action: () throws -> Void) {
        do {
            try action()
            (draft, problem, isReplacing) = ("", nil, false)
        } catch { problem = failure }
        model.refreshKey()
    }
}

/// 记忆:记不记,工作区里记下了哪几句,清空。
private struct MemorySection: View {
    @Environment(AppModel.self) private var model
    @State private var isAsking = false
    private let text = SystemText.mac

    var body: some View {
        let memory = model.memory
        Section {
            Toggle(text.pick("记住我做过的事", "Remember what I do"), isOn: Binding(get: { model.remembers }, set: { model.setRemembers($0) }))
            ForEach(memory.workspace.lines(.memory)) { line in row(line.text) { model.forget(line) } }
            ForEach(memory.workspace.goals) { goal in
                let done = goal.steps.count - goal.left.count
                row(goal.name, note: text.pick("办好 \(done) / \(goal.steps.count)", "\(done) of \(goal.steps.count) done")) { model.forget(goal) }
            }
            if model.remembers {
                LabeledContent(text.pick("GenUI 的工作区", "GenUI’s workspace")) {
                    Button(text.pick("打开文件夹", "Open Folder")) { if let folder = model.workspaceFolder() { NSWorkspace.shared.open(folder) } }
                        .help(text.pick("它怎么做事、记得什么、在办哪几件大事，都在这几个文件里，可以直接改", "How it behaves, what it remembers and the plans it is working on. Plain files you can edit"))
                }
            }
            if !memory.isEmpty {
                HStack {
                    Spacer()
                    Button(text.pick("清空…", "Forget Everything…"), role: .destructive) { isAsking = true }
                        .confirmationDialog(text.pick("清空全部记忆？", "Forget everything?"), isPresented: $isAsking) {
                            Button(text.pick("清空", "Forget Everything"), role: .destructive, action: model.forgetEverything)
                        } message: { Text(text.pick("做过的事和记下的话都会删掉，不能恢复。", "Everything GenUI has done and noted for you is deleted. This can’t be undone.")) }
                }
            }
        } header: {
            Text(text.pick("记忆", "Memory"))
        } footer: {
            Text(text.pick("只存在这台 Mac 上。提要求时，记下的话、在办的大事和最近做过的几件事会一起发给模型。", "Kept on this Mac only. Notes, plans and the last few things you did go along with each request to the model."))
        }
    }

    private func row(_ words: String, note: String? = nil, forget: @escaping () -> Void) -> some View {
        LabeledContent(words) {
            HStack {
                if let note { Text(note) }
                Button(text.pick("忘掉这一条", "Forget this"), systemImage: "trash", action: forget).labelStyle(.iconOnly).buttonStyle(.borderless)
            }
        }
    }
}
