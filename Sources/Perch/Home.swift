import SwiftUI
import Intents

// Drive all corners from the live window height. No phase-dependent
// mask swap at the last frame of a collapse.
struct Notch:Shape {
    let top:CGFloat
    func path(in r:CGRect)->Path{
        let growth=max(0,r.height-top)
        let lower=10+min(14,max(0,growth-36)*0.07)
        return UnevenRoundedRectangle(topLeadingRadius:0,bottomLeadingRadius:lower,
            bottomTrailingRadius:lower,topTrailingRadius:0,style:.continuous).path(in:r)
    }
}
// A square icon frame gives a circle. Only the selected label extends it.
struct TabTarget:Shape {
    static let diameter:CGFloat=36
    func path(in rect:CGRect)->Path {
        Capsule(style:.circular).path(in:rect)
    }
}

struct Island:View {
    @ObservedObject var m:Model
    @ObservedObject var d:Dashboard
    var gap:CGFloat
    var top:CGFloat
    @State var volume:Float=0.5
    @State var slider=false
    @State var minutes=10
    @State var timerOptions=false
    @State var dragging=false
    let icons=["house.fill","shippingbox","square.grid.2x2","clipboard"]
    let names=["Home","Files","Pins","Clipboard"]
    var body:some View {
        VStack(spacing:0){
            HStack(spacing:0){
                HStack(spacing:5){
                    if m.shortcutCount>0 {Image(systemName:"square.2.layers.3d.fill").foregroundStyle(.cyan)}
                    if d.focused {Image(systemName:"moon.fill").foregroundStyle(.purple)}
                    if d.playing {art(21)}
                }.frame(maxWidth:.infinity,alignment:.trailing)
                Color.clear.frame(width:gap+6)
                HStack(spacing:5){
                    if d.playing {Image(systemName:"waveform").symbolEffect(.variableColor.iterative,options:.repeating).foregroundStyle(.pink)}
                    if d.remaining>0 {Label(d.clock(d.remaining),systemImage:"timer").foregroundStyle(.orange)}
                    if d.watchStart != nil {Label(d.clock(d.elapsed),systemImage:"stopwatch").foregroundStyle(.cyan)}
                }.frame(maxWidth:.infinity,alignment:.leading)
            }.font(.system(size:12,weight:.semibold)).monospacedDigit().frame(height:top)
            if m.phase==1 {StatusRow(status:m.statusMenus,settings:m.settings).transition(.identity)}
            if m.phase==2 {
                VStack(spacing:10){
                    toolbar
                    // Keep Home mounted and keep tab changes out of the window animation.
                    ZStack(alignment:.top) {
                        home.opacity(m.tab==0 ? 1:0)
                            .allowsHitTesting(m.tab==0)
                            .accessibilityHidden(m.tab != 0)
                        if m.tab==1 {files}
                        if m.tab>=2 {LibraryView(m:m).id(m.tab)}
                    }
                    .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
                    .transaction { transaction in
                        transaction.animation=nil
                        transaction.disablesAnimations=true
                    }
                }.frame(width:652,height:m.panelHeight-14,alignment:.top)
                    .padding(.bottom,14).transition(.identity)
            }
            Spacer(minLength:0)
        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
        .background(Color.black)
        .preferredColorScheme(.dark).foregroundStyle(.white).buttonStyle(.plain)
        .dropDestination(for:URL.self){urls,_ in
            for url in urls where url.isFileURL && !d.files.contains(url){d.files.append(url)}
            d.store();return true
        }isTargeted:{active in if active {m.dragOpen()}}
    }
    func art(_ n:CGFloat)->some View {
        Group{if let image=d.artwork {Image(nsImage:image).resizable().scaledToFill()} else {Image(systemName:"music.note").foregroundStyle(.pink)}}.frame(width:n,height:n).background(.white.opacity(0.12)).clipShape(.rect(cornerRadius:n*0.21))
    }
    func tool(_ symbol:String,_ help:String,_ active:Bool=false,_ action:@escaping ()->Void)->some View {
        Button(action:action){Image(systemName:symbol).frame(width:30,height:30).background(active ? Color.indigo:.white.opacity(0.09),in:Circle())}.help(help).accessibilityLabel(help)
    }
    var toolbar:some View {
        HStack(spacing:6){
            HStack(spacing:0){
                ForEach(icons.indices,id:\.self){i in
                    Button { m.selectTab(i) } label: {
                        HStack(spacing:0){
                            Image(systemName:icons[i])
                                .frame(width:TabTarget.diameter,height:TabTarget.diameter)
                            if i==m.tab {
                                Text(names[i]).fontWeight(.medium).padding(.trailing,12)
                            }
                        }
                        .background {
                            if i==m.tab {
                                Capsule().fill(.white.opacity(0.19)).frame(height:28)
                            }
                        }
                        .contentShape(.interaction,TabTarget())
                    }
                    .help(names[i])
                    .accessibilityLabel(names[i])
                    .accessibilityAddTraits(i==m.tab ? .isSelected:[])
                }
            }.padding(.horizontal,3).background {
                Capsule().fill(.white.opacity(0.09)).frame(height:34)
            }
            Spacer()
            tool("stopwatch","Start or stop stopwatch",d.watchStart != nil){d.watchStart=d.watchStart==nil ? Date():nil;d.elapsed=0;d.resize()}
            if d.volume() != nil {
                tool("speaker.wave.2.fill","Volume"){volume=d.volume() ?? 0;slider.toggle()}
                    .popover(isPresented:$slider){Slider(value:$volume,in:0...1).frame(width:155).padding().onChange(of:volume){_,v in _=d.volume(v)}}
            }
            tool("cup.and.saucer.fill","Keep awake",d.activity != nil){d.toggleAwake()}
            tool("pin.fill","Keep open",d.pinned){d.pinned.toggle()}
            tool("gearshape.fill","Settings",false,m.settings)
        }.font(.system(size:13)).frame(height:34)
    }
    func card<V:View>(_ label:String,_ symbol:String,_ height:CGFloat,@ViewBuilder content:()->V)->some View{
        VStack(alignment:.leading,spacing:7){
            Label(label,systemImage:symbol).font(.system(size:12,weight:.medium)).foregroundStyle(.white.opacity(0.9))
            content()
        }.padding(12).frame(maxWidth:.infinity,minHeight:height,maxHeight:height,alignment:.topLeading)
            .background(Color(white:0.145),in:.rect(cornerRadius:15))
            .overlay(RoundedRectangle(cornerRadius:15).stroke(.white.opacity(0.08)))
    }
    var home:some View {
        VStack(spacing:8){
            HStack(spacing:8){
                card(Date.now.formatted(.dateTime.month(.wide).year()),"calendar",268){month}
                VStack(spacing:8){
                    card("Weather","cloud.sun",130){weather}
                    card("Timer","timer",130){
                        Button{timerOptions.toggle()}label:{Text(d.remaining>0 ? d.clock(d.remaining):"–:–").font(.title).monospacedDigit()}
                            .help("Custom timer and Pomodoro")
                            .popover(isPresented:$timerOptions){timerOptionsView}
                        if d.remaining==0 {presets} else {controls}
                    }
                }
                card("System","gauge.with.dots.needle.50percent",268){
                    Spacer()
                    HStack{gauge("CPU",d.cpu,.orange);gauge("Memory",d.ram,.purple)}
                    Spacer()
                    ProgressView(value:Double(d.disk),total:100).tint(.cyan)
                    HStack{Text("Disk");Spacer();Text("\(d.disk)%")}
                    Divider()
                    HStack{Text("Network");Spacer();Text(d.network)}
                }
            }.font(.system(size:12))
            if d.showPlayer {player}
        }
    }
    func gauge(_ name:String,_ value:Int,_ tint:Color)->some View{
        VStack{
            ZStack{
                Circle().stroke(.white.opacity(0.12),lineWidth:6)
                Circle().trim(from:0,to:Double(value)/100).stroke(tint,style:StrokeStyle(lineWidth:6,lineCap:.round)).rotationEffect(.degrees(-90))
                Text("\(value)%").bold()
            }.frame(width:64,height:64)
            Text(name).foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity)
    }
    var month:some View {
        let grid=MonthGrid(.now)
        return VStack(spacing:6){
            HStack(spacing:0){
                ForEach(0..<7,id:\.self){i in
                    Text(grid.headings[i]).font(.caption.bold()).foregroundStyle(.secondary).frame(maxWidth:.infinity)
                }
            }
            ForEach(0..<6,id:\.self){row in
                HStack(spacing:0){
                    ForEach(0..<7,id:\.self){column in
                        let day=row*7+column-grid.offset+1
                        let today=day==grid.today
                        Text(day>0 && day<=grid.count ? String(day):"")
                            .font(.system(size:12,weight:today ? .bold:.regular)).monospacedDigit()
                            .frame(width:24,height:24)
                            .background(today ? Color.red:Color.clear,in:Circle())
                            .frame(maxWidth:.infinity)
                    }
                }
            }
            Spacer(minLength:0)
            Button("Open Calendar  ↗"){if let u=URL(string:"ical://"){NSWorkspace.shared.open(u)}}.foregroundStyle(.secondary)
        }.padding(.top,6)
    }
    @ViewBuilder var weather:some View {
        let hours=ForecastHour.nextFive(d.forecast,after:.now)
        if hours.count==5 {
            Spacer(minLength:0)
            HStack(spacing:0){
                ForEach(hours){hour in
                    VStack(spacing:6){
                        Text(hour.date,format:.dateTime.hour()).font(.system(size:10)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.75)
                        Image(systemName:hour.symbol).symbolRenderingMode(.multicolor).font(.system(size:15)).frame(height:18)
                        Text("\(hour.temperature)°").font(.system(size:13,weight:.medium))
                    }.frame(maxWidth:.infinity)
                }
            }
            Spacer(minLength:0)
        } else {
            Spacer(minLength:0)
            Button{d.weather()}label:{Label(d.weatherText,systemImage:"location.fill").foregroundStyle(.cyan)}
            Text("Rounded location shared with Open-Meteo").font(.caption).foregroundStyle(.secondary)
            Spacer(minLength:0)
        }
        Link("Open-Meteo ↗",destination:URL(string:"https://open-meteo.com/")!).font(.system(size:10)).foregroundStyle(.secondary)
    }
    var presets:some View {
        HStack{ForEach([5,10,15,25],id:\.self){n in Button("\(n)m"){d.start(n)}.frame(maxWidth:.infinity).padding(.vertical,5).background(.white.opacity(0.1),in:Capsule())}}
    }
    var controls:some View {
        HStack{
            Button(d.end==nil ? "Resume":"Pause"){d.end=d.end==nil ? Date().addingTimeInterval(Double(d.remaining)):nil}.foregroundStyle(.orange)
            Spacer()
            Button("Reset"){d.end=nil;d.remaining=0;d.pomodoro=false}
        }
    }
    var timerOptionsView:some View {
        VStack(spacing:12){
            Stepper("\(minutes) min",value:$minutes,in:1...180)
            Button("Start countdown"){d.start(minutes);timerOptions=false}
            Button("Pomodoro · 25 / 5"){d.start(25,true);timerOptions=false}
        }.frame(width:170).padding()
    }
    var player:some View {
        HStack{
            art(34)
            VStack(alignment:.leading){Text(d.title.isEmpty ? "No media playing":d.title).bold();Text(d.artist).foregroundStyle(.secondary)}.lineLimit(1)
            Spacer()
            tool("backward.fill","Previous"){d.send(5)}
            tool(d.playing ? "pause.fill":"play.fill","Play or pause"){d.send(2)}
            tool("forward.fill","Next"){d.send(4)}
        }.padding(.horizontal,12).frame(height:50).background(.white.opacity(0.08),in:.rect(cornerRadius:14))
    }
    var files:some View {
        VStack {
            if d.files.isEmpty {Label("Drop files here to keep them within reach",systemImage:"shippingbox").foregroundStyle(.secondary).frame(maxHeight:.infinity)}
            else {
                ScrollView{LazyVStack{
                    ForEach(d.files,id:\.self){u in
                        HStack{
                            Image(nsImage:NSWorkspace.shared.icon(forFile:u.path)).resizable().frame(width:26,height:26)
                            Text(u.lastPathComponent).lineLimit(1)
                            if !FileManager.default.fileExists(atPath:u.path){Text("Unavailable").foregroundStyle(.orange)}
                            Spacer()
                            Button{NSWorkspace.shared.activateFileViewerSelecting([u])}label:{Image(systemName:"magnifyingglass")}
                            Button{d.files.removeAll{$0==u};d.store()}label:{Image(systemName:"xmark.circle")}
                        }.padding(8).background(.white.opacity(0.08),in:.rect(cornerRadius:9)).onDrag{NSItemProvider(object:u as NSURL)}
                    }
                }}
            }
            if d.fileError {Text("Could not save shelf").foregroundStyle(.orange)}
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
}
