import Foundation
var h = History()
for i in 0...55 { h.add(.text(String(i))) }
assert(h.items.count == 50 && h.items.last == .text("6"))
h.add(.text("9"))
assert(h.items.first == .text("9") && h.items.count == 50)
h.add(.image(Data(count:20_000_001)))
assert(h.items.first == .text("9"))
for i in 0...5 {h.add(.image(Data(repeating:UInt8(i),count:17_000_000)))}
assert(h.items.count == 5)
assert(Payload.files([URL(fileURLWithPath:"/tmp/Notes")]).matches("note"))
assert(!Payload.image(Data()).matches("note"))
var c = Config()
let original = try Config.read(JSONEncoder().encode(c))
assert(original == c)
c.delay = -1
assert((try? Config.read(JSONEncoder().encode(c))) == nil)
print("Core checks passed")
var cal=Calendar(identifier:.gregorian)
cal.firstWeekday=2
let leap=MonthGrid(cal.date(from:DateComponents(year:2024,month:2,day:29))!,calendar:cal)
assert(leap.count==29 && leap.today==29 && leap.offset==3)
let six=MonthGrid(cal.date(from:DateComponents(year:2026,month:3,day:1))!,calendar:cal)
assert(six.offset==6 && six.count==31)
let sample=ForecastHour.parse(Data(#"{"hourly":{"time":[0,3600,7200,10800,14400,18000,21600],"temperature_2m":[12,11,10,9,8,7,6],"weather_code":[0,0,2,3,61,71,95],"is_day":[0,0,0,0,0,0,1]}}"#.utf8))
assert(ForecastHour.nextFive(sample,after:Date(timeIntervalSince1970:1800)).map(\.temperature)==[11,10,9,8,7])
assert(ForecastHour.nextFive(sample,after:Date(timeIntervalSince1970:3600)).last?.temperature==6)
print("Calendar and hourly forecast checks passed")
