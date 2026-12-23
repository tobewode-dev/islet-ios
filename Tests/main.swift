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
