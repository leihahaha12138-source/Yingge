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
        let ink=NSColor(hex:dark ? "FFF9EF":"181715")
        var accent=NSColor(hex:dark ? (theme == .blue ? "FFF9EE":"EBB96A"):"AE3526")
        switch theme {
        case .ticket:accent=NSColor(hex:dark ? "CF5035":"AE3526")
        case .calendar:accent=NSColor(hex:dark ? "CBF3D8":"265442")
        case .neon:accent=NSColor(hex:dark ? "ABEFE8":"6734AE")
        case .cover:accent=ink
        default:break
        }
        backdrop(bg,ink,covers,dirty:dirty)
        heading((ink,accent),covers:covers)
        let ctx=NSGraphicsContext.current!.cgContext
        for (i,b) in blocks.enumerated() {
            let r=b.rect,f=b.movie
            if let dirty=dirty,!dirty.intersects(r.insetBy(dx:-8,dy:-labelHeight-6)){continue}
            let frame=r
            let gap=CGFloat(d.gap)
            if theme == .calendar {
                let w=min(0.032*unit,max(1,gap/3))
                box(CGRect(x:r.minX-w,y:r.minY-w,width:r.width+2*w,height:r.height+2*w+labelHeight),NSColor(hex:dark ? "26342F":"FFFCF7"))
            }
            if theme == .ticket {
                let a=max(1,min(5,gap/4))
                box(r.insetBy(dx:-a,dy:-a),accent)
            }
            if theme == .neon {
                ctx.saveGState()
                ctx.setShadow(offset:.zero,blur:14,color:NSColor(hex:"BE4CFF").withAlphaComponent(0.7).cgColor)
                box(r.insetBy(dx:-2,dy:-2),NSColor(hex:i%2==0 ? "CFA2FF":"8EF3E5"),unit*0.054+2)
                ctx.restoreGState()
            }
            ctx.saveGState()
            if theme == .cinema || theme == .neon {
                let radius=theme == .cinema ? unit*0.029:unit*0.054
                NSBezierPath(roundedRect:r,xRadius:radius,yRadius:radius).addClip()
            }
            if let img=Pictures.shared.load(f,covers) {
                if d.fit==true {
                    box(frame,NSColor.black.withAlphaComponent(0.12))
                    printPoster(img,in:frame,fit:true)
                } else {printPoster(img,in:frame)}
            }else{
                box(r,ink.withAlphaComponent(0.10))
                paintText(f.title,r.minX+r.width*0.07,r.midY,r.width*0.86,r.width*0.110,ink,"Songti SC Bold",align:0.5)
                paintText(f.date,r.minX,r.maxY-r.width*0.18,r.width,r.width*0.065,ink.withAlphaComponent(0.65),"Menlo",align:0.5)
            }
            ctx.restoreGState()
            var y=r.maxY
            let metadataInk=theme == .calendar ? accent:ink
            if d.showTitle {
                paintText(f.title,r.minX,y+unit*0.079,r.width,unit*0.094,metadataInk,"PingFangSC-Semibold")
                y+=unit*0.143
            }
            if d.showStars || d.showDate {
                y+=unit*0.071
                let hasIndex=theme == .cinema && !d.showDate
                let starWidth=(d.showDate || hasIndex) ? r.width*0.54:r.width
                if d.showStars {
                    let s=f.stars==0 ? "—" : f.starText+String(repeating:"☆",count:5-max(0,min(5,f.stars)))
                    paintText(s,r.minX,y,starWidth,unit*0.094,accent,"Arial Unicode MS",spacing:0.02)
                }
                if d.showDate || hasIndex {
                    let date=span.yearText.count==4 ? String(f.date.suffix(5)) : f.date
                    let dw=d.showStars ? r.width*0.445:r.width
                    let str=hasIndex ? String(format:"▶ %03d",offset+i+1) : date.replacingOccurrences(of:"-",with:".")
                    paintText(str,r.maxX-dw,y,dw,unit*0.082,hasIndex ? accent:metadataInk,theme == .paper ? "Georgia":"Menlo",align:1,spacing:0.02)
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
        guard real>0 && (real>=480 || width<480) else {throw Note("长图太长。请增加列数，或改为 3:4 分页导出。")}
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
