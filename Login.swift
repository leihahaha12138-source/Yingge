import SwiftUI
import WebKit
import Cocoa

@MainActor final class Douban: NSObject,ObservableObject,WKNavigationDelegate,WKUIDelegate {
    private var store=WKWebsiteDataStore.nonPersistent()
    @Published var message="在豆瓣官方网站完成登录后，点「读取我的看过」。"
    @Published var host="accounts.douban.com"; @Published var working=false; @Published var detected=false
    var web:WKWebView!
    var account="", collecting=false, findMine=false
    var session=false
    var job=Collector(span:Span())
    var pending:Task<Void,Never>?
    var complete:((String,[Film],Span)->Void)?
    private var generation=UUID()
    private let login="https://accounts.douban.com/passport/login?redir=https%3A%2F%2Fmovie.douban.com%2Fmine"
    private let mine="https://movie.douban.com/mine"
    private func show(_ address:String) {
        if let url=URL(string:address){web.load(URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:30))}
    }
    func start(_ span:Span,onDone:@escaping (String,[Film],Span)->Void) {
        stop()
        let config=WKWebViewConfiguration()
        config.websiteDataStore=store
        web=WKWebView(frame:.zero,configuration:config);web.navigationDelegate=self;web.uiDelegate=self
        web.allowsBackForwardNavigationGestures=true
        message="请在豆瓣官方页面登录，登录后点「读取我的看过」。"
        working=false;detected=false;account="";job=Collector(span:span);complete=onDone
        if session {read()} else {show(login)}
    }
    func stop() {
        generation=UUID();pending?.cancel()
        web?.navigationDelegate=nil;web?.uiDelegate=nil;web?.stopLoading();web=nil
        complete=nil;working=false;collecting=false;findMine=false
    }
    func logout(){stop();store=WKWebsiteDataStore.nonPersistent();session=false;account="";job=Collector(span:Span())}
    func relogin(){
        pending?.cancel();generation=UUID();web.stopLoading();working=false;collecting=false;findMine=false;detected=false
        account="";message="登录完成后，点「读取我的看过」。";show(login)
    }
    func read() {
        pending?.cancel();generation=UUID()
        job=Collector(span:job.span);collecting=false;working=true;findMine=true
        if detected && !account.isEmpty {
            findMine=false;collecting=true;page();return
        }
        message="正在打开你的豆瓣电影主页…";show(mine)
    }
    private func pause(_ msg:String) {
        generation=UUID();pending?.cancel();collecting=false;findMine=false;working=false;message=msg
    }
    private func page() {
        guard working,collecting,web != nil else{return}
        message="正在读取第 \(job.pages+1) 页 · 已找到 \(job.items.count) 条符合日期的记录"
        show("https://movie.douban.com/people/\(account)/collect?start=\(job.offset)&sort=time&rating=all&filter=all&mode=grid")
    }
    private func handle(_ html:String) {
        do {
            let parsed=try ReadPage.parse(html)
            let more=try job.add(parsed)
            if !more {
                let callback=complete
                session=true
                let uid=account,items=job.items,range=job.span
                stop();callback?(uid,items,range);return
            }
            message="已读取 \(job.pages) 页 · 找到 \(job.items.count) 条记录，稍后继续"
            pending=Task { [weak self] in
                do {try await Task.sleep(nanoseconds:1_650_000_000);self?.page()}catch{}
            }
        } catch {pause(error.localizedDescription)}
    }
    func webView(_ w:WKWebView,didFinish navigation:WKNavigation!) {
        guard w===web,let url=w.url,let h=url.host?.lowercased() else{return}
        host=h
        if h != "movie.douban.com" && h != "www.douban.com" {
            if working {pause("请先在页面内登录或完成验证，然后重新读取。")};return
        }
        let token=generation
        if collecting {
            guard h=="movie.douban.com",url.path.trimmingCharacters(in:CharacterSet(charactersIn:"/"))=="people/\(account)/collect" else {pause("豆瓣已跳转，请完成验证后重新读取。");return}
            // Only the collection content and paginator are passed to the local parser.
            let js=#"""
            (()=>{
              const root=document.querySelector('#content') || document.querySelector('.article') || document;
              const box=root.querySelector('.grid-view') || root.querySelector('.list-view');
              const items=box ? box.outerHTML : [...root.querySelectorAll('.item')].map(n=>n.outerHTML).join('');
              return (document.querySelector('h1')?.outerHTML||'')+items+(root.querySelector('.paginator')?.outerHTML||'');
            })()
            """#
            w.evaluateJavaScript(js,in:nil,in:.defaultClient) { [weak self] result in
                guard let self=self,self.generation==token,self.web===w,self.collecting else{return}
                guard case .success(let value)=result,let html=value as? String else {self.pause("页面暂时无法读取，请稍后重试。");return}
                self.handle(html)
            };return
        }
        // Use only account-navigation links. No access to login forms, cookies or passwords.
        let identify=#"""
        (()=>{
            const nav=document.querySelector("#db-global-nav .nav-user-account, .nav-user-account, .nav-user-profile, #db-global-nav .user-account");
            const idOf=(url)=>{try {const u=new URL(url,location.href); if(!['movie.douban.com','www.douban.com'].includes(u.hostname))return '';return u.pathname.match(/^\/people\/([A-Za-z0-9_.-]+)(?:\/|$)/)?.[1]||'';}catch{return ''}};
            const user=nav && [...nav.querySelectorAll('a[href]')].map(a=>idOf(a.href)).find(Boolean);
            const mine=/^\/mine\/?$/.test(location.pathname);
            const collect=[...document.querySelectorAll('a[href*="/collect"]')].map(a=>idOf(a.href)).find(Boolean);
            const here=idOf(location.href);
            return [user||'',mine ? (collect||'') : '',here,!!nav || !!document.querySelector('a[href*="/logout"]')];
        })()
        """#
        w.evaluateJavaScript(identify,in:nil,in:.defaultClient){ [weak self] result in
            guard let self=self,self.web===w,self.generation==token,!self.collecting else{return}
            guard case .success(let value)=result,let fields=value as? [Any],fields.count==4 else {if self.working{self.pause("未找到个人主页，请重新登录。")};return}
            var uid=(fields[0] as? String) ?? ""
            if uid.isEmpty {uid=(fields[1] as? String) ?? ""}
            if uid.isEmpty && (self.findMine || url.path.hasSuffix("/collect")) && (fields[3] as? Bool)==true {uid=(fields[2] as? String) ?? ""}
            if uid.matches(#"^[A-Za-z0-9_-][A-Za-z0-9_.-]{0,98}$"#) != nil {
                self.account=uid;self.detected=true;self.session=true
                if self.working && self.findMine {
                    self.findMine=false;self.collecting=true;self.page()
                }else {self.message="已登录豆瓣，点「读取我的看过」开始同步。"}
            }else if self.working {
                if h=="movie.douban.com" && self.findMine {
                    self.message="正在检查个人主页…";self.show("https://www.douban.com/mine/")
                }else {self.pause("暂未识别到你的账号。请先登录豆瓣，再点「读取我的看过」。")}
            }
        }
    }
    func webView(_ w:WKWebView,didFail navigation:WKNavigation!,withError error:Error){failed(error)}
    func webView(_ w:WKWebView,didFailProvisionalNavigation navigation:WKNavigation!,withError error:Error){failed(error)}
    func failed(_ e:Error){if (e as NSError).code != NSURLErrorCancelled {pause("页面未加载完成。检查网络后重试，或导入已保存的看过网页。")}}
    func webView(_ w:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void){
        if action.targetFrame?.isMainFrame == false {decisionHandler(.allow);return}
        guard let url=action.request.url,let h=url.host?.lowercased(),url.scheme=="https",(h=="douban.com" || h.hasSuffix(".douban.com")) else {decisionHandler(.cancel);return}
        host=h;decisionHandler(.allow)
    }
    func webView(_ w:WKWebView,createWebViewWith configuration:WKWebViewConfiguration,for action:WKNavigationAction,windowFeatures:WKWindowFeatures)->WKWebView?{
        if action.targetFrame==nil,let url=action.request.url,let h=url.host,h.hasSuffix(".douban.com"),url.scheme=="https"{w.load(action.request)}
        return nil
    }
}
struct SiteView:NSViewRepresentable {
    let web:WKWebView
    func makeNSView(context:Context)->WKWebView{web}
    func updateNSView(_ nsView:WKWebView,context:Context){}
}
struct LoginScreen:View {
    @ObservedObject var site:Douban
    let cancel:()->Void
    var body:some View{
        VStack(spacing:0){
            HStack(spacing:12){
                Label(site.host,systemImage:"lock.fill").font(.system(.caption,design:.monospaced))
                Spacer()
                Button("重新登录"){site.relogin()}.disabled(site.working)
                Button("取消",action:cancel).keyboardShortcut(.cancelAction)
            }.padding(14)
            Divider()
            if let web=site.web {SiteView(web:web)}
            Divider()
            HStack(spacing:12){
                if site.working {ProgressView().controlSize(.small)}
                VStack(alignment:.leading,spacing:4){
                    Text(site.message).font(.system(size:13,weight:.medium)).lineLimit(2)
                    Text("\(site.job.span.label)  ·  仅在本机保存片名、海报、标记日期和个人评分。退出应用后结束登录。").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("读取我的看过"){site.read()}.buttonStyle(.borderedProminent).tint(Color(nsColor:NSColor(hex:"168357"))).controlSize(.large).disabled(site.working)
            }.padding(16)
        }.frame(width:940,height:620)
    }
}
