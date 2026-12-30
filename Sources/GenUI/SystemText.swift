import GenUIAgent
import Foundation
import GenUICore

extension Home {
    /// 什么也没打开时,系统说的话。
    var text: SystemText { SystemText(isEnglish: isEnglish) }
}

/// 系统自己说的话。生成的界面里的文字在图纸里,不在这里。
struct SystemText {
    var isEnglish: Bool

    /// 设备外面的应用用的:跟着这台 Mac 的语言。
    static let mac = SystemText(isEnglish: Locale.isMacEnglish)

    /// 里程、地名照这台 Mac 所在的地区写。
    var locale: Locale { Locale(identifier: "\(isEnglish ? "en" : "zh-Hans")_\(Locale.current.region?.identifier ?? "CN")") }

    func pick(_ chinese: String, _ english: String) -> String { isEnglish ? english : chinese }

    var ask: String { pick("想做什么?", "What would you like to do?") }
    /// 界面都画好了。
    var sayChange: String { pick("哪里要改，直接说", "Say what to change") }
    var forgetThis: String { pick("忘掉这个", "Forget this") }
    /// 替用户猜的,旁边这样写。
    var myGuess: String { pick("我猜的", "My guess") }
    var sayWrong: String { pick("不对就说", "Tell me if it’s wrong") }
    var guessNote: String { pick("\(myGuess)，\(sayWrong)", "\(myGuess). \(sayWrong)") }
    /// 不用按就办好了的,怎么撤回。
    var sayBack: String { pick("说“回到刚才”就撤回", "Say “go back” to undo") }
    var pickFirst: String { pick("先选一项", "Pick one first") }
    var nothingPicked: String { pick("还没有选", "Nothing picked yet") }
    var showAll: String { pick("放宽条件", "Show everything") }
    var from: String { pick("起", "and up") }
    var cancel: String { pick("取消", "Cancel") }
    var go: String { pick("开始", "Go") }
    var send: String { pick("发送", "Send") }
    var stop: String { pick("停止", "Stop") }
    var fine: String { pick("好", "OK") }
    var working: String { pick("正在准备", "Getting it ready") }
    var tryAgain: String { pick("再试一次", "Try again") }

    var putAway: String { pick("收起来", "Put away") }
    /// 理解条目点开以后能换。
    var change: String { pick("换一个", "Change") }

    // 部件上的
    var copy: String { pick("拷贝", "Copy") }
    var copied: String { pick("拷好了", "Copied") }
    func showLines(_ count: Int) -> String { pick("展开全部 \(count) 行", "Show all \(count) lines") }
    var showLess: String { pick("收起", "Show less") }
    var pause: String { pick("停一下", "Pause") }
    var goOn: String { pick("接着走", "Resume") }
    var again: String { pick("再来一次", "Again") }
    var reset: String { pick("从头来", "Reset") }
    var isOpen: String { pick("开着", "Open") }
    var isClosed: String { pick("收着", "Closed") }
    var nothingNearby: String { Nearby.nothing(isEnglish: isEnglish) }
    func mapCredit(hasAmap: Bool) -> String { hasAmap ? pick("地图来自 Apple、高德", "Map by Apple, AutoNavi") : pick("地图来自 Apple", "Map by Apple") }
    func round(_ number: Int, of count: Int) -> String { pick("第 \(number) 轮，共 \(count) 轮", "Round \(number) of \(count)") }

    // 手表和眼镜
    var warning: String { pick("注意", "Important") }
    var tip: String { pick("提示", "Good to know") }
    var previous: String { pick("上一条", "Previous") }
    var next: String { pick("下一条", "Next") }

    func choose(_ glance: Glance) -> String {
        switch glance.choice {
        case .toggle: glance.isOn ? pick("已打开", "On") : pick("打开", "Turn on")
        case .clearFilters: showAll
        case .fold: glance.isOn ? pick("收起", "Close") : pick("点开", "Open")
        case .timer: glance.isOn ? pause : go
        case .item, .option, nil: glance.isOn ? pick("已选", "Picked") : pick("选这一项", "Pick this")
        }
    }

    // 说话
    var speak: String { pick("说话", "Speak") }
    var stopListening: String { pick("说完了", "Done speaking") }
    var listening: String { pick("正在听，请说", "Listening") }
    var openingMicrophone: String { pick("正在打开麦克风", "Turning on the microphone") }
    var readyToSpeak: String { pick("语音模型下载好了，现在可以说了", "Ready. You can speak now") }
    var spokenLanguage: String { pick("说话的语言", "Spoken language") }
    func downloading(_ language: SpokenLanguage, _ fraction: Double) -> String {
        let percent = fraction.formatted(.percent.precision(.fractionLength(0)))
        return switch language {
        case .chinese: pick("正在下载中文语音模型 \(percent)，只需要这一次", "Getting Chinese speech ready, just this once: \(percent)")
        case .english: pick("正在下载英文语音模型 \(percent)，只需要这一次", "Getting English speech ready, just this once: \(percent)")
        }
    }

    func explain(_ problem: Listener.Problem) -> String {
        switch problem {
        case .ear(.notAllowed): pick("GenUI 还不能用麦克风", "GenUI can’t use the microphone yet")
        case .ear(.noMicrophone): pick("没有找到麦克风，接上一个再试", "No microphone found. Connect one and try again")
        case .ear(.unavailable): pick("这台 Mac 现在不能识别说话", "This Mac can’t recognise speech right now")
        case .ear(.noDownload): pick("语音模型没有下载好，看看网络再试", "Speech couldn’t be downloaded. Check your connection and try again")
        case .nothingHeard: pick("没有听到说话，再试一次", "Didn’t hear anything. Try again")
        }
    }

    // 照片
    var addPhotos: String { pick("添加照片", "Add photos") }
    func removePhoto(_ number: Int) -> String { pick("去掉第 \(number) 张照片", "Remove photo \(number)") }
    func photo(_ number: Int) -> String { pick("第 \(number) 张照片", "Photo \(number)") }
    func photoOnly(_ count: Int) -> String { pick("\(count) 张照片", count == 1 ? "1 photo" : "\(count) photos") }

    func explain(_ problem: AppModel.PhotoProblem) -> String {
        switch problem {
        case .file(.unreadable): pick("这个打不开，换一张 HEIC、JPEG 或 PNG 照片", "Couldn’t open that. Use a HEIC, JPEG or PNG photo")
        case .file(.tooLarge): pick("这张照片太大，换一张 50 MB 以内的", "That photo is too large. Use one under 50 MB")
        case .tooMany: pick("一次最多放四张照片", "Four photos at most")
        }
    }

    /// 第一次发照片之前说一声。
    func photosGo(to service: Service) -> String {
        pick("照片会发给 \(service.name)，它把数据存放在\(service.home.chinese)", "Photos go to \(service.name), which stores data in \(service.home.english)")
    }

    func requestsGo(to service: Service) -> String {
        pick("你的要求会发给 \(service.name)，它把数据存放在\(service.home.chinese)。", "Your requests go to \(service.name), which stores data in \(service.home.english).")
    }

    func explain(_ problem: ScreenModel.Problem) -> String {
        let name = Service.current.name
        return switch problem {
        case .unusable, .model(.badRequest): pick("这次没能画好", "This one didn’t come out right")
        case .model(.noKey): pick("还没有填 \(name) 密钥", "Add your \(name) key first")
        case .model(.keyLocked): pick("没能从钥匙串读取密钥", "The key couldn’t be read from your keychain")
        case .model(.wrongKey): pick("\(name) 不认这个密钥", "\(name) didn’t accept this key")
        case .model(.noCredit): pick("\(name) 账户的余额用完了", "Your \(name) account has no credit left")
        case .model(.tooManyRequests), .model(.busy): pick("\(name) 现在很忙，过一会儿再试", "\(name) is busy. Try again in a moment")
        case .model(.offline): pick("没有连上网络", "You’re offline")
        case .model(.timeout): pick("等了很久，没有回音", "This took too long")
        case .model(.interrupted): pick("说到一半断了", "The connection dropped")
        case .model(.refused): pick("\(name) 不处理这个要求", "\(name) won’t handle this request")
        }
    }

    /// 确认界面最上面的一行:说一声和按下去一样。
    func sayYes(_ purpose: Purpose) -> String {
        switch purpose {
        case .payment: pick("说“好”就付款", "Say “yes” to pay")
        case .booking: pick("说“好”就预约", "Say “yes” to book")
        case .send: pick("说“好”就发送", "Say “yes” to send")
        case .act: pick("说“好”就办", "Say “yes” to go ahead")
        }
    }

    func confirmAction(_ purpose: Purpose) -> String {
        switch purpose {
        case .payment: pick("付款", "Pay")
        case .booking: pick("预约", "Book")
        case .send: pick("发送", "Send")
        case .act: pick("就这么办", "Do it")
        }
    }

    func completed(_ purpose: Purpose) -> String {
        switch purpose {
        case .payment: pick("已付款", "Paid")
        case .booking: pick("已预约", "Booked")
        case .send: pick("已发送", "Sent")
        case .act: pick("办好了", "Done")
        }
    }

    func recipient(_ purpose: Purpose, _ names: [String]) -> String {
        let list = names.joined(separator: pick("、", ", "))
        return switch purpose {
        case .payment: pick("付给 \(list)", "To \(list)")
        case .booking: pick("向\(list)预约", "With \(list)")
        case .send: pick("发给 \(list)", "To \(list)")
        case .act: list
        }
    }
}
