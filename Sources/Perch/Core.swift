import Foundation
struct Pin: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var path: String?
    var confirm = false
}
struct Config: Codable, Equatable {
    var version = 1
    var pins = [Pin]()
    var battery = false, clock = false, delay = 60
    var enabled = false, asked = false
    var exclude = [String]()
    static func read(_ data: Data) throws -> Self {
        let c = try JSONDecoder().decode(Self.self, from:data)
        guard (1...2).contains(c.version), (0...3000).contains(c.delay),
              Set(c.pins.map(\.id)).count == c.pins.count,
              c.pins.allSatisfy({ !$0.name.isEmpty && ($0.path == nil || ($0.path!.hasPrefix("/") && $0.path!.hasSuffix(".app"))) })
        else { throw CocoaError(.fileReadCorruptFile) }
        return c
    }
}
enum Payload: Equatable {
    case text(String), image(Data), files([URL])
    var kind: String {
        switch self {
        case .text(let s): return s.hasPrefix("http://") || s.hasPrefix("https://") ? "Link":"Text"
        case .image: return "Image"
        case .files: return "Files"
        }
    }
    var label: String {
        switch self {
        case .text(let s): return s
        case .files(let urls): return urls.map(\.lastPathComponent).joined(separator:", ")
        case .image: return "Image"
        }
    }
    var size: Int {
        switch self {
        case .text(let s): return s.utf8.count
        case .image(let d): return d.count
        case .files(let urls): return urls.reduce(0){$0+$1.absoluteString.utf8.count}
        }
    }
    func matches(_ q:String) -> Bool {
        q.isEmpty || kind.localizedCaseInsensitiveContains(q) || label.localizedCaseInsensitiveContains(q)
    }
}
struct History {
    var items = [Payload]()
    mutating func add(_ item:Payload) {
        guard (1...20_000_000).contains(item.size) else { return }
        items.removeAll{$0 == item}
        items.insert(item,at:0)
        while items.count > 50 || items.reduce(0,{$0+$1.size}) > 100_000_000 { items.removeLast() }
    }
}

struct ForecastHour:Identifiable {
    let date:Date
    let temperature:Int
    let code:Int
    let day:Bool
    var id:Date {date}
    var symbol:String {
        switch code {
        case 0: return day ? "sun.max.fill":"moon.stars.fill"
        case 1,2: return day ? "cloud.sun.fill":"cloud.moon.fill"
        case 3: return "cloud.fill"
        case 45,48: return "cloud.fog.fill"
        case 51...57: return "cloud.drizzle.fill"
        case 71...77,85,86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.rain.fill"
        }
    }
    static func parse(_ data:Data)->[Self] {
        struct Reply:Decodable {
            struct Hourly:Decodable {
                var time:[Double], temperature_2m:[Double], weather_code:[Int], is_day:[Int]
            }
            var hourly:Hourly
        }
        guard let h=try? JSONDecoder().decode(Reply.self,from:data).hourly else{return []}
        let n=min(h.time.count,h.temperature_2m.count,h.weather_code.count,h.is_day.count)
        return (0..<n).map{Self(date:Date(timeIntervalSince1970:h.time[$0]),temperature:Int(h.temperature_2m[$0].rounded()),code:h.weather_code[$0],day:h.is_day[$0]==1)}
    }
    static func nextFive(_ hours:[Self],after now:Date)->[Self]{
        Array(hours.lazy.filter{$0.date>now}.prefix(5))
    }
}
struct MonthGrid {
    let offset:Int
    let count:Int
    let today:Int
    let headings:[String]
    init(_ date:Date,calendar c:Calendar = .autoupdatingCurrent){
        let start=c.dateInterval(of:.month,for:date)?.start ?? date
        offset=(c.component(.weekday,from:start)-c.firstWeekday+7)%7
        count=c.range(of:.day,in:.month,for:date)?.count ?? 31
        today=c.component(.day,from:date)
        headings=(0..<7).map{c.veryShortStandaloneWeekdaySymbols[($0+c.firstWeekday-1)%7]}
    }
}
