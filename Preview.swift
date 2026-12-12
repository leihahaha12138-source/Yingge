import SwiftUI
import Cocoa

final class PrintView:NSView {
    override var isFlipped:Bool {true}
    override var acceptsFirstResponder:Bool{true}
    var wall:Wall!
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
struct TemplateCard:View {
    let theme:Theme
    var active:Bool
    static var previews:[NSImage] = {
        [CGRect(x:12,y:21,width:499,height:730),CGRect(x:521,y:21,width:495,height:730),CGRect(x:1025,y:21,width:501,height:730)].compactMap {r in
            guard let image=Pictures.board?.cropping(to:r) else{return nil}
            return NSImage(cgImage:image,size:.zero)
        }
    }()
    var body:some View{
        VStack(spacing:7){
            let idx=Theme.allCases.firstIndex(of:theme)!
            if Self.previews.indices.contains(idx) {
                Image(nsImage:Self.previews[idx]).resizable().interpolation(.high).frame(width:67,height:96).clipShape(RoundedRectangle(cornerRadius:3))
                    .padding(3).overlay(RoundedRectangle(cornerRadius:6).stroke(active ? warm : .clear,lineWidth:2))
            }
            Text(theme.rawValue).font(.system(size:11.5,weight:active ? .semibold : .regular)).foregroundStyle(active ? warm:ink)
        }.contentShape(Rectangle())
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
                    Button {studio.enlarge(b)}label:{Label(b.big ? "恢复尺寸":"放大",systemImage:b.big ? "arrow.down.right.and.arrow.up.left":"arrow.up.left.and.arrow.down.right")}.disabled(studio.paged && studio.project.style.count(studio.project.theme,studio.visible.count)==2)
                    Button("换海报"){studio.replaceCover(f)}
                    if studio.catalog.covers[f.id] != nil {Button("原图"){studio.catalog.covers[f.id]=nil;studio.save();studio.download()}}
                    Button("隐藏"){studio.hide(f.id)}
                }
                Button{studio.selection=nil}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain).foregroundStyle(.secondary)
            }else{
                Spacer()
                if studio.browsing {Text("点选海报，查看片名、个人星级和标记日期").foregroundStyle(.secondary)}
                else {Label("拖动两张海报换位    ·    点选海报可放大、换图或隐藏",systemImage:"hand.draw").foregroundStyle(.secondary)}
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
                Picker("",selection:$studio.paged){
                    Text("整张长图").tag(false)
                    Text("3:4 分页").tag(true)
                }.labelsHidden().pickerStyle(.segmented).frame(width:174)
                    .onChange(of:studio.paged){_,_ in studio.normalize()}
                if pages.count>1 {
                    Button{studio.selection=nil;studio.page-=1}label:{Image(systemName:"chevron.left")}.disabled(studio.page==0)
                    Text("\(studio.page+1) / \(pages.count)").monospacedDigit().font(.caption)
                    Button{studio.selection=nil;studio.page+=1}label:{Image(systemName:"chevron.right")}.disabled(studio.page>=pages.count-1)
                }
                Spacer()
                Button{studio.zoom=max(0.45,studio.zoom-0.1)}label:{Image(systemName:"minus.magnifyingglass")}
                Button("\(Int(round(studio.zoom*100)))%"){studio.zoom=1}.monospacedDigit().frame(minWidth:42).help("恢复默认预览大小")
                Button{studio.zoom=min(2.6,studio.zoom+0.1)}label:{Image(systemName:"plus.magnifyingglass")}
                Button {studio.browsing.toggle()} label:{Label(studio.browsing ? "排版":"浏览",systemImage:studio.browsing ? "slider.horizontal.3":"rectangle.expand.vertical")}.padding(.leading,6)
            }.buttonStyle(.plain).padding(.horizontal,20).frame(height:45).font(.system(size:12,weight:.medium)).background(canvas)
            GeometryReader{geo in
                if let wall=cur {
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
            SelectionBar(studio:studio,block:cur?.blocks.first{$0.movie.id==studio.selection})
        }
    }
}
