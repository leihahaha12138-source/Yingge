import Cocoa

struct Block {
    let movie:Film,rect:CGRect,big:Bool
}
struct Wall {
    static let width:CGFloat=1200
    let project:Project,blocks:[Block],height:CGFloat,top:CGFloat,bottom:CGFloat,labelHeight:CGFloat,unit:CGFloat,index:Int,count:Int
    var design:Design {project.style}
    static func layout(_ films:[Film],_ project:Project,paged:Bool)->[Wall] {
        guard !films.isEmpty else{return []}
        let d=project.style, theme=project.theme
        let cols=d.count(theme,films.count)
        let pad=CGFloat(d.padding),gap=CGFloat(d.gap)
        let head:CGFloat=d.header ? (theme == .night ? 128 : theme == .paper ? 226 : 252) : 0
        let foot:CGFloat=d.header ? 76 : 0
        let usable=width-2*pad
        let cell=(usable-gap*CGFloat(cols-1))/CGFloat(cols)
        let label=cell*((d.showTitle ? 0.147 : 0) + ((d.showStars || d.showDate) ? 0.145 : 0))
        var row=cell*1.49+label
        var top=head+pad
        let available=1600-head-foot-2*pad
        var limit=Int.max
        if paged {
            limit=max(1,Int(((available+gap)/(row+gap)).rounded()))
            let fill=(available+gap)/CGFloat(limit)-gap
            row=min(cell*1.72+label,max(cell*1.22+label,fill))
            if row>fill {limit=max(1,limit-1);row=min((available+gap)/CGFloat(limit)-gap,cell*1.70+label)}
            top+=max(0,(available-(row+gap)*CGFloat(limit)+gap)*0.5)
        }
        let heroes=Set(films.enumerated().filter{$0.element.stars==5 && !d.regular.contains($0.element.id)}.prefix(max(1,(films.count+10)/13)).map{$0.element.id})
        var pages=[Wall](),blocks=[Block](),used=Set<Int>(),cursor=0,rows=0,bigCursor=0
        func finish() {
            if blocks.isEmpty {return}
            let end=top+CGFloat(rows)*(row+gap)-gap
            let dy=paged ? max(0,(1600-foot-pad-end)*0.5) : 0
            let lastX=blocks.map{$0.rect.maxX}.max() ?? 0
            let dx=paged ? max(0,(width-pad-lastX)*0.5) : 0
            let placed=blocks.map{Block(movie:$0.movie,rect:$0.rect.offsetBy(dx:dx,dy:dy),big:$0.big)}
            pages.append(Wall(project:project,blocks:placed,height:paged ? 1600 : end+foot+pad,top:top,bottom:paged ? 1600-foot-pad : end,labelHeight:label,unit:cell,index:pages.count+1,count:films.count))
            blocks=[];used=[];cursor=0;rows=0;bigCursor=0
        }
        for (i,f) in films.enumerated() {
            let big=(d.large.contains(f.id) || (d.autoHero && (heroes.contains(f.id) || (heroes.isEmpty && i==0)) && !d.regular.contains(f.id))) && limit>=2
            let n=big ? 2 : 1
            var x=0,y=0
            while true {
                var pos=big ? max(bigCursor,cursor) : cursor
                var hit=false
                while pos/cols+n<=limit {
                    x=pos%cols;y=pos/cols
                    if !used.contains(pos) && (!big || (x+1<cols && !used.contains(pos+1) && !used.contains(pos+cols) && !used.contains(pos+cols+1))) {hit=true;break}
                    pos+=1
                }
                if hit {
                    if big {bigCursor=pos+1}else{cursor=pos+1}
                    break
                }
                finish()
            }
            for j in y..<(y+n) {for k in x..<(x+n) {used.insert(j*cols+k)}}
            let r=CGRect(x:pad+CGFloat(x)*(cell+gap),y:top+CGFloat(y)*(row+gap),width:CGFloat(n)*(cell+gap)-gap,height:CGFloat(n)*(row+gap)-gap-label)
            blocks.append(Block(movie:f,rect:r,big:big));rows=max(rows,y+n)
        }
        finish()
        return pages
    }
    func hit(_ p:CGPoint)->Block? {blocks.first{$0.rect.contains(p)}}
}
final class Pictures {
    static let shared=Pictures()
    private let cache=NSCache<NSString,NSImage>()
    init(){cache.totalCostLimit=115_000_000}
    static let board:CGImage? = {
        let url=Bundle.main.url(forResource:"SampleBoard",withExtension:"png") ?? URL(fileURLWithPath:"Assets/SampleBoard.png")
        guard let src=CGImageSourceCreateWithURL(url as CFURL,nil) else{return nil}
        return CGImageSourceCreateImageAtIndex(src,0,nil)
    }()
    static func demo(_ i:Int)->CGImage? {
        guard i>=0 && i<20 else{return nil}
        let x=[23,143,263,384][i%4],y=[87,270,449,621,795][i/4]
        let h=[177,173,168,168,168][i/4]
        let r=CGRect(x:x,y:y,width:116,height:h)
        if i==0 {return board?.cropping(to:CGRect(x:1036,y:157,width:242,height:292))}
        if i==7 {return board?.cropping(to:CGRect(x:1301,y:458,width:215,height:295))}
        return board?.cropping(to:r)
    }
    func load(_ f:Film,_ overrides:[String:String])->NSImage? {
        let key=overrides[f.id] ?? (f.isDemo ? f.id : f.image)
        guard !key.isEmpty else{return nil}
        if let im=cache.object(forKey:key as NSString) {return im}
        var cg:CGImage?
        if f.isDemo && overrides[f.id]==nil {cg=Self.demo(Int(f.id.dropFirst(5)) ?? -1)}
        else if let src=CGImageSourceCreateWithURL(Files.url(key) as CFURL,nil) {cg=CGImageSourceCreateImageAtIndex(src,0,nil)}
        guard let img=cg else{return nil}
        let image=NSImage(cgImage:img,size:NSSize(width:img.width,height:img.height))
        cache.setObject(image,forKey:key as NSString,cost:img.width*img.height*4)
        return image
    }
    func clear(){cache.removeAllObjects()}
    static func jpeg(_ data:Data)throws->Data {
        guard data.count<=32_000_000,let source=CGImageSourceCreateWithData(data as CFData,nil),
              let pic=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:1350,kCGImageSourceCreateThumbnailWithTransform:true] as CFDictionary),
              pic.width>=40,pic.height>=40,
              let out=NSBitmapImageRep(cgImage:pic).representation(using:.jpeg,properties:[.compressionFactor:0.93]) else {throw Note("这张图片无法读取，请换一张海报。")}
        return out
    }
}
