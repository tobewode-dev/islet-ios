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
                            Text("屿笺 · Islet 2.0").font(.headline)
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
                    Text("内容保存在本机，删除应用会清除本地数据。JSON 备份包括图片和回收站，未加密，请妥善保存。单页可从编辑器分享 Markdown 文本。")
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
                        let ids = library.book.descendants(of:p.id)
                        library.book.pages.removeAll { ids.contains($0.id) && $0.removed }
                    }
                }
            }
    }
}
struct Guide: View {
    var body: some View {
        List {
            Section("整理页面") {
                Text("轻点底部加号选择模板。轻点标题更换图标、风景或照片，也可以隐藏封面。用空格分隔多个标签。")
                Text("从页面末尾新建子页面。也可以在页面右上角的菜单中移动到其他页面。")
            }
            Section("编辑内容") {
                Text("点进任意一段文字，用底部工具条在它后面添加内容块。长按内容块或点编辑中的省略号，切换类型、复制或删除。右上角菜单内可以拖动排序。书本按钮可切换沉浸阅读。")
                Text("用页面链接串起相关笔记，被引用的页面底部会列出链接来源。Markdown 分享仅含文字与图片说明，完整图片请用备份导出。")
            }
            Section("安排任务") {
                Text("待办块会自动加入看板。设定日期后，任务也会出现在日历中。点任务文字可调整日期和进度，点下方页面名称返回原页面。日历中橙点代表任务，深色或浅色小点代表手记。")
            }
            Section("示例内容") { Text("首次打开时包含旅行、阅读和灵感示例。长按页面列表中的示例即可移至回收站。") }
        }.navigationTitle("使用指南")
    }
}
