import SwiftUI

enum Panel: String, Identifiable {
    case settings, templates, search, task
    var id: String { rawValue }
}

struct Workspace: View {
    @EnvironmentObject var library: Library
    @Environment(\.accessibilityReduceMotion) var reduce
    @AppStorage("accent") var accent = 0
    @State private var tab = 0
    @State private var panel: Panel?
    @Namespace private var dock
    private let icons = ["house.fill","square.stack.3d.up.fill","rectangle.3.group.fill","calendar"]
    private let names = ["首页","页面","看板","日历"]
    var body: some View {
        NavigationStack(path:$library.path) {
            ZStack {
                Color.paper.ignoresSafeArea()
                Group {
                    switch tab {
                    case 0: home
                    case 1: PagesView()
                    case 2: Board()
                    default: Agenda()
                    }
                }.id(tab).transition(reduce ? .opacity : .opacity.combined(with:.scale(scale:0.965)))
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.topBarLeading) {
                    Button { panel = .settings } label: {
                        HStack(spacing:7) {
                            Image(systemName:"sailboat.fill").foregroundStyle(.white).padding(7).background(.tint,in:RoundedRectangle(cornerRadius:10))
                            Text("屿笺").font(.headline).foregroundStyle(.primary)
                            Image(systemName:"chevron.down").font(.caption2.bold()).foregroundStyle(.secondary)
                        }
                    }.accessibilityLabel("工作区设置")
                }
                ToolbarItemGroup(placement:.topBarTrailing) {
                    Button("搜索",systemImage:"magnifyingglass") { panel = .search }
                    Button("新建待办",systemImage:"checkmark.circle.badge.plus") { panel = .task }
                }
            }
            .safeAreaInset(edge:.bottom,spacing:0) { bar }
            .navigationDestination(for:UUID.self) { id in
                if let binding = library.binding(id) { Editor(page:binding) }
                else { ContentUnavailableView("页面已移入回收站",systemImage:"trash") }
            }
            .sheet(item:$panel) { value in
                switch value {
                case .templates: Templates(parent:nil)
                case .settings: Preferences()
                case .search: Finder()
                case .task: NewTask()
                }
            }
        }
        .sensoryFeedback(.selection,trigger:tab)
    }
    var bar: some View {
        HStack(spacing:3) {
            dockButton(0); dockButton(1)
            Button { panel = .templates } label: {
                Image(systemName:"plus").font(.title2.bold()).foregroundStyle(.white).frame(width:50,height:50)
                    .background(Palette.at(accent).ink.gradient,in:Circle()).shadow(color:Palette.at(accent).ink.opacity(0.28),radius:6,y:4)
            }.buttonStyle(Bounce()).accessibilityLabel("新建页面")
            dockButton(2); dockButton(3)
        }.padding(7).frame(maxWidth:540)
            .background(.regularMaterial,in:Capsule()).overlay(Capsule().stroke(.secondary.opacity(0.12)))
            .shadow(color:.black.opacity(0.08),radius:12,y:4).padding(.horizontal,18).padding(.vertical,8)
    }
    func dockButton(_ i: Int) -> some View {
        Button {
            withAnimation(reduce ? nil : .spring(duration:0.42,bounce:0.25)) { tab = i }
        } label: {
            VStack(spacing:4) {
                Image(systemName:icons[i]).font(.system(size:17,weight:.medium))
                Text(names[i]).font(.caption2.weight(.semibold))
            }.frame(maxWidth:.infinity,minHeight:49)
                .foregroundStyle(tab == i ? Palette.at(accent).ink : Color.secondary)
                .background {
                    if tab == i { Capsule().fill(.tint.opacity(0.12)).matchedGeometryEffect(id:"dock",in:dock) }
                }
        }.buttonStyle(Bounce()).accessibilityAddTraits(tab == i ? .isSelected : [])
    }
    var home: some View {
        let live = library.book.live
        let favorites = live.filter(\.starred)
        let today = library.book.tasks.filter { item in item.block.due.map { Calendar.current.isDateInToday($0) } == true }
        let count = today.filter { $0.block.stage == .done }.count
        return ScrollView {
            VStack(alignment:.leading,spacing:20) {
                ZStack(alignment:.topLeading) {
                    Island(index:accent)
                    VStack(alignment:.leading,spacing:5) {
                        Text(Date.now,format:.dateTime.month(.wide).day().weekday(.wide)).font(.subheadline.weight(.semibold))
                        Text("我的空间").font(.system(size:31,weight:.bold,design:.rounded))
                    }.foregroundStyle(Palette.at(accent).near).padding(20)
                    VStack {
                        Spacer()
                        Button { library.add(Blueprint.day.page) } label: {
                            Label("写手记",systemImage:"pencil.line").font(.subheadline.bold()).foregroundStyle(.white)
                                .padding(.horizontal,14).padding(.vertical,10).background(.white.opacity(0.19),in:Capsule())
                        }.buttonStyle(Bounce())
                    }.padding(16)
                }.frame(height:194).clipShape(RoundedRectangle(cornerRadius:26))
                Button {
                    withAnimation(reduce ? nil : .snappy) { tab = 3 }
                } label: {
                    HStack(spacing:16) {
                        ProgressDial(done:count,total:today.count)
                        VStack(alignment:.leading,spacing:5) {
                            Text("今日待办").font(.headline)
                            Text(today.isEmpty ? "今日暂无安排" : (count == today.count ? "都完成了，好好休息吧" : "还有 \(today.count-count) 件事待完成")).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName:"chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
                    }.padding(17).background(Color.card,in:RoundedRectangle(cornerRadius:22))
                }.buttonStyle(Bounce())
                if !favorites.isEmpty {
                    Text("收藏").font(.title3.bold())
                    ScrollView(.horizontal) {
                        LazyHStack(spacing:12) {
                            ForEach(favorites) { p in
                                Button { library.open(p.id) } label: { FavoriteCard(page:p) }.buttonStyle(Bounce())
                            }
                        }
                    }.scrollIndicators(.hidden)
                }
                HStack {
                    Text("最近编辑").font(.title3.bold())
                    Spacer()
                    Button("全部") { withAnimation(reduce ? nil : .snappy) { tab = 1 } }.font(.subheadline)
                }
                if live.isEmpty {
                    Button("选择模板，开始第一篇笔记") { panel = .templates }.padding()
                } else {
                    VStack(spacing:0) {
                        ForEach(live.prefix(5)) { page in PageRow(page:page) }
                    }.background(Color.card,in:RoundedRectangle(cornerRadius:22))
                }
            }.padding(.horizontal,18).padding(.vertical,12).frame(maxWidth:780)
        }
    }
}
struct FavoriteCard: View {
    let page: Page
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            Island(index:page.cover,moving:false).frame(height:86)
            HStack(spacing:7) {
                Image(systemName:page.icon).foregroundStyle(Palette.at(page.cover).ink)
                Text(page.name).font(.subheadline.bold()).lineLimit(1)
            }.padding(13)
        }.frame(width:173,alignment:.leading).background(Color.card).clipShape(RoundedRectangle(cornerRadius:18))
    }
}
struct PageRow: View {
    @EnvironmentObject var library: Library
    var page: Page
    var body: some View {
        Button { library.open(page.id) } label: {
            HStack(spacing:12) {
                Image(systemName:page.icon).foregroundStyle(Palette.at(page.cover).ink).frame(width:39,height:39)
                    .background(Palette.at(page.cover).ink.opacity(0.12),in:RoundedRectangle(cornerRadius:12))
                VStack(alignment:.leading,spacing:4) {
                    Text(page.name).font(.body.weight(.semibold)).lineLimit(1)
                    Text(page.summary).lineLimit(1).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if page.starred { Image(systemName:"star.fill").font(.caption).foregroundStyle(.orange) }
                Image(systemName:"chevron.right").font(.caption2.bold()).foregroundStyle(.tertiary)
            }.padding(14).contentShape(Rectangle())
        }.buttonStyle(Bounce()).contextMenu {
            Button(page.starred ? "取消收藏" : "收藏",systemImage:"star") { library.binding(page.id)?.wrappedValue.starred.toggle() }
            Button("制作副本",systemImage:"doc.on.doc") { library.copy(page) }
            Button("移至回收站",systemImage:"trash",role:.destructive) { library.book.trash(page.id) }
        }
    }
}
struct PagesView: View {
    @EnvironmentObject var library: Library
    @State private var filter = ""
    @State private var mode = 0
    @State private var grid = false
    var body: some View {
        let pages = library.book.live
        let tags = Set(pages.flatMap(\.labels)).sorted()
        let visible = pages.filter { p in (mode == 0 || (mode == 1 ? p.starred : p.parent == nil)) && (filter.isEmpty || p.labels.contains(filter)) }
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                HStack {
                    Text("页面").font(.largeTitle.bold())
                    Spacer()
                    Button(grid ? "列表" : "画廊",systemImage:grid ? "list.bullet" : "square.grid.2x2") { withAnimation { grid.toggle() } }
                }
                Picker("显示",selection:$mode) {
                    Text("全部 \(pages.count)").tag(0); Text("收藏").tag(1); Text("顶层页面").tag(2)
                }.pickerStyle(.segmented)
                ScrollView(.horizontal) {
                    HStack {
                        ForEach([""]+tags,id:\.self) { tag in
                            Button(tag.isEmpty ? "所有标签" : "#"+tag) { filter = tag }
                                .buttonStyle(.borderedProminent).tint(filter == tag ? Color.accentColor : Color.secondary.opacity(0.55))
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
                                    Island(index:p.cover,moving:false).frame(height:86)
                                    Text(p.name).lineLimit(1).font(.headline).padding(.horizontal,12)
                                    Text(p.summary).lineLimit(2).font(.caption).foregroundStyle(.secondary).frame(height:36,alignment:.topLeading).padding(.horizontal,12).padding(.bottom,12)
                                }.background(Color.card).clipShape(RoundedRectangle(cornerRadius:18))
                            }.buttonStyle(Bounce())
                        }
                    }
                } else {
                    LazyVStack(spacing:0) { ForEach(visible) { page in PageRow(page:page) } }.background(Color.card,in:RoundedRectangle(cornerRadius:22))
                }
            }.padding(18).frame(maxWidth:780)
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
            List(matches) { page in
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
            }.searchable(text:$query,placement:.navigationBarDrawer(displayMode:.always),prompt:"标题、标签或正文")
                .overlay { if matches.isEmpty { ContentUnavailableView.search(text:query) } }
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
                            library.add(p,parent:parent)
                        } label: {
                            VStack(alignment:.leading,spacing:12) {
                                Island(index:p.cover,moving:false).frame(height:82)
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
