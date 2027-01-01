"""Asks nonsense of the solver on several processors at once (main.swift), and says what crashed it or never came to an
end: each such line cut down to the least that still does it. ./test.sh --nonsense [--seconds N] [--seed N]"""
import argparse, os, random, subprocess, sys, time, urllib.parse
from concurrent.futures import ThreadPoolExecutor

p = argparse.ArgumentParser()
p.add_argument('binary'); p.add_argument('--seconds', type=float, default=40); p.add_argument('--seed', type=int)
a = p.parse_args()
seed = a.seed if a.seed is not None else random.randrange(10**6)
workers = max(1, (os.cpu_count() or 2) - 2)
end = time.monotonic() + a.seconds
FAULTS = {3: 'never ends', 4: 'crashes'}


def fault(line, limit=3):
    """How the line stops the solver, or None."""
    try: code = subprocess.run([a.binary, '--ask', urllib.parse.quote(line)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=limit).returncode
    except subprocess.TimeoutExpired: return 'never ends'
    return None if code == 0 else 'crashes'


def least(line, kind):
    """The line with every piece taken out that it does as well without, for up to half a minute."""
    until, size = time.monotonic() + 30, max(1, len(line) // 2)
    while size and time.monotonic() < until:
        i = 0
        while i < len(line) and time.monotonic() < until:
            shorter = line[:i] + line[i + size:]
            if shorter and fault(shorter) == kind: line = shorter
            else: i += size
        size //= 2
    return line


def work(k):
    """One processor's share: begun again with other questions whenever it is stopped."""
    asked, slowest, faults, turn = 0, (0.0, ''), [], 0
    while (left := end - time.monotonic()) > 1:
        r = subprocess.run([a.binary, str(seed + k * 1000 + turn), str(left)], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        last = (r.stdout.decode('utf-8', 'replace').strip().split('\n') or [''])[-1]
        turn += 1
        if last.startswith('ASKED '):
            _, n, seconds, line = (last.split(' ', 3) + [''])[:4]
            asked += int(n); slowest = max(slowest, (float(seconds), urllib.parse.unquote(line)))
        else: faults.append((FAULTS.get(r.returncode, f'stops it (exit {r.returncode})'), urllib.parse.unquote(last.partition(' ')[2])))
        if len(faults) >= 5: break
    return asked, slowest, faults


with ThreadPoolExecutor(workers) as pool:
    results = list(pool.map(work, range(workers)))
    found = [f for r in results for f in r[2]]
    short = sorted(set(pool.map(lambda f: (f[0], least(f[1], f[0]) if f[1] and fault(f[1]) else f[1]), found)))
asked, (seconds, line) = sum(r[0] for r in results), max(r[1] for r in results)
print(f'nonsense, seed {seed}: {asked} lines asked; the slowest took {seconds:.2f} s' + (f', {line[:90]!r}' if seconds > 0.5 else ''))
for kind, q in short: print(f'  {kind}: {q!r}')
if not asked and not found: sys.exit('nothing was asked')
sys.exit(1 if found else 0)
