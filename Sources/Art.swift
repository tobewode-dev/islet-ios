import SwiftUI

extension Color {
    init(rgb: Int) {
        self.init(red:Double((rgb>>16)&255)/255,green:Double((rgb>>8)&255)/255,blue:Double(rgb&255)/255)
    }
    static func adaptive(_ light: Int,_ dark: Int) -> Color {
        Color(uiColor:UIColor { t in
            let n = t.userInterfaceStyle == .dark ? dark : light
            return UIColor(red:CGFloat((n>>16)&255)/255,green:CGFloat((n>>8)&255)/255,blue:CGFloat(n&255)/255,alpha:1)
        })
    }
    static let paper = adaptive(0xF9F8F4,0x12181E)
    static let ink = adaptive(0x192F40,0xECE9E0)
    static let dim = adaptive(0x66737B,0xA3B1BA)
    static let card = adaptive(0xFFFEFB,0x1C252D)
    static let wash = adaptive(0xEFEEE8,0x263039)
    static let ember = adaptive(0xC34F27,0xFFA171)
    static let line = adaptive(0xE6E4DE,0x34414B)
    static let navy = Color(rgb:0x16374D)
}
struct Palette {
    let ink: Color
    static let all = [
        Palette(ink:.adaptive(0x1F576E,0x8DC7DD)),
        Palette(ink:.ember),
        Palette(ink:.adaptive(0x555DA0,0xB1B9FF)),
        Palette(ink:.adaptive(0x446F57,0x93D2A5))
    ]
    static func at(_ i:Int) -> Palette { all.indices.contains(i) ? all[i] : all[0] }
}
extension Font {
    static func printTitle(_ size: CGFloat) -> Font { .custom("SongtiSC-Bold",size:size,relativeTo:.title2) }
}
extension View {
    func folio(_ radius: CGFloat = 20) -> some View {
        background(Color.card,in:RoundedRectangle(cornerRadius:radius,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:radius,style:.continuous).stroke(Color.line.opacity(0.86),lineWidth:0.7))
            .shadow(color:.black.opacity(0.026),radius:6,x:0,y:3)
    }
    func sectionLabel() -> some View {
        font(.system(size:11,weight:.semibold,design:.rounded)).tracking(1.6).foregroundStyle(Color.dim)
    }
}
enum PrintArt {
    static let names = ["海岸","花田","月湖","山野"]
    static let plates: [UIImage] = {
        guard let sheet = UIImage(named:"Landscapes")?.cgImage else { return [] }
        let w = sheet.width/2, h = sheet.height/2
        return (0..<4).compactMap { i in
            let frame = CGRect(x:i%2*w+3,y:i/2*h+3,width:w-6,height:h-6)
            return sheet.cropping(to:frame).map { UIImage(cgImage:$0) }
        }
    }()
}
struct Island: View {
    var index: Int
    var moving = true
    var custom: Data? = nil
    @State private var drift = false
    @Environment(\.accessibilityReduceMotion) var reduce
    var body: some View {
        GeometryReader { proxy in
            if let data = custom, let photo = UIImage(data:data) {
                // Keep the whole illustration (including any baked-in lettering) visible.
                ZStack {
                    Color.navy
                    Image(uiImage:photo).resizable().scaledToFill()
                        .frame(width:proxy.size.width,height:proxy.size.height).clipped().blur(radius:18).opacity(0.48)
                    Image(uiImage:photo).resizable().scaledToFit()
                        .frame(width:proxy.size.width,height:proxy.size.height)
                }
            } else if PrintArt.plates.indices.contains(index) {
                let photo = PrintArt.plates[index]
                Image(uiImage:photo).resizable().scaledToFill()
                    .frame(width:proxy.size.width,height:proxy.size.height,alignment:.center)
                    .scaleEffect(moving && !reduce && drift ? 1.065 : 1.001,anchor:.trailing)
                    .animation(moving && !reduce ? .easeInOut(duration:12).repeatForever(autoreverses:true) : nil,value:drift)
                    .onAppear { if moving && !reduce { drift = true } }
            } else { Color.navy }
        }.clipped().accessibilityHidden(true)
    }
}
struct Cover: View {
    let page: Page
    var animated = false
    var body: some View { Island(index:page.cover,moving:animated,custom:page.coverImage) }
}
struct Seal: View {
    var symbol: String
    var size: CGFloat = 40
    var body: some View {
        Image(systemName:symbol).font(.system(size:17,weight:.medium)).foregroundStyle(Color.ink)
            .frame(width:size,height:size).background(Color.card,in:Circle())
            .overlay(Circle().stroke(Color.line,lineWidth:0.8)).frame(minWidth:44,minHeight:44)
    }
}
struct Bounce: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) var reduce
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed && !reduce ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.76 : 1)
            .animation(.spring(duration:0.26,bounce:0.3),value:configuration.isPressed)
    }
}
struct Tick: View {
    var stage: Stage
    var toggle: () -> Void
    var body: some View {
        Button(action:toggle) {
            ZStack {
                RoundedRectangle(cornerRadius:7).stroke(stage == .pending ? Color.dim.opacity(0.55) : stage.color,lineWidth:1.5)
                if stage == .done {
                    RoundedRectangle(cornerRadius:7).fill(stage.color)
                    Image(systemName:"checkmark").font(.system(size:12,weight:.bold)).foregroundStyle(Color.card)
                } else if stage == .doing { Circle().fill(stage.color).padding(6) }
            }.frame(width:21,height:21).frame(width:40,height:44).contentShape(Rectangle())
        }.buttonStyle(Bounce()).accessibilityLabel(stage == .done ? "标为未完成" : "标为完成")
            .sensoryFeedback(.success,trigger:stage) { _,new in new == .done }
    }
}
struct Meter: View {
    let count: Int
    let total: Int
    @Environment(\.accessibilityReduceMotion) var reduce
    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment:.leading) {
                Capsule().fill(Color.line)
                Capsule().fill(Color.ember).frame(width:proxy.size.width * CGFloat(count)/CGFloat(max(total,1)))
            }
        }.frame(height:4).animation(reduce ? nil : .spring(duration:0.46),value:count)
    }
}
struct TagWrap: Layout {
    func arrange(_ views: Subviews,_ width: CGFloat) -> ([CGPoint],CGFloat) {
        var x:CGFloat = 0, y:CGFloat = 0, row:CGFloat = 0
        var points:[CGPoint] = []
        for v in views {
            let size = v.sizeThatFits(ProposedViewSize(width:width,height:nil))
            if x > 0 && x + size.width > width { x = 0; y += row + 7; row = 0 }
            points.append(CGPoint(x:x,y:y))
            x += size.width + 7
            row = max(row,size.height)
        }
        return (points,y+row)
    }
    func sizeThatFits(proposal: ProposedViewSize,subviews: Subviews,cache: inout ()) -> CGSize {
        let w = proposal.width ?? 340
        return CGSize(width:w,height:arrange(subviews,w).1)
    }
    func placeSubviews(in bounds:CGRect,proposal:ProposedViewSize,subviews:Subviews,cache: inout ()) {
        let positions = arrange(subviews,bounds.width).0
        for (i,v) in subviews.enumerated() {
            let p = positions[i]
            v.place(at:CGPoint(x:bounds.minX+p.x,y:bounds.minY+p.y),proposal:ProposedViewSize(width:bounds.width,height:nil))
        }
    }
}
