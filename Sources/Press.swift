import SwiftUI
import UIKit
import CoreText
import PDFKit
import UniformTypeIdentifiers

private extension UTType {
    static var isletMarkdown: UTType { UTType(filenameExtension:"md") ?? .plainText }
}

private struct OutputFile: FileDocument {
    static var readableContentTypes: [UTType] { [.pdf,.isletMarkdown] }
    let data: Data
    init(_ data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents:data)
    }
}

private struct PreviewPaper: UIViewRepresentable {
    let data: Data
    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.backgroundColor = .clear
        view.document = PDFDocument(data:data)
        view.autoScales = true
        return view
    }
    func updateUIView(_ uiView: PDFView,context: Context) {}
}

struct PublishSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var library: Library
    var volume: Manuscript? = nil
    let pages: [Page]
    @State private var format = 0
    @State private var output: OutputFile?
    @State private var exporting = false
    @State private var failure: String?
    private var title: String { volume?.name ?? pages.first?.name ?? "文稿" }
    private var fileName: String {
        let clean = title.components(separatedBy:CharacterSet(charactersIn:"/:\n\r")).joined(separator:"-")
        return String(clean.prefix(48)) + (format == 0 ? ".pdf" : ".md")
    }
    var body: some View {
        NavigationStack {
            VStack(spacing:12) {
                Picker("格式",selection:$format) {
                    Text("PDF").tag(0)
                    Text("Markdown").tag(1)
                }.pickerStyle(.segmented).padding(.horizontal)
                Text(format == 0 ? "可缩放预览 · 含正文图片和页码" : "保留块结构与图片说明，不含图片文件")
                    .font(.footnote).foregroundStyle(Color.dim).padding(.horizontal)
                preview.frame(maxWidth:.infinity,maxHeight:.infinity)
            }.padding(.top,8).background(Color.wash)
                .navigationTitle("导出预览").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) { Button("关闭") { dismiss() } }
                    ToolbarItem(placement:.confirmationAction) {
                        Button("存储到文件") { exporting = true }.disabled(output == nil)
                    }
                }
                .task(id:format) { await render() }
                .fileExporter(isPresented:$exporting,document:output,contentType:format == 0 ? .pdf : .isletMarkdown,defaultFilename:fileName) { result in
                    if case .failure(let error) = result { failure = error.localizedDescription }
                }
                .alert("导出失败",isPresented:Binding(get:{ failure != nil },set:{ if !$0 { failure = nil } })) {
                    Button("关闭") {}
                } message: { Text(failure ?? "") }
        }
    }
    @ViewBuilder private var preview: some View {
        if let output {
            if format == 0 { PreviewPaper(data:output.data) }
            else {
                ScrollView {
                    Text(verbatim:String(decoding:output.data,as:UTF8.self))
                        .font(.system(.footnote,design:.monospaced)).textSelection(.enabled)
                        .frame(maxWidth:.infinity,alignment:.leading).padding(18)
                }.background(Color.card).clipShape(RoundedRectangle(cornerRadius:12)).padding(.horizontal)
            }
        } else { ProgressView("正在排版") }
    }
    @MainActor private func render() async {
        output = nil
        let book = library.book
        let volume = self.volume
        let pages = self.pages
        if format == 1 {
            let value = volume.map { book.manuscriptMarkdown($0) } ?? pages.first?.markdown(in:book.live) ?? ""
            output = OutputFile(Data(value.utf8))
            return
        }
        let plates = PrintArt.plates
        let data = await Task.detached(priority:.userInitiated) {
            PaperRenderer().make(volume:volume,pages:pages,all:book.live,plates:plates)
        }.value
        guard !Task.isCancelled else { return }
        guard let preview = PDFDocument(data:data), preview.pageCount > 0 else {
            failure = "无法预览文稿，请重试。"
            return
        }
        output = OutputFile(data)
    }
}

// Each render owns its pagination state. Only the selected chapters enter the PDF.
private final class PaperRenderer {
    private let page = CGRect(x:0,y:0,width:595,height:842)
    private let margin: CGFloat = 55
    private let bottom: CGFloat = 772
    private var width: CGFloat { page.width - margin * 2 }
    private let ink = UIColor(red:0.10,green:0.17,blue:0.21,alpha:1)
    private let warm = UIColor(red:0.65,green:0.25,blue:0.12,alpha:1)
    private var y: CGFloat = 0
    private var number = 0

    func make(volume: Manuscript?,pages: [Page],all: [Page],plates: [UIImage]) -> Data {
        let names = Dictionary(uniqueKeysWithValues:all.map { ($0.id,$0.name) })
        return UIGraphicsPDFRenderer(bounds:page).pdfData { context in
            if let m = volume {
                begin(context)
                if let cover = m.image.flatMap({ UIImage(data:$0) }) ?? (plates.indices.contains(m.cover) ? plates[m.cover] : nil) {
                    draw(cover,limit:390,context:context)
                }
                text("文 集    /    \(pages.count) 篇",size:13,color:warm,context:context)
                text(m.name,size:32,bold:true,context:context)
                text(m.note,size:16,context:context)
            }
            for (offset,p) in pages.enumerated() {
                begin(context)
                if volume != nil {
                    text("第 \(offset + 1) 章",size:13,color:warm,context:context)
                } else if p.hideCover != true,
                          let image = p.coverImage.flatMap({ UIImage(data:$0) }) ?? (plates.indices.contains(p.cover) ? plates[p.cover] : nil) {
                    draw(image,limit:265,context:context)
                }
                text(p.name,size:27,bold:true,context:context)
                for b in p.blocks {
                    switch b.kind {
                    case .line:
                        if y + 30 > bottom { begin(context) }
                        ink.withAlphaComponent(0.25).setFill()
                        context.cgContext.fill(CGRect(x:margin,y:y+5,width:width,height:0.8))
                        y += 24
                    case .heading:
                        if y + 80 > bottom { begin(context) }
                        y += 8
                        text(b.text,size:20,bold:true,context:context)
                    case .photo:
                        autoreleasepool {
                            if let data = b.image,let photo = UIImage(data:data) {
                                draw(photo,limit:520,context:context)
                            } else { text("[图片不可用]",size:13,context:context) }
                        }
                        text(b.text,size:12,context:context)
                    case .quote,.highlight: text((b.kind == .quote ? "“" : "◇  ") + b.text + (b.kind == .quote ? "”" : ""),size:16,color:warm,context:context)
                    case .todo:
                        let due = b.due.map { " · " + $0.formatted(date:.abbreviated,time:.omitted) } ?? ""
                        text("【\(b.stage.rawValue)】" + b.text + due,size:15,context:context)
                    case .link: text("↗ " + (b.target.flatMap { names[$0] } ?? "链接失效"),size:15,color:warm,context:context)
                    case .bullet: text("•  " + b.text,size:16,context:context)
                    case .code: text(b.text,size:13,mono:true,context:context)
                    case .text: text(b.text,size:16,context:context)
                    }
                }
            }
        }
    }
    private func begin(_ context: UIGraphicsPDFRendererContext) {
        context.beginPage()
        number += 1
        y = 60
        let footer: [NSAttributedString.Key:Any] = [.font:UIFont.systemFont(ofSize:10),.foregroundColor:ink.withAlphaComponent(0.6)]
        ("屿笺    /    \(number)" as NSString).draw(at:CGPoint(x:margin,y:798),withAttributes:footer)
    }
    private func draw(_ image: UIImage, limit: CGFloat, context: UIGraphicsPDFRendererContext) {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return }
        let scale = min(width/size.width,limit/size.height)
        let h = size.height * scale
        if y + h > bottom { begin(context) }
        image.draw(in:CGRect(x:(page.width-size.width*scale)/2,y:y,width:size.width*scale,height:h))
        y += h + 20
    }
    private func text(_ string: String,size: CGFloat,bold: Bool = false,mono: Bool = false,
                      color: UIColor? = nil,context: UIGraphicsPDFRendererContext) {
        guard !string.isEmpty else { return }
        let style = NSMutableParagraphStyle()
        style.lineSpacing = size * 0.42
        style.lineBreakMode = .byCharWrapping
        let font = mono ? UIFont.monospacedSystemFont(ofSize:size,weight:.regular) :
            (UIFont(name:bold ? "SongtiSC-Bold" : "SongtiSC-Regular",size:size) ?? UIFont.systemFont(ofSize:size,weight:bold ? .bold : .regular))
        let value = NSAttributedString(string:string,attributes:[.font:font,.paragraphStyle:style,.foregroundColor:color ?? ink])
        let setter = CTFramesetterCreateWithAttributedString(value as CFAttributedString)
        var start = 0
        while start < value.length {
            if y + size * 2 > bottom { begin(context) }
            let available = bottom - y
            let path = CGPath(rect:CGRect(x:0,y:0,width:width,height:available),transform:nil)
            let frame = CTFramesetterCreateFrame(setter,CFRange(location:start,length:0),path,nil)
            let visible = CTFrameGetVisibleStringRange(frame)
            guard visible.length > 0 else {
                if y > 60 { begin(context); continue }
                return
            }
            let cg = context.cgContext
            cg.saveGState()
            cg.textMatrix = .identity
            cg.translateBy(x:margin,y:bottom)
            cg.scaleBy(x:1,y:-1)
            CTFrameDraw(frame,cg)
            cg.restoreGState()
            start += visible.length
            if start < value.length { begin(context) }
            else {
                let used = CTFramesetterSuggestFrameSizeWithConstraints(setter,visible,nil,
                    CGSize(width:width,height:CGFloat.greatestFiniteMagnitude),nil)
                y += ceil(used.height) + 13
            }
        }
    }
}
