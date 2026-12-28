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
    var drafts: [Draft]?
    var finished: Bool?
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
    var manuscripts: [Manuscript]?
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
            for d in p.drafts ?? [] {
                guard ids.insert(d.id).inserted, Set(d.blocks.map(\.id)).count == d.blocks.count else { throw invalid }
            }
        }
        for m in volumes {
            guard ids.insert(m.id).inserted, (0...3).contains(m.cover), (0...9_999_999).contains(m.goal),
                  Set(m.order).count == m.order.count, parents.isSuperset(of:m.order) else { throw invalid }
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

// Chapters are references. Editing a page never changes the order of a manuscript.
struct Manuscript: Identifiable, Codable, Equatable {
    var id = UUID()
    var title = ""
    var note = ""
    var cover = 2
    var image: Data?
    var goal = 10000
    var order: [UUID] = []
    var lastChapter: UUID?

    var name: String {
        let clean = title.trimmingCharacters(in:.whitespacesAndNewlines)
        return clean.isEmpty ? "未命名文集" : clean
    }
    mutating func include(_ id: UUID) {
        if !order.contains(id) { order.append(id) }
    }
    mutating func exclude(_ id: UUID) {
        order.removeAll { $0 == id }
        if lastChapter == id { lastChapter = nil }
    }
    func current(in pages: [Page]) -> Page? {
        pages.first { $0.id == lastChapter } ?? pages.first { $0.finished != true } ?? pages.first
    }
    // Keep a trashed page's place even when the remaining chapters are reordered.
    mutating func reorder(_ visible: [UUID]) {
        let ids = Set(visible)
        let slots = order.indices.filter { ids.contains(order[$0]) }
        guard ids.count == visible.count, slots.count == visible.count else { return }
        for (index, id) in zip(slots,visible) { order[index] = id }
    }
}

enum CollectionPlan: String, CaseIterable, Identifiable {
    case empty = "自由编排", memoir = "人生回忆录", journey = "旅行随笔"
    var id: String { rawValue }
    var suggestions: [String] {
        switch self {
        case .empty: return []
        case .memoir: return ["记忆里的家","第一次远行","改变我的人","走过的弯路","写给未来的我"]
        case .journey: return ["出发那天","路上遇见的人","带回家的风景"]
        }
    }
}

extension Book {
    var volumes: [Manuscript] {
        get { manuscripts ?? [] }
        set { manuscripts = newValue }
    }
    func chapters(in volume: Manuscript) -> [Page] {
        let index = Dictionary(uniqueKeysWithValues:pages.filter { !$0.removed }.map { ($0.id,$0) })
        return volume.order.compactMap { index[$0] }
    }
    mutating func create(_ value: Manuscript, plan: CollectionPlan = .empty) {
        var m = value
        for (index, title) in plan.suggestions.enumerated() {
            let p = Page(title:title,icon:"pencil.line",cover:(m.cover+index)%4,tags:plan.rawValue)
            pages.append(p)
            m.include(p.id)
        }
        volumes.insert(m,at:0)
    }
    mutating func eraseTrashed(_ id: UUID) {
        guard pages.contains(where: { $0.id == id && $0.removed }) else { return }
        let group = descendants(of:id)
        let erased = Set(pages.filter { group.contains($0.id) && $0.removed }.map(\.id))
        pages.removeAll { erased.contains($0.id) }
        for i in pages.indices where pages[i].parent.map(erased.contains) == true { pages[i].parent = nil }
        for i in volumes.indices {
            for pageID in erased { volumes[i].exclude(pageID) }
        }
    }
    func manuscriptMarkdown(_ volume: Manuscript) -> String {
        let all = live
        var parts = ["# " + volume.name]
        if !volume.note.isEmpty { parts.append(volume.note) }
        for page in chapters(in:volume) {
            parts.append("---")
            parts.append(page.markdown(in:all))
        }
        return parts.joined(separator:"\n\n")
    }
}

// Text snapshots share photo IDs with their source. Never embed image data in history.
struct Draft: Identifiable, Equatable, Codable {
    var id = UUID()
    let date: Date
    let reason: String
    let title: String
    let blocks: [Block]
    var count: Int { blocks.reduce(0) { $0 + $1.text.count } }
    init(_ page: Page, reason: String, date: Date) {
        self.date = date
        self.reason = reason
        title = page.title
        blocks = page.blocks.map { b in
            var block = b
            block.image = nil
            return block
        }
    }
    func copy(using source: Page) -> Page {
        var copy = Page(title:(title.isEmpty ? "无标题" : title) + " · 恢复稿",
                        icon:source.icon,cover:source.cover,tags:source.tags)
        let media = Dictionary(uniqueKeysWithValues:source.blocks.map { ($0.id,$0.image) })
        copy.blocks = blocks.map { original in
            var b = original
            b.id = UUID()
            if b.kind == .photo {
                b.image = media[original.id] ?? nil
                if b.image == nil { b.kind = .text; b.text = "[原图已移除] " + b.text }
            }
            return b
        }
        return copy
    }
}

extension Page {
    var versions: [Draft] { drafts ?? [] }
    var minutes: Int { max(1,(words + 399)/400) }
    @discardableResult
    mutating func checkpoint(_ reason: String, at date: Date = Date()) -> Bool {
        let d = Draft(self,reason:reason,date:date)
        if let first = versions.first,first.title == title,first.blocks == d.blocks { return false }
        drafts = [d] + Array(versions.prefix(11))
        return true
    }
    func occurrences(of query: String, in b: Block) -> Int {
        guard !query.isEmpty, b.kind != .link, b.kind != .line else { return 0 }
        return b.text.components(separatedBy:query).count - 1
    }
    @discardableResult
    mutating func replaceText(_ query: String, with replacement: String, in only: UUID? = nil) -> Int {
        guard !query.isEmpty, query != replacement else { return 0 }
        var hits = 0
        for i in blocks.indices where only == nil || blocks[i].id == only {
            let count = occurrences(of:query,in:blocks[i])
            if count == 0 { continue }
            if hits == 0 { checkpoint("替换前") }
            blocks[i].text = blocks[i].text.replacingOccurrences(of:query,with:replacement)
            hits += count
        }
        return hits
    }
    static func importing(_ source: String, name: String) -> Page {
        let input = source.replacingOccurrences(of:"\r\n",with:"\n").replacingOccurrences(of:"\r",with:"\n")
        var result = Page(title:name,icon:"doc.plaintext",blocks:[])
        var fence: String?
        var code: [String] = []
        var hasTitle = false
        for line in input.components(separatedBy:"\n") {
            if let marker = fence {
                if line.hasPrefix(marker) {
                    result.blocks.append(Block(.code,code.joined(separator:"\n")))
                    fence = nil
                    code = []
                } else { code.append(line) }
                continue
            }
            let text = line.trimmingCharacters(in:.whitespaces)
            if text.isEmpty { continue }
            if line.hasPrefix("~~~") || line.hasPrefix("```") {
                fence = String(line.prefix(3))
            } else if !hasTitle && result.blocks.isEmpty && line.hasPrefix("# ") {
                result.title = String(line.dropFirst(2)); hasTitle = true
            } else if line.hasPrefix("#"), let space = line.firstIndex(of:" "), line[..<space].allSatisfy({ $0 == "#" }) {
                result.blocks.append(Block(.heading,String(line[line.index(after:space)...])))
            } else if text == "---" || text == "***" {
                result.blocks.append(Block(.line))
            } else if line.hasPrefix("- [ ] ") || line.lowercased().hasPrefix("- [x] ") {
                result.blocks.append(Block(.todo,String(line.dropFirst(6)),stage:line.hasPrefix("- [ ] ") ? .pending : .done))
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                result.blocks.append(Block(.bullet,String(line.dropFirst(2))))
            } else if line.hasPrefix("> ") {
                result.blocks.append(Block(.quote,String(line.dropFirst(2))))
            } else {
                result.blocks.append(Block(.text,line))
            }
        }
        if fence != nil { result.blocks.append(Block(.code,code.joined(separator:"\n"))) }
        if result.blocks.isEmpty { result.blocks = [Block(.text)] }
        return result
    }
}
