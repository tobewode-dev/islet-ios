import SwiftUI
import PhotosUI

// A cloth spine, inset rule and fore-edge keep the artwork separate from text.
struct BindingArt: View {
    let volume: Manuscript
    var animated = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var entered = false
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius:7).fill(Color(rgb:0xD4C6AB)).offset(x:2,y:3)
            RoundedRectangle(cornerRadius:7).fill(Color(rgb:0xFFF8E7)).offset(x:1,y:1.5)
            Island(index:volume.cover,moving:animated)
                .overlay {
                    if let data = volume.image,let photo = UIImage(data:data) {
                        ZStack {
                            Color.navy
                            Image(uiImage:photo).resizable().scaledToFit().padding(.leading,10).padding(.trailing,4)
                        }
                    }
                }
                .overlay {
                    HStack(spacing:0) {
                        Rectangle().fill(.black.opacity(0.27)).frame(width:5)
                        Rectangle().fill(.white.opacity(0.28)).frame(width:1)
                        Rectangle().fill(.black.opacity(0.25)).frame(width:2)
                        Spacer()
                    }
                }
                .overlay {
                    if volume.image == nil {
                        RoundedRectangle(cornerRadius:3).stroke(Color.white.opacity(0.5),lineWidth:0.7).padding(7).padding(.leading,4)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius:6))
        }
        .aspectRatio(0.75,contentMode:.fit)
        .shadow(color:.black.opacity(0.20),radius:7,x:2,y:5)
        .rotation3DEffect(.degrees(entered || !animated || reduce ? 0 : -48),axis:(x:0,y:1,z:0),anchor:.leading)
        .onAppear { withAnimation(reduce ? nil : .spring(duration:0.65,bounce:0.14)) { entered = true } }
        .accessibilityHidden(true)
    }
}

struct GoalStrip: View {
    let words: Int
    let goal: Int
    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            HStack(alignment:.firstTextBaseline,spacing:5) {
                Text("\(words)").font(.system(.subheadline,design:.rounded,weight:.bold))
                    .monospacedDigit().foregroundStyle(Color.ink).contentTransition(.numericText())
                Text(goal > 0 ? "/ \(goal) 字" : "字").font(.caption).foregroundStyle(Color.dim)
                Spacer(minLength:0)
                if goal > 0 && words >= goal {
                    Image(systemName:"checkmark.seal.fill").foregroundStyle(Color.ember).accessibilityLabel("已达标")
                }
            }
            if goal > 0 { Meter(count:min(goal,words),total:goal) }
        }
    }
}

struct WritingDesk: View {
    @EnvironmentObject private var library: Library
    @Environment(\.dynamicTypeSize) private var size
    @Binding var panel: Panel?
    var showAll: () -> Void
    @AppStorage("lastVolume") private var last = ""
    private var recent: Manuscript? {
        library.book.volumes.first { $0.id.uuidString == last } ?? library.book.volumes.first
    }
    var body: some View {
        if let m = recent {
            let pages = library.book.chapters(in:m)
            let active = m.current(in:pages)
            VStack(spacing:10) {
                HStack {
                    Text("书桌").font(.title3.bold()).foregroundStyle(Color.ink)
                    Spacer()
                    Button("全部文集",systemImage:"chevron.right",action:showAll)
                        .labelStyle(.titleOnly).font(.subheadline.weight(.medium))
                }
                VStack(spacing:0) {
                    Button { library.open(m.id) } label: {
                        HStack(spacing:19) {
                            if !size.isAccessibilitySize {
                                BindingArt(volume:m,animated:true).frame(width:75,height:100).rotationEffect(.degrees(-4))
                            }
                            VStack(alignment:.leading,spacing:10) {
                                Text(m.name).font(.printTitle(21).bold()).lineLimit(2).foregroundStyle(Color.ink)
                                Text("\(pages.count) 篇  ·  \(pages.filter { $0.finished == true }.count) 篇定稿")
                                    .font(.caption).foregroundStyle(Color.dim)
                                GoalStrip(words:pages.reduce(0) { $0 + $1.words },goal:m.goal)
                            }
                        }.padding(18).contentShape(Rectangle())
                    }.buttonStyle(Bounce()).multilineTextAlignment(.leading)
                    if let active {
                        Divider().padding(.horizontal,16)
                        Button { library.openChapter(active.id,in:m.id) } label: {
                            HStack(spacing:8) {
                                Image(systemName:"pencil.line").foregroundStyle(Color.ember)
                                Text("接着写").foregroundStyle(Color.dim)
                                Text(active.name).lineLimit(1).foregroundStyle(Color.ink)
                                Spacer(minLength:0)
                                Image(systemName:"arrow.up.right")
                            }.font(.subheadline).frame(minHeight:44).padding(.horizontal,18).padding(.bottom,4)
                        }.buttonStyle(Bounce())
                    }
                }.folio()
            }
            .padding(.top,2)
        } else {
            Button { panel = .volume } label: {
                HStack(spacing:16) {
                    if !size.isAccessibilitySize {
                        BindingArt(volume:Manuscript(cover:3),animated:true)
                            .frame(width:51,height:68).rotationEffect(.degrees(-7))
                    }
                    VStack(alignment:.leading,spacing:6) {
                        Text("把故事编成一本书").font(.printTitle(19).bold()).foregroundStyle(Color.ink)
                        Text("新建文集，或从回忆录模板起笔").font(.caption).foregroundStyle(Color.dim)
                    }.fixedSize(horizontal:false,vertical:true)
                    Spacer(minLength:0)
                    Image(systemName:"plus").font(.headline).foregroundStyle(Color.ember)
                }.multilineTextAlignment(.leading).padding(17).folio(19)
            }.buttonStyle(Bounce())
        }
    }
}

struct VolumeShelf: View {
    @EnvironmentObject private var library: Library
    @State private var new = false
    var body: some View {
        LazyVStack(alignment:.leading,spacing:17) {
            Button { new = true } label: {
                HStack {
                    Label("新建文集",systemImage:"plus.circle.fill")
                    Spacer()
                    Text("\(library.book.volumes.count) 本").foregroundStyle(Color.dim)
                }.font(.subheadline.weight(.semibold)).padding(16).background(Color.wash,in:RoundedRectangle(cornerRadius:16))
            }.buttonStyle(Bounce())
            if library.book.volumes.isEmpty {
                ContentUnavailableView("第一本文集",systemImage:"books.vertical",description:Text("把已有页面编排成章节，或从空白新书开始写。"))
            }
            ForEach(library.book.volumes) { m in
                let pages = library.book.chapters(in:m)
                Button { library.open(m.id) } label: {
                    HStack(spacing:21) {
                        BindingArt(volume:m).frame(width:84,height:112)
                        VStack(alignment:.leading,spacing:10) {
                            Text(m.name).font(.printTitle(21)).foregroundStyle(Color.ink).fixedSize(horizontal:false,vertical:true)
                            Text("\(pages.count) 篇  ·  \(pages.filter { $0.finished == true }.count) 篇定稿").foregroundStyle(Color.dim).font(.caption)
                            GoalStrip(words:pages.reduce(0) { $0 + $1.words },goal:m.goal)
                        }
                    }.padding(17).folio(18)
                }.buttonStyle(Bounce()).multilineTextAlignment(.leading)
            }
        }.sheet(isPresented:$new) { VolumeSetup() }
    }
}

struct VolumeSetup: View {
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    @State private var volume: Manuscript
    @State private var plan: CollectionPlan = .empty
    @State private var goal: String
    @State private var photo: PhotosPickerItem?
    @State private var loading = false
    @State private var failed = false
    private let creating: Bool
    init(editing: Manuscript? = nil, page: UUID? = nil) {
        let initial = editing ?? Manuscript(order:page.map { [$0] } ?? [])
        _volume = State(initialValue:initial)
        _goal = State(initialValue:String(initial.goal))
        creating = editing == nil
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    BindingArt(volume:volume,animated:true).frame(width:100,height:134).frame(maxWidth:.infinity).padding(.vertical,6)
                    fields
                    if creating { templates }
                    covers
                }.padding(20).frame(maxWidth:590)
            }.scrollDismissesKeyboard(.interactively).background(Color.paper)
                .navigationTitle(creating ? "新建文集" : "编辑文集").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement:.confirmationAction) {
                        Button(creating ? "创建" : "完成") {
                            var result = volume
                            result.goal = Int(goal) ?? 0
                            dismiss()
                            if creating { library.makeVolume(result,plan:plan) }
                            else { library.volumeBinding(result.id)?.wrappedValue = result }
                        }.disabled(loading || volume.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    }
                }
                .alert("未能读取封面",isPresented:$failed) { Button("知道了") {} }
        }
    }
    private var fields: some View {
        VStack(spacing:13) {
            TextField("文集名称",text:$volume.title,axis:.vertical).font(.title2.bold())
            Divider()
            TextField("写在前面的话（选填）",text:$volume.note,axis:.vertical)
            Divider()
            HStack {
                Text("目标字数").font(.subheadline)
                Spacer()
                TextField("不设目标",text:$goal).keyboardType(.numberPad).multilineTextAlignment(.trailing)
                    .onChange(of:goal) { _,value in
                        goal = String(value.filter { $0.isASCII && $0.isNumber }.prefix(7))
                    }
                Button { goal = "" } label: { Image(systemName:"xmark.circle.fill").foregroundStyle(Color.dim) }
                    .accessibilityLabel("清除目标")
            }
        }.padding(16).folio(16)
    }
    private var templates: some View {
        VStack(alignment:.leading,spacing:10) {
            Text("章节模板").font(.headline)
            TagWrap {
                ForEach(CollectionPlan.allCases) { option in
                    Button(option.rawValue) { plan = option }.buttonStyle(.borderedProminent)
                        .tint(option == plan ? Color.navy : Color.wash)
                        .foregroundStyle(option == plan ? Color.white : Color.ink).buttonBorderShape(.capsule)
                }
            }
            Text(plan == .empty ? "稍后可以添加已有页面或新建章节。" : "将新建这些页面 · " + plan.suggestions.joined(separator:"、"))
                .font(.footnote).foregroundStyle(Color.dim).fixedSize(horizontal:false,vertical:true)
        }
    }
    private var covers: some View {
        VStack(alignment:.leading,spacing:12) {
            Text("装帧").font(.headline)
            HStack(spacing:12) {
                ForEach(0..<4,id:\.self) { i in
                    Button {
                        volume.cover = i
                        volume.image = nil
                    } label: {
                        Island(index:i,moving:false).aspectRatio(0.78,contentMode:.fit)
                            .clipShape(RoundedRectangle(cornerRadius:9))
                            .overlay { if volume.cover == i && volume.image == nil {
                                Image(systemName:"checkmark.circle.fill").font(.title2).foregroundStyle(.white,Color.navy)
                            } }
                    }.accessibilityLabel(PrintArt.names[i])
                }
            }.disabled(loading)
            PhotosPicker(selection:$photo,matching:.images) {
                Label(loading ? "正在读取" : "从相册选择封面",systemImage:"photo")
            }.disabled(loading).onChange(of:photo) { _,item in
                guard let item else { return }
                loading = true
                Task { @MainActor in
                    defer { loading = false; photo = nil }
                    do { volume.image = try await imageData(item) }
                    catch { failed = true }
                }
            }
        }
    }
}
