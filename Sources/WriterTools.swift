import SwiftUI
import UniformTypeIdentifiers

struct ImportSheet: View {
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    var volumeID: UUID? = nil
    @State private var source = ""
    @State private var name = "导入的文稿"
    @State private var choosing = false
    @State private var failed = false
    @FocusState private var editing: Bool
    private var supported: [UTType] {
        [.plainText,UTType(filenameExtension:"md") ?? .text]
    }
    private var ready: Bool {
        !source.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && source.utf8.count <= 1_000_000
    }
    var body: some View {
        NavigationStack {
            VStack(alignment:.leading,spacing:14) {
                TextField("页面标题",text:$name).font(.headline).padding().folio(15)
                HStack {
                    Button("选取文件",systemImage:"folder") { choosing = true }
                    Spacer()
                    if editing {
                        Button { editing = false } label: { Image(systemName:"keyboard.chevron.compact.down") }.accessibilityLabel("收起键盘")
                    }
                }
                TextEditor(text:$source).focused($editing).scrollContentBackground(.hidden)
                    .font(.body).padding(10).folio(15).accessibilityLabel("粘贴或修改文稿")
                Text(source.utf8.count > 1_000_000 ? "超过 1 MB，请拆分文稿。" : "粘贴文字或选择 UTF-8 编码的 .md、.txt 文件。首行 # 标题会替代上面的名称。")
                    .font(.footnote).foregroundStyle(Color.dim).fixedSize(horizontal:false,vertical:true)
            }.padding(18).background(Color.paper)
                .navigationTitle(volumeID == nil ? "导入为新页面" : "导入为新章节").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement:.confirmationAction) {
                        Button("导入") {
                            let value = Page.importing(source,name:name)
                            dismiss()
                            if let volumeID { library.addChapter(value,to:volumeID) }
                            else { library.add(value) }
                        }.disabled(!ready)
                    }
                }
                .fileImporter(isPresented:$choosing,allowedContentTypes:supported) { result in
                    do {
                        let url = try result.get()
                        let scoped = url.startAccessingSecurityScopedResource()
                        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                        let handle = try FileHandle(forReadingFrom:url)
                        defer { try? handle.close() }
                        guard let data = try handle.read(upToCount:1_000_001), data.count <= 1_000_000,
                              let text = String(data:data,encoding:.utf8),!text.contains("\0") else {
                            throw CocoaError(.fileReadCorruptFile)
                        }
                        source = text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
                        name = url.deletingPathExtension().lastPathComponent
                    } catch { failed = true }
                }
                .alert("请选取 1 MB 以内的 UTF-8 文本文件",isPresented:$failed) { Button("知道了") {} }
        }
    }
}

struct DraftList: View {
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    @Binding var page: Page
    @State private var same = false
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button("保存当前文稿",systemImage:"plus.circle") { same = !page.checkpoint("手动留稿") }
                    if same { Text("当前文字与最近一稿相同").font(.footnote).foregroundStyle(Color.dim) }
                } footer: {
                    Text("本页保留最近 12 份文字稿。恢复会新建页面。图片沿用原页面中仍存在的照片，完整存档请导出 JSON 备份。")
                }
                Section("历史文稿") {
                    if page.versions.isEmpty { Text("还没有历史文稿").foregroundStyle(Color.dim) }
                    ForEach(page.versions) { draft in
                        NavigationLink {
                            preview(draft)
                        } label: {
                            VStack(alignment:.leading,spacing:6) {
                                Text(draft.title.isEmpty ? "无标题" : draft.title).font(.headline).lineLimit(2)
                                Text(draft.date,format:.dateTime.year().month().day().hour().minute()).font(.subheadline)
                                Text("\(draft.reason) · \(draft.count) 字").font(.caption).foregroundStyle(Color.dim)
                            }.padding(.vertical,4)
                        }
                    }.onDelete { offsets in
                        var drafts = page.versions
                        drafts.remove(atOffsets:offsets)
                        page.drafts = drafts
                    }
                }
            }.navigationTitle("历史文稿").toolbar { Button("完成") { dismiss() } }
        }
    }
    private func preview(_ draft: Draft) -> some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                Text(draft.title.isEmpty ? "无标题" : draft.title).font(.printTitle(25))
                Text(draft.date,style:.date).font(.caption).foregroundStyle(Color.dim)
                Divider()
                ForEach(draft.blocks) { b in
                    if b.kind == .line { Divider() }
                    else if b.kind == .link {
                        Label(library.book.live.first { $0.id == b.target }?.name ?? "链接失效",systemImage:"link")
                    } else {
                        Text(b.kind == .photo ? "[图片] " + b.text : b.text)
                            .font(b.kind == .heading ? .headline : .body).lineSpacing(5).textSelection(.enabled)
                    }
                }
            }.frame(maxWidth:.infinity,alignment:.leading).padding(22)
        }.navigationTitle("预览").navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge:.bottom) {
                Button("恢复为新页面",systemImage:"doc.badge.plus") {
                    let copy = draft.copy(using:page)
                    dismiss()
                    library.add(copy)
                }.buttonStyle(.borderedProminent).controlSize(.large).padding(12)
            }
    }
}

struct FindInPage: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var page: Page
    @Binding var jump: UUID?
    @State private var query = ""
    @State private var replacement = ""
    @State private var prompt = false
    @State private var changed: Int?
    @FocusState private var focused: Bool
    private var hits: [Block] { page.blocks.filter { page.occurrences(of:query,in:$0) > 0 } }
    private var count: Int { hits.reduce(0) { $0 + page.occurrences(of:query,in:$1) } }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("查找内容",text:$query).focused($focused).autocorrectionDisabled()
                    TextField("替换为（留空将删除匹配文字）",text:$replacement).autocorrectionDisabled()
                    Button("替换全部 \(count) 处") { prompt = true }
                        .disabled(count == 0 || query == replacement)
                } footer: {
                    Text("区分大小写，仅在本页内容块内查找。轻点匹配项定位到原文。替换前会保留文字稿。")
                }
                if let changed {
                    Text("已替换 \(changed) 处").foregroundStyle(Color.ember)
                }
                ForEach(hits) { b in
                    Button {
                        jump = b.id
                        dismiss()
                    } label: {
                        VStack(alignment:.leading,spacing:8) {
                            Label("\(b.kind.rawValue) · \(page.occurrences(of:query,in:b)) 处",systemImage:b.kind.symbol)
                                .font(.caption).foregroundStyle(Color.dim)
                            excerpt(b).lineLimit(4).foregroundStyle(Color.ink)
                        }.padding(.vertical,5)
                    }.swipeActions {
                        Button("替换本段") { changed = page.replaceText(query,with:replacement,in:b.id) }
                            .tint(Color.ember).disabled(query == replacement)
                    }
                }
            }.navigationTitle("查找与替换").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("关闭") { dismiss() } }
                .onAppear { focused = true }
                .onChange(of:query) { _,_ in changed = nil }
                .confirmationDialog("替换本页中的 \(count) 处文字？",isPresented:$prompt,titleVisibility:.visible) {
                    Button("确认替换") { changed = page.replaceText(query,with:replacement) }
                }
        }
    }
    private func excerpt(_ block: Block) -> Text {
        let s = block.text
        guard !query.isEmpty,let range = s.range(of:query) else { return Text(s) }
        let before = s[..<range.lowerBound].suffix(16)
        let after = s[range.upperBound...].prefix(50)
        return Text(String(before)) + Text(String(s[range])).bold().foregroundColor(.ember) + Text(String(after))
    }
}
