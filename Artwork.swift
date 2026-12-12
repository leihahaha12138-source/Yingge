import Cocoa

struct Palette {
    let color:NSColor, order:Double
    static var saved=[String:Palette]()
    static func sample(_ f:Film,_ covers:[String:String])->Palette {
        let key=covers[f.id] ?? (f.isDemo ? f.id : f.image)
        if let sample=saved[key] {return sample}
        let none=Palette(color:NSColor(hex:"485672"),order:2.0)
        guard let image=Pictures.shared.load(f,covers)?.cgImage(forProposedRect:nil,context:nil,hints:nil) else{return none}
        let n=18
        guard let c=CGContext(data:nil,width:n,height:n,bitsPerComponent:8,bytesPerRow:n*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return none}
        c.interpolationQuality = .medium;c.draw(image,in:CGRect(x:0,y:0,width:n,height:n))
        guard let p=c.data?.assumingMemoryBound(to:UInt8.self) else{return none}
        var buckets=[Double](repeating:0,count:18),lum=0.0
        for i in 0..<(n*n){
            let r=Double(p[4*i])/255,g=Double(p[4*i+1])/255,b=Double(p[4*i+2])/255
            let lo=min(r,g,b),hi=max(r,g,b),delta=hi-lo
            lum+=0.25*r+0.6*g+0.15*b
            if delta<0.067 {continue}
            let h=hi==r ? (g-b)/delta : hi==g ? 2+(b-r)/delta:4+(r-g)/delta
            let j=(Int((h*3).rounded())+18)%18
            buckets[j]+=delta
        }
        let weight=buckets.reduce(0,+)/Double(n*n)
        let dominant=buckets.indices.max{a,b in buckets[a]<buckets[b]} ?? 0
        let hue=Double(dominant)/18,light=lum/Double(n*n)
        let color=NSColor(calibratedHue:hue,saturation:weight<0.04 ? 0.13:0.62,brightness:0.46+0.36*light,alpha:1)
        let value=Palette(color:color,order:weight<0.05 ? 1.1+light : hue+light/19)
        saved[key]=value;return value
    }
}
func line(_ x1:CGFloat,_ y1:CGFloat,_ x2:CGFloat,_ y2:CGFloat,_ col:NSColor,_ thickness:CGFloat=1.5,dash:[CGFloat]=[]){
    let p=NSBezierPath();p.move(to:.init(x:x1,y:y1));p.line(to:.init(x:x2,y:y2));p.lineWidth=thickness
    if !dash.isEmpty {p.setLineDash(dash,count:dash.count,phase:0)}
    col.setStroke();p.stroke()
}
func box(_ rect:CGRect,_ color:NSColor,_ radius:CGFloat=0){
    color.setFill()
    if radius>0 {NSBezierPath(roundedRect:rect,xRadius:radius,yRadius:radius).fill()}else{rect.fill()}
}
func dot(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ color:NSColor){
    color.setFill();NSBezierPath(ovalIn:.init(x:x-r,y:y-r,width:2*r,height:2*r)).fill()
}
func fillGradient(_ r:NSRect,_ a:NSColor,_ b:NSColor,_ angle:CGFloat){
    NSGradient(starting:a,ending:b)?.draw(in:r,angle:angle)
}
func printPoster(_ image:NSImage,in r:CGRect,fit:Bool=false) {
    let src=image.size
    guard src.width>0,src.height>0 else{return}
    if fit {
        let s=min(r.width/src.width,r.height/src.height)
        let sz=CGSize(width:src.width*s,height:src.height*s)
        let dest=NSRect(x:r.midX-sz.width/2,y:r.midY-sz.height/2,width:sz.width,height:sz.height)
        image.draw(in:dest,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:[.interpolation:NSImageInterpolation.high])
    }else{
        let scale=max(r.width/src.width,r.height/src.height)
        let sw=r.width/scale,sh=r.height/scale
        let part=NSRect(x:(src.width-sw)/2,y:(src.height-sh)/2,width:sw,height:sh)
        image.draw(in:r,from:part,operation:.sourceOver,fraction:1,respectFlipped:true,hints:[.interpolation:NSImageInterpolation.high])
    }
}
extension Wall {
    func backdrop(_ bg:NSColor,_ ink:NSColor,_ covers:[String:String],dirty:CGRect?){
        let band=CGRect(x:0,y:0,width:Self.width,height:height)
        box(band,bg)
        switch project.theme {
        case .cinema:
            let hole=NSColor(hex:"D6C6A8")
            let spots=max(4,Int(height/48)),pitch=height/CGFloat(spots)
            for k in 0..<spots {
                let y=(CGFloat(k)+0.5)*pitch
                if let d=dirty, y<d.minY-28 || y>d.maxY+28 {continue}
                for x:CGFloat in [14,Self.width-44] {
                    box(CGRect(x:x,y:y-10,width:30,height:20),hole,5)
                }
            }
        case .neon:
            let a=bg.blended(withFraction:0.47,of:NSColor(hex:"631675")) ?? bg
            fillGradient(.init(x:0,y:0,width:Self.width,height:min(height,960)),a,bg,90)
        case .cover:
            if let film=blocks.first?.movie {
                let blend=Palette.sample(film,covers).color
                let shade=ink.hex=="FFF9EF" ? NSColor.black:NSColor.white
                let a=(bg.blended(withFraction:0.84,of:blend) ?? bg).blended(withFraction:0.23,of:shade) ?? bg
                let hh=min(height,1340)
                fillGradient(.init(x:0,y:0,width:Self.width,height:hh),a,bg,90)
            }
        default:break
        }
    }

    func heading(_ colors:(NSColor,NSColor),covers:[String:String]){
        let theme=project.theme,d=design
        guard d.header else{return}
        let span=project.span,year=span.yearText
        let (ink,accent)=colors
        let w=Self.width,p=CGFloat(d.padding),margin=max(p,theme == .cinema ? 64:30),inner=w-margin*2
        let title=d.text.clean.isEmpty ? theme.title : d.text.clean
        let yy=year.count==4 ? String(year.suffix(2)) : year
        let base=p,tail=height-p-32
        let num=String(format:"%02d",index),all=String(format:"%02d",pageCount)
        let serial=pageCount>1 ? "\(num) / \(all)" : num
        let caption="\(span.label)    /    \(count) 部"
        switch theme {
        case .night:
            paintText("\(year)   /   \(title)",margin,base+42,inner-230,48,ink,"Songti SC Bold",spacing:0.12)
            paintText("FILM  LOG",margin,base+44,inner,23,accent,"Georgia-Bold",align:1,spacing:0.17)
            line(margin,base+93,w-margin,base+93,accent.withAlphaComponent(0.75))
        case .paper:
            let a=year.count>4 ? inner*0.56:inner*0.46
            paintText(year,margin,base+74,a,181,ink,"Bodoni 72 Bold",spacing:-0.055)
            paintText(title,margin+a+28,base+95,inner-a-129,58,ink,"Songti SC Bold",spacing:0.12)
            dot(w-margin-33,base+87,32,accent)
            line(margin,base+181,w-margin,base+181,ink,2.5)
        case .blue:
            let label="\(title) \(yy)"
            let f=NSFont(name:"HelveticaNeue-CondensedBlack",size:196) ?? .boldSystemFont(ofSize:196)
            let attrs:[NSAttributedString.Key:Any]=[.font:f,.foregroundColor:ink,.kern:-3]
            let native=(label as NSString).size(withAttributes:attrs)
            let gx=NSGraphicsContext.current!.cgContext
            gx.saveGState();gx.translateBy(x:margin-4,y:base-17)
            gx.scaleBy(x:(inner+8)/max(1,native.width),y:260/max(1,native.height))
            (label as NSString).draw(at:.zero,withAttributes:attrs)
            gx.restoreGState()
        case .cinema:
            let color=NSColor(hex:ink.hex=="FFF9EF" ? "FFAC35":"994408")
            paintText("35 MM    /    COLOR NEGATIVE",margin,p+15,inner*0.6,20,color,"Menlo-Bold",spacing:0.15)
            paintText("ROLL   \(num)     ▶",margin,p+15,inner,20,color,"Menlo-Bold",align:1,spacing:0.1)
            paintText(title,margin,p+84,inner-290,82,ink,"HelveticaNeue-CondensedBlack",spacing:-0.015)
            paintText(year,w-margin-276,p+84,276,74,color,"Menlo-Bold",align:1,spacing:-0.04)
            line(margin,tail-19,w-margin,tail-19,color)
            paintText("\(caption)   ◀",margin,tail+12,inner*0.65,21,color,"Menlo-Bold",spacing:0.04)
            paintText("FRAME   \(String(format:"%03d",offset+1)) — \(String(format:"%03d",offset+blocks.count))",margin,tail+12,inner,21,color,"Menlo-Bold",align:1)
            return
        case .ticket:
            let red=accent
            let cream=NSColor(hex:"FFF4D9")
            box(.init(x:margin,y:p,width:inner,height:172),red,12)
            let split=w-margin-272
            line(split,p,split,p+172,cream,3,dash:[8,8])
            paintText("A D M I T   O N E     /     C I N E M A",margin+27,p+35,inner-350,22,cream,"AvenirNext-Bold")
            paintText(title,margin+23,p+105,inner-346,82,cream,"PingFangSC-Heavy",spacing:0.045)
            paintText(year,split,p+64,272,71,cream,"HelveticaNeue-CondensedBlack",align:0.5)
            paintText("NO.   \(num)    /    \(all)",split,p+130,272,21,cream,"Menlo-Bold",align:0.5)
            line(margin,p+199,w-margin,p+199,red,2.3,dash:[9,8])
            line(margin,tail-42,w-margin,tail-42,red,2.3,dash:[9,8])
            for corner in [margin,w-margin] {
                dot(corner,p+199,6.5,red);dot(corner,tail-42,6.5,red)
            }
            paintText(caption,margin,tail+4,inner-340,25,red,"Menlo-Bold",spacing:0.065)
            var x=w-margin-324
            for t in 0..<60 where x<w-margin-6 {
                let width=CGFloat((t*7+count+t*t+index)%5+1)
                box(.init(x:x,y:tail-14,width:width,height:43),red);x+=width+2.3
            }
            return
        case .calendar:
            let dark=accent
            paintText(title,margin,p+39,inner*0.57,62,dark,"Songti SC Bold",spacing:0.08)
            paintText("\(year)   /   \(count) 部   /   \(stars) 部五星",margin+inner*0.48,p+46,inner*0.52,26,dark,"Menlo-Bold",align:1)
            line(margin,p+98,w-margin,p+98,dark,1.8)
            let peak=max(1,months.max() ?? 1)
            for j in 0..<12 {
                let v=months[j],x=margin+(CGFloat(j)+0.5)*inner/12
                let mark=CGFloat(v)*70/CGFloat(peak)
                let col=v==peak ? NSColor(hex:"CC572F"):dark
                if v>0{
                    box(CGRect(x:x-14,y:p+224-mark,width:28,height:mark),col,3)
                    paintText("\(v)",x-34,p+207-mark,68,18,col,"Menlo-Bold",align:0.5)
                }else{box(.init(x:x-12,y:p+222,width:24,height:2),dark.withAlphaComponent(0.32))}
                paintText(String(format:"%02d",j+1),x-34,p+243,68,17,ink,"Menlo",align:0.5)
            }
        case .cover:
            let col=ink
            paintText("M O V I N G    P I C T U R E S",margin,p+20,inner*0.65,22,col,"AvenirNext-Bold")
            paintText("VOL.  \(num)    /    \(year)",margin+inner*0.62,p+20,inner*0.38,21,col,"Menlo-Bold",align:1)
            line(margin,p+54,w-margin,p+54,col.withAlphaComponent(0.7),1.5)
            paintText(title,margin-6,p+157,inner-218,138,col,"Songti SC Black",spacing:0.05)
            let cx=w-margin-85
            col.withAlphaComponent(0.85).setStroke()
            let border=NSBezierPath(ovalIn:.init(x:cx-77,y:p+81,width:154,height:154));border.lineWidth=2;border.stroke()
            paintText("\(count)",cx-63,p+139,126,63,col,"Bodoni 72 Bold",align:0.5)
            paintText("F I L M S",cx-63,p+192,126,18,col,"AvenirNext-Bold",align:0.5)
            let featured=blocks.first?.movie.title ?? ""
            paintText("本页开场   /   \(featured)",margin,p+260,inner,22,col,"PingFangSC-Medium",spacing:0.045)
        case .neon:
            let c=NSGraphicsContext.current!.cgContext
            let purple=NSColor(hex:ink.hex=="FFF9EF" ? "E9A6FF":"5A156A"),mint=NSColor(hex:ink.hex=="FFF9EF" ? "8CF6E7":"0C525A")
            c.saveGState();c.setShadow(offset:.zero,blur:23,color:NSColor(hex:"CB29FF").cgColor)
            paintText(title,margin-3,p+78,inner-235,106,purple,"AvenirNext-HeavyItalic",spacing:-0.04)
            paintText(yy,margin+inner-207,p+78,207,96,mint,"AvenirNext-UltraLightItalic",align:1)
            for i in 0...2 {line(margin,p+148+CGFloat(i)*11,w-margin,p+148+CGFloat(i)*11,i==0 ? mint:purple,CGFloat(5-i*2))}
            c.restoreGState()
        case .mosaic:
            paintText(title,margin,p+50,inner-227,58,ink,"PingFangSC-Heavy",spacing:0.02)
            paintText(year,margin+inner-223,p+50,223,44,ink,"HelveticaNeue-Bold",align:1)
        }
        let footer=caption+"    /    "+serial
        let fw=min(inner*0.74,CGFloat(footer.count)*15.3)
        line(margin,tail,w-margin-fw-14,tail,accent.withAlphaComponent(0.78))
        paintText(footer,w-margin-fw,tail,fw,23,accent,"Menlo",align:1,spacing:0.03)
    }
}
