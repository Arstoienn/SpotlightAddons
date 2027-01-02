#!/bin/sh
# Builds the solver with its tests and runs them.
#   ./test.sh                  runs the tests, and then nonsense for twenty seconds
#   ./test.sh --nonsense       types nonsense and half-typed questions, and finds what crashes the solver or
#                              never comes to an end: --seconds, --seed
#   ./test.sh --snapshot       writes what every input of the corpus gives to build/snapshot.txt
#   ./test.sh --baseline       does the same, and keeps it as build/snapshot-baseline.txt
#   ./test.sh --fuzz           makes up questions at random, and checks the answers and the working
#                              against an independent algebra system (SymPy)
#   ./test.sh --booklets       puts every question of Tests/booklets.json (the IB maths and physics
#                              booklets) to the solver and checks each answer
# After a snapshot, the differences from the baseline are listed in build/snapshot.diff.
set -e
cd "$(dirname "$0")"
mkdir -p build
./setup-astronomy.sh
build/astronomy-runtime/bin/python3 -I Tests/AstronomyEngineTests.py
sources="Sources/Solver.swift Sources/Latex.swift Sources/Math.swift Sources/Details.swift Sources/System.swift Sources/Comparison.swift Sources/Number.swift Sources/Hash.swift Sources/Simplify.swift Sources/Location.swift Sources/Convert.swift Sources/Inequality.swift Sources/Algebra.swift Sources/ComplexMath.swift Sources/MatrixMath.swift Sources/Domain.swift Sources/Given.swift Sources/Grouped.swift Sources/Insufficient.swift Sources/Interval.swift Sources/BigInt.swift Sources/RationalEquation.swift Sources/TrigSimplify.swift Sources/Sequence.swift Sources/Currency.swift Sources/Exact.swift Sources/Pipeline.swift Sources/Series.swift Sources/Integration.swift Sources/Differential.swift Sources/Letters.swift Sources/Intent.swift Sources/Roles.swift Sources/Notes.swift Sources/Command.swift Sources/TrigProof.swift Sources/Euler.swift Sources/AngleIdentity.swift Sources/Colour.swift Sources/Circuit.swift Sources/Working.swift Sources/Completion.swift Sources/Relation.swift Sources/Trace.swift Sources/Written.swift Sources/Conditioned.swift Sources/Counting.swift Sources/Proof.swift Sources/Astronomy.swift Sources/AstronomyEngine.swift Sources/AstronomyFormula.swift Sources/AstronomySubstitution.swift Sources/AstronomyText.swift Sources/Uncertain.swift Sources/Moment.swift Sources/Fit.swift Sources/Cast.swift Sources/Unfinished.swift Sources/Surd.swift Sources/ExactWorking.swift Sources/Strategy.swift Sources/Integrator.swift Sources/AlgebraicFraction.swift Sources/Asymptotes.swift Sources/Bishop.swift Sources/Lookup.swift Sources/Country.swift Sources/Perch.swift Sources/Pace.swift Sources/Trigonometry.swift Sources/CompletedSquare.swift Sources/Argand.swift Sources/Release.swift Sources/Activity.swift Sources/Addresses.swift Sources/Brew.swift Sources/Guide.swift Sources/Shut.swift Sources/Quantity.swift Sources/FunctionValue.swift Sources/ComplexRoots.swift Sources/ImaginaryAngle.swift"

case "$1" in
--snapshot|--baseline)
    python3 -I Tests/corpus.py
    swiftc -O -wmo -num-threads 4 -o build/snapshot $sources Tests/Snapshot/main.swift
    ./build/snapshot Tests/corpus.txt build/snapshot.txt
    if [ "$1" = "--baseline" ]; then
        cp build/snapshot.txt build/snapshot-baseline.txt
        echo "Baseline kept in build/snapshot-baseline.txt"
    elif [ -f build/snapshot-baseline.txt ]; then
        diff build/snapshot-baseline.txt build/snapshot.txt > build/snapshot.diff || true
        echo "$(grep -c '^>' build/snapshot.diff || true) inputs differ from the baseline; see build/snapshot.diff"
    fi
    ;;
--booklets)
    swiftc -O -wmo -num-threads 4 -o build/booklets $sources Tests/Booklets/main.swift
    ./build/booklets Tests/booklets.json
    ;;
--fuzz)
    # Questions made up at random and checked by SymPy: ./test.sh --fuzz [--seed N] [--count N] [--only kind,kind]
    swiftc -O -wmo -num-threads 4 -o build/fuzz $sources Tests/Fuzz/main.swift
    shift
    build/astronomy-runtime/bin/python3 -B Tests/Fuzz/fuzz.py build/fuzz "$@"
    ;;
--nonsense)
    # Built as the app is: a fault of the optimiser's is not there otherwise.
    swiftc -O -wmo -num-threads 8 -o build/nonsense $sources Tests/Nonsense/main.swift
    shift
    python3 -B Tests/Nonsense/nonsense.py build/nonsense "$@"
    ;;
*)
    swiftc -O -wmo -num-threads 4 -o build/nonsense $sources Tests/Nonsense/main.swift &
    nonsense=$!
    swiftc -O -wmo -num-threads 4 -o build/solver-tests $sources Tests/main.swift Tests/AstronomyTests.swift Tests/RelationTests.swift Tests/RatesTests.swift Tests/SubstitutionTests.swift Tests/UnitTests.swift Tests/FeatureTests.swift
    wait $nonsense
    ./build/solver-tests
    python3 -B Tests/Nonsense/nonsense.py build/nonsense --seconds 20
    ;;
esac

if [ "${1:-}" = "--visual" ]; then
    python3 - <<'PYTHON'
from pathlib import Path
import subprocess
sources = [str(p) for p in sorted(Path('Sources').glob('*.swift')) if p.name != 'main.swift']
subprocess.run(['swiftc', '-o', 'build/astronomy-visual', *sources, 'Tests/AstronomyVisual/main.swift'], check=True)
subprocess.run(['./build/astronomy-visual'], check=True)
PYTHON
fi
