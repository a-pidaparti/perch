import AudioToolbox
import SwiftUI
import CoreLocation

import CoreAudio

final class Dashboard:NSObject,ObservableObject,CLLocationManagerDelegate {
    @Published var playing=false; @Published var title=""; @Published var artist=""; @Published var artwork:NSImage?
    @Published var remaining=0
    @Published var elapsed=0
    @Published var end:Date?
    @Published var watchStart:Date?
    @Published var activity:NSObjectProtocol?
    @Published var files=[URL]()
    @Published var fileError=false
    @Published var focused=false
    @Published var pomodoro=false
    @Published var rest=false
    @Published var pinned=false
    var stream:Process?
    var resize:()->Void={}
    var test=false
    func process(_ args:[String])->Process {
        let p=Process()
        p.executableURL=URL(fileURLWithPath:"/usr/bin/perl")
        let base=Bundle.main.resourcePath ?? ""
        p.arguments=[base+"/mediaremote-adapter.pl",base+"/MediaRemoteAdapter.framework"]+args
        p.standardError=FileHandle.nullDevice
        return p
    }
    func send(_ n:Int){try? process(["send",String(n)]).run()}
    func listen(){
        let p=process(["stream","--no-diff","--debounce=100"]),pipe=Pipe()
        stream=p
        p.standardOutput=pipe
        do {try p.run()} catch {return}
        Task {
            do {
                for try await line in pipe.fileHandleForReading.bytes.lines {
                    guard let json=try JSONSerialization.jsonObject(with:Data(line.utf8)) as? [String:Any],let data=json["payload"] as? [String:Any] else{continue}
                    await MainActor.run{self.update(data)}
                }
            }catch{}
        }
    }
    var showPlayer:Bool {playing || !title.isEmpty}
    func update(_ d:[String:Any]){
        let wasVisible=showPlayer
        title=d["title"] as? String ?? ""
        artist=d["artist"] as? String ?? ""
        artwork=(d["artworkData"] as? String).flatMap{Data(base64Encoded:$0)}.flatMap{NSImage(data:$0)}
        let active=d["playing"] as? Bool ?? false
        if playing != active {playing=active;resize()} else if wasVisible != showPlayer {resize()}
    }
    lazy var location=CLLocationManager()
    @Published var forecast=[ForecastHour]()
    @Published var weatherText="Use my location"
    var nextWeather=Date.distantPast
    func refresh(){
        guard !test else{return}
        stats()
        refreshWeather()
    }
    func refreshWeather(){
        guard !test else{return}
        if Date()>=nextWeather && location.authorizationStatus == .authorizedAlways {weather()}
    }
    func weather(){
        location.delegate=self
        nextWeather=Date().addingTimeInterval(1800)
        location.desiredAccuracy=kCLLocationAccuracyThreeKilometers
        weatherText="Locating…"
        if location.authorizationStatus == .notDetermined {location.requestAlwaysAuthorization()}
        else {location.requestLocation()}
    }
    func locationManagerDidChangeAuthorization(_ manager:CLLocationManager){
        if manager.authorizationStatus == .authorizedAlways {manager.requestLocation()}
        else if manager.authorizationStatus == .denied {weatherText="Allow in System Settings"}
    }
    func locationManager(_ manager:CLLocationManager,didFailWithError error:Error){weatherText="Location unavailable · Retry"}
    func locationManager(_ manager:CLLocationManager,didUpdateLocations locations:[CLLocation]){
        guard let c=locations.last?.coordinate else{return}
        let unit=Locale.current.measurementSystem == .us ? "fahrenheit":"celsius"
        let url="https://api.open-meteo.com/v1/forecast?latitude=\((c.latitude*10).rounded()/10)&longitude=\((c.longitude*10).rounded()/10)&hourly=temperature_2m,weather_code,is_day&timeformat=unixtime&forecast_hours=12&temperature_unit="+unit
        weatherText="Loading…"
        URLSession.shared.dataTask(with:URL(string:url)!){data,_,_ in
            let result=data.map(ForecastHour.parse) ?? []
            DispatchQueue.main.async {
                if !result.isEmpty {self.forecast=result}
                self.weatherText="Retry weather"
            }
        }.resume()
    }
    @Published var cpu=0; @Published var ram=0; @Published var disk=0; @Published var network="—"
    var ticks:[UInt32]=[], lastBytes:UInt64=0,lastSample=Date()
    func stats(){
        var info=host_cpu_load_info()
        var n=mach_msg_type_number_t(MemoryLayout.size(ofValue:info)/4)
        _=withUnsafeMutablePointer(to:&info){ptr in ptr.withMemoryRebound(to:integer_t.self,capacity:Int(n)){host_statistics(mach_host_self(),HOST_CPU_LOAD_INFO,$0,&n)}}
        let a=info.cpu_ticks,now=[a.0,a.1,a.2,a.3]
        if !ticks.isEmpty {
            let diff=zip(now,ticks).map{Int($0 &- $1)}
            let total=diff.reduce(0,+)
            if total>0 {cpu=100-diff[2]*100/total}
        }
        ticks=now
        var vm=vm_statistics64()
        var count=mach_msg_type_number_t(MemoryLayout.size(ofValue:vm)/4)
        _=withUnsafeMutablePointer(to:&vm){ptr in ptr.withMemoryRebound(to:integer_t.self,capacity:Int(count)){host_statistics64(mach_host_self(),HOST_VM_INFO64,$0,&count)}}
        ram=min(100,Int(UInt64(vm.active_count+vm.wire_count+vm.compressor_page_count)*UInt64(vm_kernel_page_size)*100/ProcessInfo.processInfo.physicalMemory))
        if let d=try? FileManager.default.attributesOfFileSystem(forPath:NSHomeDirectory()),let total=d[.systemSize] as? Int64,let free=d[.systemFreeSize] as? Int64,total>0 {disk=Int(100-free*100/total)}
        var head:UnsafeMutablePointer<ifaddrs>?
        if getifaddrs(&head)==0,let head {
            defer{freeifaddrs(head)}
            var bytes:UInt64=0
            for p in sequence(first:head,next:{$0.pointee.ifa_next}){
                let e=p.pointee
                if e.ifa_addr?.pointee.sa_family==UInt8(AF_LINK),String(cString:e.ifa_name).hasPrefix("en"),let raw=e.ifa_data {
                    let d=raw.assumingMemoryBound(to:if_data.self).pointee
                    bytes+=UInt64(d.ifi_ibytes)+UInt64(d.ifi_obytes)
                }
            }
            if bytes>=lastBytes,lastBytes>0 {network=ByteCountFormatter.string(fromByteCount:Int64(Double(bytes-lastBytes)/max(0.1,Date().timeIntervalSince(lastSample))),countStyle:.file)+"/s"}
            lastBytes=bytes;lastSample=Date()
        }
    }
}

import Intents
extension Dashboard {
    func volume(_ set:Float?=nil)->Float? {
        var address=AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDefaultOutputDevice,mScope:kAudioObjectPropertyScopeGlobal,mElement:0)
        var device:AudioDeviceID=0,size:UInt32=4
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject),&address,0,nil,&size,&device)==0 else{return nil}
        address.mSelector=kAudioHardwareServiceDeviceProperty_VirtualMainVolume
        address.mScope=kAudioDevicePropertyScopeOutput
        var v:Float=set ?? 0
        if set != nil {AudioObjectSetPropertyData(device,&address,0,nil,size,&v)}
        guard AudioObjectGetPropertyData(device,&address,0,nil,&size,&v)==0 else{return nil}
        return v
    }
    func toggleAwake(){
        if let activity {ProcessInfo.processInfo.endActivity(activity);self.activity=nil}
        else {activity=ProcessInfo.processInfo.beginActivity(options:[.idleDisplaySleepDisabled,.idleSystemSleepDisabled],reason:"Perch Keep Awake")}
    }
    func start(_ minutes:Int,_ focus:Bool=false){
        pomodoro=focus;rest=false;remaining=minutes*60;end=Date().addingTimeInterval(Double(remaining))
    }
    func tick(){
        if let end {
            remaining=max(0,Int(ceil(end.timeIntervalSinceNow)))
            if remaining==0 {
                NSSound.beep()
                self.end=nil
                if pomodoro {rest.toggle();remaining=rest ? 300:1500;self.end=Date().addingTimeInterval(Double(remaining))}
            }
        }
        if let watchStart {elapsed=Int(Date().timeIntervalSince(watchStart))}
    }
    func clock(_ n:Int)->String{String(format:"%02d:%02d",n/60,n%60)}
    var shelfURL:URL {settingsURL.deletingLastPathComponent().appendingPathComponent("shelf.json")}
    func store(){
        guard !test else{return}
        do {
            try FileManager.default.createDirectory(at:shelfURL.deletingLastPathComponent(),withIntermediateDirectories:true)
            try JSONEncoder().encode(files).write(to:shelfURL,options:.atomic)
        } catch {fileError=true}
    }
}
