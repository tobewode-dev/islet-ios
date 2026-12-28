import SwiftUI
extension Stage {
    var color: Color {
        switch self {
        case .pending: return .dim
        case .doing: return .ember
        case .done: return .adaptive(0x37735B,0x80C6A7)
        }
    }
}
struct StageMark: View {
    var stage: Stage
    var body: some View {
        Text(stage.rawValue).font(.caption.weight(.medium)).foregroundStyle(stage.color).lineLimit(1)
            .padding(.horizontal,9).padding(.vertical,5).background(stage.color.opacity(0.09),in:Capsule())
            .fixedSize().frame(minHeight:40).contentShape(Rectangle())
    }
}
struct TaskDetails: View {
    @EnvironmentObject var library: Library
    @Environment(\.dismiss) var dismiss
    @State var block: Block
    @State private var calendar = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:17) {
                    TextField("待办事项",text:$block.text,axis:.vertical)
                        .font(.title3.weight(.semibold)).fixedSize(horizontal:false,vertical:true).padding().folio()
                    Picker("进度",selection:$block.stage) {
                        ForEach(Stage.allCases) { stage in Text(stage.rawValue).tag(stage) }
                    }.pickerStyle(.segmented)
                    Text(block.due?.formatted(.dateTime.year().month().day().weekday()) ?? "暂未安排日期").font(.headline)
                    TagWrap {
                        Button("今天") { block.due = Date() }
                        Button("明天") { block.due = Calendar.current.date(byAdding:.day,value:1,to:.now) }
                        Button("选日期") { calendar.toggle() }
                        Button("清除日期") { block.due = nil; calendar = false }
                    }.buttonStyle(.bordered).buttonBorderShape(.capsule)
                    if calendar {
                        DatePicker("日期",selection:Binding(get:{block.due ?? Date()},set:{block.due = $0}),displayedComponents:.date)
                            .datePickerStyle(.graphical).padding(4).folio()
                    }
                }.padding(20)
            }.background(Color.paper).navigationTitle("编辑待办").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement:.confirmationAction) {
                        Button("完成") { library.book.revise(block); dismiss() }
                    }
                }
        }.presentationDetents([.large])
    }
}
struct Board: View {
    @EnvironmentObject var library: Library
    @Environment(\.accessibilityReduceMotion) var reduce
    @State private var hover: Stage?
    @State private var selected: UUID?
    @State private var filter: Int
    init(overdueFirst: Bool = false) {
        _filter = State(initialValue:overdueFirst ? 2 : 0)
    }
    @AppStorage("islet.board") private var lanes = true
    @State private var editing: Item?
    var items: [Item] {
        let source: [Item]
        switch filter {
        case 1: source = library.book.due(on:.now)
        case 2: source = library.book.overdue(asOf:.now)
        case 3: source = library.book.tasks.filter { $0.block.due == nil && $0.block.stage != .done }
        default: source = library.book.tasks
        }
        return source.filter { selected == nil || $0.page == selected }
    }
    var body: some View {
        VStack(alignment:.leading,spacing:15) {
            HStack {
                Text("任务").font(.printTitle(32).bold()).foregroundStyle(Color.ink)
                Spacer()
                Menu {
                    Button("所有页面") { selected = nil }
                    ForEach(library.book.live.filter { !$0.tasks.isEmpty }) { p in
                        Button(p.name) { selected = p.id }
                    }
                } label: {
                    Label(library.book.live.first { $0.id == selected }?.name ?? "所有页面",systemImage:"line.3.horizontal.decrease.circle")
                        .font(.subheadline).lineLimit(1)
                }
                Button { withAnimation(reduce ? nil : .snappy) { lanes.toggle() } } label: {
                    Image(systemName:lanes ? "list.bullet" : "rectangle.3.group").frame(width:34,height:40)
                }.accessibilityLabel(lanes ? "切换为列表" : "切换为看板")
            }.padding(.horizontal,19)
            Picker("筛选任务",selection:$filter) {
                Text("全部").tag(0); Text("今天").tag(1); Text("逾期").tag(2); Text("未排期").tag(3)
            }.pickerStyle(.segmented).padding(.horizontal,19)
            if items.isEmpty {
                ContentUnavailableView("这里没有待办",systemImage:"checkmark.circle",description:Text("切换筛选条件，或用右上角的勾号添加。"))
                    .frame(maxHeight:.infinity)
            } else if lanes {
                ScrollView(.horizontal) {
                    HStack(spacing:14) {
                        ForEach(Stage.allCases) { stage in
                            column(stage,items.filter { $0.block.stage == stage })
                                .containerRelativeFrame(.horizontal) { width,_ in min(334,width*0.84) }
                        }
                    }.scrollTargetLayout()
                }.contentMargins(.horizontal,19,for:.scrollContent).scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden)
            } else {
                ScrollView {
                    LazyVStack(spacing:11) {
                        ForEach(items.sorted { ($0.block.due ?? .distantFuture) < ($1.block.due ?? .distantFuture) }) { item in
                            TaskCard(item:item) { editing = item }
                        }
                    }.padding(.horizontal,19).padding(.bottom,18)
                }
            }
        }.padding(.top,12).sheet(item:$editing) { item in TaskDetails(block:item.block) }
    }
    func column(_ stage: Stage,_ items: [Item]) -> some View {
        VStack(spacing:12) {
            HStack {
                Label(stage.rawValue,systemImage:stage.symbol).font(.headline).foregroundStyle(stage.color)
                Spacer()
                Text("\(items.count)").font(.subheadline.monospacedDigit().bold()).foregroundStyle(stage.color).contentTransition(.numericText())
            }.padding(.horizontal,5)
            ScrollView {
                LazyVStack(spacing:11) {
                    ForEach(items) { item in TaskCard(item:item) { editing = item }.draggable(item.id.uuidString) }
                    if items.isEmpty {
                        Text("拖动到这里").font(.subheadline).foregroundStyle(.secondary).padding(.vertical,40).frame(maxWidth:.infinity)
                            .background(RoundedRectangle(cornerRadius:16).stroke(.secondary.opacity(0.3),style:StrokeStyle(lineWidth:1,dash:[6,5])))
                    }
                }
            }.scrollIndicators(.hidden)
        }.padding(12).padding(.top,4).background(stage.color.opacity(hover == stage ? 0.18 : 0.07),in:RoundedRectangle(cornerRadius:22))
            .contentShape(Rectangle())
            .dropDestination(for:String.self) { strings,_ in
                guard let raw = strings.first,let id = UUID(uuidString:raw),library.book.tasks.contains(where:{ $0.id == id }) else { return false }
                withAnimation(reduce ? nil : .spring(duration:0.46,bounce:0.23)) { library.book.setStage(id,stage) }
                return true
            } isTargeted: { active in
                if active { hover = stage } else if hover == stage { hover = nil }
            }
    }
}
struct TaskCard: View {
    @EnvironmentObject var library: Library
    @Environment(\.accessibilityReduceMotion) var reduce
    let item: Item
    var edit: () -> Void
    var body: some View {
        VStack(alignment:.leading,spacing:6) {
            HStack(spacing:5) {
                Tick(stage:item.block.stage) {
                    withAnimation(reduce ? nil : .snappy) { library.book.setStage(item.id,item.block.stage == .done ? .pending : .done) }
                }
                Button(action:edit) {
                    Text(item.block.text.isEmpty ? "无标题待办" : item.block.text).strikethrough(item.block.stage == .done)
                        .font(.body.weight(.medium)).foregroundStyle(Color.ink).multilineTextAlignment(.leading).frame(maxWidth:.infinity,alignment:.leading)
                }
                Button(action:edit) { Image(systemName:"ellipsis").foregroundStyle(Color.dim).frame(width:32,height:40) }.accessibilityLabel("编辑任务")
            }
            HStack {
                Button { library.open(item.page) } label: { Label(item.source,systemImage:"doc.text").lineLimit(1) }
                Spacer()
                if let due = item.block.due {
                    Text(due,format:.dateTime.month().day()).foregroundStyle(due < Calendar.current.startOfDay(for:Date()) && item.block.stage != .done ? Color.ember : .dim)
                }
            }.font(.caption).foregroundStyle(Color.dim).padding(.horizontal,10)
        }.padding(.horizontal,8).padding(.top,6).padding(.bottom,15).folio(16).buttonStyle(Bounce())
    }
}
struct Agenda: View {
    @EnvironmentObject var library: Library
    @State private var day = Date()
    @State private var add = false
    @State private var editing: Item?
    @Environment(\.accessibilityReduceMotion) var reduce
    private var cal: Calendar { var cal = Calendar.current; cal.firstWeekday = 2; return cal }
    private var beginning: Date { cal.dateInterval(of:.month,for:day)?.start ?? day }
    private var dates: [Date] {
        let pad = (cal.component(.weekday,from:beginning)+5)%7
        let count = cal.range(of:.day,in:.month,for:day)?.count ?? 31
        let size = ((pad + count + 6)/7) * 7
        return (0..<size).compactMap { cal.date(byAdding:.day,value:$0-pad,to:beginning) }
    }
    var body: some View {
        let items = library.book.due(on:day)
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                HStack {
                    Text(day,format:.dateTime.year().month(.wide)).font(.printTitle(26).bold()).foregroundStyle(Color.ink)
                    Spacer()
                    Button("今天") { day = .now }.font(.subheadline)
                    ForEach([-1,1],id:\.self) { n in
                        Button {
                            withAnimation(reduce ? nil : .snappy) { day = cal.date(byAdding:.month,value:n,to:day) ?? day }
                        } label: { Image(systemName:n == 1 ? "chevron.right" : "chevron.left").frame(width:32,height:40) }
                            .accessibilityLabel(n == 1 ? "下一月" : "上一月")
                    }
                }
                month
                HStack {
                    Text(day,format:.dateTime.month().day().weekday()).font(.headline).foregroundStyle(Color.ink)
                    Spacer()
                    Button("添加任务",systemImage:"plus") { add = true }.font(.subheadline)
                }
                Button { library.journal(day) } label: {
                    HStack(spacing:12) {
                        Island(index:1,moving:false).frame(width:56,height:46).clipShape(RoundedRectangle(cornerRadius:9))
                        Text(library.book.journal(on:day)?.name ?? "写这一天的手记").font(.subheadline.weight(.medium)).foregroundStyle(Color.ink).lineLimit(2)
                        Spacer()
                        Image(systemName:"arrow.up.right").foregroundStyle(Color.dim)
                    }.padding(12).folio(16)
                }.buttonStyle(Bounce())
                ForEach(items) { item in TaskCard(item:item) { editing = item } }
                if items.isEmpty { Text("当天暂无任务").font(.subheadline).foregroundStyle(Color.dim) }
            }.padding(19).frame(maxWidth:680)
        }.sheet(isPresented:$add) { NewTask(date:day) }
            .sheet(item:$editing) { item in TaskDetails(block:item.block) }
    }
    var month: some View {
        let jobs = Dictionary(grouping:library.book.tasks.compactMap { $0.block.due },by:{ cal.startOfDay(for:$0) })
        let journals = Set(library.book.live.compactMap { $0.journalDay }.map { cal.startOfDay(for:$0) })
        return LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:0),count:7),spacing:5) {
            ForEach(["一","二","三","四","五","六","日"],id:\.self) { d in Text(d).font(.caption).foregroundStyle(Color.dim) }
            ForEach(dates,id:\.self) { date in
                let selected = cal.isDate(date,inSameDayAs:day)
                let sameMonth = cal.isDate(date,equalTo:day,toGranularity:.month)
                Button { withAnimation(reduce ? nil : .snappy) { day = date } } label: {
                    VStack(spacing:3) {
                        Text("\(cal.component(.day,from:date))").font(.system(size:16,weight:cal.isDateInToday(date) ? .bold : .regular,design:.rounded))
                            .foregroundStyle(selected ? Color.paper : (cal.isDateInToday(date) ? Color.ember : Color.ink))
                        HStack(spacing:2) {
                            if jobs[date] != nil { Circle().fill(Color.ember).frame(width:4,height:4) }
                            if journals.contains(date) { Circle().fill(selected ? Color.paper : Color.ink).frame(width:4,height:4) }
                        }.frame(height:4)
                    }.frame(maxWidth:.infinity,minHeight:40).background(selected ? Color.ink : Color.clear,in:RoundedRectangle(cornerRadius:13))
                        .opacity(sameMonth ? 1 : 0.31).contentShape(Rectangle())
                }.buttonStyle(Bounce()).accessibilityLabel(date.formatted(date:.complete,time:.omitted))
            }
        }.padding(12).folio()
    }
}
struct NewTask: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var library: Library
    @State private var name = ""
    @State private var pageID: UUID?
    @State private var dated = true
    @State var date = Date()
    @FocusState private var focused: Bool
    var body: some View {
        NavigationStack {
            Form {
                TextField("接下来要做什么？",text:$name,axis:.vertical).focused($focused)
                Picker("记到页面",selection:$pageID) {
                    Text("收件箱").tag(nil as UUID?)
                    ForEach(library.book.live.filter { $0.id != inbox }) { p in Text(p.name).tag(Optional(p.id)) }
                }
                Toggle("设置日期",isOn:$dated)
                if dated { DatePicker("计划日期",selection:$date,displayedComponents:.date) }
            }.navigationTitle("新建待办").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement:.confirmationAction) {
                        Button("添加") {
                            library.task(name,in:pageID ?? inbox,due:dated ? date : nil)
                            dismiss()
                        }.disabled(name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    }
                }.onAppear { focused = true }
        }.presentationDetents([.medium,.large])
    }
    var inbox: UUID? { library.book.live.first { $0.title == "收件箱" && $0.icon == "tray.fill" }?.id }
}
