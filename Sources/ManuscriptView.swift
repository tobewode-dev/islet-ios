import SwiftUI

private enum StudioSheet: String, Identifiable {
    case setup, arrange, select, read, send, intake
    var id: String { rawValue }
}

struct ManuscriptView: View {
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Binding var volume: Manuscript
    @State private var sheet: StudioSheet?
    @State private var removing = false
    @AppStorage("lastVolume") private var last = ""
    private var pages: [Page] { library.book.chapters(in:volume) }
    private var words: Int { pages.reduce(0) { $0 + $1.words } }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:21) {
                front
                stats
                chapters
            }.padding(.horizontal,20).padding(.bottom,24).frame(maxWidth:720)
        }.background(Color.paper.ignoresSafeArea()).navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible,for:.navigationBar)
            .safeAreaInset(edge:.bottom,spacing:0) { controls }
            .toolbar {
                ToolbarItemGroup(placement:.topBarTrailing) {
                    Button { sheet = .send } label: { Image(systemName:"square.and.arrow.up") }
                        .accessibilityLabel("导出文集").disabled(pages.isEmpty)
                    Menu {
                        Button("文集设置",systemImage:"paintpalette") { sheet = .setup }
                        Button("编排章节",systemImage:"arrow.up.arrow.down") { sheet = .arrange }.disabled(pages.isEmpty)
                        Button("导入文稿",systemImage:"square.and.arrow.down") { sheet = .intake }
                        Button("删除文集",systemImage:"trash",role:.destructive) { removing = true }
                    } label: { Image(systemName:"ellipsis.circle") }.accessibilityLabel("文集操作")
                }
            }
            .sheet(item:$sheet) { option in
                switch option {
                case .setup: VolumeSetup(editing:volume)
                case .arrange: ChapterOrder(volume:$volume)
                case .select: ChapterSelection(volume:$volume)
                case .read: BookReader(volume:$volume)
                case .send: PublishSheet(volume:volume,pages:pages)
                case .intake: ImportSheet(volumeID:volume.id)
                }
            }
            .confirmationDialog("删除这本文集？所有原页面都会保留。",isPresented:$removing,titleVisibility:.visible) {
                Button("仅删除文集",role:.destructive) {
                    let id = volume.id
                    dismiss()
                    library.book.volumes.removeAll { $0.id == id }
                }
            }
            .onAppear {
                last = volume.id.uuidString
                #if DEBUG && targetEnvironment(simulator)
                if ProcessInfo.processInfo.environment["ISLET_SCREEN"] == "press" { sheet = .send }
                #endif
            }
    }
    private var front: some View {
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment:.leading,spacing:20)) : AnyLayout(HStackLayout(alignment:.center,spacing:23))
        return Button { sheet = .setup } label: {
            layout {
                BindingArt(volume:volume,animated:true).frame(width:102,height:136)
                VStack(alignment:.leading,spacing:11) {
                    Label("文 集",systemImage:"books.vertical").font(.caption.weight(.semibold)).foregroundStyle(Color.ember)
                    Text(volume.name).font(.printTitle(27)).lineSpacing(5).foregroundStyle(Color.ink)
                        .fixedSize(horizontal:false,vertical:true).accessibilityIdentifier("volume-title")
                    Text(volume.note.isEmpty ? "编辑封面与简介" : volume.note)
                        .font(.subheadline).foregroundStyle(Color.dim).lineSpacing(4)
                        .fixedSize(horizontal:false,vertical:true)
                }.frame(maxWidth:.infinity,alignment:.leading)
            }.padding(.vertical,10).contentShape(Rectangle())
        }.buttonStyle(Bounce()).multilineTextAlignment(.leading)
    }
    private var stats: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Text("定稿 \(pages.filter { $0.finished == true }.count) / \(pages.count) 篇")
                Spacer()
                Text("约 \(words == 0 ? 0 : (words + 399) / 400) 分钟读完")
            }.foregroundStyle(Color.dim).font(.subheadline)
            GoalStrip(words:words,goal:volume.goal)
        }.padding(17).folio(17)
    }
    private var chapters: some View {
        LazyVStack(alignment:.leading,spacing:0) {
            HStack {
                Text("目录").font(.title3.bold()).foregroundStyle(Color.ink)
                Spacer()
                Button("编排",systemImage:"arrow.up.arrow.down") { sheet = .arrange }
                    .font(.subheadline).disabled(pages.isEmpty)
            }.padding(.bottom,8)
            if pages.isEmpty {
                ContentUnavailableView("还没有章节",systemImage:"text.book.closed",description:Text("点下方加号，新写一章或选取已有页面。"))
            }
            ForEach(Array(pages.enumerated()),id:\.element.id) { index,page in
                chapter(page,index)
                Divider()
            }
            if pages.count < volume.order.count {
                Label("回收站内的章节不参与阅读、统计与导出。",systemImage:"trash")
                    .font(.footnote).foregroundStyle(Color.dim).padding(.top,15)
            }
        }
    }
    private func chapter(_ page: Page,_ index: Int) -> some View {
        HStack(spacing:11) {
            Button { library.openChapter(page.id,in:volume.id) } label: {
                HStack(alignment:.firstTextBaseline,spacing:13) {
                    Text(String(format:"%02d",index+1)).font(.system(.headline,design:.serif))
                        .foregroundStyle(page.id == volume.lastChapter ? Color.ember : Color.dim)
                    VStack(alignment:.leading,spacing:6) {
                        Text(page.name).font(.headline).foregroundStyle(Color.ink).fixedSize(horizontal:false,vertical:true)
                        Text("\(page.words) 字 · \(page.finished == true ? "已定稿" : "草稿")")
                            .font(.caption).foregroundStyle(Color.dim)
                    }.frame(maxWidth:.infinity,alignment:.leading)
                }.padding(.vertical,14).contentShape(Rectangle())
            }.multilineTextAlignment(.leading)
            Button {
                withAnimation(reduce ? nil : .snappy) {
                    library.binding(page.id)?.wrappedValue.finished = page.finished != true
                }
            } label: {
                Image(systemName:page.finished == true ? "checkmark.seal.fill" : "circle.dashed")
                    .font(.title3).foregroundStyle(page.finished == true ? Color.ember : Color.dim)
                    .frame(width:44,height:44).contentShape(Rectangle())
            }.accessibilityLabel(page.finished == true ? "改为草稿" : "标为定稿")
                .sensoryFeedback(.selection,trigger:page.finished)
        }.buttonStyle(Bounce())
    }
    private var controls: some View {
        HStack(spacing:12) {
            Button { sheet = .read } label: {
                Label("连读",systemImage:"book").font(.headline).frame(maxWidth:.infinity,minHeight:48)
                    .foregroundStyle(Color.ink).background(Color.wash,in:Capsule())
            }.disabled(pages.isEmpty).opacity(pages.isEmpty ? 0.5 : 1)
            Menu {
                Button("写新章节",systemImage:"square.and.pencil") { library.addChapter(Page(cover:volume.cover),to:volume.id) }
                Button("选取已有页面",systemImage:"doc.on.doc") { sheet = .select }
                Button("导入文稿",systemImage:"square.and.arrow.down") { sheet = .intake }
            } label: {
                Label("加一章",systemImage:"plus").font(.headline).frame(maxWidth:.infinity,minHeight:48)
                    .foregroundStyle(Color.paper).background(Color.ink,in:Capsule())
            }
        }.buttonStyle(Bounce()).padding(.horizontal,19).padding(.vertical,9)
            .frame(maxWidth:560).frame(maxWidth:.infinity).background(.regularMaterial)
    }
}

struct ChapterOrder: View {
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    @Binding var volume: Manuscript
    var body: some View {
        NavigationStack {
            let pages = library.book.chapters(in:volume)
            List {
                Section {
                    ForEach(pages) { page in Label(page.name,systemImage:page.icon) }
                        .onMove { from,to in
                            var ids = pages.map(\.id)
                            ids.move(fromOffsets:from,toOffset:to)
                            volume.reorder(ids)
                        }
                        .onDelete { indices in for i in indices { volume.exclude(pages[i].id) } }
                } footer: { Text("拖动章节改变顺序。移出文集会保留原页面。") }
            }.environment(\.editMode,.constant(.active))
                .navigationTitle("编排章节").toolbar { Button("完成") { dismiss() } }
        }
    }
}

struct ChapterSelection: View {
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    @Binding var volume: Manuscript
    @State private var query = ""
    @State private var chosen: [UUID] = []
    var body: some View {
        NavigationStack {
            let available = library.book.live.filter { !volume.order.contains($0.id) && $0.matches(query) }
            List(available) { page in
                Button {
                    if chosen.contains(page.id) { chosen.removeAll { $0 == page.id } }
                    else { chosen.append(page.id) }
                } label: {
                    HStack {
                        Label(page.name,systemImage:page.icon)
                        Spacer()
                        if let i = chosen.firstIndex(of:page.id) {
                            Text("\(i+1)").font(.caption.bold()).foregroundStyle(Color.white)
                                .padding(8).background(Color.ember,in:Circle())
                        } else { Image(systemName:"circle").foregroundStyle(Color.dim) }
                    }.contentShape(Rectangle())
                }
            }.overlay { if available.isEmpty { ContentUnavailableView("没有可添加的页面",systemImage:"doc.on.doc") } }
                .searchable(text:$query,prompt:"搜索页面")
                .navigationTitle("按选择顺序加入").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement:.confirmationAction) {
                        Button("添加 \(chosen.count)") {
                            for id in chosen { volume.include(id) }
                            dismiss()
                        }.disabled(chosen.isEmpty)
                    }
                }
        }
    }
}

struct PageMembership: View {
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    let pageID: UUID
    @State private var new = false
    var body: some View {
        NavigationStack {
            List {
                Button("新建文集",systemImage:"plus") { new = true }
                Section {
                    ForEach(library.book.volumes) { m in
                        let selected = m.order.contains(pageID)
                        Button {
                            guard let binding = library.volumeBinding(m.id) else { return }
                            if selected { binding.wrappedValue.exclude(pageID) }
                            else { binding.wrappedValue.include(pageID) }
                        } label: {
                            HStack {
                                Label(m.name,systemImage:"book.closed")
                                Spacer()
                                Image(systemName:selected ? "checkmark.circle.fill" : "circle")
                            }.contentShape(Rectangle())
                        }
                    }
                } footer: { Text("轻点即可加入或移出。同一页面可出现在多本文集中，编辑会同步到每一本。") }
            }.navigationTitle("收录到文集").toolbar { Button("完成") { dismiss() } }
                .sheet(isPresented:$new,onDismiss:{
                    if library.path.last != pageID { dismiss() }
                }) { VolumeSetup(page:pageID) }
        }
    }
}

struct BookReader: View {
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Binding var volume: Manuscript
    @AppStorage("islet.type.size") private var size = 17.0
    @AppStorage("islet.type.serif") private var serif = false
    @AppStorage("islet.type.spacing") private var spacing = 5.0
    @State private var typography = false
    @FocusState private var focus: UUID?
    var body: some View {
        NavigationStack {
            let pages = library.book.chapters(in:volume)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:0) {
                        ForEach(Array(pages.enumerated()),id:\.element.id) { index,p in
                            VStack(alignment:.leading,spacing:9) {
                                Text("第 \(index+1) 章").font(.caption.bold()).foregroundStyle(Color.ember)
                                Text(p.name).font(.printTitle(29)).fixedSize(horizontal:false,vertical:true)
                                Divider().padding(.bottom,9)
                            }.padding(.top,36).id(p.id)
                            ForEach(p.blocks) { block in
                                if block.kind == .link {
                                    let name = library.book.live.first { $0.id == block.target }?.name ?? "链接失效"
                                    Label(name,systemImage:"link").font(.subheadline).padding(.vertical,8)
                                } else {
                                    Paragraph(block:.constant(block),focus:$focus,reading:true,size:size,serif:serif,spacing:spacing,plan:{},action:{ _ in })
                                }
                            }
                        }
                        Text("全书完").font(.printTitle(19)).foregroundStyle(Color.dim).frame(maxWidth:.infinity).padding(.vertical,50)
                    }.padding(.horizontal,24).frame(maxWidth:710)
                }.background(Color.paper)
                    .navigationTitle(volume.name).navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement:.cancellationAction) { Button("关闭") { dismiss() } }
                        ToolbarItemGroup(placement:.topBarTrailing) {
                            Button { typography = true } label: { Image(systemName:"textformat.size") }.accessibilityLabel("阅读排版")
                            Menu {
                                ForEach(pages) { p in
                                    Button(p.name) {
                                        withAnimation(reduce ? nil : .snappy) { proxy.scrollTo(p.id,anchor:.top) }
                                    }
                                }
                            } label: { Image(systemName:"list.bullet.indent") }.accessibilityLabel("目录")
                        }
                    }
            }
        }.sheet(isPresented:$typography) { Typography(size:$size,serif:$serif,spacing:$spacing) }
    }
}
