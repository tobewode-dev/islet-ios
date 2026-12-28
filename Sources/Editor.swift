import SwiftUI
import PhotosUI

private enum Sheet: String, Identifiable {
    case details, sort, child, link, outline, type, drafts, find, publish, membership
    var id: String { rawValue }
}
enum Change { case delete, duplicate, convert(Kind) }

struct Editor: View {
    @EnvironmentObject var library: Library
    @Environment(\.dismiss) var dismiss
    @Environment(\.accessibilityReduceMotion) var reduce
    @Binding var page: Page
    @State private var panel: Sheet?
    @State private var showingDelete = false
    @State private var picking = false
    @State private var history: [Page] = []
    @State private var photo: PhotosPickerItem?
    @State private var loading = false
    @State private var reading = false
    @State private var quiet = false
    @State private var jump: UUID?
    @State private var taskEdit: Block?
    @State private var shown = false
    @FocusState private var focus: UUID?
    @AppStorage("islet.type.size") private var textSize = 17.0
    @AppStorage("islet.type.serif") private var serif = false
    @AppStorage("islet.type.spacing") private var spacing = 5.0
    private var motion: Animation? { reduce ? nil : .spring(duration:0.36,bounce:0.14) }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment:.leading,spacing:0) {
                    if !quiet { header }
                    article.padding(.top,quiet ? 18 : 0)
                    if !quiet { footer }
                }.frame(maxWidth:740,alignment:.leading).padding(.bottom,50)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge:.bottom,spacing:0) {
                if quiet { quietBar }
                else if !reading { insertBar.transition(reduce ? .opacity : .move(edge:.bottom).combined(with:.opacity)) }
            }
            .onChange(of:jump) { _,id in
                guard let id else { return }
                DispatchQueue.main.asyncAfter(deadline:.now()+0.28) {
                    withAnimation(motion) { proxy.scrollTo(id,anchor:.center) }
                    jump = nil
                }
            }
        }
        .background(Color.paper.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible,for:.navigationBar)
        .toolbarBackground(Color.paper,for:.navigationBar)
        .toolbar { tools }
        .sheet(item:$panel) { target in
            switch target {
            case .drafts: DraftList(page:$page)
            case .find: FindInPage(page:$page,jump:$jump)
            case .publish: PublishSheet(pages:[page])
            case .membership: PageMembership(pageID:page.id)
            case .details: PageDetails(page:$page)
            case .sort: BlockOrder(page:$page)
            case .child: Templates(parent:page.id)
            case .link: LinkPicker(page:$page)
            case .outline: ChapterList(page:page,jump:$jump)
            case .type: Typography(size:$textSize,serif:$serif,spacing:$spacing)
            }
        }
        .sheet(item:$taskEdit) { b in TaskDetails(block:b) }
        .photosPicker(isPresented:$picking,selection:$photo,matching:.images)
        .onChange(of:photo) { _,item in
            guard let item else { return }
            loading = true
            Task { @MainActor in
                defer { loading = false; photo = nil }
                do {
                    var b = Block(.photo)
                    b.image = try await imageData(item)
                    insert(b)
                } catch { library.error = "无法读取这张图片，请换一张试试。" }
            }
        }
        .confirmationDialog("同时移入所有子页面？",isPresented:$showingDelete,titleVisibility:.visible) {
            Button("移至回收站",role:.destructive) {
                let id = page.id
                dismiss()
                library.book.trash(id)
            }
        }
        .onAppear {
            guard !shown else { return }
            shown = true
            #if DEBUG && targetEnvironment(simulator)
            let mode = ProcessInfo.processInfo.environment["ISLET_SCREEN"]
            if mode == "reader" { reading = true }
            if mode == "quiet" { quiet = true }
            if mode == "drafts" { page.checkpoint("手动留稿"); panel = .drafts }
            if mode == "keyboard" { focus = page.blocks.first?.id }
            #endif
            if page.title.isEmpty && page.words == 0 { panel = .details }
        }
    }
    var header: some View {
        VStack(alignment:.leading,spacing:0) {
            if page.hideCover != true {
                Group {
                    if let data = page.coverImage,let photo = UIImage(data:data) {
                        Image(uiImage:photo).resizable().scaledToFit().frame(maxWidth:.infinity,maxHeight:360)
                    } else {
                        Cover(page:page,animated:!reading).frame(height:167)
                    }
                }.clipShape(RoundedRectangle(cornerRadius:19))
                    .padding(.horizontal,18).padding(.top,8).padding(.bottom,21)
                    .onTapGesture { if !reading { panel = .details } }
            }
            Button { panel = .details } label: {
                VStack(alignment:.leading,spacing:11) {
                    TagWrap {
                        Label {
                            Text(page.updated,format:.dateTime.year().month().day())
                        } icon: { Image(systemName:page.icon).foregroundStyle(Color.ember) }
                        Text("·  \(page.words) 字")
                        if page.finished == true { Label("定稿",systemImage:"checkmark.seal.fill").foregroundStyle(Color.ember) }
                        if !reading { Image(systemName:"pencil").font(.subheadline) }
                    }.font(.caption).foregroundStyle(Color.dim).fixedSize(horizontal:false,vertical:true)
                    Text(page.name)
                        .font(.printTitle(31).bold()).foregroundStyle(Color.ink)
                        .lineSpacing(5).lineLimit(nil).fixedSize(horizontal:false,vertical:true)
                        .frame(maxWidth:.infinity,alignment:.leading)
                        .padding(.vertical,3).accessibilityIdentifier("page-title")
                    if !page.labels.isEmpty {
                        TagWrap {
                            ForEach(Array(page.labels.enumerated()),id:\.offset) { _,tag in
                                Text("# "+tag).font(.caption.weight(.medium)).foregroundStyle(Palette.at(page.cover).ink)
                                    .fixedSize(horizontal:false,vertical:true)
                                    .padding(.horizontal,10).padding(.vertical,5)
                                    .background(Palette.at(page.cover).ink.opacity(0.085),in:Capsule())
                            }
                        }
                    }
                }.multilineTextAlignment(.leading).contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(reading).padding(.horizontal,23)
                .padding(.top,page.hideCover == true ? 25 : 0)
            Divider().padding(.horizontal,23).padding(.top,19).padding(.bottom,16)
        }
    }
    var article: some View {
        LazyVStack(alignment:.leading,spacing:0) {
            ForEach($page.blocks) { $b in
                Paragraph(block:$b,focus:$focus,reading:reading,size:textSize,serif:serif,spacing:spacing,
                          plan:{ taskEdit = b },action:{ act($0,on:b.id) })
                .id(b.id)
                .transition(reduce ? .opacity : .asymmetric(insertion:.opacity.combined(with:.offset(y:10)),removal:.opacity))
            }
        }.padding(.horizontal,23)
    }
    var footer: some View {
        VStack(alignment:.leading,spacing:12) {
            if loading { ProgressView("正在添加图片") }
            if !reading {
                Button("继续书写",systemImage:"plus") { insert(Block(.text)) }.foregroundStyle(Color.dim).padding(.vertical,8)
                Divider()
                Button("新建子页面",systemImage:"doc.badge.plus") { panel = .child }
            }
            ForEach(library.book.live.filter { $0.parent == page.id }) { child in
                Button(child.name,systemImage:child.icon) { library.open(child.id) }
            }
            let backlinks = library.book.live.filter { p in p.blocks.contains { $0.kind == .link && $0.target == page.id } }
            if !backlinks.isEmpty {
                Divider()
                Text("链接到此页").sectionLabel()
                ForEach(backlinks) { source in Button(source.name,systemImage:"arrow.turn.down.right") { library.open(source.id) } }
            }
        }.font(.subheadline).padding(23)
    }
    @ToolbarContentBuilder var tools: some ToolbarContent {
        ToolbarItemGroup(placement:.topBarTrailing) {
            if quiet {
                Button { panel = .type } label: { Image(systemName:"textformat.size") }.accessibilityLabel("排版")
                Button("退出专注") { withAnimation(motion) { quiet = false } }
            } else {
                if !reading {
                    Button { page.starred.toggle() } label: {
                        Image(systemName:page.starred ? "bookmark.fill" : "bookmark").foregroundStyle(page.starred ? Color.ember : .ink)
                            .symbolEffect(.bounce,value:page.starred)
                    }.accessibilityLabel(page.starred ? "取消收藏" : "收藏")
                } else {
                    Button("阅读排版",systemImage:"textformat.size") { panel = .type }
                    Button("目录",systemImage:"list.bullet.indent") { panel = .outline }
                }
                Button {
                    focus = nil
                    withAnimation(motion) { reading.toggle() }
                } label: {
                    Image(systemName:reading ? "square.and.pencil" : "book").contentTransition(.symbolEffect(.replace))
                }.accessibilityLabel(reading ? "编辑" : "沉浸阅读")
                if !reading {
                    Menu {
                        Button("专注写作",systemImage:"viewfinder") { withAnimation(motion) { quiet = true } }
                        Button("查找与替换",systemImage:"magnifyingglass") { focus = nil; panel = .find }
                        Button("历史文稿",systemImage:"clock.arrow.circlepath") { focus = nil; panel = .drafts }
                        Button("收录到文集",systemImage:"books.vertical") { panel = .membership }
                        Button(page.finished == true ? "改为草稿" : "标为定稿",systemImage:"checkmark.seal") { page.finished = page.finished != true }
                        Divider()
                        Button("标题、标签与封面",systemImage:"paintpalette") { panel = .details }
                        Button("文字排版",systemImage:"textformat.size") { panel = .type }
                        Button("拖动排序",systemImage:"arrow.up.arrow.down") { remember(); panel = .sort }
                        Button("撤销上次块操作",systemImage:"arrow.uturn.backward") {
                            if let old = history.popLast() { undo(old) }
                        }.disabled(history.isEmpty)
                        Divider()
                        Button("导出 PDF 或 Markdown",systemImage:"doc.richtext") { focus = nil; panel = .publish }
                        ShareLink(item:page.markdown(in:library.book.live)) { Label("分享 Markdown 文本",systemImage:"square.and.arrow.up") }
                        Button("制作副本",systemImage:"doc.on.doc") { library.copy(page) }
                        Menu("移动到",systemImage:"folder") {
                            Button("工作区顶层") { page.parent = nil }
                            let ids = library.book.descendants(of:page.id)
                            ForEach(library.book.live.filter { !ids.contains($0.id) }) { p in Button(p.name) { page.parent = p.id } }
                        }
                        Button("移至回收站",systemImage:"trash",role:.destructive) { showingDelete = true }
                    } label: { Image(systemName:"ellipsis.circle") }.accessibilityLabel("页面操作")
                }
            }
        }
    }
    private var quietBar: some View {
        HStack(spacing:6) {
            Text("\(page.words) 字").font(.subheadline.monospacedDigit()).foregroundStyle(Color.dim)
                .contentTransition(.numericText())
            Spacer()
            Button { insert(Block(.text)) } label: { Image(systemName:"plus").frame(width:44,height:44) }.accessibilityLabel("添加段落")
            Button { panel = .outline } label: { Image(systemName:"list.bullet.indent").frame(width:44,height:44) }.accessibilityLabel("目录")
            if focus != nil {
                Button { focus = nil } label: {
                    Image(systemName:"keyboard.chevron.compact.down").frame(width:44,height:44)
                }.accessibilityLabel("收起键盘")
            }
        }.padding(.horizontal,19).padding(.vertical,5).frame(maxWidth:700).frame(maxWidth:.infinity).background(.regularMaterial)
    }
    func tool(_ symbol:String,_ name:String,_ action:@escaping () -> Void) -> some View {
        Button(action:action) {
            Image(systemName:symbol).frame(maxWidth:.infinity,minHeight:46).contentShape(Rectangle())
        }.accessibilityLabel(name)
    }
    var insertBar: some View {
        HStack(spacing:0) {
            Menu {
                ForEach(Kind.allCases) { k in
                    Button(k.rawValue,systemImage:k.symbol) {
                        switch k {
                        case .link: remember(); panel = .link
                        case .photo: picking = true
                        default: insert(Block(k))
                        }
                    }
                }
            } label: {
                Image(systemName:"plus.circle.fill").font(.system(size:26))
                    .foregroundStyle(Color.ember).frame(maxWidth:.infinity,minHeight:46).contentShape(Rectangle())
            }.accessibilityLabel("全部内容块")
            tool("text.alignleft","正文") { insert(Block(.text)) }
            tool("textformat.size.larger","标题") { insert(Block(.heading)) }
            tool("checkmark.square","待办") { insert(Block(.todo)) }
            tool("photo","图片") { picking = true }
            if focus != nil {
                tool("keyboard.chevron.compact.down","收起键盘") { focus = nil }
            } else { tool("list.bullet.indent","查看目录") { panel = .outline } }
        }.font(.system(size:18,weight:.medium)).foregroundStyle(Color.ink).buttonStyle(Bounce())
            .padding(.horizontal,10).padding(.vertical,4).frame(maxWidth:560).frame(maxWidth:.infinity)
            .background(.regularMaterial).overlay(alignment:.top) { Divider() }
    }
    func undo(_ previous: Page) {
        let current = Dictionary(uniqueKeysWithValues:page.blocks.map { ($0.id,$0) })
        page.blocks = previous.blocks.map { before in
            guard var now = current[before.id] else { return before }
            now.kind = before.kind
            return now
        }
    }
    func remember() {
        history = Array(history.suffix(11)) + [page]
    }
    func insert(_ block: Block) {
        remember()
        let index = page.blocks.firstIndex { $0.id == focus }.map { $0 + 1 } ?? page.blocks.count
        withAnimation(reduce ? nil : .spring(duration:0.35)) { page.blocks.insert(block,at:index) }
        jump = block.id; if block.kind != .line { focus = block.id }
    }
    func act(_ action: Change,on id: UUID) {
        guard let i = page.blocks.firstIndex(where:{ $0.id == id }) else { return }
        remember()
        withAnimation(reduce ? nil : .snappy) {
            switch action {
            case .delete: page.blocks.remove(at:i)
            case .duplicate:
                var b = page.blocks[i]; b.id = UUID()
                page.blocks.insert(b,at:i+1)
            case .convert(let k): page.blocks[i].kind = k
            }
        }
    }
}
struct LinkPicker: View {
    @EnvironmentObject var library: Library
    @Environment(\.dismiss) var dismiss
    @Binding var page: Page
    @State private var term = ""
    var body: some View {
        NavigationStack {
            List(library.book.live.filter { $0.id != page.id && $0.matches(term) }) { other in
                Button(other.name,systemImage:other.icon) {
                    page.blocks.append(Block(.link,target:other.id))
                    dismiss()
                }
            }.searchable(text:$term).navigationTitle("链接到页面").toolbar { Button("取消") { dismiss() } }
        }
    }
}

struct Paragraph: View {
    @EnvironmentObject var library: Library
    @Environment(\.dynamicTypeSize) var typeSize
    @Environment(\.accessibilityReduceMotion) var reduce
    @Binding var block: Block
    var focus: FocusState<UUID?>.Binding
    var reading: Bool
    var size: Double
    var serif: Bool
    var spacing: Double
    var plan: () -> Void
    var action: (Change) -> Void
    private var active: Bool { focus.wrappedValue == block.id }
    private var isTask: Bool { block.kind == .todo }
    private var complete: Bool { isTask && block.stage == .done }
    private var isQuote: Bool { block.kind == .quote }
    private var shaded: Bool { block.kind == .code || block.kind == .highlight || isQuote }
    var body: some View {
        HStack(alignment:.top,spacing:6) {
            prefix
            if isTask {
                let layout = typeSize >= .xxLarge || active ? AnyLayout(VStackLayout(alignment:.leading,spacing:2)) : AnyLayout(HStackLayout(spacing:8))
                layout {
                    content
                    if !reading || block.due != nil {
                        Button(action:plan) {
                            Group {
                                if let d = block.due {
                                    Text(d,format:.dateTime.month(.defaultDigits).day())
                                } else { Text(block.stage.rawValue) }
                            }.font(.caption.weight(.medium)).fixedSize()
                                .foregroundStyle(taskColor).padding(.horizontal,9).padding(.vertical,5)
                                .background(taskColor.opacity(0.09),in:Capsule())
                                .frame(minHeight:42).contentShape(Rectangle())
                        }.disabled(reading).accessibilityLabel("修改任务日期与进度")
                    }
                }.frame(maxWidth:.infinity,alignment:.leading)
            } else { content }
            if !reading && (active || block.kind == .line || block.kind == .link) {
                Menu { commands } label: {
                    Image(systemName:"ellipsis").foregroundStyle(Color.dim).frame(width:28,height:40).contentShape(Rectangle())
                }.accessibilityLabel("块操作")
            }
        }
        .padding(.horizontal,shaded ? 14 : 0)
        .padding(.vertical,shaded ? 7 : 0)
        .background(fill,in:RoundedRectangle(cornerRadius:14))
        .padding(.top,block.kind == .heading ? 14 : 0)
        .padding(.vertical,shaded ? 5 : 1)
        .contextMenu { if !reading { commands } }
    }
    private var taskColor: Color {
        if let due = block.due,!complete,due < Calendar.current.startOfDay(for:Date()) { return .ember }
        return block.stage == .doing ? .ember : .dim
    }
    private var fill: Color {
        switch block.kind {
        case .code: return .wash
        case .highlight: return Color.ember.opacity(0.085)
        case .quote: return Color.adaptive(0xE9F0F2,0x20323D)
        default: return .clear
        }
    }
    @ViewBuilder var prefix: some View {
        switch block.kind {
        case .quote:
            Image(systemName:"quote.opening").font(.body.weight(.bold)).foregroundStyle(.tint).padding(.top,9).padding(.trailing,3)
        case .highlight:
            Image(systemName:"lightbulb.fill").foregroundStyle(Color.ember).padding(.top,10)
        case .bullet:
            Circle().fill(Color.ember).frame(width:6,height:6).frame(width:16,height:40)
        case .todo:
            Tick(stage:block.stage) {
                withAnimation(reduce ? nil : .snappy) { block.stage = complete ? .pending : .done }
            }.disabled(reading).padding(.leading,-8)
        default: EmptyView()
        }
    }
    @ViewBuilder var commands: some View {
        if ![Kind.link,.line,.photo].contains(block.kind) {
            Menu("转换为") {
                ForEach(Kind.allCases.filter { ![Kind.link,.line,.photo].contains($0) }) { k in
                    Button(k.rawValue,systemImage:k.symbol) { action(.convert(k)) }
                }
            }
        }
        if isTask { Button("编辑待办",systemImage:"calendar") { plan() } }
        Button("复制块",systemImage:"doc.on.doc") { action(.duplicate) }
        Button("删除块",systemImage:"trash",role:.destructive) { action(.delete) }
    }
    var font: Font {
        switch block.kind {
        case .heading: return .system(.title3,design:.default,weight:.bold)
        case .code: return .system(.subheadline,design:.monospaced)
        case .photo: return .caption
        default:
            if serif || isQuote { return .custom("SongtiSC-Regular",size:size,relativeTo:.body) }
            return .custom("PingFangSC-Regular",size:size,relativeTo:.body)
        }
    }
    @ViewBuilder var content: some View {
        if block.kind == .line { Divider().padding(.vertical,18) }
        else if block.kind == .link {
            if let p = library.book.live.first(where:{ $0.id == block.target }) {
                Button(p.name,systemImage:"arrow.up.right.square") { library.open(p.id) }.padding(.vertical,10).frame(maxWidth:.infinity,alignment:.leading)
            } else { Label("链接的页面不可用",systemImage:"link").foregroundStyle(.secondary) }
        } else {
            VStack(alignment:.leading,spacing:6) {
                if block.kind == .photo,let data = block.image,let image = UIImage(data:data) {
                    Image(uiImage:image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius:14))
                }
                if reading {
                    if !block.text.isEmpty {
                        Text(block.text).font(font).lineSpacing(spacing).strikethrough(complete)
                            .foregroundStyle(complete ? Color.dim : .ink).textSelection(.enabled)
                            .fixedSize(horizontal:false,vertical:true).padding(.vertical,9)
                    }
                } else {
                    TextField(block.kind == .photo ? "图片说明" : block.kind.rawValue,text:$block.text,axis:.vertical)
                        .textFieldStyle(.plain).focused(focus,equals:block.id)
                        .font(font).lineSpacing(spacing).strikethrough(complete && !active)
                        .foregroundStyle(complete && !active ? Color.dim : .ink)
                        .autocorrectionDisabled(block.kind == .code)
                        .lineLimit(nil).fixedSize(horizontal:false,vertical:true)
                        .padding(.vertical,7).frame(minHeight:isTask ? 44 : 36,alignment:.leading)
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
        }
    }
}
func imageData(_ item: PhotosPickerItem) async throws -> Data {
    guard let source = try await item.loadTransferable(type:Data.self),
          let input = UIImage(data:source),
          let scaled = await input.byPreparingThumbnail(ofSize:CGSize(width:1600,height:1600)),
          let data = scaled.jpegData(compressionQuality:0.81) else { throw CocoaError(.fileReadCorruptFile) }
    return data
}
struct PageDetails: View {
    @Environment(\.dismiss) var dismiss
    @Binding var page: Page
    @State private var photo: PhotosPickerItem?
    @State private var loading = false
    @State private var failed = false
    @FocusState private var naming: Bool
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:17) {
                    Text("标题").sectionLabel()
                    TextField("给页面起个名字",text:$page.title,axis:.vertical)
                        .font(.title2.bold()).lineLimit(nil).fixedSize(horizontal:false,vertical:true)
                        .focused($naming).padding(16).folio(15)
                    Text("标签").sectionLabel()
                    TextField("用空格分隔多个标签",text:$page.tags,axis:.vertical)
                        .fixedSize(horizontal:false,vertical:true).padding(16).folio(15)
                    Text("页面图标").sectionLabel()
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:42))]) {
                        ForEach(["doc.text","paperplane.fill","book.fill","leaf.fill","moon.stars.fill","sailboat.fill","heart.fill","briefcase.fill","camera.fill","sparkles","flag.fill","lightbulb.fill"],id:\.self) { icon in
                            Button { page.icon = icon } label: {
                                Image(systemName:icon).frame(width:42,height:42)
                                    .background(page.icon == icon ? Color.ember.opacity(0.15) : Color.card,in:Circle())
                            }
                        }
                    }
                    Toggle("显示封面",isOn:Binding(get:{ page.hideCover != true },set:{ page.hideCover = !$0 }))
                    if page.hideCover != true {
                        LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:10) {
                            ForEach(0..<4,id:\.self) { i in
                                Button {
                                    page.cover = i
                                    page.coverImage = nil
                                } label: {
                                    Island(index:i,moving:false).frame(height:93).clipShape(RoundedRectangle(cornerRadius:14))
                                        .overlay(alignment:.bottomTrailing) {
                                            if page.cover == i && page.coverImage == nil { Image(systemName:"checkmark.circle.fill").foregroundStyle(.white,Color.navy).padding(9) }
                                        }
                                }.accessibilityLabel(PrintArt.names[i])
                            }
                        }
                        PhotosPicker(selection:$photo,matching:.images) {
                            Label(loading ? "正在处理" : "从相册选择封面",systemImage:"photo.on.rectangle")
                        }.disabled(loading)
                        if page.coverImage != nil { Cover(page:page).frame(height:128).clipShape(RoundedRectangle(cornerRadius:14)) }
                    }
                }.padding(20)
            }.background(Color.paper).scrollDismissesKeyboard(.interactively)
                .navigationTitle("页面设置").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("完成") { dismiss() }.disabled(loading) }
                .onAppear { naming = page.title.isEmpty }
                .onChange(of:photo) { _,item in
                    guard let item else { return }
                    loading = true
                    Task { @MainActor in
                        defer { loading = false; photo = nil }
                        do { page.coverImage = try await imageData(item) }
                        catch { failed = true }
                    }
                }
                .alert("无法载入此图片",isPresented:$failed) { Button("关闭") {} }
        }
    }
}
struct BlockOrder: View {
    @Binding var page: Page
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            List {
                ForEach(page.blocks) { b in
                    Label(b.text.isEmpty ? b.kind.rawValue : b.text,systemImage:b.kind.symbol).lineLimit(2)
                }.onMove { page.blocks.move(fromOffsets:$0,toOffset:$1) }
            }.environment(\.editMode,.constant(.active)).navigationTitle("拖动排序").toolbar { Button("完成") { dismiss() } }
        }
    }
}
struct ChapterList: View {
    var page: Page
    @Binding var jump: UUID?
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            let sections = page.blocks.filter { $0.kind == .heading }
            List(sections) { b in
                Button(b.text.isEmpty ? "未命名章节" : b.text,systemImage:"text.alignleft") { jump = b.id; dismiss() }
            }.overlay { if sections.isEmpty { ContentUnavailableView("还没有章节",systemImage:"textformat.size.larger",description:Text("添加标题块后，就可以从这里跳转。")) } }
                .navigationTitle("目录").toolbar { Button("关闭") { dismiss() } }
        }.presentationDetents([.medium,.large])
    }
}
struct Typography: View {
    @Binding var size: Double
    @Binding var serif: Bool
    @Binding var spacing: Double
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("海风穿过窗帘，阳光落在摊开的书页上。").font(.custom(serif ? "SongtiSC-Regular" : "PingFangSC-Regular",size:size,relativeTo:.body)).lineSpacing(spacing)
                }
                Toggle("宋体正文",isOn:$serif)
                Stepper("字号  \(Int(size))",value:$size,in:15...24)
                Stepper("行距  \(Int(spacing))",value:$spacing,in:1...12)
            }.navigationTitle("文字排版").navigationBarTitleDisplayMode(.inline).toolbar { Button("完成") { dismiss() } }
        }.presentationDetents([.medium,.large])
    }
}
