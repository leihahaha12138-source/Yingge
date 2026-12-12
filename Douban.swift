import Foundation
import libxml2

extension String {
    func matches(_ regex:String,_ index:Int=0)->String? {
        guard let re=try? NSRegularExpression(pattern:regex),
              let result=re.firstMatch(in:self,range:NSRange(startIndex...,in:self)),
              index<result.numberOfRanges,let range=Range(result.range(at:index),in:self) else {return nil}
        return String(self[range])
    }
    var clean:String {split(whereSeparator:{$0.isWhitespace}).joined(separator:" ")}
}
func coverURL(_ raw:String)->URL? {
    var address=raw.trimmingCharacters(in:.whitespacesAndNewlines)
    if address.hasPrefix("//") {address="https:"+address}
    if address.hasPrefix("http://"){address="https://"+String(address.dropFirst(7))}
    guard let url=URL(string:address),url.scheme=="https",url.user==nil,url.password==nil,url.port==nil,
          let host=url.host?.lowercased(),host.matches(#"^(?:img[0-9]*|img|movie|pic|images)\.(?:doubanio|douban)\.com$"#) != nil
    else {return nil}
    return url
}
final class HTML {
    let doc:htmlDocPtr, ctx:xmlXPathContextPtr
    init(_ html:String) throws {
        let bits=HTML_PARSE_NONET.rawValue | HTML_PARSE_NOERROR.rawValue | HTML_PARSE_NOWARNING.rawValue | HTML_PARSE_RECOVER.rawValue
        guard !html.isEmpty,html.utf8.count<22_000_000,let document=htmlReadMemory(html,Int32(html.utf8.count),nil,"UTF-8",Int32(bits)) else {throw Note("无法读取列表网页。")}
        guard let context=xmlXPathNewContext(document) else {xmlFreeDoc(document);throw Note("无法分析网页。")}
        doc=document;ctx=context
    }
    deinit {xmlXPathFreeContext(ctx);xmlFreeDoc(doc)}
    func nodes(_ path:String,_ base:xmlNodePtr?=nil)->[xmlNodePtr] {
        ctx.pointee.node=base ?? xmlDocGetRootElement(doc)
        guard let found=xmlXPathEvalExpression(path,ctx) else {return []}
        defer{xmlXPathFreeObject(found)}
        guard let set=found.pointee.nodesetval?.pointee, set.nodeNr>0, let ptr=set.nodeTab else{return []}
        return (0..<Int(set.nodeNr)).compactMap{ptr[$0]}
    }
    func value(_ path:String,_ base:xmlNodePtr?=nil)->String {
        guard let n=nodes(path,base).first,let s=xmlNodeGetContent(n) else {return ""}
        defer {xmlFree(s)}
        return String(cString:s).clean
    }
}
struct ReadPage {
    let films:[Film], next:Int?
    static func parse(_ html:String) throws ->ReadPage {
        let doc=try HTML(html)
        func cls(_ s:String)->String {"contains(concat(' ',normalize-space(@class),' '),' \(s) ')"}
        let rows=doc.nodes("//*[\(cls("item")) and .//a[contains(@href,'/subject/')]]")
        let head=doc.value("//h1")
        if !head.isEmpty && ["想看","在看","读过","听过"].contains(where:head.contains) && !head.contains("看过") {throw Note("请打开豆瓣电影的「看过」页面。")}
        guard !rows.isEmpty else {
            if head.contains("看过") && (head.contains("(0)") || head.contains("（0）")) {return ReadPage(films:[],next:nil)}
            throw Note("没有识别到「看过」列表。请检查登录状态或完成豆瓣页面上的验证，再重试。")
        }
        var list=[Film]()
        for row in rows {
            func v(_ path:String)->String {doc.value(path,row)}
            let id=v(".//a[contains(@href,'/subject/')]/@href").matches(#"/subject/(\d+)"#,1)
            let date=v(".//*[\(cls("date"))]").matches(#"\d{4}-\d\d-\d\d"#)
            var title=v(".//*[\(cls("title"))]//em")
            if title.isEmpty {title=v(".//*[\(cls("title"))]//a")}
            if title.isEmpty {title=v(".//img/@alt")}
            title=(title.components(separatedBy:" / ").first ?? title).clean
            let rating=v(".//*[contains(@class,'rating')]/@class").matches(#"rating([1-5])(?:-t|\s|$)"#,1) ?? "0"
            let image=["data-original","data-src","src"].compactMap{coverURL(v(".//img/@"+$0))}.first
            guard let id=id,let d=date,Dates.parse(d) != nil,!title.isEmpty else {throw Note("有条目缺少片名或标记日期，已停止同步，保留原有片库。")}
            list.append(Film(id:id,title:title,date:d,stars:Int(rating) ?? 0,image:image?.absoluteString ?? ""))
        }
        let href=doc.value("//*[\(cls("next"))]//a/@href | //a[@rel='next']/@href | //a[\(cls("next"))]/@href")
        let next=href.matches(#"[?&]start=(\d+)"#,1).flatMap{Int($0)}
        if !href.isEmpty && next==nil {throw Note("无法识别下一页，未覆盖原有数据。")}
        if next == nil,let cur=Int(doc.value("//*[\(cls("paginator"))]//*[\(cls("thispage"))]")),
            let total=Int(doc.value("//*[\(cls("paginator"))]//*[\(cls("thispage"))]/@data-total-page")),cur<total {throw Note("列表仍有下一页，请重新同步。")}
        return ReadPage(films:list,next:next)
    }
}
struct Collector {
    let span:Span
    var items=[Film](),ids=Set<String>(),offset=0,pages=0
    mutating func add(_ page:ReadPage)throws ->Bool {
        let (a,b)=span.limits
        pages+=1
        var newCount=0
        for film in page.films where ids.insert(film.id).inserted {
            newCount+=1
            if film.date>=a && film.date<=b {items.append(film)}
        }
        guard newCount>0 || (pages==1 && page.films.isEmpty) else {throw Note("豆瓣返回了重复页面，已暂停同步。")}
        guard let next=page.next, !page.films.allSatisfy({$0.date<a}) else {return false}
        guard next>offset else {throw Note("翻页位置异常，已暂停同步。")}
        offset=next;return true
    }
}
