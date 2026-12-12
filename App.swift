import SwiftUI
import Cocoa

struct ExportPanel:View {
    @ObservedObject var studio:Studio
    var body:some View{
        let pages=studio.exportingWalls
        let real=pages.first?.exportWidth(studio.width) ?? 0
        let h=Int(ceil((pages.first?.height ?? 0)*CGFloat(real)/1200))
        let missing=Set(studio.missing.map(\.id))
        let list=pages.flatMap{$0.blocks.map(\.movie)}
        let lack=list.filter{missing.contains($0.id)}.count
        VStack(alignment:.leading,spacing:18){
            HStack{Text("导出海报墙").font(.title2.bold());Spacer();Text("\(list.count) 部").foregroundStyle(.secondary)}
            Picker("版式",selection:$studio.paged){Text("整张长图").tag(false);Text("3:4 分页").tag(true)}.pickerStyle(.segmented)
                .onChange(of:studio.paged){_,v in studio.singlePage=false;if !v{studio.overview=false};studio.normalize()}
            if studio.paged && studio.walls.count>1 {
                Picker("范围",selection:$studio.singlePage){
                    Text("全部 \(studio.walls.count) 页").tag(false)
                    Text("仅第 \(studio.page+1) 页").tag(true)
                }.pickerStyle(.segmented)
            }
            Picker("宽度",selection:$studio.width){ForEach([1440,2160,3240,4320],id:\.self){Text("\($0) px").tag($0)}}.pickerStyle(.segmented)
            Picker("格式",selection:$studio.png){Text("JPG · 适合分享").tag(false);Text("PNG · 无损").tag(true)}.pickerStyle(.segmented)
            Divider()
            if real<480 {
                Text("长图过长，请改为分页或增加列数。").foregroundStyle(warm)
            }else{
                Text("\(pages.count) 张  ·  \(real) × \(h) 像素").font(.system(.headline,design:.rounded)).monospacedDigit()
                if real<studio.width {Text("本张长图已自动调低宽度，分页可保留所选分辨率。").foregroundStyle(warm)}
                if lack>0 {Text("仍有 \(lack) 张海报未就绪，图片里会用片名占位。你可以稍后重试或手动换图。").foregroundStyle(warm).fixedSize(horizontal:false,vertical:true)}
                if studio.catalog.demo {Text("正在导出示例片单。").foregroundStyle(.secondary)}
            }
            HStack{
                if pages.count==1 {
                    Button {studio.copyImage()} label:{Label("复制图片",systemImage:"doc.on.doc")}.disabled(real<480 || studio.fetching)
                }
                Spacer();Button("返回"){studio.sheet=nil}.keyboardShortcut(.cancelAction)
                Button(pages.count>1 ? "选择文件夹…":"存储图片…"){
                    studio.sheet=nil
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.23){studio.saveImages()}
                }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).tint(ink).disabled(real<480 || studio.fetching)
            }
        }.padding(26).frame(width:465).tint(warm)
    }
}
struct Manage:View {
    @ObservedObject var studio:Studio
    var q:String {studio.searchText}
    var tab:Int {studio.manageTab}
    var body:some View {
        let p=studio.project
        let missing=Set(studio.missing.map(\.id))
        let (a,b)=p.span.limits
        let list=p.ordered(studio.entries).filter{ f in
            let pass=tab==0 ? f.date>=a && f.date<=b : tab==1 ? p.hidden.contains(f.id) : tab==2 ? missing.contains(f.id) : true
            return pass && (q.isEmpty || f.title.localizedCaseInsensitiveContains(q))
        }
        VStack(alignment:.leading,spacing:14){
            HStack{Text("管理影片").font(.title2.bold());Text("\(list.count) 部").foregroundStyle(.secondary);Spacer();Button("完成"){studio.sheet=nil}.keyboardShortcut(.defaultAction)}
            HStack{
                Picker("",selection:$studio.manageTab){
                    Text("所选时段").tag(0);Text("已隐藏").tag(1);Text("缺海报").tag(2);Text("全部").tag(3)
                }.labelsHidden().pickerStyle(.segmented)
                TextField("搜索片名",text:$studio.searchText).textFieldStyle(.roundedBorder).frame(width:170)
            }
            List(list){f in
                HStack(spacing:12){
                    if let cover=Pictures.shared.load(f,studio.catalog.covers){Image(nsImage:cover).resizable().scaledToFit().frame(width:36,height:51)}
                    else {Image(systemName:"photo").frame(width:36,height:51)}
                    VStack(alignment:.leading,spacing:4){Text(f.title).fontWeight(.medium).lineLimit(1);Text(f.date).font(.caption).foregroundStyle(.secondary)}
                    Spacer()
                    Text(f.starText).font(.caption).foregroundStyle(warm)
                    Button("换海报"){studio.replaceCover(f)}
                    Button(p.hidden.contains(f.id) ? "恢复":"隐藏"){
                        studio.change{pr in if pr.hidden.contains(f.id){pr.hidden.remove(f.id)}else{pr.hidden.insert(f.id)}}
                    }
                }.padding(.vertical,3).buttonStyle(.bordered)
            }.listStyle(.bordered(alternatesRowBackgrounds:true))
            HStack{
                Text("隐藏只影响本机海报墙。").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("恢复全部隐藏"){studio.change{$0.hidden=[]}}.disabled(p.hidden.isEmpty)
                Button("重试下载"){studio.download()}.disabled(studio.fetching || missing.isEmpty)
            }
        }.padding(24).frame(width:620,height:555)
    }
}
struct HelpPanel:View {
    @ObservedObject var studio:Studio
    var body:some View {
        VStack(alignment:.leading,spacing:18){
            HStack{Emblem();Text("映格使用说明").font(.title2.bold());Spacer();Button("知道了"){studio.sheet=nil}.keyboardShortcut(.defaultAction)}
            ForEach([
                ("01   选日期，登录豆瓣","首次默认今年。点「登录豆瓣」，在官网完成登录，再点「读取我的看过」。以后先改日期，在本机筛选。没有同步过的时段，请再点「同步此时段」。日期按豆瓣标记时间计算。"),
                ("02   换款式，挑出喜欢的电影","九款模板各自保存版式。精选随片量分散挑选五星，全部五星会自动包含新增的五星。点「固定当前放大」保存为本款手动设置。拖动换位，单击编辑，双击看大图。⌘Z 撤销排版。"),
                ("03   分享或翻看","「片单」可搜索定位或按色彩排序。「排版」里可选完整显示海报。「总览」一次检查所有分页，点选后可单独导出当前页。新增影片时会按照每页的占用空间重新分页。"),
                ("04   同步与隐私","豆瓣的看过列表可能含剧集，可手动隐藏。登录状态在本次运行内有效，片单、版式和海报保存在本机。遇到登录验证时在官网完成，或在浏览器中将「看过」以网页形式另存后导入，支持多页。备份 JSON 不含海报图片。")
            ],id:\.0){item in
                VStack(alignment:.leading,spacing:6){Text(item.0).fontWeight(.semibold);Text(item.1).foregroundStyle(.secondary).lineSpacing(3).fixedSize(horizontal:false,vertical:true)}
            }
        }.padding(26).frame(width:510)
    }
}
struct MainView:View{
    @ObservedObject var studio:Studio
    var body:some View{
        VStack(spacing:0){
            TopBar(studio:studio)
            HStack(spacing:0){
                Gallery(studio:studio)
                if !studio.browsing && !studio.comparing {Divider();Tools(studio:studio)}
            }
        }.frame(minWidth:970,minHeight:626).background(porcelain).foregroundStyle(ink)
            .disabled(studio.exporting)
            .sheet(item:$studio.sheet,onDismiss:{studio.normalize()}){sheet in
                switch sheet{
                case .detail:FilmDetail(studio:studio)
                case .help:HelpPanel(studio:studio)
                case .login:LoginScreen(site:studio.site,cancel:{studio.site.stop();studio.sheet=nil}).interactiveDismissDisabled()
                case .manage:Manage(studio:studio)
                case .export:ExportPanel(studio:studio)
                }
            }
            .alert("映格",isPresented:Binding(get:{!studio.warning.isEmpty && studio.sheet==nil},set:{if !$0 {studio.warning=""}})){
                Button("好"){studio.warning=""}
            }message:{Text(studio.warning)}
            .environment(\.locale,Locale(identifier:"zh_CN")).preferredColorScheme(.light)
    }
}
struct FramebookApp:App {
    @StateObject private var studio=Studio()
    var body:some Scene{
        Window("映格 2  ·  观影海报墙",id:"framebook"){
            MainView(studio:studio)
        }.defaultSize(width:1160,height:820).windowResizability(.contentMinSize)
        .commands{
            CommandGroup(replacing:.newItem){}
            CommandGroup(replacing:.help){Button("映格使用说明"){studio.sheet = .help}}
        }
    }
}

@main enum LaunchApp {
    @MainActor static func main() throws {
        if CommandLine.arguments.dropFirst().first=="--check-bundle" {
            guard Bundle.main.url(forResource:"SampleBoard",withExtension:"png") != nil,
                Pictures.board != nil, Bundle.main.url(forResource:"Framebook",withExtension:"icns") != nil else {throw Note("缺少预览资源")}
            for theme in Theme.allCases {
                let layouts=Wall.layout(Film.examples,Project(theme:theme),paged:true)
                guard let wall=layouts.first,layouts.flatMap({$0.blocks}).count==20 else {throw Note("模板无效")}
                guard wall.height==1600,let demo=Pictures.demo(0),demo.width>0 else {throw Note("预览资源无效")}
                print(theme.rawValue,layouts.count,"pages",Int(Wall.width),Int(wall.height))
            }
            return
        }
        FramebookApp.main()
    }
}
