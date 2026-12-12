import SwiftUI
import UniformTypeIdentifiers

final class CoverLoader:NSObject,URLSessionTaskDelegate,@unchecked Sendable {
    static let shared=CoverLoader()
    private lazy var session:URLSession={
        let c=URLSessionConfiguration.ephemeral;c.httpShouldSetCookies=false;c.httpCookieStorage=nil
        c.timeoutIntervalForRequest=16;c.timeoutIntervalForResource=26;c.httpMaximumConnectionsPerHost=3
        return URLSession(configuration:c,delegate:self,delegateQueue:nil)
    }()
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping(URLRequest?)->Void) {
        completionHandler(coverURL(request.url?.absoluteString ?? "") != nil ? request:nil)
    }
    func fetch(_ f:Film) async ->Bool {
        guard let u=coverURL(f.image) else{return false}
        let big=u.absoluteString.replacingOccurrences(of:"/s_ratio_poster/",with:"/m_ratio_poster/").replacingOccurrences(of:"/s/public/",with:"/m/public/")
        for raw in big==u.absoluteString ? [big] : [big,u.absoluteString] {
            guard !Task.isCancelled,let url=coverURL(raw) else{return false}
            do{
                var request=URLRequest(url:url)
                request.setValue("https://movie.douban.com/",forHTTPHeaderField:"Referer")
                let (data,response)=try await session.data(for:request)
                guard let http=response as? HTTPURLResponse,http.statusCode==200,
                    response.mimeType?.hasPrefix("image/")==true else{continue}
                let jpeg=try Pictures.jpeg(data)
                try Task.checkCancellation()
                try jpeg.write(to:Files.url(f.image),options:.atomic)
                return true
            }catch{continue}
        }
        return false
    }
}

@MainActor final class Studio: ObservableObject {
    @Published var catalog=Catalog()
    @Published var selection:String?
    @Published var page=0
    @Published var searchText=""
    @Published var manageTab=0
    @Published var paged=false
    @Published var overview=false
    @Published var comparing=false
    @Published var inspector=0
    @Published var singlePage=false
    @Published var query=""
    @Published var jump=0
    @Published var zoom=1.0
    @Published var browsing=false
    @Published var status=""
    @Published var warning=""
    @Published var sheet:Sheet?
    @Published var revision=0
    @Published var fetching=false
    @Published var exporting=false
    @Published var width=2160
    @Published var png=false
    @Published var undoList=[Project]()
    @Published var redoList=[Project]()
    enum Sheet:String, Identifiable { case login, export, manage, help, detail;var id:String{rawValue} }
    lazy var site=Douban()
    var loading:Task<Void,Never>?
    var lastEdit=Date.distantPast,lastKind=""
    var storageOK=true
    var project:Project {catalog.project}
    var entries:[Film]{catalog.movies}
    var visible:[Film]{project.visible(entries)}
    private var cache=[String:(Project,[Film],[Wall])]()
    func layouts(for p:Project,list:[Film],paged:Bool)->[Wall]{
        let key=p.theme.rawValue+(paged ? "-p":"-long")
        if let (last,items,walls)=cache[key],p==last,list==items{return walls}
        let walls=Wall.layout(list,p,paged:paged)
        cache[key]=(p,list,walls)
        return walls
    }
    var walls:[Wall]{layouts(for:project,list:visible,paged:paged)}
    var exportingWalls:[Wall]{
        let all=walls
        return singlePage && paged && all.indices.contains(page) ? [all[page]]:all
    }
    func openPage(_ index:Int){
        selection=nil;paged=true;page=index;overview=false;zoom=1
    }
    func focus(_ f:Film) {
        selection=f.id;overview=false;comparing=false;normalize();jump+=1
    }
    func proof(_ theme:Theme,list:[Film])->Wall{
        var p=project;p.theme=theme
        if project.mode == .selected {p.emphasis = .selected}
        return layouts(for:p,list:list.isEmpty ? Film.examples:list,paged:true)[0]
    }
    func chooseTheme(_ theme:Theme){
        comparing=false
        change {p in
            let mode=p.mode
            p.theme=theme
            if p.emphasis==nil && mode == .selected {p.emphasis=mode}
        }
    }
    func pin(){
        let list=visible,ids=project.featured(list)
        change{$0.style.large.formUnion(ids);$0.emphasis = .off}
        status="当前放大已固定，新增影片按普通尺寸排入"
    }
    func byColor(){
        let list=visible
        var colors=[(Int,String,Double)]()
        for (i,f) in list.enumerated() {colors.append((i,f.id,Palette.sample(f,catalog.covers).order))}
        colors.sort{a,b in if a.2==b.2 {return a.0<b.0};return a.2<b.2}
        let sorted=colors.map{$0.1}
        let shown=Set(sorted)
        var order=sorted.makeIterator()
        let ids=project.ordered(entries).map{shown.contains($0.id) ? order.next()! : $0.id}
        change{$0.manual=ids;$0.ordering = .manual}
        status="已按海报色彩排列，可继续拖动调整"
    }
    var missing:[Film] {entries.filter{f in
        if f.isDemo && catalog.covers[f.id]==nil {return false}
        let key=catalog.covers[f.id] ?? f.image
        return key.isEmpty || !FileManager.default.fileExists(atPath:Files.url(key).path)
    }}
    init(){
        do{
            try Files.prepare()
            try Files.migrate()
            if FileManager.default.fileExists(atPath:Files.state.path){
                catalog=try JSONDecoder().decode(Catalog.self,from:Data(contentsOf:Files.state))
            }
        }catch{storageOK=false;warning="未能打开本机片库，已保护原始文件。"+error.localizedDescription}
    }
    func save(){
        guard storageOK else{return}
        do{try JSONEncoder().encode(catalog).write(to:Files.state,options:.atomic)}
        catch{warning="本机保存失败。"+error.localizedDescription}
    }
    func change(_ key:String="",_ body:(inout Project)->Void) {
        var p=project;body(&p)
        guard p != project else{return}
        if key.isEmpty || key != lastKind || Date().timeIntervalSince(lastEdit)>0.6 {
            undoList.append(project);if undoList.count>70 {undoList.removeFirst()}
        }
        lastKind=key;lastEdit=Date();redoList.removeAll()
        if project.span != p.span || project.minStars != p.minStars {selection=nil;page=0}
        catalog.project=p;save();normalize()
    }
    func normalize(){
        let pages=walls
        if let id=selection,let pos=pages.firstIndex(where:{$0.blocks.contains{$0.movie.id==id}}){page=pos}
        else{selection=nil;page=min(max(0,pages.count-1),page)}
    }
    func undo(){if let last=undoList.popLast(){redoList.append(project);catalog.project=last;lastKind="";normalize();save()}}
    func redo(){if let last=redoList.popLast(){undoList.append(project);catalog.project=last;lastKind="";normalize();save()}}
    func bind<T>(_ key:WritableKeyPath<Project,T>,_ kind:String="")->Binding<T>{
        Binding(get:{self.project[keyPath:key]},set:{v in self.change(kind){$0[keyPath:key]=v}})
    }
    func swap(_ a:String,_ b:String){let list=entries;change{$0.swap(a,b,films:list)};selection=a;normalize()}
    func hide(_ id:String){change{_=$0.hidden.insert(id)}}
    func enlarge(_ b:Block){
        guard project.mode != .all || b.movie.stars != 5 else{return}
        let id=b.movie.id
        change {p in
            var d=p.style
            if b.big{d.large.remove(id);d.regular.insert(id)}
            else {d.regular.remove(id);d.large.insert(id)}
            p.style=d
        }
    }
    func replaceCover(_ f:Film){
        let panel=NSOpenPanel();panel.allowedContentTypes=[.image];panel.message="选择本机海报，仅在映格里使用"
        guard panel.runModal() == .OK,let url=panel.url else{return}
        do{
            let key="custom-"+UUID().uuidString
            try Pictures.jpeg(Data(contentsOf:url)).write(to:Files.url(key),options:.atomic)
            catalog.covers[f.id]=key;save();revision+=1
        }catch{warning=error.localizedDescription}
    }
    func sync(){
        guard !exporting else{return}
        site.start(project.span){[weak self] user,items,range in
            guard let self=self else{return}
            self.sheet=nil
            do {
                guard !items.isEmpty else{self.warning="所选日期内没有找到「看过」记录。原有片库已保留，可以换个时间再试。";return}
                try self.catalog.merge(items,owner:user,replace:range)
                self.updated("本次同步 \(items.count) 部")
            }catch{self.warning=error.localizedDescription}
        }
        sheet = .login
    }
    func updated(_ msg:String){
        selection=nil;page=0;undoList=[];redoList=[];save();status=msg;download()
    }
    func download(){
        loading?.cancel();fetching=false;revision+=1
        let backlog=missing
        let jobs=backlog.filter{coverURL($0.image) != nil && catalog.covers[$0.id]==nil}
        guard !jobs.isEmpty else {status=backlog.isEmpty ? "已保存在本机":"\(backlog.count) 张缺图，选中后可换海报";return}
        fetching=true
        loading=Task{
            for start in stride(from:0,to:jobs.count,by:3){
                guard !Task.isCancelled else{return}
                let end=min(start+3,jobs.count)
                self.status="正在保存海报  \(start) / \(jobs.count)"
                await withTaskGroup(of:Bool.self){group in
                    for f in jobs[start..<end] {group.addTask{await CoverLoader.shared.fetch(f)}}
                    for await _ in group {}
                }
                guard !Task.isCancelled else{return}
                revision+=1
                try? await Task.sleep(nanoseconds:160_000_000)
            }
            guard !Task.isCancelled else{return}
            fetching=false
            let n=missing.count;status=n==0 ? "已保存在本机":"缺 \(n) 张海报，可在片库中重试"
        }
    }
    func importHTML(){
        let panel=NSOpenPanel();panel.allowedContentTypes=[.html];panel.allowsMultipleSelection=true
        panel.message="选择浏览器另存的豆瓣电影「看过」网页，可以一次导入多页"
        guard panel.runModal() == .OK else{return}
        do{
            var films=[Film](),uids=Set<String>()
            for url in panel.urls {
                let html=try String(contentsOf:url,encoding:.utf8)
                if let uid=html.matches(#"movie\.douban\.com/people/([A-Za-z0-9_.-]+)/collect"#,1){uids.insert(uid)}
                films+=try ReadPage.parse(html).films
            }
            guard !films.isEmpty,uids.count<=1 else{throw Note("请一次选择同一个账号的「看过」网页。")}
            let user=uids.first ?? (catalog.demo ? "offline" : catalog.owner)
            try catalog.merge(films,owner:user)
            if visible.isEmpty {catalog.project.span.mode = .all;catalog.project.minStars=0}
            updated("已导入 \(films.count) 条")
        }catch{warning=error.localizedDescription}
    }
    func backup(){
        let panel=NSSavePanel();panel.allowedContentTypes=[.json];panel.nameFieldStringValue="映格-片单与排版.json"
        guard panel.runModal() == .OK,let url=panel.url else{return}
        do{try JSONEncoder().encode(catalog).write(to:url,options:.atomic);status="已备份片单与排版"}catch{warning=error.localizedDescription}
    }
    func restore(){
        let panel=NSOpenPanel();panel.allowedContentTypes=[.json]
        guard panel.runModal() == .OK,let url=panel.url else{return}
        do{
            let incoming=try JSONDecoder().decode(Catalog.self,from:Data(contentsOf:url))
            guard Set(incoming.films.map(\.id)).count==incoming.films.count,
                  incoming.films.allSatisfy({$0.id.matches(#"^\d+$"#) != nil && Dates.parse($0.date) != nil && (0...5).contains($0.stars) && ($0.image.isEmpty || coverURL($0.image) != nil)}),
                  incoming.project.designs.values.allSatisfy({(0...40).contains($0.gap) && (0...80).contains($0.padding) && $0.text.count<=60 && (0...12).contains($0.columns)})
            else{throw Note("备份文件格式有误。")}
            guard catalog.demo || confirm("用备份替换本机片单和排版？","本机现有的片单和排版将被替换，豆瓣记录保持原样。") else{return}
            catalog=incoming;catalog.covers=catalog.covers.filter{FileManager.default.fileExists(atPath:Files.url($0.value).path)}
            updated("已恢复")
        }catch{warning=error.localizedDescription}
    }
    func confirm(_ title:String,_ text:String)->Bool{
        let alert=NSAlert();alert.messageText=title;alert.informativeText=text;alert.addButton(withTitle:"继续");alert.addButton(withTitle:"取消")
        return alert.runModal() == .alertFirstButtonReturn
    }
    func erase(){
        guard storageOK,confirm("清空映格的本机片库？","会删除已同步的片单、排版和本机缓存的海报。豆瓣上的标记和已导出的图片会保留。") else{return}
        loading?.cancel();site.logout();fetching=false
        do{try FileManager.default.removeItem(at:Files.posters);try Files.prepare();Pictures.shared.clear();cache.removeAll();Palette.saved.removeAll()
            catalog=Catalog();selection=nil;undoList=[];redoList=[];page=0;status="";save()
        }catch{warning=error.localizedDescription}
    }
    func copyImage(){
        guard let first=exportingWalls.first else{return}
        do{
            let image=try first.data(catalog.covers,width:width,png:true)
            let clipboard=NSPasteboard.general
            clipboard.clearContents()
            guard clipboard.setData(image,forType:.png) else{throw Note("未能复制，请使用存储图片。")}
            status=paged ? "已复制第 \(first.index) 页":"已复制长图"
            sheet=nil
        }catch{sheet=nil;warning=error.localizedDescription}
    }
    func saveImages(){
        let targets=exportingWalls,covers=catalog.covers,format=png,px=width
        guard !targets.isEmpty else{return}
        let ext=png ? "png":"jpg"
        let name="映格-\(project.span.label)-\(project.theme.rawValue)" + (targets.count==1 && targets[0].pageCount>1 ? "-第\(targets[0].index)页":"")
        var urls=[URL]()
        if targets.count==1{
            let panel=NSSavePanel();panel.nameFieldStringValue=name+"."+ext;panel.allowedContentTypes=png ? [.png]:[.jpeg]
            guard panel.runModal() == .OK,let url=panel.url else{return};urls=[url]
        }else{
            let panel=NSOpenPanel();panel.canChooseFiles=false;panel.canChooseDirectories=true;panel.canCreateDirectories=true;panel.prompt="导出到这里";panel.message="在所选位置新建文件夹，保存 \(targets.count) 张海报图"
            guard panel.runModal() == .OK,let url=panel.url else{return}
            var dir=url.appendingPathComponent(name)
            var i=2
            while FileManager.default.fileExists(atPath:dir.path){dir=url.appendingPathComponent(name+"-\(i)");i+=1}
            do{try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:false)}
            catch{warning=error.localizedDescription;return}
            urls=targets.indices.map{dir.appendingPathComponent(String(format:"%03d.",$0+1)+ext)}
        }
        exporting=true
        Task{
            defer{exporting=false}
            do{
                for (ix,wall) in targets.enumerated(){
                    status="导出中  \(ix+1) / \(targets.count)"
                    try await Task.sleep(nanoseconds:20_000_000)
                    try autoreleasepool{try wall.data(covers,width:px,png:format).write(to:urls[ix],options:.atomic)}
                }
                status="已导出 \(targets.count) 张图片";NSWorkspace.shared.activateFileViewerSelecting([urls[0]])
            }catch{warning=error.localizedDescription;status="导出未完成"}
        }
    }
}
