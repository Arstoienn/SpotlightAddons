import Foundation

// The whole of a working in writing, to be pasted into notes: what was typed, each step under its name with what is said
// of it, and the answers, in the order and the words of the panel. Either in Markdown with its mathematics in LaTeX, which
// Obsidian and the like set as the panel does, or as plain text, each line as it is shown.
struct Written {
    enum Part { case heading(String), math(Math), words(String), table([String], [[String]]) }
    var parts: [Part] = []

    mutating func section(_ heading: String, _ inside: [Part]) { if !inside.isEmpty { parts += [.heading(heading)] + inside } }

    var text: String {
        var out = ""
        for part in parts {
            switch part {
            case .heading(let s): out += (out.isEmpty ? "" : "\n") + s + "\n"
            case .math(let m): out += m.plain + "\n"
            case .words(let s): out += s + "\n"
            case .table(let heads, let rows): out += ([heads] + rows).map { $0.joined(separator: "\t") }.joined(separator: "\n") + "\n"
            }
        }
        return out.trimmingCharacters(in: .newlines)
    }

    var markdown: String {
        // $ would begin mathematics, and * slant what follows it.
        func plain(_ s: String) -> String { s.replacingOccurrences(of: "([\\\\*$])", with: "\\\\$1", options: .regularExpression) }
        return parts.map { part in
            switch part {
            case .heading(let s): return "**\(plain(s))**"
            case .words(let s): return plain(s)
            case .math(let m):
                let latex = m.latex
                // All words, No real solutions: not mathematics at all.
                if latex.range(of: "^\\\\text\\{[^{}]*\\}$", options: .regularExpression) != nil { return plain(m.plain) }
                return "$$\(latex)$$"
            case .table(let heads, let rows):
                func line(_ cells: [String]) -> String { "| " + cells.joined(separator: " | ") + " |" }
                return ([line(heads), line(heads.map { _ in "---" })] + rows.map(line)).joined(separator: "\n")
            }
        }.joined(separator: "\n\n")
    }
}

extension Details {
    // notes: what the card said of how the line was read. Nil where there is no working, only what was looked up.
    func written(notes: [String] = []) -> Written? {
        if let astronomyWorking { return written(astronomyWorking) }
        guard sheets.isEmpty, draft == nil else { return nil }
        let shown = presentation
        var out = Written()
        out.section("Input", [.math(equation)] + notes.map { .words($0) })
        for (i, step) in shown.steps.enumerated() {
            out.section("\(i + 1). \(step.label)", (step.math.map { [.math($0)] } ?? []) + (step.note.map { [.words($0)] } ?? []))
            if step.math == nil, step.note == nil { out.parts.append(.heading("\(i + 1). \(step.label)")) }
        }
        // One value over several lines is written as the one it is.
        out.section(shown.solutionTitle, (whole.map { [.words($0)] } ?? solutions.map { .math($0) }) + [shown.solutionNote, note].compactMap { $0.map { .words($0) } })
        if let truthTable {
            out.section("Truth table", [.table(truthTable.inputs + truthTable.outputs, truthTable.rows.map { $0.map { $0 ? "1" : "0" } })])
        }
        if let caption = unitCircle?.caption { out.section("Unit circle", [.words(caption)]) }
        return out
    }

    // Every page of it, and not only the one in view.
    private func written(_ working: AstronomyWorking) -> Written {
        func rows(_ rows: [AstronomyWorking.Row]) -> [Written.Part] {
            rows.map { .words("\(AstronomyWorkingText.name($0.name)): \(AstronomyWorkingText.shown($0.value))" + ($0.detail.map { $0.isEmpty ? "" : " (\(AstronomyWorkingText.shown($0)))" } ?? "")) }
        }
        var out = Written()
        out.section("Input", [.words(equation.plain)])
        out.section("Result", rows(working.results))
        out.section("Inputs", rows(working.inputs))
        out.section("Formula", [AstronomyFormula.math(working.formula).map { .math($0) } ?? .words(working.formula)])
        let worked = AstronomySubstitution.work(working)
        let used: [(String?, AstronomyWorking.Used)] = worked.map { $0.assigned.map { ($0.symbol, $0.used) } } ?? working.values.map { (nil, $0) }
        out.section("Values", used.map { symbol, value in
            .words("\(AstronomyWorkingText.label(value.label)): " + (symbol.map { $0 + " = " } ?? "") + AstronomySubstitution.written(value.value, figures: 6) + (value.unit.isEmpty ? "" : " " + value.unit))
        })
        if let worked { out.section("Substituting the values", [.math(worked.line)]) }
        out.section("Intermediate values", rows(working.intermediates))
        out.section("Constants", rows(working.constants))
        out.section("Model", ([working.model] + working.notes).filter { !$0.isEmpty }.map { .words(AstronomyWorkingText.sentence($0)) })
        out.section("Source", working.source.isEmpty ? [] : [.words(working.source)])
        return out
    }
}
