// Inline calculator check (SmartCalc on the ExoCalc engine), fixed rates. Build — see run.sh.
import Foundation

let rates = RateStore(cacheURL: nil)
rates.setTestRates(["USD": 1, "EUR": 0.5, "UAH": 40, "BTC": 0.00001])
let c = SmartCalc(cacheURL: nil, rates: rates)
L10n.lang = .ru

let cases: [(String, String?)] = [
    ("давай купим биткоин за баксы 1 btc in usd ", "100000 USD"),
    ("1 btc in usd", "100000 USD"),
    ("33 inch in meter", "0.84 m"),
    ("5/8\" in mm", "15.88 mm"),
    ("5' in cm", "152.4 cm"),
    ("5' 5\" in cm", "165.1 cm"),
    ("5 ft 5 5/8 in in cm", "166.69 cm"),
    ("5/8″ in mm", "15.88 mm"), ("⅝\" in mm", "15.88 mm"), ("5⅝\" in mm", "142.88 mm"), ("доска 5 ⅝\" in mm", "142.88 mm"),
    ("5' 5⅝\" in cm", "166.69 cm"), ("1½ + 2¼", "3.75"), ("½", "0.5"), ("¹⁄₁₆\" in mm", "1.59 mm"),
    ("10 mm in in ¹⁄₁₆", "3/8″"), ("10 mm in in 1/16", "3/8″"),
    ("итого 2+2", "4"),
    ("600*2", "1200"),
    ("600*2=1200+200", "1400"),
    ("сумма 1200*15%", "180"),
    ("было 1000. 1200*15%", "180"),
    ("100 + 15%", "115"),
    ("15% of 800", "120"),
    ("sqrt(144)", "12"),
    ("посчитай sqrt(144)", "12"), ("корень 144", "12"),
    ("5!", "120"),
    ("2,5*2", "5"),
    ("10/3", "3.33"),
    ("10,5/3", "3,5"),
    ("100 eur в грн", "8000 UAH"),
    ("сколько это 100 долларов в гривнах", "4000 UAH"),
    ("usd in uah", "40 UAH"),
    ("а сейчас usd in uah", "40 UAH"),
    ("$20 + €15", "50 USD"),
    ("5 miles to km", "8.05 km"),
    ("1 pound in kg", "0.45 kg"),
    ("100 F in C", "37.78 °C"),
    ("рост 5 ft in cm", "152.4 cm"),
    ("10:00:00+12:00:00", "22:00:00"),
    ("работал 18:45-9:30", "9:15"),
    ("15:00 Kyiv in LA", nil),   // depends on today; printed only
    ("255 in hex", "0xFF"),
    ("в 2026 году", nil),
    ("1,500", nil),
    ("тел 050-307-27-27", nil),
    ("12/10/2026", nil),
    ("5 kg", nil),
    ("50%", nil),
    ("12 in", nil),
    ("привет как дела", nil),
    ("Note: 2+2", "4"),
]
var bad = 0
for (line, want) in cases {
    let got = c.find(line)
    let mark = (want == nil && line.contains("Kyiv")) ? "·" : (got == want ? "✓" : "✗")
    if mark == "✗" { bad += 1 }
    print("\(mark) «\(line)» → \(got ?? "nil")" + (mark == "✗" ? "   (ожидалось \(want ?? "nil"))" : ""))
}
print(bad == 0 ? "OK" : "ошибок: \(bad)")
exit(bad == 0 ? 0 : 1)
