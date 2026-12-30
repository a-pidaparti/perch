import Intents
import SwiftUI
import ServiceManagement
import UniformTypeIdentifiers

struct Preferences:View {
    @ObservedObject var m:Model
    @State var login=SMAppService.mainApp.status == .enabled
    var body:some View {
        Form {
            StatusOptions(status:m.statusMenus)
            Section("Notch"){
                Button("Allow Focus status…"){INFocusStatusCenter.default.requestAuthorization{_ in }}
                Text("A moon appears when macOS shares that notifications are silenced.").font(.caption)
                Stepper("Hover delay   \(m.config.delay) ms",value:$m.config.delay,in:0...3000,step:10)
                Toggle("Launch at login",isOn:$login).onChange(of:login){_,v in
                    do {if v {try SMAppService.mainApp.register()} else {try SMAppService.mainApp.unregister()}}
                    catch {m.alert("Check Login Items in System Settings")}
                    login=SMAppService.mainApp.status == .enabled
                }
            }
            Section("Pins"){
                ForEach(m.config.pins){p in
                    HStack {
                        Text(p.name).lineLimit(1)
                        Spacer()
                        if p.path==nil {Toggle("Confirm",isOn:Binding(get:{p.confirm},set:{v in
                            if let i=m.config.pins.firstIndex(of:p){m.config.pins[i].confirm=v}
                        }))}
                        Button("Remove"){m.config.pins.removeAll{$0.id==p.id}}
                    }
                }
                HStack{Button("Add app"){m.chooseApp()};Button("Add Shortcut"){m.shortcut()}}
            }
            Section("Clipboard privacy"){
                Toggle("Keep history in memory",isOn:$m.config.enabled)
                Text("Up to 50 items • 100 MB total • 20 MB per item. Cleared on lock or quit. Capture continues with the lid closed while unlocked. App exclusions are best effort.").font(.caption).foregroundStyle(.secondary)
                ForEach(m.config.exclude,id:\.self){id in HStack{Text(id);Spacer();Button("Remove"){m.config.exclude.removeAll{$0==id}}}}
                HStack{Button("Exclude app…"){m.chooseApp(exclude:true)}; Button("Clear history"){m.history=History()}}
            }
            if !m.warning.isEmpty {Text(m.warning).foregroundStyle(.orange)}
            Button("Reveal settings.json"){NSWorkspace.shared.activateFileViewerSelecting([settingsURL])}
        }.formStyle(.grouped).frame(width:460,height:590)
        .onChange(of:m.config){old,c in
            if old.enabled != c.enabled {m.stamp=NSPasteboard.general.changeCount;m.paused=false}
            if !c.enabled && old.enabled {m.history=History()}
            if m.warning.isEmpty {m.save()}
        }
    }
}
struct Thumb:View {
    let data:Data
    @State var img:NSImage?
    var body:some View {
        Group{if let img {Image(nsImage:img).resizable().scaledToFit()} else {Image(systemName:"photo")}}
        .frame(width:28,height:28).task(id:data){
            if let source=CGImageSourceCreateWithData(data as CFData,nil),
               let thumb=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:64] as CFDictionary){
                img=NSImage(cgImage:thumb,size:.zero)
            }
        }
    }
}
struct LibraryView:View {
    @ObservedObject var m:Model
    @FocusState var focus:Bool
    @State var dragging:UUID?
    var body:some View {
        content.onAppear{focus=true}.onChange(of:m.query){m.index=0}
    }
    var content:some View {
        VStack(spacing:10){
            HStack{
                Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                TextField("Search pins and clipboard",text:$m.query).textFieldStyle(.plain).focused($focus).disabled(m.phase != 2)
                    .onSubmit{
                        if m.index<m.pins.count {m.run(m.pins[m.index])}
                        else if m.rows.indices.contains(m.index-m.pins.count){m.copy(m.rows[m.index-m.pins.count])}
                    }
                Button(action:m.settings){Image(systemName:"gearshape")}.help("Settings")
            }.padding(.horizontal,12).frame(height:36).background(.white.opacity(0.09),in:.rect(cornerRadius:11))
            if m.tab==2 { ScrollViewReader{proxy in
                ScrollView(.horizontal){
                    HStack(spacing:6){
                        ForEach(Array(m.pins.enumerated()),id:\.element.id){i,p in
                            Button{m.run(p)}label:{
                                VStack(spacing:4){
                                    if let path=p.path {Image(nsImage:NSWorkspace.shared.icon(forFile:path)).resizable().frame(width:32,height:32)}
                                    else {Image(systemName:"square.2.layers.3d.fill").font(.title).foregroundStyle(.cyan).frame(height:32)}
                                    Text(p.name).font(.caption).lineLimit(1)
                                }.frame(width:69,height:64).background(m.phase==2 && m.index==i ? Color.blue.opacity(0.38):.white.opacity(0.06),in:.rect(cornerRadius:12))
                            }.id(i).help(p.name).onDrag{dragging=p.id;return NSItemProvider(object:p.id.uuidString as NSString)}
                            .dropDestination(for:String.self){ids,_ in
                                guard let dragging,ids.first==dragging.uuidString,let a=m.config.pins.firstIndex(where:{$0.id==dragging}),let b=m.config.pins.firstIndex(of:p) else{return false}
                                m.config.pins.move(fromOffsets:[a],toOffset:b>a ? b+1:b)
                                self.dragging=nil;m.save();return true
                            }
                        }
                        Menu{Button("App…"){m.chooseApp()};Button("Apple Shortcut…"){m.shortcut()}}label:{
                            VStack{Image(systemName:"plus").font(.title2);Text("Add").font(.caption)}.frame(width:66,height:62).background(.white.opacity(0.08),in:.rect(cornerRadius:12))
                        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    }
                }.scrollIndicators(.hidden).frame(height:66).onChange(of:m.index){_,i in proxy.scrollTo(i)}
            }
            }
            if m.tab==3 { HStack{Text("CLIPBOARD").tracking(1.2);Spacer();Text(!m.warning.isEmpty ? "Check settings":m.denied ? "Access denied":!m.config.enabled ? "Off":m.paused ? "Paused":"\(m.history.items.count) / 50")}.font(.caption2.bold()).foregroundStyle(.secondary)
            if m.rows.isEmpty {
                VStack(spacing:8){
                    Image(systemName:"clipboard").font(.title2)
                    Text(!m.query.isEmpty ? "No clipboard matches":m.config.enabled ? "Copied items will appear here":"Enable history in Settings")
                }.foregroundStyle(.secondary).frame(maxHeight:.infinity)
            } else {
                ScrollViewReader{proxy in
                    ScrollView{
                        LazyVStack(spacing:2){
                            ForEach(Array(m.rows.enumerated()),id:\.offset){i,row in
                                Button{m.copy(row)}label:{
                                    HStack{
                                        if case .image(let d)=row,m.phase==2 {Thumb(data:d)}
                                        else {Image(systemName:["Files":"folder","Image":"photo","Link":"link"][row.kind] ?? "text.alignleft").frame(width:28).foregroundStyle(.cyan)}
                                        Text(m.phase==2 ? String(row.label.prefix(180)):row.kind).lineLimit(1)
                                        Spacer()
                                        Image(systemName:m.phase==2 ? "doc.on.doc":"lock").foregroundStyle(.secondary)
                                    }.padding(.horizontal,9).frame(height:39).background(m.phase==2 && m.index==i+m.pins.count ? Color.blue.opacity(0.4):.white.opacity(0.055),in:.rect(cornerRadius:9))
                                }.id(i)
                            }
                        }
                    }.onChange(of:m.index){_,i in proxy.scrollTo(i-m.pins.count)}
                }
            }
            }
        }.buttonStyle(.plain)
    }
}
