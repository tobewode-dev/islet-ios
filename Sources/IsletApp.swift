import SwiftUI
import UniformTypeIdentifiers

struct Backup: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var book: Book
    init(_ book: Book) { self.book = book }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        book = try JSONDecoder().decode(Book.self, from:data).validated()
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents:try JSONEncoder().encode(book))
    }
}

final class Library: ObservableObject {
    @Published var error: String?
    @Published var path: [UUID] = []
    @Published var book: Book { didSet { schedule() } }
    private let url: URL
    private var waiting: DispatchWorkItem?
    private let queue = DispatchQueue(label:"islet.save",qos:.utility)
    private var writable = true
    init() {
        let directory = URL.applicationSupportDirectory.appendingPathComponent("Islet", isDirectory:true)
        url = directory.appendingPathComponent("Space.json")
        book = Book(pages:[])
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.environment["ISLET_SCREEN"] != nil {
            writable = false
            book = Book.demo
            return
        }
        #endif
        do {
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
            if FileManager.default.fileExists(atPath:url.path) {
                book = try JSONDecoder().decode(Book.self,from:Data(contentsOf:url)).validated()
            } else {
                book = Book.demo
                try JSONEncoder().encode(book).write(to:url, options:.atomic)
            }
        } catch {
            writable = false
            self.error = "无法打开工作区。为保护原文件，已暂停保存。请从设置导入备份。\n" + error.localizedDescription
        }
    }
    func schedule(immediately: Bool = false) {
        guard writable else { return }
        waiting?.cancel()
        let snapshot = book
        let dest = url
        let work = DispatchWorkItem { [weak self] in
            do {
                try JSONEncoder().encode(snapshot).write(to:dest, options:.atomic)
            } catch {
                let reason = error.localizedDescription
                DispatchQueue.main.async { self?.error = "保存失败 · " + reason }
            }
        }
        waiting = work
        if immediately { queue.sync(execute:work) }
        else { queue.asyncAfter(deadline:.now() + 0.36,execute:work) }
    }
    func replace(_ value: Book) {
        writable = true
        path = []
        book = value
        schedule(immediately:true)
    }
    func binding(_ id: UUID) -> Binding<Page>? {
        guard let initial = book.pages.first(where: { $0.id == id && !$0.removed }) else { return nil }
        return Binding(get:{ self.book.pages.first { $0.id == id } ?? initial },set:{ page in
            guard let i = self.book.pages.firstIndex(where:{ $0.id == id }) else { return }
            var edited = page
            var old = self.book.pages[i]
            // Coalesce typing into at most one automatic snapshot per ten minutes.
            if old.drafts == edited.drafts,
               old.versions.first.map({ Date().timeIntervalSince($0.date) >= 600 }) ?? true,
               old.words > 0 || !old.title.isEmpty,
               old.title != page.title || old.blocks != page.blocks {
                old.checkpoint("自动留稿")
                edited.drafts = old.drafts
            }
            edited.updated = Date()
            self.book.pages[i] = edited
        })
    }
    func open(_ id: UUID) {
        if let i = path.firstIndex(of:id) { path = Array(path.prefix(i+1)) }
        else { path.append(id) }
    }
    func add(_ page: Page, parent: UUID? = nil) {
        var new = page
        new.parent = parent
        new.updated = Date()
        book.pages.insert(new,at:0)
        open(new.id)
    }
    func copy(_ page: Page) {
        var new = page
        new.id = UUID()
        new.title = page.name + " · 副本"
        new.journalDay = nil
        new.drafts = nil
        new.finished = nil
        new.blocks = new.blocks.map { var b = $0; b.id = UUID(); return b }
        add(new,parent:page.parent)
    }
    func task(_ title: String, in id: UUID?, due: Date?) {
        let b = Block(.todo,title,due:due)
        if let i = book.pages.firstIndex(where:{ $0.id == id && !$0.removed }) {
            book.pages[i].blocks.append(b)
            book.pages[i].updated = Date()
        } else {
            book.pages.insert(Page(title:"收件箱",icon:"tray.fill",cover:2,blocks:[b]),at:0)
        }
    }
}
@main
struct IsletApp: App {
    @StateObject private var library = Library()
    @AppStorage("theme") private var theme = 0
    @AppStorage("accent") private var accent = 0
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            Workspace()
                .environmentObject(library)
                .environment(\.locale,Locale(identifier:"zh_Hans_CN"))
                .tint(Palette.at(accent).ink)
                .preferredColorScheme(theme == 0 ? nil : (theme == 1 ? .light : .dark))
                .alert("工作区提示",isPresented:Binding(get:{ library.error != nil },set:{ if !$0 { library.error = nil } })) {
                    Button("知道了") { library.error = nil }
                } message: { Text(library.error ?? "") }
                .onChange(of:phase) { _,next in if next != .active { library.schedule(immediately:true) } }
        }
    }
}

extension Library {
    func journal(_ date: Date) {
        if let p = book.journal(on:date) { open(p.id); return }
        var p = Blueprint.day.page
        p.journalDay = date
        p.title = date.formatted(.dateTime.month().day().weekday().locale(Locale(identifier:"zh_CN")))
        for i in p.blocks.indices where p.blocks[i].kind == .todo { p.blocks[i].due = date }
        add(p)
    }
}

extension Library {
    func volumeBinding(_ id: UUID) -> Binding<Manuscript>? {
        guard let initial = book.volumes.first(where:{ $0.id == id }) else { return nil }
        return Binding(get:{ self.book.volumes.first { $0.id == id } ?? initial },set:{ value in
            guard let i = self.book.volumes.firstIndex(where:{ $0.id == id }) else { return }
            self.book.volumes[i] = value
        })
    }
    func openChapter(_ pageID: UUID, in id: UUID) {
        if let volume = volumeBinding(id), volume.wrappedValue.order.contains(pageID) {
            volume.wrappedValue.lastChapter = pageID
        }
        open(pageID)
    }
    func makeVolume(_ value: Manuscript, plan: CollectionPlan) {
        book.create(value,plan:plan)
        open(value.id)
    }
    func addChapter(_ value: Page, to id: UUID) {
        var next = book
        guard let index = next.volumes.firstIndex(where:{ $0.id == id }) else { return }
        next.pages.insert(value,at:0)
        next.volumes[index].include(value.id)
        next.volumes[index].lastChapter = value.id
        book = next
        open(value.id)
    }
}
