import Foundation
var book = Book.demo
let root = book.pages[0].id
let child = book.pages.first(where:{ $0.parent == root })!.id
let item = book.tasks.first(where:{ $0.block.stage == .doing })!
book.setStage(item.id,.done)
precondition(book.pages.flatMap(\.blocks).first(where:{ $0.id == item.id })?.stage == .done)
precondition(book.pages[0].markdown(in:book.live).contains("- [x] 整理日落拍摄清单"))
precondition(book.pages[0].matches("海边") && book.pages[0].matches("确认民宿"))
let encoded = try JSONEncoder().encode(book)
let restored = try JSONDecoder().decode(Book.self,from:encoded).validated()
precondition(restored == book)
book.trash(root)
precondition(!book.live.contains { $0.id == child })
precondition(!book.tasks.contains { $0.page == root || $0.page == child })
book.restore(root)
precondition(book.live.count == restored.live.count)
book.trash(root)
book.restore(child)
precondition(book.live.first(where:{ $0.id == child })?.parent == nil)
var cycle = Book.demo
cycle.pages[0].parent = cycle.pages.last!.id
precondition((try? cycle.validated()) == nil)
var duplicate = Book.demo
duplicate.pages.append(duplicate.pages[0])
precondition((try? duplicate.validated()) == nil)
let templates = Book(pages:Blueprint.allCases.map(\.page))
_ = try templates.validated()
print("Passed Islet model checks")
let legacy = try JSONSerialization.jsonObject(with:encoded) as! [String:Any]
let oldPage = (legacy["pages"] as! [[String:Any]])[0]
precondition(oldPage["journalDay"] == nil && oldPage["coverImage"] == nil)
precondition(restored.pages[0].hideCover == nil)
let date = Date()
var journal = Blueprint.day.page
journal.journalDay = date
journal.coverImage = Data([1,2,3])
var calendarBook = Book(pages:[journal])
precondition(calendarBook.journal(on:date)?.id == journal.id)
var task = calendarBook.due(on:date)[0].block
task.due = Calendar.current.date(byAdding:.day,value:-1,to:date)
calendarBook.revise(task)
precondition(calendarBook.overdue(asOf:date).count == 1 && calendarBook.due(on:date).isEmpty)
calendarBook.setStage(task.id,.done)
precondition(calendarBook.overdue(asOf:date).isEmpty)
let persisted = try JSONDecoder().decode(Book.self,from:JSONEncoder().encode(calendarBook)).validated()
precondition(persisted == calendarBook)
print("Passed notebook, calendar and rescheduling checks")

precondition(restored.manuscripts == nil && restored.volumes.isEmpty && restored.pages[0].drafts == nil)
var writing = Book(pages:[])
writing.create(Manuscript(title:"第一本",note:"序",goal:5000),plan:.memoir)
let order = writing.volumes[0].order
precondition(order.count == 5 && writing.chapters(in:writing.volumes[0]).map(\.id) == order)
writing.pages[2].updated = .distantFuture
writing.volumes[0].include(order[0])
writing.volumes[0].lastChapter = order[1]
writing.trash(order[1])
let afterTrash = writing.chapters(in:writing.volumes[0])
precondition(afterTrash.count == 4 && writing.volumes[0].current(in:afterTrash)?.id == order[0])
writing.volumes[0].reorder(afterTrash.reversed().map(\.id))
writing.restore(order[1])
precondition(writing.volumes[0].order == [order[4],order[1],order[3],order[2],order[0]])
let output = writing.manuscriptMarkdown(writing.volumes[0])
precondition(output.hasPrefix("# 第一本\n\n序\n\n---\n\n# 写给未来的我"))
writing.trash(order[1])
writing.eraseTrashed(order[1])
precondition(writing.volumes[0].lastChapter == nil && !writing.volumes[0].order.contains(order[1]))
var invalid = writing
invalid.volumes[0].order.append(order[1])
precondition((try? invalid.validated()) == nil)
invalid = writing
invalid.volumes[0].order.append(order[0])
precondition((try? invalid.validated()) == nil)
var sample = Page.importing("# 海风\r\n## 开篇\n海风，海风🌊\n- [x] 订票\n- [ ] 返程\n> 引语\n\n~~~\n# code\n  - [x] raw\n~~~\n---",name:"fallback")
precondition(sample.title == "海风" && sample.blocks.map(\.kind) == [.heading,.text,.todo,.todo,.quote,.code,.line])
precondition(sample.tasks.map(\.stage) == [.done,.pending])
precondition(sample.blocks[5].text == "# code\n  - [x] raw")
var photo = Block(.photo,"海风")
photo.image = Data([7,8,9])
sample.blocks.append(photo)
precondition(sample.replaceText("",with:"test") == 0 && sample.versions.isEmpty)
let firstText = sample.blocks[1].id
precondition(sample.replaceText("海风",with:"晚风",in:firstText) == 2)
precondition(sample.title == "海风" && sample.blocks[1].text == "晚风，晚风🌊" && sample.blocks.last?.text == "海风")
let before = sample.versions[0]
precondition(before.blocks.last?.image == nil && before.copy(using:sample).blocks.last?.image == photo.image)
precondition(sample.replaceText("海风",with:"") == 1)
sample.blocks.removeLast()
let recovered = before.copy(using:sample)
precondition(recovered.blocks.last?.text == "[原图已移除] 海风" && recovered.blocks[1].id != firstText)
for i in 1...16 {
    sample.title = "第\(i)稿"
    precondition(sample.checkpoint("测试"))
    precondition(!sample.checkpoint("重复"))
}
precondition(sample.versions.count == 12)
writing.pages += [sample,recovered]
let reloaded = try JSONDecoder().decode(Book.self,from:JSONEncoder().encode(writing)).validated()
precondition(reloaded == writing)
print("Passed Islet 3.0 collection order, trash, import, draft, replacement and migration checks")

// A hand-written 2.0 backup must decode even when new optional keys are absent.
let oldJSON = """
{"pages":[{"id":"12121212-1212-1212-1212-121212121212","title":"旧日","icon":"leaf",
"cover":1,"tags":"手记","starred":true,"removed":false,"updated":50,"blocks":[
{"id":"10101010-1010-1010-1010-101010101010","kind":"正文","text":"旧日的光","stage":"待开始"}]}]}
"""
let legacySpace = try JSONDecoder().decode(Book.self,from:Data(oldJSON.utf8)).validated()
precondition(legacySpace.pages[0].title == "旧日" && legacySpace.pages[0].versions.isEmpty)
precondition(legacySpace.pages[0].finished == nil && legacySpace.volumes.isEmpty)
var shared = legacySpace
let sharedID = shared.pages[0].id
for label in ["甲","乙"] {
    shared.create(Manuscript(title:label,order:[sharedID]))
}
shared.pages[0].blocks[0].text = "新版"
precondition(shared.volumes.allSatisfy { shared.manuscriptMarkdown($0).contains("新版") })
shared.volumes[0].exclude(sharedID)
precondition(shared.pages.count == 1 && shared.volumes[1].order == [sharedID])
shared.trash(sharedID)
precondition(!shared.manuscriptMarkdown(shared.volumes[1]).contains("新版"))
shared.restore(sharedID)
shared.volumes.removeAll()
precondition(shared.live.count == 1)
var broken = writing
broken.volumes[0].id = sample.id
precondition((try? broken.validated()) == nil)
broken = writing
broken.volumes[0].goal = -100
precondition((try? broken.validated()) == nil)
broken = writing
broken.volumes[0].cover = 50
precondition((try? broken.validated()) == nil)
let unfinishedCode = Page.importing("~~~\n  ab\n\ncd",name:"示例")
precondition(unfinishedCode.blocks[0].kind == .code && unfinishedCode.blocks[0].text == "  ab\n\ncd")
var repeated = Page(title:"正则符号",blocks:[Block(.text,".*🌕.*"),Block(.line,".*"),Block(.link,".*")])
precondition(repeated.replaceText(".*",with:"月") == 2 && repeated.blocks.first?.text == "月🌕月")
precondition(repeated.versions.count == 1 && repeated.versions[0].blocks[0].text == ".*🌕.*")
print("Passed independent legacy fixture, shared pages, malformed metadata and literal substitution checks")
