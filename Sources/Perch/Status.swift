import SwiftUI
import ScreenCaptureKit

struct StatusIcon:Identifiable {
    var name:String
    var symbol:String
    var frame:CGRect
    var element:AXUIElement?
    var image:NSImage?
    var id:String {"\(name)-\(frame.minX)"}
}

final class StatusMenus:ObservableObject {
    @Published var icons=[StatusIcon]()
    @Published var trusted=false
    @Published var ready=false
    @Published var note="" {
        didSet {
            guard !test else{return}
            let summary="Accessibility=\(trusted) Capture=\(lastPermission) Found=\(icons.count) Mirrored=\(covers.count) · \(note)"
            if UserDefaults.standard.string(forKey:"MenuDiagnostics") != summary {
                UserDefaults.standard.set(summary,forKey:"MenuDiagnostics")
            }
        }
    }
    @Published var mirror=(UserDefaults.standard.object(forKey:"MirrorStatus") as? Bool ?? true) {
        didSet {UserDefaults.standard.set(mirror,forKey:"MirrorStatus");restore();refresh()}
    }
    var resize:()->Void={}
    var dismiss:()->Void={}
    var covers=[NSPanel]()
    var pending=false
    var lastLayout=[String]()
    var lastPermission=false
    var dirty=true
    var retryAfter=Date.distantPast
    // Watch only status-layer geometry. Never inspect other windows' titles.
    static func signature(_ windows:[[String:Any]],pid:Int32)->[String]{
        windows.compactMap { entry -> String? in
            guard entry["kCGWindowLayer"] as? Int == 25,
                  let owner=entry["kCGWindowOwnerPID"] as? Int32,owner != pid,
                  let id=entry["kCGWindowNumber"] as? Int,
                  let rect=entry["kCGWindowBounds"] as? [String:Any],
                  let h=rect["Height"] as? Double,h<=45,
                  let x=rect["X"] as? Double,let y=rect["Y"] as? Double,
                  let w=rect["Width"] as? Double else{return nil}
            return "\(owner)-\(id)-\(x)-\(y)-\(w)-\(h)"
        }.sorted()
    }
    func watch(){
        guard !test else{return}
        let access=AXIsProcessTrusted()
        if !access {
            if trusted || note.isEmpty {refresh()}
            return
        }
        let permission=mirror && CGPreflightScreenCaptureAccess()
        let list=CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] ?? []
        let current=Self.signature(list,pid:getpid())
        if !trusted || permission != lastPermission || current != lastLayout {
            lastPermission=permission
            lastLayout=current
            // Remove stale masks before any rearranged item can be covered.
            restore()
            dirty=true
            retryAfter=Date().addingTimeInterval(0.9)
        }
        if dirty && !pending {
            dirty=false
            refresh()
        } else if retryAfter != .distantPast && Date()>=retryAfter && !pending {
            retryAfter = .distantPast
            refresh()
        }
    }
    var generation=0
    var test=false
    var width:CGFloat {max(214,icons.reduce(0){$0+$1.frame.width}+24)}
    func restore(){
        generation+=1
        for p in covers {p.orderOut(nil)}
        covers=[]
        ready=false
    }
    func authorize(){
        if !AXIsProcessTrusted() {
            _=AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt":true] as CFDictionary)
        }else if !CGPreflightScreenCaptureAccess(){
            _=CGRequestScreenCaptureAccess()
        }
        refresh()
    }
    static func attribute(_ item:AXUIElement,_ name:String)->CFTypeRef? {
        var result:CFTypeRef?
        AXUIElementCopyAttributeValue(item,name as CFString,&result)
        return result
    }
    static func scan(_ screen:CGRect)->[StatusIcon] {
        var result=[StatusIcon]()
        let sys=["wifi":("Wi-Fi","wifi"),"controlcenter":("Control Center","switch.2"),"now-playing":("Now Playing","play.circle.fill"),"focusmode":("Focus","moon.fill"),"bluetooth":("Bluetooth","antenna.radiowaves.left.and.right"),"sound":("Sound","speaker.wave.2.fill"),"spotlight":("Spotlight","magnifyingglass")]
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy != .prohibited && app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            let root=AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(root,0.12)
            guard let bar=attribute(root,"AXExtrasMenuBar"),let children=attribute(bar as! AXUIElement,"AXChildren") as? [AXUIElement] else{continue}
            for node in children {
                guard let pos=attribute(node,"AXPosition"),let size=attribute(node,"AXSize") else{continue}
                var point=CGPoint.zero,dim=CGSize.zero
                guard AXValueGetValue(pos as! AXValue,.cgPoint,&point),AXValueGetValue(size as! AXValue,.cgSize,&dim),
                      point.x>screen.midX,point.x<screen.maxX,point.y>=screen.minY-1,point.y<screen.minY+20,dim.width>0,dim.width<140,dim.height>0,dim.height<45 else{continue}
                let id=attribute(node,"AXIdentifier") as? String ?? ""
                let key=id.components(separatedBy:".").last ?? ""
                if ["clock","battery"].contains(key) {continue}
                var name=app.localizedName ?? "Menu"
                var symbol="menubar.rectangle"
                if let match=sys[key] {(name,symbol)=match}
                else if name=="TextInputMenuAgent" {name="Emoji & Symbols";symbol="face.smiling"}
                else if name=="Tailscale" {symbol="circle.grid.3x3.fill"}
                else if name=="ChatGPT" {symbol="bubble.left.and.bubble.right.fill"}
                else if let text=attribute(node,"AXDescription") as? String,!text.isEmpty {name=String(text.prefix(50))}
                let box=CGRect(origin:point,size:dim)
                result.append(StatusIcon(name:name,symbol:symbol,frame:box,element:node))
            }
        }
        return result.sorted{$0.frame.minX<$1.frame.minX}
    }
    // Keep ScreenCaptureKit’s default background. A temporary NSColor.cgColor
    // can expire before the framework copies the stream configuration.
    static func captureOptions(width:Int,height:Int,window:Bool)->SCStreamConfiguration {
        let options=SCStreamConfiguration()
        options.width=width
        options.height=height
        options.showsCursor=false
        if window {
            options.ignoreShadowsSingleWindow=true
            options.shouldBeOpaque=false
        }
        return options
    }
    func refresh(){
        guard !test,!pending else{return}
        trusted=AXIsProcessTrusted()
        guard trusted else{restore();icons=[];note="Allow Accessibility to open the original menus.";resize();return}
        guard let s=NSScreen.screens.first(where:{CGDisplayIsBuiltin(($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32) ?? 0) != 0}),
              let display=s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32 else {restore();return}
        let bounds=CGDisplayBounds(display)
        let scale=s.backingScaleFactor,screenFrame=s.frame
        let token=generation
        pending=true
        DispatchQueue.global(qos:.userInitiated).async {
            let items=Self.scan(bounds)
            DispatchQueue.main.async {
                guard token==self.generation else{self.pending=false;return}
                if items.isEmpty {self.restore();self.icons=[];self.pending=false;self.note="No visible menus found.";self.resize();return}
                if self.icons.map(\.id) != items.map(\.id){self.restore();self.icons=items;self.resize()}
                guard self.mirror,!items.isEmpty,CGPreflightScreenCaptureAccess() else {
                    self.pending=false
                    self.icons=items
                    self.note=self.mirror ? "Enable Screen Recording for original artwork and hiding.":"Mirroring off. Original menus remain visible."
                    if self.ready {self.restore()}
                    return
                }
                let current=self.generation
                Task { @MainActor in
                    defer{self.pending=false}
                    do{
                        let content=try await SCShareableContent.excludingDesktopWindows(false,onScreenWindowsOnly:true)
                        guard let displayInfo=content.displays.first(where:{$0.displayID==display}) else{self.restore();return}
                        let windows=content.windows.filter{$0.windowLayer==25 && $0.owningApplication?.processID != getpid() && $0.frame.height<=45}
                        var pairs=[(StatusIcon,SCWindow)]()
                        for item in items {
                            let center=CGPoint(x:item.frame.midX,y:item.frame.midY)
                            if let w=windows.first(where:{$0.frame.contains(center) && $0.frame.width<150}) {pairs.append((item,w))}
                        }
                        guard let first=pairs.first,let last=pairs.last else{self.restore();self.note="Waiting for visible menu bar items.";return}
                        let strip=first.1.frame.union(last.1.frame)
                        let cfg=Self.captureOptions(width:Int(strip.width*scale),height:Int(strip.height*scale),window:false)
                        cfg.sourceRect=strip.offsetBy(dx:-bounds.minX,dy:-bounds.minY)
                        // Each source window has its own transparent surface at the display scale.
                        // Capture just that window to avoid picking up adjacent icons or wallpaper.
                        let own=content.windows.filter{$0.owningApplication?.processID==getpid()}
                        let backdrop=SCContentFilter(display:displayInfo,excludingWindows:own+pairs.map{$0.1})
                        let bg=try await SCScreenshotManager.captureImage(contentFilter:backdrop,configuration:cfg)
                        guard self.generation==current else{return}
                        var updated=items,panels=[NSPanel]()
                        for (var item,w) in pairs {
                            let box=w.frame
                            let crop=CGRect(x:(box.minX-strip.minX)*scale,y:(box.minY-strip.minY)*scale,width:box.width*scale,height:box.height*scale)
                            let source=SCContentFilter(desktopIndependentWindow:w)
                            let options=Self.captureOptions(width:Int(box.width*scale),height:Int(box.height*scale),window:true)
                            guard let icon=try? await SCScreenshotManager.captureImage(contentFilter:source,configuration:options),
                                  let back=bg.cropping(to:crop) else{continue}
                            guard self.generation==current else{return}
                            item.image=NSImage(cgImage:icon,size:box.size)
                            item.frame.size=box.size
                            guard let index=updated.firstIndex(where:{$0.id==item.id}) else {continue}
                            updated[index]=item
                            let rect=CGRect(x:screenFrame.minX+box.minX-bounds.minX,y:screenFrame.maxY-box.maxY+bounds.minY,width:box.width,height:box.height)
                            let p=NSPanel(contentRect:rect,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
                            p.isOpaque=false;p.backgroundColor = .clear;p.hasShadow=false;p.hidesOnDeactivate=false
                            p.ignoresMouseEvents=true;p.level=NSWindow.Level(rawValue:26)
                            p.collectionBehavior=[.canJoinAllSpaces,.stationary,.ignoresCycle]
                            let view=NSImageView(frame:CGRect(origin:.zero,size:box.size))
                            view.image=NSImage(cgImage:back,size:box.size)
                            p.contentView=view
                            panels.append(p)
                        }
                        guard !panels.isEmpty else{self.restore();return}
                        self.icons=updated
                        panels.forEach{$0.orderFrontRegardless()}
                        self.covers.forEach{$0.orderOut(nil)}
                        self.covers=panels
                        self.ready=true;self.note="Automatically mirrored \(panels.count) of \(items.count) menus"
                        self.resize()
                    }catch{self.restore();self.note="Screen capture unavailable. Original menus remain visible."}
                }
            }
        }
    }
    func select(_ icon:StatusIcon){
        guard let item=icon.element else{return}
        dismiss()
        DispatchQueue.main.asyncAfter(deadline:.now()+0.08){
            let result=AXUIElementPerformAction(item,kAXPressAction as CFString)
            if result != .success {self.restore();self.note="Could not open \(icon.name). Original menus restored."}
        }
    }
}
struct StatusRow:View {
    @ObservedObject var status:StatusMenus
    let settings:()->Void
    var body:some View {
        HStack(spacing:0){
            if status.icons.isEmpty || (!status.test && !status.icons.contains(where:{$0.image != nil})) {
                Button(action:settings){Label(!status.trusted ? "Allow Accessibility" : !status.mirror ? "Enable status menus" : !status.lastPermission ? "Allow Screen Recording" : "Loading status menus…",systemImage:"menubar.rectangle").font(.system(size:12,weight:.medium)).padding(.horizontal,9)}
            } else {
                ForEach(status.icons.filter{status.test || $0.image != nil}){item in
                    Button{status.select(item)}label:{
                        Group{
                            if let image=item.image {Image(nsImage:image).renderingMode(.original)}
                            else if status.test {Image(systemName:item.symbol).font(.system(size:16,weight:.medium))}
                        }.frame(width:item.frame.width,height:34).contentShape(Rectangle())
                    }.help(item.name).accessibilityLabel(item.name)
                }
            }
        }.frame(height:36)
    }
}
struct StatusOptions:View {
    @ObservedObject var status:StatusMenus
    var body:some View {
        Section("Status menus"){
            Toggle("Automatically move status icons to the hover panel",isOn:$status.mirror)
            Text(status.note).font(.caption).foregroundStyle(.secondary)
            if !status.trusted || (status.mirror && !status.ready) {
                Button(!status.trusted ? "Allow Accessibility…":"Allow Screen Recording…"){status.authorize()}
            }
            Text("Includes new icons automatically. Date, time and battery stay in the menu bar. Accessibility opens menus. Screen Recording mirrors the menu strip in memory. Turn off to uncover the originals.").font(.caption)
        }
    }
}
