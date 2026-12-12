import SwiftUI

struct Tools: View {
    @ObservedObject var studio:Studio
    var p:Project{studio.project}
    var d:Design{p.style}
    var columns:Int{d.count(p.theme,studio.visible.count)}
    func title(_ t:String)->some View {Text(t).font(.system(size:13,weight:.semibold))}
    func slider(_ t:String,_ key:WritableKeyPath<Project,Int>,_ range:ClosedRange<Double>)->some View{
        HStack(spacing:12) {
            Text(t)
            Slider(value:Binding(get:{Double(p[keyPath:key])},set:{v in studio.change(t){$0[keyPath:key]=Int(v.rounded())}}),in:range,step:1).controlSize(.small)
            Text("\(p[keyPath:key])").monospacedDigit().frame(width:21,alignment:.trailing)
        }.font(.system(size:12))
    }
    var templates:some View {
        VStack(spacing:12) {
            HStack{title("海报样式");Spacer()
                Button("重置本款"){studio.change{$0.style = .preset($0.theme)}}.buttonStyle(.plain).font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing:11) {
                ForEach(Theme.allCases,id:\.self){t in
                    Button{studio.change{$0.theme=t}}label:{TemplateCard(theme:t,active:p.theme==t)}.buttonStyle(.plain)
                }
            }
        }
    }
    var arrangement:some View {
        VStack(spacing:12){
            HStack{title("布局");Spacer()
                Button(d.columns==0 ? "自动 · \(columns) 列":"自动列数"){studio.change{$0.style.columns=0}}.buttonStyle(.plain).font(.caption).foregroundStyle(d.columns==0 ? warm:.secondary)
            }
            HStack{
                Text("每行海报").font(.system(size:12));Spacer()
                Stepper(value:Binding(get:{columns},set:{v in studio.change("列数"){$0.style.columns=v}}),in:2...12){Text("\(columns) 列").monospacedDigit().font(.system(size:12,weight:.medium))}.fixedSize()
            }
            slider("间距",\.style.gap,0...40)
            slider("边距",\.style.padding,0...80)
            HStack(spacing:6){
                Text("底色").font(.system(size:12)).fixedSize()
                Spacer()
                ForEach(["171719","F7F0E2","101989","792F30","234841","FFFFFF"],id:\.self){s in
                    Button{studio.change{$0.style.background=s}}label:{
                        Circle().fill(Color(nsColor:NSColor(hex:s))).frame(width:16,height:16).overlay(Circle().stroke(.black.opacity(0.14)))
                            .padding(2).overlay(Circle().stroke((d.background.isEmpty ? p.theme.bg:d.background)==s ? warm:.clear,lineWidth:1.4))
                    }.buttonStyle(.plain)
                }
                ColorPicker("自选",selection:Binding(get:{Color(nsColor:NSColor(hex:d.background.isEmpty ? p.theme.bg:d.background))},set:{v in studio.change("底色"){$0.style.background=NSColor(v).hex}}),supportsOpacity:false).labelsHidden().controlSize(.small).frame(width:40)
            }
            Toggle("自动放大部分五星影片",isOn:studio.bind(\.style.autoHero)).font(.system(size:12)).frame(maxWidth:.infinity,alignment:.leading)
        }
    }
    var labels:some View{
        VStack(alignment:.leading,spacing:11){
            HStack{title("文字与标记");Spacer();Toggle("页眉页脚",isOn:studio.bind(\.style.header)).font(.system(size:12))}
            if d.header {
                TextField(p.theme.title,text:Binding(get:{d.text},set:{v in studio.change("标题"){$0.style.text=String(v.prefix(36))}})).textFieldStyle(.roundedBorder).help("自定义标题，留空使用模板标题")
            }
            HStack{
                Toggle("片名",isOn:studio.bind(\.style.showTitle));Spacer()
                Toggle("我的星级",isOn:studio.bind(\.style.showStars));Spacer()
                Toggle("日期",isOn:studio.bind(\.style.showDate))
            }.font(.system(size:12))
        }
    }
    var filters:some View{
        VStack(alignment:.leading,spacing:12){
            HStack{title("影片");Spacer()
                Button("管理 · 已隐藏 \(p.hidden.count)"){studio.sheet = .manage}.buttonStyle(.plain).font(.caption).foregroundStyle(warm)
            }
            Picker("排序",selection:studio.bind(\.ordering)){
                ForEach(Ordering.allCases,id:\.self){Text($0.rawValue).tag($0)}
            }
            Picker("星级",selection:studio.bind(\.minStars)){
                Text("全部，含未评分").tag(0)
                ForEach(1...5,id:\.self){n in Text(n==5 ? "只看五星":"\(n) 星及以上").tag(n)}
            }
        }.font(.system(size:12))
    }
    var body:some View{
        ScrollView{
            VStack(alignment:.leading,spacing:16){
                templates;Divider();arrangement;Divider();labels;Divider();filters
            }.padding(.horizontal,20).padding(.vertical,18)
        }.frame(width:288).background(porcelain).tint(warm)
    }
}
struct RangePanel:View {
    @ObservedObject var studio:Studio
    var span:Span{studio.project.span}
    func binding(_ start:Bool)->Binding<Date>{
        Binding(get:{Dates.parse(start ? span.from:span.to) ?? Date()},set:{v in studio.change{p in
            let dt=Dates.string(v)
            if start {p.span.from=dt;p.span.to=max(p.span.to,dt)}else{p.span.to=dt;p.span.from=min(p.span.from,dt)}
        }})
    }
    var body:some View{
        HStack(spacing:10){
            Image(systemName:"calendar").foregroundStyle(.secondary)
            Picker("标记日期",selection:studio.bind(\.span.mode)){
                ForEach(Period.allCases,id:\.self){Text($0.rawValue).tag($0)}
            }.labelsHidden().frame(width:94)
            if span.mode == .custom {
                DatePicker("开始",selection:binding(true),displayedComponents:.date).labelsHidden().fixedSize()
                Text("至").foregroundStyle(.secondary)
                DatePicker("结束",selection:binding(false),displayedComponents:.date).labelsHidden().fixedSize()
            }else{
                Text(span.label).monospacedDigit().foregroundStyle(.secondary)
            }
        }.font(.system(size:12))
    }
}
struct TopBar:View {
    @ObservedObject var studio:Studio
    var fileMenu:some View {
        Menu{
            Button("管理影片与隐藏项"){studio.sheet = .manage}
            Button("重试缺失的海报"){studio.download()}.disabled(studio.fetching || studio.catalog.demo)
            Divider()
            Button("导入豆瓣「看过」网页…"){studio.importHTML()}
            Button("备份片单与排版…"){studio.backup()}.disabled(studio.catalog.demo)
            Button("恢复片单与排版…"){studio.restore()}
            Divider()
            Button("使用说明"){studio.sheet = .help}
            Button("结束本次豆瓣登录"){studio.site.logout();studio.status="已结束登录"}
            Button("清空本机片库…",role:.destructive){studio.erase()}
        }label:{Label("片库",systemImage:"film.stack")}.fixedSize()
    }
    var body:some View{
        VStack(spacing:0){
            HStack(spacing:13){
                Emblem()
                VStack(alignment:.leading,spacing:2){
                    Text("映格").font(.system(size:18,weight:.bold)).tracking(2)
                    Text("FRAMEBOOK").font(.system(size:8,weight:.semibold,design:.monospaced)).tracking(1.3).foregroundStyle(.secondary)
                }
                Divider().frame(height:26).padding(.horizontal,3)
                RangePanel(studio:studio)
                Text("\(studio.visible.count) 部").font(.system(size:13,weight:.semibold)).fixedSize()
                Spacer(minLength:0)
                fileMenu
                Button{studio.sync()}label:{Label(studio.catalog.demo ? "登录豆瓣":"同步此时段",systemImage:studio.catalog.demo ? "person.crop.circle":"arrow.triangle.2.circlepath")}
                    .buttonStyle(TopButton(fill:green)).fixedSize()
                Button{studio.sheet = .export}label:{Label("导出",systemImage:"square.and.arrow.up")}
                    .buttonStyle(TopButton(fill:ink)).fixedSize().disabled(studio.visible.isEmpty)
            }.padding(.horizontal,20).frame(height:66)
            Divider()
            HStack(spacing:9){
                Circle().fill(studio.catalog.demo ? warm:green).frame(width:6,height:6)
                if studio.catalog.demo {
                    Text("示例片单").bold()
                    Text("登录后读取所选时段的「看过」记录").foregroundStyle(.secondary)
                }else{
                    Text("本机片库 \(studio.catalog.films.count) 部").bold()
                    Text("·  更新于 \(studio.catalog.synced)   ·   切换时段后可点「同步此时段」").foregroundStyle(.secondary)
                }
                if studio.fetching || studio.exporting {ProgressView().controlSize(.mini)}
                Text(studio.status).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                Button{studio.undo()}label:{Image(systemName:"arrow.uturn.backward")}.keyboardShortcut("z",modifiers:.command).disabled(studio.undoList.isEmpty).help("撤销排版更改")
                Button{studio.redo()}label:{Image(systemName:"arrow.uturn.forward")}.keyboardShortcut("z",modifiers:[.command,.shift]).disabled(studio.redoList.isEmpty).help("重做")
                Divider().frame(height:14)
                Button{studio.sheet = .help}label:{Image(systemName:"questionmark.circle")}
            }.font(.system(size:12)).buttonStyle(.plain).padding(.horizontal,21).frame(height:33)
            Divider()
        }.background(porcelain)
    }
}

struct TopButton:ButtonStyle {
    var fill:Color
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration:Configuration)->some View{
        configuration.label.font(.system(size:13,weight:.semibold)).foregroundStyle(.white)
            .padding(.horizontal,16).frame(height:34)
            .background(fill,in:RoundedRectangle(cornerRadius:9)).opacity(enabled ? (configuration.isPressed ? 0.70 : 1) : 0.4)
    }
}
