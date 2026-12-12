import Cocoa

struct Block {
    let movie:Film,rect:CGRect,big:Bool
}
struct Wall {
    static let width:CGFloat=1200
    let project:Project,blocks:[Block],height:CGFloat,top:CGFloat,bottom:CGFloat,labelHeight:CGFloat,unit:CGFloat,index:Int,count:Int
    let pageCount:Int,columns:Int,stars:Int,months:[Int],offset:Int
    var design:Design {project.style}
    func hit(_ p:CGPoint)->Block? {blocks.first{$0.rect.contains(p)}}

    // Costs are additive over consecutive slices. Keep the original order across pages.
    static func ranges(_ large:[Bool],cols:Int,rows:Int)->[Range<Int>] {
        let total=large.count, capacity=cols*rows, maxBig=(cols/2)*(rows/2)
        guard total>0 else{return []}
        var cost=Array(repeating:Double.infinity,count:total+1)
        var back=Array(repeating:0,count:total+1)
        cost[0]=0
        for start in 0..<total {
            var slots=0,heroes=0
            for i in start..<min(start+capacity,total) {
                slots+=large[i] ? 4:1
                if large[i] {heroes+=1}
                if slots>capacity || heroes>maxBig {break}
                let number=i+1-start
                let load=Double(slots)/Double(capacity), quantity=Double(number)/Double(capacity)
                // Penalize a sparse last page even when it contains a large poster.
                var value=cost[start]+1.55+load*load+0.62*quantity*quantity
                if number<=2 && total>4 {
                    value += Double(3-number)*(i==total-1 ? 85:10)
                }
                if slots<capacity/3 && i==total-1 {value+=0.32}
                let ideal=(cols-slots%cols)%cols
                value+=Double(ideal)*0.00007
                if value+1e-9 < cost[i+1] {cost[i+1]=value;back[i+1]=start}
            }
        }
        var end=total,pages=[Range<Int>]()
        while end>0 {let start=back[end];pages.append(start..<end);end=start}
        return pages.reversed()
    }
    static func layout(_ films:[Film],_ project:Project,paged:Bool)->[Wall] {
        guard !films.isEmpty else{return []}
        let d=project.style,theme=project.theme
        let pad=CGFloat(d.padding),gap=CGFloat(d.gap)
        let left=theme == .cinema ? max(pad,61):pad
        let head:CGFloat=d.header ? theme.head:0
        let foot:CGFloat=d.header ? theme.foot:0
        let usable=width-2*left,available=1600-head-foot-2*pad
        let ids=project.featured(films)
        let flags=films.map{ids.contains($0.id)}
        let heroCount=flags.filter{$0}.count
        let stars=films.filter{$0.stars==5}.count
        var months=Array(repeating:0,count:12)
        if theme == .calendar {
            for f in films {if let m=Int(f.date.dropFirst(5).prefix(2)),(1...12).contains(m){months[m-1]+=1}}
        }
        var cols=d.count(theme,films.count)
        if d.columns==0 && films.count<=5 && heroCount==0 {cols=films.count<3 ? films.count:films.count<5 ? 2:3}
        if d.columns==0 && heroCount>0 && films.count<=3 {
            cols=films.count==1 ? 2:heroCount==1 ? 3:4
        }
        if paged && heroCount>0 && films.count>3 {cols=max(4,cols)}
        if paged && heroCount>=2 && films.count<=3 {cols=max(4,cols)}
        if paged && heroCount==1 && (2...3).contains(films.count){cols=max(3,cols)}
        if d.columns==0 && heroCount>0 && heroCount*2>=films.count && films.count>3 {cols+=(cols%2)}
        if heroCount>0 {cols=max(cols,2)}
        let caption:CGFloat=(d.showTitle ? 0.143:0)+((d.showStars || d.showDate) ? 0.139:0)
        let ideal=(usable+gap)/CGFloat(cols)-gap
        let nominal=ideal*(1.49+caption)
        var limit=max(1,Int(((available+gap)/(nominal+gap)).rounded()))
        if cols>1 {limit=max(2,limit)}
        if heroCount>0 {limit=max(2,limit)}
        if paged && heroCount>0 && films.count>=4 {
            let most=(cols/2)*(limit/2)
            if most<3 && heroCount>=3 {limit=max(limit,4)}
            if films.count<=5 && heroCount>=3 {cols=max(cols,6);limit=max(limit,4)}
            if films.count<=5 {limit=max(limit,3)}
        }
        if paged && heroCount>=2 && films.count>=3 {limit=max(3,limit)}
        if paged && heroCount==3 && films.count==3 {limit=max(4,limit)}
        if paged && films.count==5 {limit=max(3,limit)}
        let parts=paged ? ranges(flags,cols:cols,rows:limit) : [0..<films.count]
        return parts.enumerated().map{ idx,range in
            let list=Array(films[range]), big=Array(flags[range])
            let nBig=big.filter{$0}.count, nSmall=list.count-nBig
            let area=nSmall+4*nBig
            var cw=cols
            if d.columns==0 && paged {
                // A page with fewer films can use a tighter grid. Prefer the requested density.
                var best=Double.infinity
                for c in (nBig>0 ? 2:1)...cols {
                    let nr=max((area+c-1)/c,nBig==0 ? 0 : 2*((nBig+c/2-1)/(c/2)))
                    let w=(usable+gap)/CGFloat(c)-gap
                    let h=(available+gap)/CGFloat(nr)-gap
                    let ratio=h/w-caption
                    let holes=Double(nr*c-area)/Double(nr*c)
                    let score=abs(log(max(0.01,ratio)/1.49))*0.74 + holes*1.52 + Double(cols-c)*0.049
                    if score<best {best=score;cw=c}
                }
            }
            let rows=max((area+cw-1)/cw,nBig==0 ? 0 : 2*((nBig+cw/2-1)/(cw/2)))
            let maxWidth=(usable+gap)/CGFloat(cw)-gap
            let maxRow=(available+gap)/CGFloat(rows)-gap
            let full=theme == .mosaic && !d.header && d.padding==0
            let unit=paged && !full ? min(maxWidth,maxRow/(1.235+caption)) : maxWidth
            let label=unit*caption
            let row=paged ? (full ? maxRow:min(maxRow,unit*1.72+label)) : unit*1.49+label
            let end=CGFloat(rows)*(row+gap)-gap
            let top=head+pad+(paged ? max(0,(available-end)*0.5):0)
            let h=paged ? 1600:top+end+foot+pad
            let boxes=arrange(list,big:big,cols:cw,rows:rows,unit:unit,row:row,gap:gap,label:label,y0:top,fill:full,justify:paged)
            return Wall(project:project,blocks:boxes,height:h,top:top,bottom:top+end,labelHeight:label,unit:unit,index:idx+1,count:films.count,pageCount:parts.count,columns:cw,stars:stars,months:months,offset:range.lowerBound)
        }
    }

    // Reserve adjacent pairs of rows for large images, then divide the free cells
    // between ordinary posters. A large poster is never split or silently demoted.
    static func arrange(_ films:[Film],big:[Bool],cols:Int,rows:Int,unit:CGFloat,row:CGFloat,gap:CGFloat,label:CGFloat,y0:CGFloat,fill:Bool,justify:Bool)->[Block] {
        let bigs=films.indices.filter{big[$0]},smalls=films.indices.filter{!big[$0]}
        let area=films.count+3*bigs.count
        var rects=Array(repeating:CGRect.zero,count:films.count)
        var bands=[(y:Int,heroes:[Int],free:Int)]()
        var bi=0,y=0
        while y<rows {
            let capacity=(rows-y)/2*(cols/2)
            let remaining=bigs.count-bi
            let needPair=remaining>0 && rows-y>=2 && ((rows-y)%2==0 || ((rows-y-1)/2)*(cols/2)<remaining || bigs[bi]+bi*3<y*cols+cols)
            var taken=[Int]()
            if needPair {
                let required=max(0,remaining-(capacity-cols/2))
                while bi<bigs.count && taken.count<cols/2 {
                    let center=bigs[bi]+bi*3+2
                    if taken.count>=required && center*cols*rows>(y+2)*cols*area {break}
                    taken.append(bigs[bi]);bi+=1
                }
            }
            if taken.isEmpty {
                bands.append((y,[],cols));y+=1
            }else{
                bands.append((y,taken,cols-taken.count*2));y+=2
            }
        }
        var sizes=Array(repeating:0,count:rows)
        for band in bands {sizes[band.y]=band.free;if !band.heroes.isEmpty {sizes[band.y+1]=band.free}}
        var holes=rows*cols-area
        // Balance the short rows, starting from the bottom. Prefer rows without a large block.
        if holes>0 {
            let singleRows=Set(bands.filter{$0.heroes.isEmpty}.map{$0.y})
            let order=sizes.indices.sorted{a,b in
                let x=sizes[a]+(singleRows.contains(a) ? 1:0),z=sizes[b]+(singleRows.contains(b) ? 1:0)
                return x==z ? a>b : x>z
            }
            while holes>0 {
                for i in order where sizes[i]>0 && holes>0 {sizes[i]-=1;holes-=1}
            }
        }
        var si=0
        var heroesDone=0
        for band in bands {
            let yy=y0+CGFloat(band.y)*(row+gap)
            let nh=band.heroes.count
            let double=nh>0
            let maxSmall=double ? max(sizes[band.y],sizes[band.y+1]):sizes[band.y]
            let lonely=double && sizes[band.y]+sizes[band.y+1]==1 && fill
            let occupied=max(1,2*nh+maxSmall)
            let pitch=unit+gap
            let rate=fill ? CGFloat(cols)/CGFloat(occupied) : (justify ? min(1.23,CGFloat(cols)/CGFloat(occupied)) : 1)
            let bandPitch=pitch*rate
            let bandWidth=bandPitch*CGFloat(occupied)-gap
            let left=(width-bandWidth)/2
            let end=left+bandWidth
            let before=band.heroes.first.map{max(0,$0-(si+heroesDone))} ?? 0
            heroesDone+=nh
            let right=double && before>0 && maxSmall>0
            let bx=right ? end+gap-CGFloat(nh*2)*bandPitch:left
            for (j,i) in band.heroes.enumerated(){
                rects[i]=CGRect(x:bx+CGFloat(j*2)*bandPitch,y:yy,width:2*bandPitch-gap,height:row*2+gap-label)
            }
            let freeLeft=right ? left : left+CGFloat(nh*2)*bandPitch
            for t in 0..<(double ? 2:1) {
                let n=sizes[band.y+t]
                if n==0 {continue}
                var part=CGFloat(maxSmall)*bandPitch/CGFloat(n)
                if !fill {part=min(part,pitch*(justify ? 1.27:1))}
                let x=freeLeft+(CGFloat(maxSmall)*bandPitch-CGFloat(n)*part)*0.5
                for col in 0..<n {
                    rects[smalls[si]]=CGRect(x:x+CGFloat(col)*part,y:yy+CGFloat(t)*(row+gap),width:part-gap,height:(lonely ? row*2+gap:row)-label)
                    si+=1
                }
            }
        }
        return films.indices.map{Block(movie:films[$0],rect:rects[$0],big:big[$0])}
    }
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
