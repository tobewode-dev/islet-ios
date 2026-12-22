import SwiftUI
import PhotosUI

struct Editor: View {
    @EnvironmentObject var library: Library
    @Environment(\.dismiss) var dismiss
    @Environment(\.accessibilityReduceMotion) var reduce
    @Binding var page: Page
    @State private var children = false
    @State private var showingDelete = false
    @State private var picking = false
    @State private var chooser = false
    @State private var history: [Page] = []
    @State private var photo: PhotosPickerItem?
    @State private var loading = false
    @FocusState private var focus: UUID?
    @State private var editing = EditMode.inactive
    var body: some View {
        List {
            header
                .listRowInsets(EdgeInsets()).listRowSeparator(.hidden)
            ForEach($page.blocks) { $block in
                BlockCell(block:$block,focus:$focus,action:{ action in act(action,on:block.id) })
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top:5,leading:19,bottom:5,trailing:12))
                    .swipeActions {
                        Button("删除",systemImage:"trash",role:.destructive) { act(.delete,on:block.id) }
                        Button("复制",systemImage:"plus.square.on.square") { act(.duplicate,on:block.id) }.tint(.indigo)
                    }
            }.onMove { from,to in
                remember()
                page.blocks.move(fromOffsets:from,toOffset:to)
            }
            footer.listRowSeparator(.hidden)
        }
        .listStyle(.plain).scrollDismissesKeyboard(.interactively)
        .environment(\.editMode,$editing)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { tools }
        .safeAreaInset(edge:.bottom) { insertBar }
        .sheet(isPresented:$children) { Templates(parent:page.id) }
        .sheet(isPresented:$picking) { LinkPicker(page:$page) }
        .photosPicker(isPresented:$chooser,selection:$photo,matching:.images)
        .onChange(of:photo) { _,item in
            guard let item else { return }
            loading = true
            Task { @MainActor in
                defer { loading = false; photo = nil }
                do {
                    guard let source = try await item.loadTransferable(type:Data.self),
                          let input = UIImage(data:source),
                          let scaled = await input.byPreparingThumbnail(ofSize:CGSize(width:1600,height:1600)),
                          let data = scaled.jpegData(compressionQuality:0.8) else { throw CocoaError(.fileReadCorruptFile) }
                    var b = Block(.photo)
                    b.image = data
                    insert(b)
                } catch { library.error = "无法插入图片，请换一张试试。" }
            }
        }
        .confirmationDialog("同时移入所有子页面？",isPresented:$showingDelete,titleVisibility:.visible) {
            Button("移至回收站",role:.destructive) {
                let id = page.id
                dismiss()
                library.book.trash(id)
            }
        }
    }
    var header: some View {
        VStack(alignment:.leading,spacing:12) {
            Island(index:page.cover).frame(height:155).id(page.cover).transition(.opacity)
                .overlay(alignment:.bottomTrailing) {
                    Menu {
                        ForEach(0..<4,id:\.self) { i in
                            Button(["浅海","落日","暮色","青山"][i]) { withAnimation(reduce ? nil : .easeInOut(duration:0.6)) { page.cover = i } }
                        }
                    } label: {
                        Image(systemName:"paintpalette.fill").foregroundStyle(.white).padding(10).background(.black.opacity(0.2),in:Circle()).padding(12)
                    }.accessibilityLabel("更换封面")
                }
            HStack(alignment:.center,spacing:12) {
                Menu {
                    ForEach(["doc.text","paperplane.fill","book.fill","leaf.fill","moon.stars.fill","sailboat.fill","heart.fill","briefcase.fill","camera.fill","sparkles","flag.fill","lightbulb.fill"],id:\.self) { icon in
                        Button { page.icon = icon } label: { Image(systemName:icon) }
                    }
                } label: {
                    Image(systemName:page.icon).font(.title).foregroundStyle(Palette.at(page.cover).ink).frame(width:46,height:46).background(Palette.at(page.cover).ink.opacity(0.13),in:RoundedRectangle(cornerRadius:13))
                }.accessibilityLabel("更换图标")
                TextField("无标题",text:$page.title,axis:.vertical).font(.title.bold())
            }.padding(.horizontal,18)
            HStack {
                Image(systemName:"number")
                TextField("添加标签，用空格分隔",text:$page.tags)
                Text("\(page.blocks.reduce(0) { $0 + $1.text.count }) 字").monospacedDigit()
            }.font(.subheadline).foregroundStyle(.secondary).padding(.horizontal,20)
            Divider().padding(.horizontal,20)
        }.padding(.bottom,8).buttonStyle(.borderless)
    }
    var footer: some View {
        VStack(alignment:.leading,spacing:12) {
            if loading { ProgressView("正在添加图片") }
            Button("新建子页面",systemImage:"doc.badge.plus") { children = true }.padding(.vertical,10)
            ForEach(library.book.live.filter { $0.parent == page.id }) { child in
                Button(child.name,systemImage:child.icon) { library.open(child.id) }
            }
            let backlinks = library.book.live.filter { p in p.blocks.contains { $0.kind == .link && $0.target == page.id } }
            if !backlinks.isEmpty {
                Divider()
                Text("链接到此页").font(.caption.bold()).foregroundStyle(.secondary)
                ForEach(backlinks) { source in Button(source.name,systemImage:"arrow.turn.down.right") { library.open(source.id) } }
            }
        }.padding(.vertical,20).buttonStyle(.borderless)
    }
    @ToolbarContentBuilder var tools: some ToolbarContent {
        ToolbarItemGroup(placement:.topBarTrailing) {
            Button { page.starred.toggle() } label: {
                Image(systemName:page.starred ? "star.fill" : "star").foregroundStyle(page.starred ? Color.orange : .secondary)
                    .symbolEffect(.bounce,value:page.starred)
            }.accessibilityLabel(page.starred ? "取消收藏" : "收藏")
            Button(editing.isEditing ? "完成" : "排序") {
                focus = nil
                withAnimation(reduce ? nil : .snappy) { editing = editing.isEditing ? .inactive : .active }
            }
            Menu {
                ShareLink(item:page.markdown(in:library.book.live)) { Label("分享 Markdown 文本",systemImage:"square.and.arrow.up") }
                Button("撤销上次块操作",systemImage:"arrow.uturn.backward") {
                    if let old = history.popLast() { undo(old) }
                }.disabled(history.isEmpty)
                Button("制作副本",systemImage:"doc.on.doc") { library.copy(page) }
                Menu("移动到",systemImage:"folder") {
                    Button("工作区顶层") { page.parent = nil }
                    let ids = library.book.descendants(of:page.id)
                    ForEach(library.book.live.filter { !ids.contains($0.id) }) { p in
                        Button(p.name) { page.parent = p.id }
                    }
                }
                Button("移至回收站",systemImage:"trash",role:.destructive) { showingDelete = true }
            } label: { Image(systemName:"ellipsis.circle") }.accessibilityLabel("页面操作")
        }
    }
    var insertBar: some View {
        HStack {
            ScrollView(.horizontal) {
                HStack(spacing:8) {
                    ForEach(Kind.allCases) { k in
                        Button {
                            switch k {
                            case .link: remember(); picking = true
                            case .photo: chooser = true
                            default: insert(Block(k))
                            }
                        } label: {
                            Label(k.rawValue,systemImage:k.symbol).font(.subheadline.weight(.medium)).padding(.horizontal,12).frame(height:40)
                                .background(.tint.opacity(0.09),in:Capsule())
                        }.buttonStyle(Bounce())
                    }
                }.padding(.horizontal,12)
            }.scrollIndicators(.hidden)
            Button("收起键盘",systemImage:"keyboard.chevron.compact.down") {
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil)
            }.labelStyle(.iconOnly).padding(.trailing,12)
        }.padding(.vertical,8).background(.regularMaterial)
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
        if block.kind != .line { focus = block.id }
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
enum Change { case delete, duplicate, convert(Kind) }

struct BlockCell: View {
    @EnvironmentObject var library: Library
    @Binding var block: Block
    var focus: FocusState<UUID?>.Binding
    let action: (Change) -> Void
    var body: some View {
        HStack(alignment:.top,spacing:9) {
            if block.kind == .todo {
                Button {
                    block.stage = block.stage == .done ? .pending : .done
                } label: {
                    Image(systemName:block.stage == .done ? "checkmark.square.fill" : "square")
                        .font(.title3).contentTransition(.symbolEffect(.replace)).padding(.top,3)
                }.accessibilityLabel("切换完成状态")
            }
            if block.kind == .bullet { Text("•").font(.title3).foregroundStyle(.tint) }
            if block.kind == .quote { RoundedRectangle(cornerRadius:2).fill(.tint).frame(width:3,height:30) }
            if block.kind == .highlight { Image(systemName:"lightbulb.fill").foregroundStyle(.orange).padding(.top,4) }
            VStack(alignment:.leading,spacing:6) {
                content
                if block.kind == .todo {
                    HStack {
                        Menu {
                            ForEach(Stage.allCases) { s in Button(s.rawValue,systemImage:s.symbol) { block.stage = s } }
                        } label: { Label(block.stage.rawValue,systemImage:block.stage.symbol) }
                        if block.due != nil {
                            DatePicker("日期",selection:Binding(get:{ block.due ?? Date() },set:{ block.due = $0 }),displayedComponents:.date).labelsHidden().fixedSize()
                            Button("清除日期",systemImage:"xmark.circle.fill") { block.due = nil }.labelStyle(.iconOnly)
                        } else { Button("日期",systemImage:"calendar.badge.plus") { block.due = Date() } }
                    }.font(.caption).foregroundStyle(.secondary)
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
            Menu {
                if ![Kind.link,.line,.photo].contains(block.kind) {
                    Menu("转换为") {
                        ForEach(Kind.allCases.filter { ![Kind.link,.line,.photo].contains($0) }) { k in
                            Button(k.rawValue,systemImage:k.symbol) { action(.convert(k)) }
                        }
                    }
                }
                Button("复制块",systemImage:"doc.on.doc") { action(.duplicate) }
                Button("删除块",systemImage:"trash",role:.destructive) { action(.delete) }
            } label: { Image(systemName:"ellipsis").foregroundStyle(.secondary).frame(width:30,height:30).contentShape(Rectangle()) }.accessibilityLabel("块操作")
        }.padding(block.kind == .highlight || block.kind == .code ? 10 : 0)
            .background(background,in:RoundedRectangle(cornerRadius:13)).buttonStyle(.borderless)
            .sensoryFeedback(.success,trigger:block.stage) { _,new in new == .done }
    }
    var background: Color {
        if block.kind == .highlight { return .orange.opacity(0.12) }
        if block.kind == .code { return .secondary.opacity(0.09) }
        return .clear
    }
    @ViewBuilder var content: some View {
        if block.kind == .line { Divider().padding(.top,14) }
        else if block.kind == .link {
            if let p = library.book.live.first(where:{ $0.id == block.target }) {
                Button(p.name,systemImage:"arrow.up.right.square") { library.open(p.id) }.padding(.vertical,5)
            } else { Label("链接的页面不可用",systemImage:"link.badge.plus").foregroundStyle(.secondary) }
        } else {
            if block.kind == .photo,let data = block.image,let image = UIImage(data:data) {
                Image(uiImage:image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius:12))
            }
            TextField(block.kind == .photo ? "图片说明" : block.kind.rawValue,text:$block.text,axis:.vertical)
                .focused(focus,equals:block.id).font(font).italic(block.kind == .quote)
                .strikethrough(block.kind == .todo && block.stage == .done)
                .foregroundStyle(block.kind == .todo && block.stage == .done ? Color.secondary : .primary)
                .autocorrectionDisabled(block.kind == .code).padding(.vertical,3)
        }
    }
    var font: Font {
        switch block.kind {
        case .heading: return .title2.bold()
        case .code: return .system(.subheadline,design:.monospaced)
        case .photo: return .caption
        default: return .body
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
