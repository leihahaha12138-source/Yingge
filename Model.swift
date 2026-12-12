import Cocoa
import SwiftUI
import CryptoKit
enum Files {
    static let base: URL = {
        if let dir=ProcessInfo.processInfo.environment["FRAMEBOOK_TEST_DIR"] { return URL(fileURLWithPath:dir,isDirectory:true) }
        return FileManager.default.urls(for:.applicationSupportDirectory, in:.userDomainMask)[0].appendingPathComponent("Framebook", isDirectory:true)
    }()
    static var state:URL { base.appendingPathComponent("collection.json") }
    static var posters:URL { base.appendingPathComponent("posters",isDirectory:true) }
    static func prepare() throws { try FileManager.default.createDirectory(at:posters, withIntermediateDirectories:true, attributes:[.posixPermissions:0o700]) }
    static func key(_ s:String) -> String { SHA256.hash(data: Data(s.utf8)).prefix(16).map{String(format:"%02x",$0)}.joined() }
    static func url(_ s:String) -> URL { posters.appendingPathComponent(key(s)+".jpg") }
}
struct Note: LocalizedError {
    var errorDescription: String?
    init(_ text:String){errorDescription=text}
}
enum Dates {
    static var cal:Calendar {var c=Calendar(identifier:.gregorian);c.timeZone = .current;return c}
    static func string(_ date:Date)->String {
        let d=cal.dateComponents([.year,.month,.day],from:date)
        return String(format:"%04d-%02d-%02d",d.year!,d.month!,d.day!)
    }
    static func parse(_ s:String)->Date?{
        let n=s.split(whereSeparator:{"-./".contains($0)}).compactMap{Int($0)}
        guard n.count==3, (1800...9999).contains(n[0]), (1...12).contains(n[1]),(1...31).contains(n[2]),
              let d=cal.date(from:DateComponents(year:n[0],month:n[1],day:n[2])),cal.component(.day,from:d)==n[2] else {return nil}
        return d
    }
    static var year:Int {cal.component(.year,from:Date())}
    static var today:String {string(Date())}
}
enum Period:String, CaseIterable, Codable {
    case year="今年", month="本月", lastMonth="上月", last="去年", all="全部", custom="自定义"
}
struct Span:Codable, Equatable {
    var mode=Period.year
    var from="\(Dates.year)-01-01", to=Dates.today
    var limits:(String,String) {
        switch mode {
        case .year:return ("\(Dates.year)-01-01","\(Dates.year)-12-31")
        case .last:return ("\(Dates.year-1)-01-01","\(Dates.year-1)-12-31")
        case .month,.lastMonth:
            let cal=Dates.cal, day=cal.date(byAdding:.month,value:mode == .month ? 0 : -1,to:Date())!
            let i=cal.dateInterval(of:.month,for:day)!
            return (Dates.string(i.start),Dates.string(i.end.addingTimeInterval(-1)))
        case .all:return ("","9999-12-31")
        case .custom:return (from,to)
        }
    }
    var yearText:String {
        let (a,b)=limits
        if a.isEmpty {return "ALL"}
        return a.prefix(4)==b.prefix(4) ? String(a.prefix(4)) : "\(a.prefix(4))–\(b.prefix(4))"
    }
    var label:String {
        let (a,b)=limits
        if a.isEmpty {return "全部记录"}
        if mode == .month || mode == .lastMonth {return String(a.prefix(7)).replacingOccurrences(of:"-",with:".")}
        if mode == .year || mode == .last {return String(a.prefix(4))}
        return (a + " — " + b).replacingOccurrences(of:"-",with:".")
    }
    func includes(_ s:String)->Bool {let (a,b)=limits;return s>=a && s<=b}
}
struct Film:Codable,Identifiable,Equatable {
    var id:String, title:String, date:String, stars:Int, image:String
    var isDemo:Bool {id.hasPrefix("demo-")}
    var starText:String {stars == 0 ? "未评分" : String(repeating:"★",count:max(0,min(stars,5)))}
    static var examples:[Film] {
        let names=["春风再起时","霓虹之下","海的另一端","红色气球","沙丘彼端","紫雾","山海录","巴黎最后的夏天","城市的灯","盛夏十三岁","她的一生","夜行列车","风吹麦浪","城下的回声","空山","鸢尾","月球来信","蓝色时分","黑猫酒店","雾中来客"]
        return names.enumerated().map{ i,t in
            let dt=Dates.cal.date(byAdding:.day,value:(19-i)*(-14),to:Date())!
            return Film(id:"demo-\(i)",title:t,date:max(Dates.string(dt),"\(Dates.year)-01-01"),stars:[5,4,5,3,4,4,3,5][i%8],image:"")
        }
    }
}
enum Theme:String, Codable,CaseIterable {
    case night="黑底年鉴", paper="纸质日记", blue="影展拼贴"
    var title:String {switch self {case .night:return "我的观影年鉴";case .paper:return "银幕日记";case .blue:return "CINEMA"}}
    var bg:String {switch self {case .night:return "171719";case .paper:return "F7F0E2";case .blue:return "101989"}}
    var base:Int {self == .paper ? 3 : 4}
}
enum Ordering:String,Codable,CaseIterable {case first="最早标记在前",recent="最近标记在前",stars="我的高分在前",name="按片名排列",manual="手动顺序"}
struct Design:Codable,Equatable {
    var columns=0, gap=9, padding=28
    var header=true, showTitle=false, showDate=false, showStars=false
    var text="", background=""
    var large=Set<String>(),regular=Set<String>(),autoHero=false
    static func preset(_ t:Theme)->Self {
        var s=Design()
        if t == .paper {s.gap=32;s.padding=48;s.showDate=true;s.showStars=true}
        if t == .blue {s.autoHero=true;s.gap=12;s.padding=24}
        return s
    }
    func count(_ t:Theme,_ n:Int)->Int {
        if columns>0 {return min(12,max(2,columns))}
        return min(10,t.base + (n>300 ? 6 : n>140 ? 4 : n>55 ? 2 : n>30 ? 1 : 0))
    }
}
struct Project:Codable,Equatable {
    var theme=Theme.night,span=Span(),ordering=Ordering.first
    var designs=[String:Design](),hidden=Set<String>(),manual=[String](),minStars=0
    var style:Design {
        get {designs[theme.rawValue] ?? .preset(theme)}
        set {designs[theme.rawValue]=newValue}
    }
    func ordered(_ films:[Film])->[Film] {
        let ranks=Dictionary(manual.enumerated().map{($1,$0)},uniquingKeysWith:min)
        return films.sorted{ l,r in
            switch ordering {
            case .stars: if l.stars != r.stars {return l.stars>r.stars}
            case .manual: if ranks[l.id] != ranks[r.id] {return (ranks[l.id] ?? Int.max)<(ranks[r.id] ?? Int.max)}
            case .name: if l.title != r.title {return l.title.localizedStandardCompare(r.title) == .orderedAscending}
            default:break
            }
            return ordering == .recent ? l.date>r.date : l.date<r.date
        }
    }
    func visible(_ films:[Film])->[Film] {
        let (a,b)=span.limits
        return ordered(films.filter{$0.date>=a && $0.date<=b && $0.stars>=minStars && !hidden.contains($0.id)})
    }
    mutating func swap(_ first:String,_ second:String,films:[Film]) {
        var ids=ordered(films).map(\.id)
        guard let a=ids.firstIndex(of:first),let b=ids.firstIndex(of:second),a != b else {return}
        ids.swapAt(a,b);manual=ids;ordering = .manual
    }
}
struct Catalog:Codable {
    var owner="",films=[Film](),project=Project(),covers=[String:String](),synced=""
    var demo:Bool {owner.isEmpty}
    var movies:[Film] {demo ? Film.examples : films}
    mutating func merge(_ incoming:[Film],owner user:String,replace period:Span?=nil) throws {
        if !demo && user != owner {throw Note("这个片库属于另一个账号。请先备份，再从片库菜单清空本机记录。")}
        if demo {project.hidden=[];project.manual=[];for k in Array(project.designs.keys){project.designs[k]?.large=[];project.designs[k]?.regular=[]};covers.removeAll()}
        var map=Dictionary(films.map{($0.id,$0)},uniquingKeysWith:{_,b in b})
        if let p=period {map=map.filter{!p.includes($0.value.date)}}
        for f in incoming {map[f.id]=f}
        var seen=Set<String>()
        films=(incoming+films).compactMap{f in guard seen.insert(f.id).inserted else{return nil};return map[f.id]}
        owner=user;synced=Dates.today
    }
}
extension NSColor {
    convenience init(hex:String){
        let h=UInt32(hex,radix:16) ?? 0
        self.init(srgbRed:CGFloat(h>>16&255)/255,green:CGFloat(h>>8&255)/255,blue:CGFloat(h&255)/255,alpha:1)
    }
    var hex:String {let s=usingColorSpace(.sRGB) ?? .black;return String(format:"%02X%02X%02X",Int(round(s.redComponent*255)),Int(round(s.greenComponent*255)),Int(round(s.blueComponent*255)))}
}
