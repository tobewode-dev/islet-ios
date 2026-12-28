import SwiftUI
import UniformTypeIdentifiers

struct Preferences: View {
    @EnvironmentObject var library: Library
    @Environment(\.dismiss) var dismiss
    @AppStorage("theme") var theme = 0
    @AppStorage("accent") var accent = 0
    @State private var importing = false
    @State private var exporting = false
    @State private var pending: Book?
    @State private var message: String?
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing:14) {
                        Image(systemName:"sailboat.fill").font(.title).foregroundStyle(.white).frame(width:60,height:60).background(Palette.at(accent).ink.gradient,in:RoundedRectangle(cornerRadius:16))
                        VStack(alignment:.leading,spacing:6) {
                            Text("屿笺 · Islet 3.0").font(.headline)
                            Text("\(library.book.live.count) 个页面 · \(library.book.tasks.count) 项待办").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }.padding(.vertical,5)
                    NavigationLink("使用指南") { Guide() }
                    NavigationLink("回收站") { Trash() }
                }
                Section("外观") {
                    Picker("主题",selection:$theme) {
                        Text("跟随系统").tag(0); Text("浅色").tag(1); Text("深色").tag(2)
                    }
                    HStack {
                        Text("强调色")
                        Spacer()
                        ForEach(0..<4,id:\.self) { i in
                            Button { accent = i } label: {
                                Circle().fill(Palette.at(i).ink).frame(width:34,height:34).overlay {
                                    if accent == i { Image(systemName:"checkmark").bold().foregroundStyle(.white) }
                                }
                            }.buttonStyle(Bounce()).accessibilityLabel(["深海","珊瑚","鸢紫","松绿"][i])
                        }
                    }
                }
                Section {
                    Button("导出完整备份",systemImage:"square.and.arrow.up") { exporting = true }
                    Button("从备份恢复",systemImage:"square.and.arrow.down") { importing = true }
                } header: { Text("数据") } footer: {
                    Text("内容保存在本机，删除应用会清除本地数据。JSON 备份包括图片、文集、历史文稿和回收站，未加密，请妥善保存。单页可从编辑器分享 Markdown 文本。")
                }
            }.navigationTitle("工作区设置").toolbar { Button("完成") { dismiss() } }
                .fileExporter(isPresented:$exporting,document:Backup(library.book),contentType:.json,defaultFilename:"Islet-Backup") { result in
                    if case .failure(let error) = result { message = error.localizedDescription }
                }
                .fileImporter(isPresented:$importing,allowedContentTypes:[.json]) { result in
                    do {
                        let url = try result.get()
                        let scoped = url.startAccessingSecurityScopedResource()
                        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                        pending = try JSONDecoder().decode(Book.self,from:Data(contentsOf:url)).validated()
                    } catch { message = "无法导入，请选择屿笺导出的完整 JSON 文件。" }
                }
                .alert("数据操作失败",isPresented:Binding(get:{ message != nil },set:{ if !$0 { message = nil } })) { Button("知道了") {} } message: { Text(message ?? "") }
                .confirmationDialog("用备份中的 \(pending?.pages.count ?? 0) 个页面覆盖当前工作区？此操作无法撤销。",isPresented:Binding(get:{ pending != nil },set:{ if !$0 { pending = nil } }),titleVisibility:.visible) {
                    Button("覆盖并恢复",role:.destructive) { if let book = pending { library.replace(book) } }
                }
        }
    }
}
struct Trash: View {
    @EnvironmentObject var library: Library
    @State private var selected: Page?
    var body: some View {
        let removed = library.book.pages.filter(\.removed)
        List(removed) { p in
            HStack {
                Label(p.name,systemImage:p.icon)
                Spacer()
                Button("恢复") { library.book.restore(p.id) }.buttonStyle(.borderless)
                Button("永久删除",systemImage:"trash",role:.destructive) { selected = p }.labelStyle(.iconOnly).buttonStyle(.borderless)
            }
        }.navigationTitle("回收站")
            .overlay { if removed.isEmpty { ContentUnavailableView("回收站为空",systemImage:"trash") } }
            .confirmationDialog("永久删除此页及其子页面？",isPresented:Binding(get:{selected != nil},set:{ if !$0 { selected = nil } }),titleVisibility:.visible) {
                Button("永久删除",role:.destructive) {
                    if let p = selected {
                        library.book.eraseTrashed(p.id)
                    }
                }
            }
    }
}
struct Guide: View {
    var body: some View {
        List {
            Section("写一本书") {
                Text("书房 → 文集 → 新建文集。先设书名和目标字数，再选择空白、回忆录或旅行随笔模板。清空目标字数即可关闭进度条。")
                Text("点「加一章」选取已有页面、导入文稿或新写一篇。在目录右侧标记定稿，点「编排」拖动排序或移出。删除文集会保留原页面。")
                Text("同一页面可以被多本文集收录。修改内容与定稿状态会同步到所有收录它的文集。回收站里的页面暂不显示，恢复后回到原来的位置。")
            }
            Section("专注与历史") {
                Text("右上角菜单可进入专注写作、查找与替换。轻点搜索结果定位到内容块，向左滑动可替换这一段。")
                Text("「历史文稿」保留最近 12 份文字稿，替换前自动留稿。打开任意稿件可恢复为独立页面。旧图片请通过完整备份保留。")
            }
            Section("导入与导出") {
                Text("书房右上角可导入 UTF-8 文本或 Markdown。页面和文集均可导出 PDF 或 Markdown。PDF 含正文照片，Markdown 只保留说明。")
            }
            Section("整理页面") {
                Text("轻点底部加号选择模板。轻点标题更换图标、风景或照片，也可以隐藏封面。用空格分隔多个标签。")
                Text("从页面末尾新建子页面。也可以在页面右上角的菜单中移动到其他页面。")
            }
            Section("编辑内容") {
                Text("点进任意一段文字，用底部工具条在它后面添加内容块。长按内容块或点编辑中的省略号，切换类型、复制或删除。右上角菜单内可以拖动排序。书本按钮可切换沉浸阅读。")
                Text("用页面链接串起相关笔记，被引用的页面底部会列出链接来源。Markdown 分享仅含文字与图片说明，要保留完整工作区，请在设置中导出备份。")
            }
            Section("安排任务") {
                Text("待办块会自动加入看板。设定日期后，任务也会出现在日历中。点任务文字可调整日期和进度，点下方页面名称返回原页面。日历中橙点代表任务，深色或浅色小点代表手记。")
            }
            Section("示例内容") { Text("首次打开时包含旅行、阅读和灵感示例。长按页面列表中的示例即可移至回收站。") }
        }.navigationTitle("使用指南")
    }
}
