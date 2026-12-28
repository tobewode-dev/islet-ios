import SwiftUI

enum Panel: String, Identifiable {
    case settings, templates, search, task, volume, intake
    var id: String { rawValue }
}
struct Workspace: View {
    @EnvironmentObject var library: Library
    @Environment(\.accessibilityReduceMotion) var reduce
    @Environment(\.dynamicTypeSize) var typeSize
    @State private var tab = 0
    @State private var showVolumes = false
    @State private var overdueFirst = false
    @State private var panel: Panel?
    @Namespace private var dock
    private let icons = ["house","books.vertical","rectangle.3.group","calendar"]
    private let names = ["今日","书房","任务","日历"]
    @State private var landing = false
    var body: some View {
        NavigationStack(path:$library.path) {
            ZStack {
                Color.paper.ignoresSafeArea()
                VStack(spacing:0) {
                    masthead
                    Group {
                        switch tab {
                        case 0: TodayView(panel:$panel,tab:$tab,showVolumes:$showVolumes,overdueFirst:$overdueFirst)
                        case 1: PagesView(showVolumes:$showVolumes,panel:$panel)
                        case 2: Board(overdueFirst:overdueFirst)
                        default: Agenda()
                        }
                    }.id(tab).transition(reduce ? .opacity : .opacity.combined(with:.offset(y:14)))
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
                }
                .safeAreaInset(edge:.bottom,spacing:0) { bar }
            }.toolbar(.hidden,for:.navigationBar)
            .navigationDestination(for:UUID.self) { id in
                if let binding = library.binding(id) { Editor(page:binding).id(id) }
                else if let m = library.volumeBinding(id) { ManuscriptView(volume:m).id(id) }
                else { ContentUnavailableView("此内容已移除",systemImage:"trash") }
            }
            .sheet(item:$panel) { value in
                switch value {
                case .templates: Templates(parent:nil)
                case .settings: Preferences()
                case .search: Finder()
                case .task: NewTask()
                case .volume: VolumeSetup()
                case .intake: ImportSheet()
                }
            }
            .onAppear {
                #if DEBUG && targetEnvironment(simulator)
                guard !landing else { return }
                landing = true
                let route = ProcessInfo.processInfo.environment["ISLET_SCREEN"]
                if route == "shelf" { tab = 1 }
                if ["volume","desk","press","shelves","drafts"].contains(route ?? "") {
                    let demo = Manuscript(title:"向海的日子",note:"沿海岸线，收集一路的风与光。",cover:0,goal:3000,order:library.book.pages.prefix(3).map(\.id))
                    library.book.volumes = [demo]
                    if route == "shelves" { tab = 1; showVolumes = true }
                    else if route == "drafts", let p = library.book.pages.first { library.open(p.id) }
                    else if route != "desk" { library.open(demo.id) }
                }
                if route == "board" { tab = 2 }
                if route == "calendar" { tab = 3 }
                if ["editor","large","dark","reader","keyboard","quiet"].contains(route ?? ""), var p = library.book.pages.first {
                    if route == "large" {
                        p.title = "去海边的周末，带着相机沿着海岸线一直走到灯塔"
                        p.tags = "旅行 周末 计划清单 摄影 海边漫步"
                        library.book.pages[0] = p
                    }
                    library.open(p.id)
                }
                #endif
            }
        }.sensoryFeedback(.selection,trigger:tab)
    }
    var masthead: some View {
        HStack(spacing:7) {
            Button { panel = .settings } label: {
                HStack(spacing:8) {
                    Image(systemName:"sailboat.fill").font(.system(size:21)).foregroundStyle(Color.ember)
                    Text("屿笺").font(.printTitle(22).bold()).foregroundStyle(Color.ink)
                    Image(systemName:"chevron.down").font(.system(size:11,weight:.semibold)).foregroundStyle(Color.dim)
                }.frame(minHeight:44)
            }.accessibilityLabel("工作区设置")
            Spacer()
            Button { panel = .search } label: { Seal(symbol:"magnifyingglass",size:38) }.accessibilityLabel("搜索所有页面")
            Button { panel = .task } label: { Seal(symbol:"checkmark.circle",size:38) }.accessibilityLabel("新建待办")
        }.buttonStyle(Bounce()).padding(.horizontal,19).padding(.vertical,5).frame(maxWidth:800)
    }
    var bar: some View {
        HStack(spacing:3) {
            dockButton(0); dockButton(1)
            Button { panel = .templates } label: {
                Image(systemName:"plus").font(.system(size:21,weight:.medium)).foregroundStyle(Color.paper)
                    .frame(width:48,height:48).background(Color.ink,in:Circle())
            }.buttonStyle(Bounce()).accessibilityLabel("新建页面")
            dockButton(2); dockButton(3)
        }.padding(.horizontal,15).padding(.vertical,7).frame(maxWidth:600)
            .frame(maxWidth:.infinity).background(.ultraThinMaterial)
            .overlay(alignment:.top) { Rectangle().fill(Color.line).frame(height:0.7) }
    }
    func dockButton(_ i: Int) -> some View {
        Button {
            withAnimation(reduce ? nil : .spring(duration:0.4,bounce:0.2)) { overdueFirst = false; tab = i }
        } label: {
            VStack(spacing:5) {
                Image(systemName:icons[i]).font(.system(size:19,weight:.medium)).symbolVariant(tab == i ? .fill : .none)
                if !typeSize.isAccessibilitySize { Text(names[i]).font(.caption2.weight(.medium)).lineLimit(1) }
            }.frame(maxWidth:.infinity,minHeight:48)
                .foregroundStyle(tab == i ? Color.ink : Color.dim)
                .overlay(alignment:.topTrailing) {
                    if tab == i { Circle().fill(Color.ember).frame(width:5,height:5).offset(x:-8,y:4).matchedGeometryEffect(id:"dock",in:dock) }
                }.contentShape(Rectangle())
        }.buttonStyle(Bounce()).accessibilityLabel(names[i]).accessibilityAddTraits(tab == i ? .isSelected : [])
    }
}

struct TodayView: View {
    @EnvironmentObject var library: Library
    @Environment(\.accessibilityReduceMotion) var reduce
    @Binding var panel: Panel?
    @Binding var tab: Int
    @Binding var showVolumes: Bool
    @Binding var overdueFirst: Bool
    @AppStorage("accent") private var accent = 0
    @State private var expanded = false
    @State private var selected: Item?
    @State private var showStar = false
    @State private var day = Date()
    @Environment(\.scenePhase) private var phase
    private var live:[Page] { library.book.live.filter { !showStar || $0.starred } }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:22) {
                panorama
                WritingDesk(panel:$panel) { showVolumes = true; tab = 1 }
                today
                recent
            }.padding(.horizontal,19).padding(.top,7).padding(.bottom,26).frame(maxWidth:800)
        }.scrollIndicators(.hidden)
            .onChange(of:phase) { _,next in if next == .active { day = .now } }
            .onReceive(NotificationCenter.default.publisher(for:.NSCalendarDayChanged)) { _ in day = .now }
            .sheet(item:$selected) { item in TaskDetails(block:item.block) }
    }
    var panorama: some View {
        Button { library.journal(day) } label: {
            ZStack(alignment:.leading) {
                Island(index:accent)
                LinearGradient(colors:[Color(rgb:0x0B2137).opacity(0.64),Color.black.opacity(0.02)],startPoint:.leading,endPoint:.trailing)
                VStack(alignment:.leading,spacing:0) {
                    Text(day,format:.dateTime.month(.wide).weekday(.wide)).font(.subheadline.weight(.medium)).tracking(1)
                    Text(day,format:.dateTime.day(.twoDigits)).font(.system(size:60,weight:.regular,design:.serif)).monospacedDigit()
                    Spacer(minLength:10)
                    HStack(spacing:9) {
                        Image(systemName:"pencil.line")
                        Text(library.book.journal(on:day) == nil ? "写今日手记" : "继续写手记")
                        Image(systemName:"arrow.up.right").font(.caption.bold())
                    }.font(.subheadline.weight(.semibold))
                }.padding(21).foregroundStyle(.white)
            }.frame(minHeight:166).clipShape(RoundedRectangle(cornerRadius:23,style:.continuous))
        }.buttonStyle(Bounce())
    }
    var today: some View {
        let items = library.book.due(on:day)
        let done = items.filter { $0.block.stage == .done }.count
        let overdue = library.book.overdue(asOf:day).count
        return VStack(alignment:.leading,spacing:12) {
            HStack(spacing:9) {
                Text("今日待办").font(.title3.bold()).foregroundStyle(Color.ink)
                Text("\(done) / \(items.count)").font(.system(.subheadline,design:.rounded,weight:.semibold))
                    .foregroundStyle(Color.dim).contentTransition(.numericText())
                Spacer()
                if overdue > 0 {
                    Button("逾期 \(overdue)") { overdueFirst = true; tab = 2 }.font(.caption.weight(.semibold)).foregroundStyle(Color.ember)
                }
                Button { panel = .task } label: {
                    Image(systemName:"plus").font(.system(size:17,weight:.medium)).foregroundStyle(Color.ink).frame(width:32,height:32).background(Color.wash,in:Circle())
                }.accessibilityLabel("添加待办")
            }
            if !items.isEmpty { Meter(count:done,total:items.count) }
            VStack(spacing:0) {
                if items.isEmpty {
                    Button { panel = .task } label: {
                        Label("为今天添加一件事",systemImage:"sun.max").font(.subheadline).frame(maxWidth:.infinity,alignment:.leading).padding(14)
                    }
                } else {
                    ForEach(Array(items.prefix(expanded ? items.count : 3))) { item in
                        HStack(spacing:4) {
                            Tick(stage:item.block.stage) {
                                withAnimation(reduce ? nil : .snappy) {
                                    library.book.setStage(item.id,item.block.stage == .done ? .pending : .done)
                                }
                            }
                            Button { library.open(item.page) } label: {
                                Text(item.block.text.isEmpty ? "无标题待办" : item.block.text).strikethrough(item.block.stage == .done)
                                    .lineLimit(2).multilineTextAlignment(.leading).frame(maxWidth:.infinity,alignment:.leading)
                                    .foregroundStyle(item.block.stage == .done ? Color.dim : Color.ink)
                            }
                            Button { selected = item } label: { StageMark(stage:item.block.stage) }
                        }.padding(.vertical,2)
                        if item.id != items.last?.id && (expanded || item.id != items.prefix(3).last?.id) { Divider().padding(.leading,45) }
                    }
                    if items.count > 3 {
                        Button(expanded ? "收起" : "查看剩余 \(items.count-3) 项") { withAnimation(reduce ? nil : .snappy) { expanded.toggle() } }
                            .font(.subheadline).padding(8)
                    }
                }
            }.padding(.leading,6).padding(.trailing,14).padding(.vertical,4).folio(18).buttonStyle(Bounce())
        }
    }
    var recent: some View {
        VStack(spacing:12) {
            HStack(spacing:18) {
                ForEach([false,true],id:\.self) { star in
                    Button(star ? "收藏" : "最近编辑") { withAnimation(reduce ? nil : .snappy) { showStar = star } }
                        .font(star == showStar ? .title3.bold() : .body)
                        .foregroundStyle(star == showStar ? Color.ink : Color.dim)
                }
                Spacer()
                Button { showVolumes = false; tab = 1 } label: { Label("全部",systemImage:"arrow.up.right").labelStyle(.iconOnly).foregroundStyle(Color.dim) }
            }
            if live.isEmpty {
                Text(showStar ? "轻点页面上的书签来收藏" : "轻点下方加号，写下第一篇笔记").foregroundStyle(Color.dim).padding(14)
            } else {
                VStack(spacing:0) {
                    ForEach(live.prefix(6)) { page in PageRow(page:page) }
                }
            }
        }
    }
}

struct PageRow: View {
    @EnvironmentObject var library: Library
    var page: Page
    var body: some View {
        Button { library.open(page.id) } label: {
            HStack(spacing:14) {
                Cover(page:page).frame(width:69,height:58).clipShape(RoundedRectangle(cornerRadius:12))
                VStack(alignment:.leading,spacing:7) {
                    Text(page.name).font(.body.weight(.semibold)).foregroundStyle(Color.ink).lineLimit(2)
                    HStack(spacing:6) {
                        Image(systemName:page.icon)
                        Text(page.labels.first ?? "未分类").lineLimit(1)
                        Text("·")
                        Text(page.progress).lineLimit(1)
                    }.font(.caption).foregroundStyle(Color.dim)
                }
                Spacer(minLength:2)
                if page.starred { Image(systemName:"bookmark.fill").font(.subheadline).foregroundStyle(Color.ember) }
            }.multilineTextAlignment(.leading).padding(.vertical,8).contentShape(Rectangle())
        }.buttonStyle(Bounce()).contextMenu {
            Button(page.starred ? "取消收藏" : "收藏",systemImage:"bookmark") { library.binding(page.id)?.wrappedValue.starred.toggle() }
            Button("制作副本",systemImage:"doc.on.doc") { library.copy(page) }
            Button("移至回收站",systemImage:"trash",role:.destructive) { library.book.trash(page.id) }
        }
    }
}
struct PagesView: View {
    @Binding var showVolumes: Bool
    @Binding var panel: Panel?
    @Environment(\.accessibilityReduceMotion) private var reduce
    @EnvironmentObject var library: Library
    @State private var filter = ""
    @State private var mode = 0
    @AppStorage("islet.gallery") private var grid = true
    var body: some View {
        let pages = library.book.live
        let tags = Set(pages.flatMap(\.labels)).sorted()
        let visible = pages.filter { p in (mode == 0 || (mode == 1 ? p.starred : p.parent == nil)) && (filter.isEmpty || p.labels.contains(filter)) }
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                HStack {
                    ForEach([false,true],id:\.self) { selected in
                        Button {
                            withAnimation(reduce ? nil : .snappy) { showVolumes = selected }
                        } label: {
                            Text(selected ? "文集" : "页面").font(.printTitle(showVolumes == selected ? 28 : 21))
                                .foregroundStyle(showVolumes == selected ? Color.ink : Color.dim).frame(minHeight:44)
                        }.accessibilityAddTraits(showVolumes == selected ? .isSelected : [])
                    }
                    Spacer()
                    Button { panel = .intake } label: {
                        Image(systemName:"square.and.arrow.down").frame(width:40,height:44)
                    }.accessibilityLabel("导入文稿")
                    if !showVolumes {
                        Button { withAnimation(reduce ? nil : .snappy) { grid.toggle() } } label: {
                            Image(systemName:grid ? "list.bullet" : "square.grid.2x2").frame(width:40,height:44)
                        }.accessibilityLabel(grid ? "列表" : "画廊")
                    }
                }
                if showVolumes {
                    VolumeShelf()
                } else {
                    pageList(pages,tags,visible)
                }
            }.padding(18).frame(maxWidth:780)
        }
    }
    @ViewBuilder
    private func pageList(_ pages:[Page], _ tags:[String], _ visible:[Page]) -> some View {
                Picker("显示",selection:$mode) {
                    Text("全部 \(pages.count)").tag(0); Text("收藏").tag(1); Text("顶层页面").tag(2)
                }.pickerStyle(.segmented)
                ScrollView(.horizontal) {
                    HStack {
                        ForEach([""]+tags,id:\.self) { tag in
                            Button(tag.isEmpty ? "所有标签" : "#"+tag) { filter = tag }
                                .buttonStyle(.borderedProminent).tint(filter == tag ? Color.navy : Color.dim)
                                .buttonBorderShape(.capsule)
                        }
                    }
                }.scrollIndicators(.hidden)
                if visible.isEmpty { ContentUnavailableView("暂无页面",systemImage:"doc",description:Text("试试其他筛选条件，或轻点下方加号新建。")) }
                else if grid {
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:145),spacing:12)],spacing:12) {
                        ForEach(visible) { p in
                            Button { library.open(p.id) } label: {
                                VStack(alignment:.leading,spacing:10) {
                                    Cover(page:p).frame(height:86)
                                    Text(p.name).lineLimit(2).font(.headline).foregroundStyle(Color.ink).fixedSize(horizontal:false,vertical:true).padding(.horizontal,12)
                                    Text(p.summary).lineLimit(2).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true).frame(minHeight:36,alignment:.topLeading).padding(.horizontal,12).padding(.bottom,12)
                                }.background(Color.card).clipShape(RoundedRectangle(cornerRadius:18))
                            }.buttonStyle(Bounce())
                        }
                    }
                } else {
                    LazyVStack(spacing:0) { ForEach(visible) { page in PageRow(page:page) } }
                }
    }
}

struct Finder: View {
    @EnvironmentObject var library: Library
    @Environment(\.dismiss) var dismiss
    @State private var query = ""
    var body: some View {
        NavigationStack {
            let matches = library.book.live.filter { $0.matches(query) }
            let volumes = library.book.volumes.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.note.localizedCaseInsensitiveContains(query) }
            List {
                ForEach(volumes) { volume in
                    Button {
                        dismiss()
                        library.open(volume.id)
                    } label: {
                        Label("文集 · " + volume.name,systemImage:"books.vertical").font(.headline)
                    }
                }
                ForEach(matches) { page in
                Button {
                    dismiss()
                    library.open(page.id)
                } label: {
                    VStack(alignment:.leading,spacing:6) {
                        Label(page.name,systemImage:page.icon).font(.headline)
                        Text(page.blocks.first { $0.text.localizedCaseInsensitiveContains(query) }?.text ?? page.summary)
                            .font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                }
            }.searchable(text:$query,placement:.navigationBarDrawer(displayMode:.always),prompt:"标题、标签或正文")
                .overlay { if matches.isEmpty && volumes.isEmpty { ContentUnavailableView.search(text:query) } }
                .navigationTitle("搜索").toolbar { Button("关闭") { dismiss() } }
        }
    }
}
struct Templates: View {
    @EnvironmentObject var library: Library
    @Environment(\.dismiss) var dismiss
    var parent: UUID?
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns:[GridItem(.adaptive(minimum:140),spacing:14)],spacing:14) {
                    ForEach(Blueprint.allCases) { template in
                        let p = template.page
                        Button {
                            dismiss()
                            if template == .day && parent == nil { library.journal(.now) } else { library.add(p,parent:parent) }
                        } label: {
                            VStack(alignment:.leading,spacing:12) {
                                Cover(page:p).frame(height:82)
                                Label(template.rawValue,systemImage:p.icon).font(.subheadline.bold()).padding([.leading,.bottom],14)
                            }.background(Color.card).clipShape(RoundedRectangle(cornerRadius:18))
                        }.buttonStyle(Bounce())
                    }
                }.padding(18)
            }.background(Color.paper).navigationTitle(parent == nil ? "新建页面" : "新建子页面")
                .toolbar { Button("取消") { dismiss() } }
        }.presentationDetents([.large])
    }
}
