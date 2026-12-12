import Cocoa
func paintText(_ str:String,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ pts:CGFloat,_ color:NSColor,_ font:String="",align:CGFloat=0,spacing:CGFloat=0) {
    guard !str.isEmpty,w>0,pts>0 else{return}
    let s=str as NSString
    func attr(_ sz:CGFloat)->[NSAttributedString.Key:Any] {
        let f=NSFont(name:font,size:sz) ?? NSFont.systemFont(ofSize:sz,weight:font=="bold" ? .bold:.regular)
        return [.font:f,.foregroundColor:color,.kern:spacing*sz]
    }
    var a=attr(pts)
    let initial=s.size(withAttributes:a)
    if initial.width>w {a=attr(pts*w/max(initial.width,1)*0.993)}
    let size=s.size(withAttributes:a)
    s.draw(at:CGPoint(x:x+(w-size.width)*align,y:y-size.height*0.5),withAttributes:a)
}
extension Wall {
    func draw(_ covers:[String:String],dirty:CGRect?=nil) {
        let d=project.style,theme=project.theme,span=project.span
        let bg=NSColor(hex:d.background.isEmpty ? theme.bg : d.background)
        let dark=bg.redComponent*0.25+bg.greenComponent*0.65+bg.blueComponent*0.10<0.54
        let ink=NSColor(hex:dark ? "FFF9EF":"181715"),accent=NSColor(hex:dark ? (theme == .blue ? "FFF9EE":"EBB96A"):"AE3526")
        let w=Self.width,p=CGFloat(d.padding),margin=max(p,28),inner=w-margin*2
        bg.setFill();NSRect(x:0,y:0,width:w,height:height).fill()
        if d.header {
            let title=d.text.clean.isEmpty ? theme.title : d.text.clean
            let year=span.yearText
            let base=p
            let tail=height-p-32
            switch theme {
            case .night:
                paintText("\(year)   /   \(title)",margin,base+42,inner-230,48,ink,"Songti SC Bold",spacing:0.12)
                paintText("FILM  LOG",margin,base+44,inner,23,accent,"Georgia-Bold",align:1,spacing:0.17)
                accent.withAlphaComponent(0.72).setFill();NSRect(x:margin,y:base+93,width:inner,height:1.6).fill()
            case .paper:
                let a=year.count>4 ? inner*0.56:inner*0.46
                paintText(year,margin,base+74,a,181,ink,"Bodoni 72 Bold",spacing:-0.055)
                paintText(title,margin+a+28,base+95,inner-a-129,58,ink,"Songti SC Bold",spacing:0.12)
                accent.setFill();NSBezierPath(ovalIn:NSRect(x:w-margin-68,y:base+55,width:65,height:65)).fill()
                ink.setFill();NSRect(x:margin,y:base+181,width:inner,height:2.6).fill()
            case .blue:
                let yy=year.count==4 ? String(year.suffix(2)) : year
                let label="\(title) \(yy)"
                let f=NSFont(name:"HelveticaNeue-CondensedBlack",size:196) ?? .boldSystemFont(ofSize:196)
                let attrs:[NSAttributedString.Key:Any]=[.font:f,.foregroundColor:ink,.kern:-3]
                let native=(label as NSString).size(withAttributes:attrs)
                let gx=NSGraphicsContext.current!.cgContext
                gx.saveGState();gx.translateBy(x:margin-4,y:base-17)
                gx.scaleBy(x:(inner+8)/max(1,native.width),y:260/max(1,native.height))
                (label as NSString).draw(at:.zero,withAttributes:attrs)
                gx.restoreGState()
            }
            let footer="\(span.label)     /     \(count) 部     /     \(String(format:"%02d",index))"
            let fw=min(inner*0.7,CGFloat(footer.count)*16)
            accent.withAlphaComponent(0.85).setFill()
            NSRect(x:margin,y:tail,width:inner-fw-12,height:1.6).fill()
            paintText(footer,margin+inner-fw,tail,fw,22,accent,"Menlo",align:1,spacing:0.025)
        }
        for b in blocks {
            let r=b.rect
            if let dirty=dirty,!dirty.intersects(r.insetBy(dx:0,dy:-labelHeight)){continue}
            let f=b.movie
            if let img=Pictures.shared.load(f,covers) {
                let source=img.size
                let scale=max(r.width/source.width,r.height/source.height)
                let sw=r.width/scale,sh=r.height/scale
                let sourceRect=CGRect(x:(source.width-sw)/2,y:(source.height-sh)/2,width:sw,height:sh)
                img.draw(in:r,from:sourceRect,operation:.sourceOver,fraction:1,respectFlipped:true,hints:[.interpolation:NSImageInterpolation.high])
            }else{
                ink.withAlphaComponent(0.10).setFill();r.fill()
                paintText(f.title,r.minX+r.width*0.07,r.midY,r.width*0.86,r.width*0.110,ink,"Songti SC Bold",align:0.5)
                paintText(f.date,r.minX,r.maxY-r.width*0.18,r.width,r.width*0.065,ink.withAlphaComponent(0.65),"Menlo",align:0.5)
            }
            var y=r.maxY
            if d.showTitle {
                paintText(f.title,r.minX,y+unit*0.079,r.width,unit*0.097,ink,"PingFang SC Semibold")
                y+=unit*0.147
            }
            if d.showStars || d.showDate {
                y+=unit*0.069
                let starWidth=d.showDate ? r.width*0.55:r.width
                if d.showStars {
                    let s=f.stars==0 ? "—" : f.starText+String(repeating:"☆",count:5-max(0,min(5,f.stars)))
                    paintText(s,r.minX,y,starWidth,unit*0.093,accent,"Arial Unicode MS",spacing:0.02)
                }
                if d.showDate {
                    let date=span.yearText.count==4 ? String(f.date.suffix(5)) : f.date
                    let dw=d.showStars ? r.width*0.44:r.width
                    paintText(date.replacingOccurrences(of:"-",with:"."),r.maxX-dw,y,dw,unit*0.079,ink,"Georgia",align:1,spacing:0.04)
                }
            }
        }
    }
    func exportWidth(_ preferred:Int)->Int {
        let ratio=height/Self.width
        return min(preferred,Int(ceil(sqrt(58_000_000/ratio)))-1,Int(64000/ratio))
    }
    func data(_ covers:[String:String],width:Int,png:Bool)throws->Data {
        let real=exportWidth(width)
        guard real>=480 else {throw Note("长图太长。请增加列数，或改为 3:4 分页导出。")}
        let scale=CGFloat(real)/Self.width
        let h=Int(ceil(height*scale))
        guard let c=CGContext(data:nil,width:real,height:h,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue) else {throw Note("图片过大，请选择分页导出。")}
        c.translateBy(x:0,y:CGFloat(h));c.scaleBy(x:scale,y:-scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=NSGraphicsContext(cgContext:c,flipped:true)
        defer{NSGraphicsContext.restoreGraphicsState()}
        draw(covers)
        guard let cg=c.makeImage(),let bytes=NSBitmapImageRep(cgImage:cg).representation(using:png ? .png : .jpeg,properties:[.compressionFactor:0.95]) else {throw Note("图片生成失败。")}
        return bytes
    }
}
