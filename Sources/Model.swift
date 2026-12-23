import Foundation

enum Kind: String, Codable, CaseIterable, Identifiable {
    case text = "正文", heading = "标题", bullet = "列表", todo = "待办", quote = "引用", highlight = "提示", code = "代码", line = "分隔线", photo = "图片", link = "页面链接"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .text: return "text.alignleft"
        case .heading: return "textformat.size.larger"
        case .bullet: return "list.bullet"
        case .todo: return "checkmark.square"
        case .quote: return "text.quote"
        case .highlight: return "lightbulb"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .line: return "minus"
        case .photo: return "photo"
        case .link: return "link"
        }
    }
}
enum Stage: String, Codable, CaseIterable, Identifiable {
    case pending = "待开始", doing = "进行中", done = "已完成"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .pending: return "circle"
        case .doing: return "circle.lefthalf.filled"
        case .done: return "checkmark.circle.fill"
        }
    }
}
struct Block: Identifiable, Codable, Equatable {
    var id = UUID()
    var kind: Kind
    var text: String
    var stage: Stage = .pending
    var due: Date?
    var target: UUID?
    var image: Data?
    init(_ kind: Kind, _ text: String = "", stage: Stage = .pending, due: Date? = nil, target: UUID? = nil) {
        self.kind = kind
        self.text = text
        self.stage = stage
        self.due = due
        self.target = target
    }
}
struct Page: Identifiable, Codable, Equatable {
    var id = UUID()
    var title = ""
    var icon = "doc.text"
    var cover = 0
    var parent: UUID?
    var tags = ""
    var starred = false
    var removed = false
    var updated = Date()
    var blocks = [Block(.text)]
    var coverImage: Data?
    var hideCover: Bool?
    var journalDay: Date?
    var name: String { title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "无标题" : title }
    var labels: [String] { tags.split(whereSeparator: { " ,，#\n".contains($0) }).map(String.init) }
    var tasks: [Block] { blocks.filter { $0.kind == .todo } }
    var summary: String { blocks.first { !$0.text.isEmpty }?.text ?? "轻点开始记录" }
    func matches(_ term: String) -> Bool {
        term.isEmpty || ([name,tags] + blocks.map(\.text)).contains { $0.localizedCaseInsensitiveContains(term) }
    }
    func markdown(in pages: [Page]) -> String {
        var lines = ["# \(name)", labels.map { "#\($0)" }.joined(separator: " ")]
        for b in blocks {
            switch b.kind {
            case .heading: lines.append("## " + b.text)
            case .bullet: lines.append("- " + b.text)
            case .todo:
                let date = b.due.map { " · " + $0.formatted(date: .abbreviated, time: .omitted) } ?? ""
                lines.append((b.stage == .done ? "- [x] " : "- [ ] ") + b.text + date)
            case .quote, .highlight: lines.append("> " + b.text)
            case .code: lines.append("~~~\n" + b.text + "\n~~~")
            case .line: lines.append("---")
            case .photo: lines.append("[图片] " + b.text)
            case .link: lines.append("[[" + (pages.first { $0.id == b.target }?.name ?? "链接失效") + "]]")
            case .text: lines.append(b.text)
            }
        }
        return lines.joined(separator: "\n\n")
    }
}
struct Item: Identifiable {
    var page: UUID
    var source: String
    var block: Block
    var id: UUID { block.id }
}
struct Book: Codable, Equatable {
    var pages: [Page]
    var live: [Page] { pages.filter { !$0.removed }.sorted { $0.updated > $1.updated } }
    var tasks: [Item] {
        live.flatMap { p in p.tasks.map { Item(page:p.id, source:p.name, block:$0) } }
    }
    func descendants(of id: UUID) -> Set<UUID> {
        var group: Set<UUID> = [id]
        var previous = 0
        while previous != group.count {
            previous = group.count
            for p in pages where p.parent.map({ group.contains($0) }) == true { group.insert(p.id) }
        }
        return group
    }
    mutating func trash(_ id: UUID) {
        let group = descendants(of:id)
        for i in pages.indices where group.contains(pages[i].id) { pages[i].removed = true }
    }
    mutating func restore(_ id: UUID) {
        let group = descendants(of:id)
        let valid = Set(live.map(\.id))
        for i in pages.indices where group.contains(pages[i].id) {
            pages[i].removed = false
            if pages[i].id == id, let parent = pages[i].parent, !valid.contains(parent) { pages[i].parent = nil }
        }
    }
    mutating func setStage(_ id: UUID, _ stage: Stage) {
        for i in pages.indices where !pages[i].removed {
            if let j = pages[i].blocks.firstIndex(where: { $0.id == id && $0.kind == .todo }) {
                pages[i].blocks[j].stage = stage
                pages[i].updated = Date()
                return
            }
        }
    }
    func validated() throws -> Book {
        var ids = Set<UUID>()
        let parents = Set(pages.map(\.id))
        let invalid = CocoaError(.fileReadCorruptFile)
        for p in pages {
            guard ids.insert(p.id).inserted, (0...3).contains(p.cover) else { throw invalid }
            if let parent = p.parent {
                guard parents.contains(parent), !descendants(of:p.id).contains(parent) else { throw invalid }
            }
            for b in p.blocks where !ids.insert(b.id).inserted { throw invalid }
        }
        return self
    }
    static var demo: Book {
        let today = Date()
        let tomorrow = Calendar.current.date(byAdding:.day, value:1, to:today)
        var trip = Page(title:"去海边的周末", icon:"sailboat.fill", cover:0, tags:"旅行 周末", starred:true, blocks:[
            Block(.quote,"留两天给海风，给自己一段没有闹钟的清晨。"),
            Block(.heading,"出发之前"), Block(.todo,"确认民宿与车次",stage:.done,due:today),
            Block(.todo,"整理日落拍摄清单",stage:.doing,due:today), Block(.todo,"给相机充电",due:tomorrow),
            Block(.heading,"想去的地方"), Block(.bullet,"灯塔下的老书店"),Block(.bullet,"南岸步道 · 夕阳")
        ])
        let kit = Page(title:"随身物品",icon:"backpack.fill",cover:3,parent:trip.id,tags:"旅行",blocks:[
            Block(.todo,"带上防晒霜"),Block(.todo,"装好耳机和充电线")])
        trip.blocks.append(Block(.link,target:kit.id))
        let ideas = Page(title:"灵感收集簿",icon:"sparkles",cover:1,tags:"设计 灵感",starred:true,blocks:[
            Block(.highlight,"把偶然遇见的好点子先放在这里。"), Block(.heading,"窗边的光"),
            Block(.text,"用同一个角度拍下四季的窗景，做成一组明信片。"),
            Block(.todo,"选出第一张照片",due:today),Block(.line),Block(.text)])
        let book = Page(title:"读书手记",icon:"books.vertical.fill",cover:2,tags:"阅读",blocks:[
            Block(.heading,"《小王子》"), Block(.text,"重读时发现，我最在意的是那些平凡的日常。"),Block(.quote,"时间如何改变我们看待一朵花的方式？")])
        trip.updated = Date()
        return Book(pages:[trip,ideas,book,kit])
    }
}

enum Blueprint: String, CaseIterable, Identifiable {
    case empty = "空白页面", day = "每日手记", project = "项目规划", notes = "会议记录", reading = "阅读笔记", week = "每周回顾"
    var id: String { rawValue }
    var page: Page {
        switch self {
        case .empty: return Page()
        case .day: return Page(title:Date().formatted(.dateTime.month().day().weekday()),icon:"sun.max.fill",cover:1,tags:"日记",blocks:[Block(.heading,"今天最重要的事"),Block(.todo,due:Date()),Block(.heading,"此刻的感受"),Block(.text),Block(.highlight,"值得记住的小事")])
        case .notes: return Page(title:rawValue,icon:"person.2.fill",cover:2,tags:"会议",blocks:[Block(.heading,"参会人"),Block(.text),Block(.heading,"议题与决定"),Block(.bullet),Block(.heading,"行动项"),Block(.todo)])
        case .project: return Page(title:rawValue,icon:"flag.fill",cover:0,tags:"项目",blocks:[Block(.highlight,"目标与交付成果"),Block(.text),Block(.heading,"里程碑"),Block(.todo,"明确范围"),Block(.todo,"完成初稿"),Block(.todo,"验收与复盘")])
        case .reading: return Page(title:rawValue,icon:"book.fill",cover:3,tags:"阅读",blocks:[Block(.heading,"作者与书名"),Block(.text),Block(.heading,"摘录"),Block(.quote),Block(.heading,"我的想法"),Block(.text)])
        case .week: return Page(title:rawValue,icon:"calendar",cover:1,tags:"复盘",blocks:[Block(.heading,"本周收获"),Block(.bullet),Block(.heading,"遇到的困难"),Block(.text),Block(.heading,"下周计划"),Block(.todo)])
        }
    }
}

extension Page {
    var words: Int { blocks.reduce(0) { $0 + $1.text.count } }
    var progress: String {
        let work = tasks
        return work.isEmpty ? "\(words) 字" : "\(work.filter { $0.stage == .done }.count)/\(work.count) 项"
    }
}
extension Book {
    func journal(on day: Date) -> Page? {
        live.first { p in p.journalDay.map { Calendar.current.isDate($0,inSameDayAs:day) } == true }
    }
    func due(on day: Date) -> [Item] {
        tasks.filter { item in item.block.due.map { Calendar.current.isDate($0,inSameDayAs:day) } == true }
    }
    func overdue(asOf day: Date) -> [Item] {
        let limit = Calendar.current.startOfDay(for:day)
        return tasks.filter { $0.block.stage != .done && ($0.block.due ?? .distantFuture) < limit }
            .sorted { ($0.block.due ?? .distantFuture) < ($1.block.due ?? .distantFuture) }
    }
    mutating func revise(_ b: Block) {
        for p in pages.indices where !pages[p].removed {
            if let i = pages[p].blocks.firstIndex(where: { $0.id == b.id && $0.kind == .todo }) {
                pages[p].blocks[i] = b
                pages[p].updated = Date()
                return
            }
        }
    }
}
