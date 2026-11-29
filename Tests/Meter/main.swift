import Foundation
func check(_ value: Bool, _ message: String) { precondition(value, message) }
check(MeterDSP.position(db: -48) == 0, "floor")
check(MeterDSP.position(db: -24) == 0.5, "midpoint")
check(MeterDSP.position(db: 0) == 1, "ceiling")
check(MeterDSP.position(db: -6, gainDB: 6) == 1, "gain")
var a = MeterDSP()
var b = MeterDSP()
for _ in 0..<100 { _ = a.process(power: 0.01, duration: 0.001) }
for _ in 0..<10 { _ = b.process(power: 0.01, duration: 0.01) }
check(abs(a.power - b.power) < 1e-10, "buffer duration independence")
let initial = a.power
_ = a.process(power: 0, duration: 0.3)
check(abs(a.power / initial - exp(-1)) < 1e-10, "release time constant")
check(MeterDSP.position(db: a.process(power: 0, duration: 100)) == 0, "silence")
print("PASS: dB range, gain, buffer independence, release, silence")
var left = MeterDSP()
var right = MeterDSP()
let l = left.process(power: 0.25, duration: 1)
let r = right.process(power: 0, duration: 1)
check(l > -7 && r < -100, "stereo isolation")
print("PASS: left-only audio leaves right meter silent")
