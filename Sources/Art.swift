import SwiftUI

extension Color {
    init(rgb: Int) {
        self.init(red:Double((rgb>>16)&255)/255,green:Double((rgb>>8)&255)/255,blue:Double(rgb&255)/255)
    }
    static let paper = Color(uiColor:UIColor { $0.userInterfaceStyle == .dark ? UIColor(red:0.075,green:0.083,blue:0.1,alpha:1) : UIColor(red:0.971,green:0.969,blue:0.955,alpha:1) })
    static let card = Color(uiColor:UIColor { $0.userInterfaceStyle == .dark ? UIColor(red:0.125,green:0.135,blue:0.15,alpha:1) : .white })
}
struct Palette {
    let sky, mist, sun, far, near, sea, ink: Color
    init(_ values: [Int]) {
        let c = values.map { Color(rgb:$0) }
        (sky,mist,sun,far,near,sea,ink) = (c[0],c[1],c[2],c[3],c[4],c[5],c[6])
    }
    static let all = [
        Palette([0x9BD7D5,0xEAF3D6,0xFFEDB4,0x75B3A9,0x185956,0x4E9A99,0x24877D]),
        Palette([0xF9AB92,0xFFE7BD,0xFFF5CC,0xE58971,0x893D52,0xCD7274,0xD65B47]),
        Palette([0x9DABE4,0xF9D8DD,0xFFF3DF,0x958BC8,0x3C406E,0x666DA8,0x7460CA]),
        Palette([0xBAD6AA,0xF9EFBA,0xFFFCDF,0x85AB77,0x305949,0x61997D,0x5D8847])
    ]
    static func at(_ index: Int) -> Palette { all.indices.contains(index) ? all[index] : all[0] }
}
struct Island: View {
    let index: Int
    var moving = true
    @Environment(\.accessibilityReduceMotion) var reduce
    @Environment(\.scenePhase) var phase
    var body: some View {
        TimelineView(.animation(minimumInterval:1.0/30,paused:reduce || !moving || phase != .active)) { time in
            let t = moving && !reduce ? time.date.timeIntervalSinceReferenceDate : 0
            Canvas { context,size in
                draw(&context,size,t)
            }
        }.accessibilityHidden(true)
    }
    private func draw(_ g: inout GraphicsContext,_ size: CGSize,_ t: Double) {
        let p = Palette.at(index)
        let w = size.width, h = size.height
        func xy(_ x: CGFloat,_ y: CGFloat) -> CGPoint { CGPoint(x:w*x,y:h*y) }
        let rect = CGRect(origin:.zero,size:size)
        g.fill(Path(rect),with:.linearGradient(Gradient(colors:[p.sky,p.mist]),startPoint:.zero,endPoint:xy(0,0.72)))
        let sun = xy(0.73,0.35)
        for radius: CGFloat in [0.28,0.215,0.155] {
            let r = radius*h
            g.fill(Path(ellipseIn:CGRect(x:sun.x-r,y:sun.y-r,width:2*r,height:2*r)),with:.color(p.sun.opacity(radius < 0.16 ? 1 : 0.21)))
        }
        for i in 0..<3 {
            var cloud = Path()
            let x = 0.16 + CGFloat(i)*0.33 + CGFloat(sin(t*0.14+Double(i)))*0.04
            let y = 0.16 + CGFloat(i%2)*0.16
            cloud.move(to:xy(x-0.09,y))
            cloud.addQuadCurve(to:xy(x+0.083,y),control:xy(x,y-0.044))
            g.fill(cloud,with:.color(.white.opacity(0.72)))
        }
        var ridge = Path()
        ridge.move(to:xy(0,0.42))
        ridge.addCurve(to:xy(0.65,0.63),control1:xy(0.36,0.22),control2:xy(0.25,0.73))
        ridge.addCurve(to:xy(1,0.38),control1:xy(0.9,0.52),control2:xy(0.89,0.31))
        ridge.addLine(to:xy(1,1)); ridge.addLine(to:xy(0,1)); ridge.closeSubpath()
        g.fill(ridge,with:.color(p.far.opacity(0.8)))
        g.fill(Path(CGRect(x:0,y:h*0.62,width:w,height:h*0.38)),with:.linearGradient(Gradient(colors:[p.sea.opacity(0.5),p.sea]),startPoint:xy(0,0.62),endPoint:xy(0,1)))
        for i in 0..<16 {
            let x = CGFloat((i*37)%97)/100 + CGFloat(sin(t*0.75+Double(i)))*0.028
            let y = 0.65 + CGFloat(i%7)*0.048
            var line = Path()
            line.move(to:xy(x,y)); line.addLine(to:xy(x+0.07,y))
            g.stroke(line,with:.color(p.sun.opacity(0.55)),lineWidth:1.4)
        }
        var hill = Path()
        hill.move(to:xy(0,0.53)); hill.addQuadCurve(to:xy(0.54,1),control:xy(0.28,0.48))
        hill.addLine(to:xy(0,1)); hill.closeSubpath()
        g.fill(hill,with:.color(p.near))
        var shore = Path()
        shore.move(to:xy(0.77,1)); shore.addQuadCurve(to:xy(1,0.71),control:xy(0.9,0.79))
        shore.addLine(to:xy(1,1)); shore.closeSubpath()
        g.fill(shore,with:.color(p.near))
        let boatX = 0.66 + CGFloat(sin(t*0.24))*0.052
        let boatY = 0.78 + CGFloat(sin(t*1.8))*0.008
        let mast = xy(boatX,boatY)
        var sail = Path()
        sail.move(to:mast); sail.addLine(to:CGPoint(x:mast.x,y:mast.y-h*0.19))
        sail.addLine(to:CGPoint(x:mast.x-h*0.10,y:mast.y)); sail.closeSubpath()
        g.fill(sail,with:.color(.white))
        var jib = Path()
        jib.move(to:xy(boatX+0.007,boatY)); jib.addLine(to:xy(boatX+0.007,boatY-0.145))
        jib.addLine(to:CGPoint(x:mast.x+h*0.088,y:mast.y)); jib.closeSubpath()
        g.fill(jib,with:.color(p.sun))
        var hull = Path()
        hull.move(to:CGPoint(x:mast.x-h*0.12,y:mast.y+2))
        hull.addQuadCurve(to:CGPoint(x:mast.x+h*0.105,y:mast.y+2),control:CGPoint(x:mast.x,y:mast.y+h*0.10))
        g.fill(hull,with:.color(p.near))
        for i in 0..<3 {
            let x = 0.44 + CGFloat(i)*0.062 + CGFloat(sin(t*0.21))*0.042
            let y = 0.33 - CGFloat(i%2)*0.083
            let flap = CGFloat(sin(t*2.4+Double(i)))*0.016
            var gull = Path()
            gull.move(to:xy(x-0.02,y-0.021+flap))
            gull.addQuadCurve(to:xy(x,y),control:xy(x-0.006,y-0.03))
            gull.addQuadCurve(to:xy(x+0.02,y-0.021+flap),control:xy(x+0.006,y-0.03))
            g.stroke(gull,with:.color(p.near),style:StrokeStyle(lineWidth:1.5,lineCap:.round))
        }
    }
}
struct Bounce: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) var reduce
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed && !reduce ? 0.955 : 1)
            .opacity(configuration.isPressed ? 0.78 : 1)
            .animation(.spring(duration:0.26,bounce:0.35),value:configuration.isPressed)
    }
}
struct ProgressDial: View {
    var done: Int
    var total: Int
    @Environment(\.accessibilityReduceMotion) var reduce
    var body: some View {
        ZStack {
            Circle().stroke(.secondary.opacity(0.14),lineWidth:6)
            Circle().trim(from:0,to:CGFloat(done)/CGFloat(max(1,total))).stroke(.tint,style:StrokeStyle(lineWidth:6,lineCap:.round)).rotationEffect(.degrees(-90))
            Text("\(done)/\(total)").font(.system(.caption,design:.rounded,weight:.bold)).contentTransition(.numericText())
        }.frame(width:48,height:48).animation(reduce ? nil : .spring(duration:0.55),value:done)
    }
}
