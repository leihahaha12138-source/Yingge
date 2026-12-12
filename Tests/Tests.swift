import Cocoa
@main struct Tests {
 static func main()throws{
    setbuf(stdout,nil)
    let html="""
    <html><head><title>example</title></head><body><h1>我的看过 (2)</h1><div class="grid-view">
    <div class="item"><div class="pic"><a href="https://movie.douban.com/subject/1111/"><img src="https://img9.doubanio.com/view/photo/s_ratio_poster/public/abc.webp"/></a></div>
    <div class="info"><ul><li class="title"><a href="/subject/1111/"><em>春风再起时 / When the Spring Returns</em></a></li><li class="intro">2012-05-09</li><li><span class="rating5-t"></span><span class="date">2026-02-01</span></li></ul></div></div>
    <div class="item"><a href="/subject/2222/"><img src="https://example.org/bad.png" alt="黑猫酒店"/></a><span class="date">2025-12-31</span></div>
    <div class="paginator"><span class="next"><a href="?start=15&amp;mode=grid">后页</a></span></div></div></body></html>
    """
    let page=try ReadPage.parse(html)
    precondition(page.next==15 && page.films.count==2)
    precondition(page.films[0].date=="2026-02-01" && page.films[0].title=="春风再起时" && page.films[0].stars==5 && page.films[1].stars==0 && page.films[1].image=="")
    let span=Span(mode:.custom,from:"2026-01-01",to:"2026-02-01")
    var gather=Collector(span:span);let more=try gather.add(page)
    precondition(more && gather.items.count==1)
    do{_=try gather.add(page);fatalError("duplicate")}catch{}
    do{_=try ReadPage.parse("<h1>请登录</h1>");fatalError("gate")}catch{}
    var catalog=Catalog()
    try catalog.merge(page.films,owner:"1234")
    try catalog.merge([page.films[0]],owner:"1234",replace:span)
    precondition(catalog.films.count==2)
    do{try catalog.merge([],owner:"12345");fatalError("account")}catch{}
    let archive=try JSONEncoder().encode(catalog)
    let restored=try JSONDecoder().decode(Catalog.self,from:archive)
    precondition(restored.films==catalog.films)
    let films=Film.examples
    var project=Project()
    project.swap("demo-0","demo-3",films:films)
    precondition(project.visible(films)[0].id=="demo-3")
    project.hidden.insert("demo-3");precondition(project.visible(films).count==19)
    var total=0
    for theme in Theme.allCases {
        var p=Project(theme:theme)
        for paged in [false,true] {
            let ws=Wall.layout(films,p,paged:paged)
            guard let first=ws.first else{fatalError("No pages")}
            let bytes=try first.data([:],width:480,png:true)
            precondition(bytes.count>500)
        }
        var thin=0
        for n in 1...155 {
            for step in [1,2,3,5,8,200] {
                let list=(0..<n).map{Film(id:"\($0)",title:"A",date:"2026-02-01",stars:$0%step==0 ? 5:2,image:"")}
                p.emphasis = .all
                let pages=Wall.layout(list,p,paged:true)
                let counts=pages.map{$0.blocks.count}
                if n>=3 && counts.min()!<3 {thin+=1;if thin<3{print("thin",theme,n,step,counts)}}
                let flat=pages.flatMap{$0.blocks}
                precondition(flat.count==n && flat.allSatisfy{$0.big==($0.movie.stars==5)})
            }
        }
        print(theme.rawValue,"short pages",thin)
        precondition(thin==0)
        for n in [1,2,3,4,5,6,7,9,11,18,31,44,55,79,203,515] {
            let entries=(0..<n).map{Film(id:"\($0)",title:"A",date:"2026-02-01",stars:$0%3==0 ? 5:4,image:"")}
            for c in [0,2,3,4,5,7,10,12] {
                p.emphasis = c.isMultiple(of:3) ? .all:.selected
                p.style.columns=c;p.style.large=Set(entries.enumerated().filter{$0.offset%4==2}.map{$0.element.id})
                for gap in [0,9,40] {
                    p.style.gap=gap;p.style.padding=2*gap;p.style.showTitle=gap>0
                    for paged in [true,false] {
                        let ws=Wall.layout(entries,p,paged:paged)
                        precondition(ws.flatMap{$0.blocks.map{$0.movie.id}}==entries.map{$0.id})
                        if paged && n>2 && ws.contains(where:{$0.blocks.count<3}) {print("tiny",theme,n,c,gap,ws.map{$0.blocks.count});fatalError()}
                        for w in ws {
                            precondition(!paged || w.height==1600)
                            for (j,b) in w.blocks.enumerated() {
                                precondition(b.rect.width>0 && b.rect.height>0)
                                precondition(b.rect.minX >= -0.01 && b.rect.maxX<=1200.01 && b.rect.minY>=0 && b.rect.maxY+w.labelHeight<=w.height+0.01)
                                for other in w.blocks.dropFirst(j+1) {
                                    precondition(!other.rect.intersects(CGRect(x:b.rect.minX+0.01,y:b.rect.minY+0.01,width:b.rect.width-0.02,height:b.rect.height+w.labelHeight-0.02)))
                                }
                            }
                        }
                        total+=1
                    }
                }
            }
        }
    }
    print("PASS",total)
 }
}
