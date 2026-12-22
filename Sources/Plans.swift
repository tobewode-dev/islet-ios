import SwiftUI

extension Stage {
    var color: Color {
        switch self {
        case .pending: return .secondary
        case .doing: return .orange
        case .done: return .teal
        }
    }
}
struct Board: View {
    @EnvironmentObject var library: Library
    @Environment(\.accessibilityReduceMotion) var reduce
    @State private var hover: Stage?
    @State private var selected: UUID?
    var body: some View {
        let items = library.book.tasks.filter { selected == nil || $0.page == selected }
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Text("任务看板").font(.largeTitle.bold())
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
            }.padding(.horizontal,18)
            Text("长按拖动任务，或轻点卡片右上角切换进度。").font(.caption).foregroundStyle(.secondary).padding(.horizontal,18)
            ScrollView(.horizontal) {
                HStack(spacing:12) {
                    ForEach(Stage.allCases) { stage in
                        column(stage,items.filter { $0.block.stage == stage })
                            .containerRelativeFrame(.horizontal) { width,_ in min(308,width*0.81) }
                    }
                }.scrollTargetLayout()
            }.contentMargins(.horizontal,18,for:.scrollContent).scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden)
        }.padding(.top,12)
    }
    func column(_ stage: Stage,_ items: [Item]) -> some View {
        VStack(spacing:14) {
            HStack {
                Label(stage.rawValue,systemImage:stage.symbol).font(.headline).foregroundStyle(stage.color)
                Spacer()
                Text("\(items.count)").font(.subheadline.monospacedDigit().bold()).contentTransition(.numericText())
            }.padding(.horizontal,6)
            ScrollView {
                LazyVStack(spacing:12) {
                    ForEach(items) { item in
                        TaskCard(item:item).draggable(item.id.uuidString)
                    }
                    if items.isEmpty {
                        Text("暂无任务").font(.subheadline).foregroundStyle(.secondary).padding(.vertical,40).frame(maxWidth:.infinity)
                            .background(RoundedRectangle(cornerRadius:16).stroke(.secondary.opacity(0.3),style:StrokeStyle(lineWidth:1,dash:[6,5])))
                    }
                }
            }.scrollIndicators(.hidden)
        }.padding(12).background(stage.color.opacity(hover == stage ? 0.2 : 0.065),in:RoundedRectangle(cornerRadius:23))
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
    var body: some View {
        VStack(alignment:.leading,spacing:11) {
            HStack(alignment:.top,spacing:8) {
                Button { change(item.block.stage == .done ? .pending : .done) } label: {
                    Image(systemName:item.block.stage.symbol).font(.title3).foregroundStyle(item.block.stage.color)
                }.accessibilityLabel("切换完成状态")
                Button { library.open(item.page) } label: {
                    Text(item.block.text.isEmpty ? "无标题待办" : item.block.text).strikethrough(item.block.stage == .done).multilineTextAlignment(.leading).lineLimit(4)
                        .frame(maxWidth:.infinity,alignment:.leading).font(.body.weight(.medium))
                }.buttonStyle(Bounce())
                Menu {
                    ForEach(Stage.allCases) { stage in Button(stage.rawValue,systemImage:stage.symbol) { change(stage) } }
                    Button("打开原页面",systemImage:"arrow.up.right") { library.open(item.page) }
                } label: { Image(systemName:"ellipsis").padding(.vertical,7).padding(.horizontal,3) }.accessibilityLabel("更改状态")
            }
            HStack {
                Label(item.source,systemImage:"doc.text").lineLimit(1)
                Spacer()
                if let due = item.block.due {
                    Text(due,format:.dateTime.month().day()).foregroundStyle(due < Calendar.current.startOfDay(for:Date()) && item.block.stage != .done ? Color.red : .secondary)
                }
            }.font(.caption).foregroundStyle(.secondary)
        }.padding(15).background(Color.card,in:RoundedRectangle(cornerRadius:17))
            .sensoryFeedback(.selection,trigger:item.block.stage)
    }
    func change(_ stage: Stage) {
        withAnimation(reduce ? nil : .spring(duration:0.42)) { library.book.setStage(item.id,stage) }
    }
}
struct Agenda: View {
    @EnvironmentObject var library: Library
    @State private var day = Date()
    @State private var add = false
    var body: some View {
        let items = library.book.tasks.filter { item in item.block.due.map { Calendar.current.isDate($0,inSameDayAs:day) } == true }
        ScrollView {
            VStack(alignment:.leading,spacing:15) {
                HStack {
                    Text("日历").font(.largeTitle.bold())
                    Spacer()
                    Button("今天") { day = Date() }.buttonStyle(.bordered).buttonBorderShape(.capsule)
                }
                DatePicker("选择日期",selection:$day,displayedComponents:.date)
                    .datePickerStyle(.graphical).padding(8).background(Color.card,in:RoundedRectangle(cornerRadius:22))
                HStack {
                    Text(day,format:.dateTime.month(.wide).day()).font(.headline)
                    Text("· \(items.count) 项").foregroundStyle(.secondary)
                    Spacer()
                    Button("添加",systemImage:"plus.circle.fill") { add = true }
                }
                if items.isEmpty { ContentUnavailableView("这一天很空闲",systemImage:"sun.max",description:Text("给自己安排一件喜欢的事吧。")) }
                ForEach(items) { item in TaskCard(item:item) }
            }.padding(18).frame(maxWidth:680)
        }.sheet(isPresented:$add) { NewTask(date:day) }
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
