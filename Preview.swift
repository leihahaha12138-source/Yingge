import SwiftUI
import Cocoa

final class PrintView:NSView {
    override var isFlipped:Bool {true}
    override var acceptsFirstResponder:Bool{true}
    var wall:Wall!
    var jump=0
    weak var studio:Studio?
    var from:Block?,origin=CGPoint.zero,point:CGPoint?
    var scale:CGFloat {max(bounds.width/Wall.width,0.01)}
    func coord(_ event:NSEvent)->CGPoint {
        let p=convert(event.locationInWindow,from:nil)
        return CGPoint(x:p.x/scale,y:p.y/scale)
    }
    override func draw(_ dirtyRect:NSRect) {
        guard let wall=wall,let studio=studio,let c=NSGraphicsContext.current?.cgContext else{return}
        c.saveGState();c.scaleBy(x:scale,y:scale)
        let dirty=dirtyRect.applying(.init(scaleX:1/scale,y:1/scale))
        wall.draw(studio.catalog.covers,dirty:dirty)
        func mark(_ r:CGRect,_ color:NSColor){
            let path=NSBezierPath(rect:r.insetBy(dx:1.6/scale,dy:1.6/scale))
            color.setStroke();path.lineWidth=3.2/scale;path.stroke()
            color.withAlphaComponent(0.1).setFill();path.fill()
        }
        if let id=studio.selection,let b=wall.blocks.first(where:{$0.movie.id==id}),!studio.browsing {
            mark(b.rect,NSColor(hex:"FF7243"))
        }
        if let pt=point,let f=from {
            if let b=wall.hit(pt){mark(b.rect,NSColor(hex:"FFE19B"))}
            if let im=Pictures.shared.load(f.movie,studio.catalog.covers){
                let s=min(f.rect.width,115/scale)
                let box=CGRect(x:pt.x-s/2,y:pt.y-s*0.745,width:s,height:s*1.49)
                im.draw(in:box,from:.zero,operation:.sourceOver,fraction:0.88,respectFlipped:true,hints:nil)
            }
        }
        c.restoreGState()
    }
    override func mouseDown(with e:NSEvent) {
        window?.makeFirstResponder(self)
        origin=coord(e);from=wall.hit(origin);studio?.selection=from?.movie.id;needsDisplay=true
        if e.clickCount==2,from != nil {from=nil;studio?.sheet = .detail}
    }
    override func mouseDragged(with e:NSEvent) {
        guard from != nil,studio?.browsing==false else{return}
        autoscroll(with:e)
        let p=coord(e)
        if hypot(p.x-origin.x,p.y-origin.y)*scale>4 {point=p;needsDisplay=true}
    }
    override func mouseUp(with e:NSEvent) {
        if point != nil,let a=from,let b=wall.hit(coord(e)),a.movie.id != b.movie.id {studio?.swap(a.movie.id,b.movie.id)}
        point=nil;from=nil;needsDisplay=true
    }
    override func resetCursorRects(){addCursorRect(visibleRect,cursor:studio?.browsing==true ? .arrow : .openHand)}
}
struct WallView:NSViewRepresentable{
    @ObservedObject var studio:Studio
    let wall:Wall
    func makeNSView(context:Context)->PrintView{PrintView()}
    func updateNSView(_ v:PrintView,context:Context){
        v.wall=wall;v.studio=studio;v.needsDisplay=true
        if studio.jump != v.jump {
            v.jump=studio.jump
            if let r=wall.blocks.first(where:{$0.movie.id==studio.selection})?.rect {
                DispatchQueue.main.async {
                    let box=r.applying(.init(scaleX:v.scale,y:v.scale)).insetBy(dx:-10,dy:-15)
                    v.scrollToVisible(box)
                }
            }
        }
    }
}

let ink=Color(nsColor:NSColor(hex:"252522"))
let warm=Color(nsColor:NSColor(hex:"D7502B"))
let green=Color(nsColor:NSColor(hex:"127450"))
let canvas=Color(nsColor:NSColor(hex:"E5E5E2"))
let porcelain=Color(nsColor:NSColor(hex:"FBFBF9"))

struct Emblem:View {
    var body:some View {
        ZStack{
            RoundedRectangle(cornerRadius:9).fill(ink)
            HStack(spacing:2){
                ForEach(0..<3) {i in Rectangle().fill(i==1 ? Color.orange:Color.white).frame(width:4,height:17)}
            }.rotationEffect(.degrees(20))
        }.frame(width:33,height:33)
    }
}
final class Thumbnail:NSView {
    var wall:Wall?, covers=[String:String](),revision = -1
    override var isFlipped:Bool{true}
    override func hitTest(_ point:NSPoint)->NSView?{nil}
    override func draw(_ dirtyRect:NSRect){
        guard let wall=wall,let ctx=NSGraphicsContext.current?.cgContext else{return}
        ctx.saveGState()
        ctx.scaleBy(x:bounds.width/Wall.width,y:bounds.height/wall.height)
        wall.draw(covers)
        ctx.restoreGState()
    }
}
struct SmallWall:NSViewRepresentable{
    let wall:Wall,covers:[String:String],revision:Int
    func makeNSView(context:Context)->Thumbnail{Thumbnail()}
    func updateNSView(_ v:Thumbnail,context:Context){
        if v.revision==revision,let old=v.wall,old.project==wall.project,old.index==wall.index,old.count==wall.count,
           old.pageCount==wall.pageCount,old.columns==wall.columns,old.months==wall.months,old.stars==wall.stars,
           old.offset==wall.offset,old.blocks.map(\.movie)==wall.blocks.map(\.movie),v.covers==covers {return}
        v.wall=wall;v.revision=revision;v.covers=covers;v.needsDisplay=true
    }
}
struct TemplateCard:View {
    @ObservedObject var studio:Studio
    let theme:Theme,list:[Film]
    var active:Bool{studio.project.theme==theme}
    var preview:Wall{studio.proof(theme,list:list)}
    var body:some View{
        VStack(spacing:4){
            SmallWall(wall:preview,covers:studio.catalog.covers,revision:studio.revision)
                .frame(width:72,height:96).clipShape(RoundedRectangle(cornerRadius:3))
                .overlay(RoundedRectangle(cornerRadius:3).stroke(.black.opacity(0.1)))
                .padding(3).overlay(RoundedRectangle(cornerRadius:6).stroke(active ? warm : .clear,lineWidth:2))
            Text(theme.rawValue).font(.system(size:11.5,weight:active ? .semibold : .regular)).foregroundStyle(active ? warm:ink)
        }.frame(width:84).contentShape(Rectangle()).help(theme.blurb)
    }
}
struct CompareThemes:View{
    @ObservedObject var studio:Studio
    var body:some View{
        let list=studio.visible
        ScrollView{
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:28),count:3),spacing:28){
                ForEach(Theme.allCases,id:\.self){t in
                    let proof=studio.proof(t,list:list)
                    let active=studio.project.theme==t
                    Button{studio.chooseTheme(t)}label:{
                        VStack(alignment:.leading,spacing:10){
                            Color.clear.aspectRatio(0.75,contentMode:.fit)
                                .overlay(SmallWall(wall:proof,covers:studio.catalog.covers,revision:studio.revision))
                                .shadow(color:.black.opacity(0.16),radius:6,y:3)
                                .padding(4).overlay(RoundedRectangle(cornerRadius:4).stroke(active ? warm:.clear,lineWidth:2))
                            HStack{
                                Text(t.rawValue).font(.system(size:14,weight:.semibold)).foregroundStyle(active ? warm:ink)
                                Spacer()
                                Text("\(proof.pageCount) 页").font(.system(size:12,weight:.medium)).foregroundStyle(.secondary)
                            }
                            Text(t.blurb).font(.system(size:12)).foregroundStyle(.secondary)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }.frame(maxWidth:1100).padding(.horizontal,36).padding(.top,8).padding(.bottom,28).frame(maxWidth:.infinity)
        }
    }
}

struct Overview:View {
    @ObservedObject var studio:Studio
    let pages:[Wall]
    var body:some View{
        ScrollView{
            LazyVGrid(columns:[GridItem(.adaptive(minimum:188,maximum:320),spacing:22)],spacing:22){
                ForEach(pages.indices,id:\.self){i in
                    let page=pages[i]
                    Button {studio.openPage(i)}label:{
                        VStack(spacing:9){
                            Color.clear.aspectRatio(0.75,contentMode:.fit)
                                .overlay(SmallWall(wall:page,covers:studio.catalog.covers,revision:studio.revision))
                                .shadow(color:.black.opacity(0.15),radius:6,y:3)
                                .padding(4).overlay(RoundedRectangle(cornerRadius:4).stroke(i==studio.page ? warm:.clear,lineWidth:2))
                            HStack{
                                Text(String(format:"%02d",i+1)).font(.system(size:13,weight:.semibold,design:.monospaced))
                                Spacer()
                                Text("\(page.blocks.count) 部").foregroundStyle(.secondary)
                                let n=page.blocks.filter{$0.movie.stars==5}.count
                                if n>0 {Text("·  \(n) 部五星").foregroundStyle(warm)}
                            }.font(.system(size:12)).padding(.horizontal,4)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).help("打开第 \(i+1) 页")
                }
            }.padding(.horizontal,28).padding(.top,10).padding(.bottom,25)
        }
    }
}
struct FilmDetail:View {
    @ObservedObject var studio:Studio
    func step(_ delta:Int) {
        let list=studio.visible
        if let i=list.firstIndex(where:{$0.id==studio.selection}),list.indices.contains(i+delta){studio.focus(list[i+delta])}
    }
    var body:some View{
        let list=studio.visible
        VStack(spacing:14){
            if let i=list.firstIndex(where:{$0.id==studio.selection}) {
                let f=list[i]
                HStack{
                    Button{step(-1)}label:{Image(systemName:"chevron.left")}.disabled(i==0).keyboardShortcut(.leftArrow,modifiers:[])
                    Text("\(i+1) / \(list.count)").monospacedDigit().frame(minWidth:82)
                    Button{step(1)}label:{Image(systemName:"chevron.right")}.disabled(i+1==list.count).keyboardShortcut(.rightArrow,modifiers:[])
                    Spacer()
                    Button("完成"){studio.sheet=nil}.keyboardShortcut(.cancelAction)
                }
                Group{
                    if let cover=Pictures.shared.load(f,studio.catalog.covers){
                        Image(nsImage:cover).resizable().interpolation(.high).scaledToFit().shadow(color:.black.opacity(0.2),radius:6,y:3)
                    }else {Text("暂无海报").foregroundStyle(.secondary)}
                }.frame(width:400,height:min(530,max(280,(NSScreen.main?.visibleFrame.height ?? 720)-260)))
                Text(f.title).font(.system(size:18,weight:.semibold)).lineLimit(2).multilineTextAlignment(.center)
                HStack{Text(f.starText).foregroundStyle(warm);Text("·   \(f.date) 标记看过").foregroundStyle(.secondary)}
            }else{Button("关闭"){studio.sheet=nil}}
        }.padding(22).frame(width:458).background(porcelain)
    }
}

struct SelectionBar:View{
    @ObservedObject var studio:Studio
    var block:Block?
    var body:some View{
        HStack(spacing:12){
            if let b=block{
                let f=b.movie
                Text(f.title).bold().lineLimit(1).help(f.title)
                Text(f.starText).foregroundStyle(warm).font(.system(size:11))
                Text(f.date).foregroundStyle(.secondary).monospacedDigit()
                Spacer(minLength:4)
                if !studio.browsing {
                    if studio.project.mode == .all && f.stars==5 {Text("五星已放大").foregroundStyle(warm)}
                    else {Button {studio.enlarge(b)}label:{Label(b.big ? "恢复尺寸":"放大",systemImage:b.big ? "arrow.down.right.and.arrow.up.left":"arrow.up.left.and.arrow.down.right")}}
                    Button("换海报"){studio.replaceCover(f)}
                    if studio.catalog.covers[f.id] != nil {Button("原图"){studio.catalog.covers[f.id]=nil;studio.save();studio.download()}}
                    Button("隐藏"){studio.hide(f.id)}
                }
                Button{studio.selection=nil}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain).foregroundStyle(.secondary)
            }else{
                Spacer()
                if studio.browsing {Text("双击查看完整海报，用方向键翻看下一部").foregroundStyle(.secondary)}
                else {Label("拖动换位    ·    单击编辑    ·    双击查看完整海报",systemImage:"hand.draw").foregroundStyle(.secondary)}
                Spacer()
            }
        }.controlSize(.small).font(.system(size:12)).padding(.horizontal,18).frame(height:45).background(porcelain)
    }
}
struct Gallery:View{
    @ObservedObject var studio:Studio
    var body:some View {
        let pages=studio.walls
        let cur=pages.isEmpty ? nil : pages[min(studio.page,pages.count-1)]
        VStack(spacing:0) {
            HStack(spacing:12){
                if studio.comparing {
                    Label("模板对比",systemImage:"rectangle.grid.3x2").font(.headline)
                    Text("同一份片单的 3:4 首页预览").foregroundStyle(.secondary)
                    Spacer()
                    Button("返回编辑"){studio.comparing=false}.keyboardShortcut(.cancelAction)
                }else{
                Picker("",selection:Binding(get:{studio.paged ? (studio.overview ? 2:1):0},set:{v in
                    studio.paged=v>0;studio.overview=v==2;studio.normalize();studio.jump+=1
                })){
                    Text("整张长图").tag(0)
                    Text("3:4 分页").tag(1)
                    Text("总览").tag(2)
                }.labelsHidden().pickerStyle(.segmented).frame(width:224)
                if studio.overview && studio.paged {
                    Text("共 \(pages.count) 页").foregroundStyle(.secondary)
                }else if pages.count>1 {
                    Button{studio.selection=nil;studio.page-=1}label:{Image(systemName:"chevron.left")}.disabled(studio.page==0)
                    Text("\(studio.page+1) / \(pages.count)").monospacedDigit().font(.caption)
                    Button{studio.selection=nil;studio.page+=1}label:{Image(systemName:"chevron.right")}.disabled(studio.page>=pages.count-1)
                }
                Spacer()
                Button {studio.comparing=true}label:{Label("对比",systemImage:"rectangle.grid.3x2")}.disabled(pages.isEmpty).help("用当前片单对比九款模板")
                if !studio.overview || !studio.paged {
                Button{studio.zoom=max(0.45,studio.zoom-0.1)}label:{Image(systemName:"minus.magnifyingglass")}
                Button("\(Int(round(studio.zoom*100)))%"){studio.zoom=1}.monospacedDigit().frame(minWidth:42).help("恢复默认预览大小")
                Button{studio.zoom=min(2.6,studio.zoom+0.1)}label:{Image(systemName:"plus.magnifyingglass")}
                }
                Button {studio.browsing.toggle()} label:{Label(studio.browsing ? "排版":"浏览",systemImage:studio.browsing ? "slider.horizontal.3":"rectangle.expand.vertical")}.padding(.leading,6)
                }
            }.buttonStyle(.plain).padding(.horizontal,20).frame(height:45).font(.system(size:12,weight:.medium)).background(canvas)
            GeometryReader{geo in
                if studio.comparing {CompareThemes(studio:studio)}
                else if studio.overview && studio.paged && !pages.isEmpty {Overview(studio:studio,pages:pages)}
                else if let wall=cur {
                    let available=max(280,geo.size.width-68)
                    let normal=studio.paged ? min(available,(geo.size.height-38)*0.75) : min(available,studio.browsing ? 1140:760)
                    let w=max(220,normal*studio.zoom)
                    ScrollView([.vertical,.horizontal]){
                        WallView(studio:studio,wall:wall).frame(width:w,height:w*wall.height/Wall.width)
                            .background(Color.white.shadow(.drop(color:.black.opacity(0.17),radius:10,y:5)))
                            .padding(.top,8).padding(.bottom,28).padding(.horizontal,16)
                            .frame(minWidth:geo.size.width,minHeight:geo.size.height,alignment:.top)
                    }.id("\(studio.paged)-\(studio.page)-\(studio.project.span.label)")
                }else {
                    VStack(spacing:15){
                        Image(systemName:"film.stack").font(.largeTitle).foregroundStyle(.secondary)
                        Text("当前范围内没有可显示的影片").font(.headline)
                        Text(studio.catalog.demo ? "先登录豆瓣，或切回今年查看示例。" : "试试同步这个时段，或检查星级和隐藏设置。").foregroundStyle(.secondary)
                        HStack{
                            Button("重置筛选"){studio.change{$0.span.mode = .all;$0.minStars=0;$0.hidden=[]}}
                            Button(studio.catalog.demo ? "登录豆瓣":"同步此时段"){studio.sync()}.buttonStyle(.borderedProminent).tint(green)
                        }
                    }.frame(maxWidth:.infinity,maxHeight:.infinity)
                }
            }.background(canvas)
            Divider()
            if studio.comparing {
                Text("点选喜欢的模板即可应用，片单和自定义排版会保留").font(.system(size:12)).foregroundStyle(.secondary).frame(maxWidth:.infinity).frame(height:45).background(porcelain)
            }else if studio.overview && studio.paged && !pages.isEmpty{
                Label("按海报大小均衡分页    ·    点击任意一页继续编辑",systemImage:"square.grid.2x2")
                    .font(.system(size:12)).foregroundStyle(.secondary).frame(maxWidth:.infinity).frame(height:45).background(porcelain)
            }else{SelectionBar(studio:studio,block:cur?.blocks.first{$0.movie.id==studio.selection})}
        }
    }
}
