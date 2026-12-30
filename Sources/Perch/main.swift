import ScreenCaptureKit
import Intents
import SwiftUI
import ServiceManagement

final class PerchHost:NSHostingView<Island> {
    var pointerChanged:()->Void={}
    private var tracking:NSTrackingArea?
    override func updateTrackingAreas(){
        super.updateTrackingAreas()
        if let tracking {removeTrackingArea(tracking)}
        let area=NSTrackingArea(rect:.zero,options:[.mouseMoved,.mouseEnteredAndExited,.activeAlways,.inVisibleRect,.enabledDuringMouseDrag],owner:self,userInfo:nil)
        addTrackingArea(area)
        tracking=area
    }
    override func mouseExited(with event:NSEvent){pointerChanged();super.mouseExited(with:event)}
    override func mouseMoved(with event:NSEvent){pointerChanged();super.mouseMoved(with:event)}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
}
// The host is laid out once at the larger endpoint. During motion only
// this mask changes, so the toolbar and the screen edge never move.
final class TopAnchor:NSView {
    override var isFlipped:Bool {true}
    let maskLayer=CAShapeLayer()
    init(host:PerchHost){
        super.init(frame:.zero)
        wantsLayer=true
        layer?.mask=maskLayer
        host.autoresizingMask=[.width,.height]
        host.frame=bounds
        addSubview(host)
    }
    required init?(coder:NSCoder){fatalError()}
    func reveal(_ size:CGSize,top:CGFloat,gap:CGFloat){
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        maskLayer.frame=bounds
        let rect=CGRect(x:(bounds.width-size.width)/2,y:0,width:size.width,height:size.height)
        maskLayer.path=Notch(top:top).path(in:rect).cgPath
        maskLayer.opacity=Float(min(1,max(0,max(size.width-gap,size.height-top)/5)))
        CATransaction.commit()
    }
}
final class Panel:NSPanel {
    // A notch overlay deliberately occupies the menu bar's reserved strip.
    override func constrainFrameRect(_ frameRect:NSRect,to screen:NSScreen?)->NSRect {frameRect}
    var acceptsKeys=false
    override var canBecomeKey:Bool {acceptsKeys}
    var click:()->Void={}
    var swallow=false
    var statusRow=false
    var menuAction:()->Void={}
    override func sendEvent(_ event:NSEvent){
        if event.type == .rightMouseDown {menuAction();return}
        if event.type == .leftMouseDown {
            if statusRow && event.locationInWindow.y < 40 {
                swallow=false
                super.sendEvent(event)
                return
            }
            swallow = !acceptsKeys
            if swallow {click();return}
        }
        if event.type == .leftMouseUp && swallow {swallow=false;return}
        super.sendEvent(event)
    }
}
final class Controller:NSObject,NSApplicationDelegate {
    let m=Model()
    let panel=Panel(contentRect:.zero,styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
    var animation:Timer?
    var revealed=CGSize.zero
    var anchor:TopAnchor?
    var verifiedFrames=0
    var prefs:NSWindow?
    var target=NSRect.zero
    var hover:Date?
    var menuOpen=false
    var screenLocked:Bool {
        (CGSessionCopyCurrentDictionary() as? [String:Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }
    var test=CommandLine.arguments.contains("--smoke")
    var top:CGFloat=0,gap:CGFloat=0
    func applicationDidFinishLaunching(_ n:Notification){
        if !test && NSRunningApplication.runningApplications(withBundleIdentifier:"local.ashvin.Perch").count>1 {NSApp.terminate(nil);return}
        panel.isOpaque=false
        panel.backgroundColor = .clear
        panel.hasShadow=false
        panel.level = .statusBar
        panel.hidesOnDeactivate=false
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        panel.click={self.show(2)}
        panel.menuAction={self.menu()}
        m.settings={self.preferences()}
        m.close={self.show(0)}
        m.layout={self.position()}
        let d=m.dashboard
        d.test=test
        m.locked = !test && screenLocked
        m.statusMenus.test=test
        m.statusMenus.resize={self.position()}
        m.statusMenus.dismiss={self.show(0)}
        if test {
            m.statusMenus.icons=["bubble.left.and.bubble.right.fill","circle.grid.3x3.fill","play.circle.fill","moon.fill","face.smiling","wifi","switch.2"].enumerated().map{
                StatusIcon(name:$0.element,symbol:$0.element,frame:CGRect(x:$0.offset*38,y:0,width:38,height:34))
            }
        }else{
            if !m.locked {m.statusMenus.watch()}
            let workspace=NSWorkspace.shared.notificationCenter
            for event in [NSWorkspace.didLaunchApplicationNotification,NSWorkspace.didTerminateApplicationNotification,NSWorkspace.activeSpaceDidChangeNotification] {
                workspace.addObserver(forName:event,object:nil,queue:.main){_ in
                    self.m.statusMenus.dirty=true
                    if !self.m.locked {self.m.statusMenus.watch()}
                }
            }
            Timer.scheduledTimer(withTimeInterval:0.5,repeats:true){_ in
                if !self.m.locked {self.m.statusMenus.watch()}
            }.tolerance=0.05
            Timer.scheduledTimer(withTimeInterval:8,repeats:true){_ in
                if !self.m.locked && self.m.statusMenus.mirror {self.m.statusMenus.refresh()}
            }
        }
        d.resize={self.position()}
        m.dragOpen={self.show(2);self.m.selectTab(1)}
        if !test {
            m.load()
            if m.config.version==1 {
                m.config.version=2
                if m.config.delay==250 {m.config.delay=60}
                m.config.battery=false;m.config.clock=false
                if m.config.asked {m.save()}
            }
            if let data=try? Data(contentsOf:d.shelfURL),let urls=try? JSONDecoder().decode([URL].self,from:data){d.files=urls.filter{$0.isFileURL}}
            d.listen()
            Timer.scheduledTimer(withTimeInterval:1,repeats:true){_ in
                d.tick()
                if self.m.phase==2 && self.m.tab==0 {d.stats();d.refreshWeather()}
                let center=INFocusStatusCenter.default
                let focus=center.authorizationStatus == .authorized && center.focusStatus.isFocused == true
                if focus != d.focused {d.focused=focus}
                self.positionIfNeeded()
            }
        }
        position()
        if test {smoke();return}
        NotificationCenter.default.addObserver(forName:NSApplication.didChangeScreenParametersNotification,object:nil,queue:.main){_ in self.m.statusMenus.restore();self.show(0);self.position();if !self.m.locked {self.m.statusMenus.refresh()}}
        for name in ["com.apple.screenIsLocked","com.apple.screenIsUnlocked"] {
            DistributedNotificationCenter.default().addObserver(forName:.init(name),object:nil,queue:.main){_ in
                self.m.locked=name.hasSuffix("Locked")
                self.m.statusMenus.restore()
                if !self.m.locked {self.m.statusMenus.refresh()}
                self.m.history=History()
                self.m.stamp=NSPasteboard.general.changeCount
                self.show(0)
                self.position()
            }
        }
        NSEvent.addLocalMonitorForEvents(matching:.keyDown){e in
            guard e.window === self.panel,self.m.phase==2 else{return e}
            switch e.keyCode {
            case 53:self.show(0)
            case 125,126:
                self.m.index=max(0,min(self.m.rows.count+self.m.pins.count-1,self.m.index+(e.keyCode==125 ? 1:-1)))
            default:return e
            }
            return nil
        }
        NSEvent.addGlobalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown]){_ in
            if !self.target.contains(NSEvent.mouseLocation) && !self.m.busy && !self.m.dashboard.pinned {self.show(0)}
        }
        Timer.scheduledTimer(withTimeInterval:0.02,repeats:true){_ in self.tick()}.tolerance=0.001
        Timer.scheduledTimer(withTimeInterval:0.4,repeats:true){_ in self.m.capture()}.tolerance=0.08
        Timer.scheduledTimer(withTimeInterval:3,repeats:true){_ in self.m.load()}.tolerance=0.5
        if !m.config.asked && !m.locked {
            m.busy=true
            NSApp.activate(ignoringOtherApps:true)
            let a=NSAlert()
            a.messageText="Welcome to Perch"
            a.informativeText="Hover over the notch to preview. Click for Home. Right-click for settings or quit.\n\nOptional history keeps up to 50 copied items in memory until lock or quit, including when the lid is closed. Sensitive content may be included. macOS may ask for clipboard access. You can enable this later in Settings."
            a.addButton(withTitle:"Enable History")
            a.addButton(withTitle:"Keep Off")
            a.buttons[0].keyEquivalent=""
            a.buttons[1].keyEquivalent="\r"
            m.config.enabled=a.runModal() == .alertFirstButtonReturn
            m.config.asked=true
            m.stamp=NSPasteboard.general.changeCount
            m.save()
            m.busy=false
            NSApp.deactivate()
            panel.orderFrontRegardless()
        }
    }
    func show(_ phase:Int){
        guard phase != m.phase else{return}
        hover=nil
        let hoverChange=(m.phase==1 && phase==0) || (m.phase==0 && phase==1)
        panel.statusRow=phase==1
        if phase==1 {m.statusMenus.refresh()}
        panel.acceptsKeys=phase==2
        if phase==2 {m.selectTab(0);m.dashboard.refresh()}
        if phase==0 {m.dashboard.pinned=false;panel.resignKey();m.query="";m.index=0}
        var transaction=Transaction(animation:nil)
        transaction.disablesAnimations=true
        withTransaction(transaction){m.phase=phase}
        position(hoverChange:hoverChange)
        if phase==2 {
            panel.makeKeyAndOrderFront(nil)
            DispatchQueue.main.asyncAfter(deadline:.now()+0.29){
                if self.m.phase==2 && !self.panel.isKeyWindow && !self.m.busy && !self.menuOpen {
                    self.panel.makeKeyAndOrderFront(nil)
                }
            }
        }
    }
    func applicationWillTerminate(_ notification:Notification){
        if m.dashboard.stream?.isRunning==true {m.dashboard.stream?.terminate()}
    }
    func compactWidth()->CGFloat{
        let d=m.dashboard
        var wing:CGFloat=0
        if d.playing {wing+=30}
        if d.remaining>0 {wing+=78}
        if d.watchStart != nil {wing+=78}
        wing=max(wing,(d.playing ? 28:0)+(d.focused ? 22:0)+(m.shortcutCount>0 ? 22:0))
        let resting=wing==0 ? gap : gap+24+2*wing
        return m.phase==1 ? max(resting+12,m.statusMenus.width):resting
    }
    func positionIfNeeded(){
        if m.phase != 2 && compactWidth() != target.width {position()}
    }
    func position(hoverChange:Bool=false){
        guard !m.locked,let s=NSScreen.screens.first(where:{
            guard let id=$0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32 else{return false}
            return CGDisplayIsBuiltin(id) != 0
        }) else {animation?.invalidate();target = .zero;panel.orderOut(nil);return}
        let h=max(24,s.safeAreaInsets.top)
        let g=max(130,(s.auxiliaryTopRightArea?.minX ?? 0)-(s.auxiliaryTopLeftArea?.maxX ?? 0))
        if top != h || gap != g || panel.contentView == nil {
            top=h;gap=g
            let view=PerchHost(rootView:Island(m:m,d:m.dashboard,gap:g,top:h))
            if !test {
                view.pointerChanged={ [weak self] in
                    guard let self,self.m.phase==1 else{return}
                    self.tick()
                }
            }
            view.sizingOptions=[]
            anchor=TopAnchor(host:view)
            panel.contentView=anchor
        }
        let w:CGFloat=m.phase==2 ? 700:compactWidth()
        let height=h+(m.phase==2 ? m.panelHeight:(m.phase==1 ? 38:0))
        let center:CGFloat
        if let left=s.auxiliaryTopLeftArea,let right=s.auxiliaryTopRightArea {
            center=(left.maxX+right.minX)/2
        }else{center=s.frame.midX}
        let next=NSRect(x:center-w/2,y:s.frame.maxY-height,width:w,height:height)
        guard next != target || !panel.isVisible else{return}
        target=next
        animation?.invalidate()
        guard let anchor else{return}
        let from=revealed
        func settle(){
            if panel.frame != next {panel.setFrame(next,display:false)}
            revealed=next.size
            anchor.reveal(next.size,top:top,gap:gap)
            panel.displayIfNeeded()
        }
        if !panel.isVisible || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            settle()
        } else {
            let height=max(from.height,next.height)
            let width=max(from.width,next.width)
            let fixed=NSRect(x:center-width/2,y:s.frame.maxY-height,width:width,height:height)
            panel.setFrame(fixed,display:false)
            let start=hoverChange ? CGSize(width:width,height:from.height):from
            revealed=start
            anchor.reveal(start,top:h,gap:g)
            panel.displayIfNeeded()
            let begin=ProcessInfo.processInfo.systemUptime
            let duration=hoverChange ? 0.26:(abs(next.height-from.height)<12 ? 0.16:0.26)
            let timer=Timer(timeInterval:1/90,repeats:true){[weak self] timer in
                guard let self else {timer.invalidate();return}
                let t=min(1,(ProcessInfo.processInfo.systemUptime-begin)/duration)
                let k=1-pow(1-t,3)
                let endWidth=hoverChange ? width:next.width
                let visible=CGSize(width:start.width+(endWidth-start.width)*k,
                                   height:start.height+(next.height-start.height)*k)
                self.revealed=visible
                anchor.reveal(visible,top:h,gap:g)
                if hoverChange && next.height<=h && next.width==g {
                    // Fade the last visible sliver into the physical cutout.
                    CATransaction.begin()
                    CATransaction.setDisableActions(true)
                    anchor.maskLayer.opacity=Float(min(1,max(0,(visible.height-h)/6)))
                    CATransaction.commit()
                }
                if self.test {
                    let path=anchor.maskLayer.path!.boundingBoxOfPath
                    precondition(abs(self.panel.frame.maxY-next.maxY)<0.01)
                    precondition(abs(path.minY)<0.01 && abs(path.height-visible.height)<0.1)
                    if hoverChange {precondition(path.width==width)}
                    self.verifiedFrames+=1
                }
                if t>=1 {timer.invalidate();settle()}
            }
            RunLoop.main.add(timer,forMode:.common)
            animation=timer
        }
        if !panel.isVisible {panel.orderFrontRegardless()}
    }
    func tick(at point:CGPoint=NSEvent.mouseLocation){
        guard !menuOpen,!m.busy,!target.isEmpty else{return}
        if m.phase==1 {
            // SwiftUI measures down from the top. Screen coordinates run upward.
            let local=CGPoint(x:point.x-target.minX,y:target.maxY-point.y)
            if !Notch(top:top).path(in:CGRect(origin:.zero,size:target.size)).contains(local) {show(0)}
            return
        }
        guard m.phase==0,target.contains(point) else {hover=nil;return}
        if hover==nil {hover=Date()}
        if Date().timeIntervalSince(hover!) >= Double(m.config.delay)/1000 {show(1)}
    }
    @objc func preferences(){
        show(0)
        if prefs==nil {
            let w=NSWindow(contentViewController:NSHostingController(rootView:Preferences(m:m)))
            w.title="Perch Settings"
            w.styleMask=[.titled,.closable]
            w.isReleasedWhenClosed=false
            w.center()
            prefs=w
        }
        NSApp.activate(ignoringOtherApps:true)
        prefs?.makeKeyAndOrderFront(nil)
    }
    @objc func toggle(){
        if !m.config.enabled {preferences();return}
        m.paused.toggle()
        m.stamp=NSPasteboard.general.changeCount
    }
    @objc func clear(){m.history=History()}
    func menu(){
        menuOpen=true
        defer{menuOpen=false}
        let menu=NSMenu()
        for (name,action) in [("Perch Settings…",#selector(preferences)),(m.paused ? "Resume History":"Pause History",#selector(toggle)),("Clear History",#selector(clear)),("Quit Perch",#selector(NSApplication.terminate(_:)))]{
            let item=menu.addItem(withTitle:name,action:action,keyEquivalent:"")
            item.target=name=="Quit Perch" ? NSApp:self
        }
        menu.popUp(positioning:nil,at:NSEvent.mouseLocation,in:nil)
    }
    func smoke(){
        m.config.enabled=true;m.battery="87%";m.time="9:41 AM";m.history.add(.text("Synthetic test item"))
        let privateBoard=NSPasteboard.withUniqueName()
        defer {privateBoard.releaseGlobally()}
        m.board=privateBoard
        m.stamp=privateBoard.changeCount
        privateBoard.clearContents()
        privateBoard.setString("example",forType:.string)
        m.capture()
        precondition(m.history.items.first == .text("example"))
        privateBoard.clearContents()
        privateBoard.setString("private",forType:.string)
        privateBoard.setString("",forType:.init("org.nspasteboard.ConcealedType"))
        m.capture()
        precondition(m.history.items.count==2)
        m.copy(.text("example"))
        m.capture()
        precondition(privateBoard.string(forType:.string)=="example" && m.history.items.count==2)
        privateBoard.clearContents()
        privateBoard.writeObjects([Bundle.main.bundleURL as NSURL])
        m.capture()
        if case .files = m.history.items.first {} else {fatalError("File capture")}
        privateBoard.clearContents()
        privateBoard.setData(Data(count:20_000_001),forType:.tiff)
        m.capture()
        precondition(m.history.items.count==3)
        let icon=NSImage(size:NSSize(width:32,height:32),flipped:false){rect in NSColor.cyan.setFill();rect.fill();return true}
        privateBoard.clearContents()
        privateBoard.setData(icon.tiffRepresentation!,forType:.tiff)
        m.capture()
        if case .image = m.history.items.first {} else {fatalError("Small TIFF capture")}
        m.copy(m.history.items[0])
        precondition(privateBoard.data(forType:.tiff) != nil)
        for single in [true,false] {
            let cfg=autoreleasepool {StatusMenus.captureOptions(width:76,height:68,window:single)}
            let copy=cfg.copy() as! SCStreamConfiguration
            precondition(copy.width==76 && copy.height==68)
        }
        print("Menu capture configuration copy passed")
        let side=TabTarget.diameter
        let targets=(0..<4).map{ TabTarget().path(in:CGRect(x:CGFloat($0)*side,y:0,width:side,height:side)) }
        for (i,target) in targets.enumerated() {
            let x=CGFloat(i)*side+side/2
            for dx in [-15.0,0,15.0] {
                let point=CGPoint(x:x+dx,y:side/2)
                precondition(target.contains(point) && targets.filter{$0.contains(point)}.count==1)
            }
            precondition(target.contains(CGPoint(x:x,y:3)))
            precondition(!target.contains(CGPoint(x:x-side/2+1,y:1)))
        }
        precondition(TabTarget().path(in:CGRect(x:0,y:0,width:96,height:side)).contains(CGPoint(x:75,y:18)))
        print("Four circular tab targets and active label passed")
        print("Private pasteboard tests passed")
        func window(_ id:Int,_ x:Double,_ owner:Int32=42)->[String:Any] {
            ["kCGWindowLayer":25,"kCGWindowOwnerPID":owner,"kCGWindowNumber":id,
             "kCGWindowBounds":["X":x,"Y":0.0,"Width":38.0,"Height":34.0]]
        }
        let original=StatusMenus.signature([window(1,1200)],pid:7)
        let added=StatusMenus.signature([window(1,1200),window(2,1162)],pid:7)
        precondition(original.count==1 && added.count==2 && original != added)
        precondition(original==StatusMenus.signature([window(1,1200),window(3,900,7)],pid:7))
        precondition(original != StatusMenus.signature([window(1,1100)],pid:7))
        print("Menu addition, removal, position and self-exclusion checks passed")
        m.dashboard.stats()
        if CommandLine.arguments.contains("--populated") {
            m.dashboard.forecast=[0,2,3,61,71,0].enumerated().map{i,code in
                ForecastHour(date:Date().addingTimeInterval(Double((i+1)*3600)),temperature:52-i,code:code,day:false)
            }
            m.dashboard.update(["playing":true,"title":"Example","artist":"Test player"])
            m.dashboard.focused=true
            m.dashboard.start(5)
        }
        let before=NSWorkspace.shared.frontmostApplication?.processIdentifier
        print("Closed",target)
        precondition(!target.isEmpty)
        if !m.dashboard.playing {precondition(target.width==gap && target.height==top)}
        show(1)
        DispatchQueue.main.asyncAfter(deadline:.now()+0.4){
            if CommandLine.arguments.contains("--snapshot"),let view=self.panel.contentView,let rep=view.bitmapImageRepForCachingDisplay(in:view.bounds){
                view.cacheDisplay(in:view.bounds,to:rep)
                try? rep.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:"work/hover.png"))
            }
            print("Preview",self.target,"key",self.panel.isKeyWindow,"focus preserved",before==NSWorkspace.shared.frontmostApplication?.processIdentifier)
            precondition(!self.panel.isKeyWindow)
            let preview=self.target
            for x in [preview.minX+0.5,preview.maxX-0.5] {
                self.tick(at:CGPoint(x:x,y:preview.maxY-0.5))
                precondition(self.m.phase==1)
            }
            self.tick(at:CGPoint(x:preview.midX,y:preview.minY+17))
            precondition(self.m.phase==1)
            self.tick(at:CGPoint(x:preview.minX+1,y:preview.minY+1))
            precondition(self.m.phase==0 && self.target.height==self.top && (self.animation?.isValid == true || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion))
            DispatchQueue.main.asyncAfter(deadline:.now()+0.35){
            precondition(self.panel.frame.size==self.target.size)
            if !self.m.dashboard.playing {precondition(self.panel.frame.size==CGSize(width:self.gap,height:self.top))}
            print("Settled frame",self.panel.frame,"top-anchored animation samples",self.verifiedFrames)
            self.show(1)
            self.tick(at:CGPoint(x:preview.midX,y:preview.minY-1))
            precondition(self.m.phase==0 && self.target.height==self.top)
            print("Rounded rectangle corners, row retention and immediate collapse start passed")
            self.show(2)
            self.tick(at:.zero)
            precondition(self.m.phase==2)
            DispatchQueue.main.asyncAfter(deadline:.now()+0.4){
                if CommandLine.arguments.contains("--snapshot"),let view=self.panel.contentView,let rep=view.bitmapImageRepForCachingDisplay(in:view.bounds){
                    view.cacheDisplay(in:view.bounds,to:rep)
                    try? rep.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:"work/preview.png"))
                }
                let homeFrame=self.target
                let oldAnimation=self.animation
                self.m.selectTab(0)
                precondition(self.target==homeFrame && self.animation===oldAnimation)
                let originalFrame=self.panel.frame
                let host=self.panel.contentView!
                for tab in [1,0,2,0,3,0,0] {
                    self.m.selectTab(tab)
                    // Allow multiple actual display passes per tab instead of
                    // letting SwiftUI coalesce all selections into one update.
                    for _ in 0..<8 {
                        RunLoop.main.run(until:Date().addingTimeInterval(0.025))
                        host.layoutSubtreeIfNeeded()
                        host.displayIfNeeded()
                        precondition(self.panel.frame==originalFrame && self.animation===oldAnimation)
                        precondition(self.m.phase==2 && self.m.tab==tab)
                    }
                    precondition(self.panel.contentView===host && self.m.phase==2)
                    precondition(self.panel.frame==originalFrame && self.target==homeFrame)
                    precondition(self.animation===oldAnimation && self.animation?.isValid != true)
                    precondition(self.top+self.m.panelHeight==homeFrame.height)
                }
                print("All tab round trips retained the original frame and hosting view without restarting animation.")
                print("Active",self.panel.isKeyWindow,"responder",String(describing:type(of:self.panel.firstResponder)))
                if self.screenLocked {print("Mac locked: keyboard focus check skipped")} else {precondition(self.panel.isKeyWindow,"canBecomeKey=\(self.panel.canBecomeKey), visible=\(self.panel.isVisible), active=\(NSApp.isActive)")}
                self.show(0)
                self.m.dashboard.start(5)
                self.m.dashboard.focused=true
                self.m.dashboard.update(["playing":true,"title":"Example"])
                print("Combined",self.target)
                precondition(self.target.width>self.gap+180)
                print("Dismissed",self.panel.isKeyWindow)
                DispatchQueue.main.asyncAfter(deadline:.now()+0.4){
                    if CommandLine.arguments.contains("--snapshot"),let view=self.panel.contentView,let rep=view.bitmapImageRepForCachingDisplay(in:view.bounds){
                        view.cacheDisplay(in:view.bounds,to:rep)
                        try? rep.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:"work/closed.png"))
                    }
                    precondition(self.panel.frame.height==self.top)
                    self.m.dashboard.remaining=0
                    self.m.dashboard.focused=false
                    self.m.dashboard.update([:])
                    self.position()
                    precondition(self.target.width==self.gap)
                    NSApp.terminate(nil)
                }
            }
            }
        }
    }
}
let app=NSApplication.shared
let controller=Controller()
app.setActivationPolicy(.accessory)
app.delegate=controller
app.run()
