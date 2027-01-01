import Foundation

// What nobody means to type, and everybody does: questions half typed, two run together, long lists that come to
// nothing, a number put where it does not belong. Spotlight's field is read at every key, on the main thread, so
// that a line which is no question must be found to be none at once; one that is not holds the card on the screen.
// Nothing is asked here of what the answers are (./test.sh --fuzz does that), only that there is an end to it.
//
//   nonsense seed seconds      asks for so long, and stops at the first line that crashes or never ends
//   nonsense --ask line        asks that one line
//
// It stops as it would in the app, and what stopped it is left on the last line of what it wrote; nonsense.py
// carries on from there. It has to be built as the app is, -O -wmo: sin 2x + cos 2x − 1 crashed only so.
let arguments = CommandLine.arguments
UserDefaults.standard.register(defaults: ["decimalFirst": false])
Rates.install(["USD": 1, "EUR": 0.9, "GBP": 0.8, "TWD": 32, "JPY": 150], recorded: Date(), offline: false)   // nothing is fetched

// Longer than anything should take, on a Mac with other things to do; and what is slow enough to be felt.
let forever: UInt32 = 6, slow = 0.5

// The line being asked, where a signal handler can write it from, which may make nothing new.
nonisolated(unsafe) let line = UnsafeMutablePointer<CChar>.allocate(capacity: 8192)
func tell(_ what: StaticString) {
    write(1, what.utf8Start, what.utf8CodeUnitCount)
    write(1, line, strlen(line))
    write(1, "\n", 1)
}
// On a stack of its own: the crash may be that the stack has run out.
var stack = stack_t(ss_sp: malloc(1 << 17), ss_size: 1 << 17, ss_flags: 0)
sigaltstack(&stack, nil)
var action = sigaction()
action.sa_flags = SA_ONSTACK
action.__sigaction_u.__sa_handler = { _ in tell("CRASH "); _exit(4) }
for signal in [SIGSEGV, SIGBUS, SIGTRAP, SIGILL, SIGABRT, SIGFPE] { sigaction(signal, &action, nil) }
signal(SIGALRM) { _ in tell("STUCK "); _exit(3) }

// Percent-encoded, so that a line with a tab or a new line in it is one line still.
let plain = CharacterSet(charactersIn: " ").union(.urlQueryAllowed).subtracting(CharacterSet(charactersIn: "%"))
var asked = 0, slowest = (0.0, "")
func ask(_ q: String) {
    // What looks outside the app: a program to run, the network, the astronomy worker.
    guard q.count < 1000, q.range(of: "^\\s*(?:[>@]|ip\\b|public|brew|top\\b)", options: [.regularExpression, .caseInsensitive]) == nil else { return }
    _ = (q.addingPercentEncoding(withAllowedCharacters: plain) ?? "?").withCString { strlcpy(line, $0, 8192) }
    asked += 1
    alarm(forever)
    let start = ProcessInfo.processInfo.systemUptime      // which stands still while the Mac is asleep
    // The card at every key; the working, as when the pointer rests on it, now and then.
    if let answer = Solver.answer(q), asked % 3 == 0 || arguments[1] == "--ask" { _ = Solver.details(q); _ = answer.copy }
    let took = ProcessInfo.processInfo.systemUptime - start
    alarm(0)
    if took > slowest.0 { slowest = (took, String(cString: line)) }
}

if arguments[1] == "--ask" {
    ask(arguments[2].removingPercentEncoding ?? arguments[2])
    exit(0)
}

// The same questions for the same seed.
struct Dice: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
let seed = Int(arguments[1])!
var dice = Dice(state: UInt64(truncatingIfNeeded: seed &* 7919 &+ 11))
func roll(_ n: Int) -> Int { Int.random(in: 0..<n, using: &dice) }
func one<T>(_ of: [T]) -> T { of[roll(of.count)] }

let corpus = try! String(contentsOfFile: "Tests/corpus.txt", encoding: .utf8).split(separator: "\n").map(String.init).filter { $0.count < 300 }
// The ends of what a number can be, and a little past them.
let edges = ["0", "-0", "1", "-1", "0.0", "2147483647", "-2147483648", "9223372036854775807", "-9223372036854775807-1", "9223372036854775808", "1e308", "1e309", "-1e308", "1e-320", "1e39", "0.1", ".5", "5.",
             "99999999999999999999", "1/0", "0/0", "inf", "nan", "i", "pi", "π", "∞", "½", "１２", "٣"]
let words = ["", "", "", "fit ", "exact fit ", "regression ", "x y ", "x\ty ", "mean(", "mean([", "stdev([", "sum(", "max(", "gcd(", "lcm(", "sort ", "(int) ", "(long) -", "(float) ", "int(", "days until ", "5 km to ", "matrix ", "[[",
             "log_2(", "sqrt(", "u_1 = ", "S_", "solve ", "f(x)=", "d/dx ", "∫", "#", "rgb(", "(", "{", "|", "$$", "\\frac{", "sin", "factor ", "expand "]
let between = [",", ", ", " ", ";", "\t", ",(", "),(", "+", "*", "-", "/", " , ", ".", "..", "][", "],[", "=", "^", "x", "x+", "!", "%", ":", "°", "±", "<", "\n", " to ", " in ", " m ", " h ", " and ", "·", "×"]
let ends = ["", "", ",", "x", "(", ")", "]", "=", " ", "a", "!", "-", "^", "$$", "\\"]

func number() -> String {
    guard roll(5) > 0 else { return one(edges) }
    let digits = String((0..<one([1, 2, 3, 4, 7, 10])).map { _ in Character(String(roll(10))) })
    return roll(6) == 0 ? digits + ".\(roll(100))" : digits
}
// One thing over and over, with another now and then: what a list is that turns out not to be one.
func list() -> String {
    let usual = one(between), other = one(between)
    let s = one(words) + (0..<(3 + roll(45))).map { _ in number() + (roll(12) == 0 ? other : usual) }.joined()
    return (roll(2) == 0 ? String(s.dropLast()) : s) + one(ends)
}
// A question with something wrong in it: a number changed for one from the edge, a piece gone, or half of another.
func mangled() -> String {
    var c = Array(one(corpus))
    switch roll(4) {
    case 0:
        let s = String(c), numbers = s.ranges(of: #/[0-9]+(?:\.[0-9]+)?/#)
        guard !numbers.isEmpty else { return s + number() }
        return s.replacingCharacters(in: one(numbers), with: one(edges))
    case 1:
        let from = roll(c.count), to = min(c.count, from + 1 + roll(4))
        c.removeSubrange(from..<to)
        return String(c)
    case 2:
        let other = Array(one(corpus))
        return String(c[..<roll(c.count + 1)]) + String(other[roll(other.count)...])
    default:
        c.insert(contentsOf: one([one(between), one(words), number(), one(ends)]), at: roll(c.count + 1))
        return String(c)
    }
}

let end = ProcessInfo.processInfo.systemUptime + Double(arguments[2])!
while ProcessInfo.processInfo.systemUptime < end {
    ask(list())
    ask(mangled())
    ask(mangled())
    let long = list()
    for k in max(1, long.count - 12)...max(1, long.count) { ask(String(long.prefix(k))) }
    let question = one(corpus)
    for k in stride(from: 1, through: question.count, by: 1 + question.count / 25) { ask(String(question.prefix(k))) }
}
print("ASKED \(asked) \(String(format: "%.2f", slowest.0)) \(slowest.1)")
