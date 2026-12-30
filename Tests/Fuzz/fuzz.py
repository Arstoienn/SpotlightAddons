"""Questions nobody has written, put to the solver and checked by an independent algebra system (SymPy).

A list of questions with their answers shows only that those questions are answered. This makes them up from
the grammar of what may be typed, anew for each seed, and checks what is shown, not only the number:

  wrong      the answer is not SymPy's
  silent     there is no answer to a question that has one
  inexact    a decimal is given where there is a short exact form
  broken     a line of the working is not equal to the answer, or does not follow
  thin       the working says nothing: no steps, or one that only states the answer to something with parts
  slow       it took longer than a keystroke may
  crash      the solver stopped

  fuzz.py <fuzz binary> [--seed N] [--count N] [--only kind,kind] [--show N]
"""
import argparse, json, math, multiprocessing, random, re, signal, subprocess, sys, tempfile, os
import sympy as sp
from sympy.parsing.sympy_parser import parse_expr, standard_transformations, implicit_multiplication_application, convert_xor

x, y, z = sp.symbols('x y z', real=True)
R = random.Random()

# ---------------------------------------------------------------- making expressions
# Each maker gives (what is typed, the same for SymPy).

def integer(lo=1, hi=12): n = R.randint(lo, hi); return str(n), sp.Integer(n)

def angle():
    d = R.choice([1, 2, 3, 4, 6, 6, 3, 4, 12, 5]); n = R.choice([k for k in range(1, 2 * d + 1) if math.gcd(k, d) == 1])
    s = ('' if n == 1 else str(n)) + 'pi' + ('' if d == 1 else f'/{d}')
    return s, sp.Rational(n, d) * sp.pi

def leaf(complex_):
    k = R.random()
    if k < 0.34: return integer()
    if k < 0.44: a, b = R.randint(1, 9), R.randint(2, 9); return f'{a}/{b}', sp.Rational(a, b)
    if k < 0.70: n = R.choice([2, 3, 5, 6, 7, 8, 12, 18, 20, 27, 45, 50]); return f'sqrt({n})', sp.sqrt(n)
    if k < 0.90 or not complex_:
        f = R.choice(['sin', 'cos', 'tan', 'cos', 'sin']); s, v = angle(); w = getattr(sp, f)(v)
        return leaf(complex_) if w.has(sp.zoo) or w.has(sp.nan) else (f'{f}({s})', w)
    return 'i', sp.I

def bracket(s): return s if re.fullmatch(r'[0-9]+|i|[a-z]+\([^()]*\)', s) else f'({s})'

def number(depth, complex_=False):
    if depth <= 0: return leaf(complex_)
    a, u = number(depth - 1, complex_); b, v = number(depth - R.choice([1, 1, 2]), complex_)
    op = R.choice(['+', '-', '*', '/', '*', '+', '-', 'juxta', '^2', 'sqrt'])
    if op == '+': return f'{a}+{b}', u + v
    if op == '-': return f'{a}-{bracket(b) if re.search(r"[+-]", b) else b}', u - v
    if op == '*': return f'{bracket(a)}*{bracket(b)}', u * v
    if op == 'juxta': n, m = integer(2, 6); return f'{n}({a})', m * u
    if op == '^2': return f'({a})^2', u ** 2
    if op == 'sqrt' and not complex_:
        r = sp.nsimplify(sp.simplify(u))
        if r.is_rational and r > 0: return f'sqrt({a})', sp.sqrt(r)
    if sp.simplify(v) == 0: return a, u
    return f'{bracket(a)}/{bracket(b)}', u / v

def polynomial(roots, lead=1):
    p = sp.expand(lead * sp.prod([x - r for r in roots])); return p

def typed(e):
    """A SymPy expression as it would be typed."""
    s = str(e).replace('**', '^').replace(' ', '')
    s = re.sub(r'(?<![A-Za-z0-9_])(\d+)\*(?=[a-z(])', r'\1', s)
    return s.replace('exp(', 'e^(').replace('log(', 'ln(').replace('I', 'i').replace('asin', 'asin')

def small(lo=-9, hi=9, zero=False):
    n = 0
    while n == 0: n = R.randint(lo, hi);
    return sp.Integer(n)

def q_number(): s, v = number(R.choice([1, 2, 2, 3])); return s, ('value', v)
def q_complex():
    while True:
        s, v = number(R.choice([1, 2, 2, 3]), True)
        if 'i' in re.sub(r'sin|pi', '', s): return s, ('value', v)
def q_logs():
    b = R.choice([2, 3, 5, 10]); k = R.choice([1, 2, 3, 4, sp.Rational(1, 2)]); n = sp.Integer(b) ** k
    forms = [(f'log({typed(n) if n.is_Integer else f"sqrt({b})"},{b})', k), (f'ln(e^{R.randint(2, 6)})', None), (f'ln({R.randint(2, 9)})+ln({R.randint(2, 9)})', None),
             (f'ln({R.randint(2, 30)})-ln({R.randint(2, 9)})', None), (f'{R.randint(2, 4)}ln({R.randint(2, 5)})+{R.randint(2, 4)}ln({R.randint(2, 5)})', None), (f'e^(ln({R.randint(2, 9)})+{R.randint(1, 2)}ln({R.randint(2, 5)}))', None)]
    s, v = R.choice(forms); return s, ('value', read(s) if v is None else v)

def q_linear():
    a, b, c, d = small(), small(), small(), small()
    if a == c: a += 1
    if R.random() < 0.4:
        m, n = R.randint(2, 7), R.randint(2, 7); l, r = (a * x + b) / m, (c * x + d) / n
        if sp.solve(l - r, x) == []: return q_linear()
        return f'({typed(a*x+b)})/{m}=({typed(c*x+d)})/{n}', ('roots', [sp.solve(l - r, x)[0]])
    return f'{typed(a*x+b)}={typed(c*x+d)}', ('roots', sp.solve(a * x + b - c * x - d, x))
def q_quadratic():
    a, b, c = small(1, 5), small(), small(); e = a * x ** 2 + b * x + c
    return f'{typed(e)}=0', ('roots', sp.solve(e, x))
def q_polynomial():
    rs = [small(-4, 4) for _ in range(R.choice([3, 3, 4]))]; return f'{typed(polynomial(rs))}=0', ('roots', sorted(set(rs)))
def q_rational():
    a, b, c, d = small(), small(), small(-6, 6), small(-6, 6)
    if c == d: d += 1 if d != -1 else 2
    l, r = a / (x + c), b / (x + d); ans = [t for t in sp.solve(sp.together(l - r), x)]
    if not ans: return q_rational()
    return f'{a}/({typed(x+c)})={b}/({typed(x+d)})', ('roots', ans)
def q_exponential():
    b, k, m = R.choice([2, 3, 5, 7]), R.randint(1, 4), R.randint(1, 3); c = R.choice([b ** k, R.randint(2, 40)]); s = small(-4, 4)
    return f'{b}^({typed(m*x+s)})={c}', ('roots', [(sp.log(c) / sp.log(b) - s) / m])
def q_logequation():
    b, k = R.choice([2, 3, 10]), R.randint(1, 3); m, s = R.randint(1, 4), small()
    return (f'log({typed(m*x+s)},{b})={k}' if b != 10 or R.random() < 0.5 else f'log({typed(m*x+s)})={k}'), ('roots', [sp.Rational(b ** k - s, m)])
def q_surdequation():
    k = R.randint(1, 6); m, s = R.randint(1, 5), small(); return f'sqrt({typed(m*x+s)})={k}', ('roots', [sp.Rational(k ** 2 - s, m)])
def q_trigequation():
    f = R.choice(['sin', 'cos', 'tan']); v, w = R.choice([('1/2', sp.Rational(1, 2)), ('sqrt(3)/2', sp.sqrt(3) / 2), ('-1/2', -sp.Rational(1, 2)), ('sqrt(2)/2', sp.sqrt(2) / 2), ('1', 1), ('0', 0), ('-1', -1)] if f != 'tan' else [('1', 1), ('sqrt(3)', sp.sqrt(3)), ('-1', -1), ('0', 0)])
    k = R.choice([1, 1, 2, 3]); g = getattr(sp, f)
    ans = [sp.pi * sp.Rational(n, 24) for n in range(0, 49) if sp.simplify(g(k * sp.pi * sp.Rational(n, 24)) - w) == 0]
    if k == 3: ans = sorted({t for n in range(0, 73) for t in [sp.pi * sp.Rational(n, 36)] if t <= 2 * sp.pi and sp.simplify(g(3 * t) - w) == 0})
    return f'{f}({"" if k == 1 else k}x)={v}', ('roots', ans)
def q_system():
    a, b, c, d = small(), small(), small(), small()
    if a * d == b * c: return q_system()
    p, q = small(), small(); return f'{typed(a*x+b*y)}={a*p+b*q}, {typed(c*x+d*y)}={c*p+d*q}', ('pair', (p, q))
def q_inequality():
    p, q = sorted([small(), small()]);
    if p == q: q += 1
    if q == 0: q = sp.Integer(q)
    op = R.choice(['<', '>', '<=', '>=']); e = sp.expand((x - p) * (x - q)); return f'{typed(e)}{op}0', ('inequality', (e, op))

def function(depth):
    k = R.random()
    if depth <= 0 or k < 0.25: return R.choice([x, x ** 2, x ** 3, small(1, 6) * x, x + small(), sp.sin(x), sp.cos(x), sp.exp(x), sp.log(x), sp.sqrt(x)])
    a, b = function(depth - 1), function(depth - 1)
    if k < 0.45: return a + b
    if k < 0.70: return a * b
    if k < 0.80 and b != 0: return a / b
    inner = R.choice([small(2, 5) * x, x ** 2, small(1, 4) * x + small()])
    return R.choice([sp.sin, sp.cos, sp.exp, sp.log])(inner)
def q_derivative():
    f = function(R.choice([1, 1, 2]));
    if not f.has(x): return q_derivative()
    return f'derivative({typed(f)})', ('function', sp.diff(f, x))
def q_integral():
    f = R.choice([small(1, 6) * x ** R.randint(1, 5) + small() * x + small(), sp.sin(small(1, 4) * x), sp.exp(small(1, 4) * x), x * sp.exp(x), x * sp.sin(x), 1 / (x + small()), x * sp.cos(small(1, 3) * x), sp.log(x), x ** 2 * sp.exp(x), sp.cos(x) ** 2, x / (x ** 2 + 1)])
    return f'integrate({typed(f)})', ('antiderivative', f)
def q_definite():
    f = R.choice([x ** R.randint(1, 4), small(1, 5) * x ** 2 + small() * x, sp.sin(x), sp.cos(x), sp.exp(x), 1 / x, sp.sqrt(x)])
    trig = f.has(sp.sin) or f.has(sp.cos); a, b = (0, R.choice([sp.pi / 2, sp.pi, sp.pi / 3, sp.pi / 4, sp.pi / 6])) if trig else (R.randint(1, 2), R.randint(3, 5))
    return f'integrate({typed(f)},{typed(sp.sympify(a))},{typed(sp.sympify(b))})', ('value', sp.integrate(f, (x, a, b)))
def q_hardintegral():
    a, b, c = small(1, 4), small(), small(-5, 5); L = a * x + b; k = R.choice([1, 2, 2, 3])
    f = R.choice([sp.sin(x) ** R.randint(2, 4), sp.cos(k * x) ** R.randint(2, 3), sp.sin(x) ** 2 * sp.cos(x) ** R.randint(1, 3), sp.tan(x), sp.tan(x) ** 2, 1 / sp.cos(x) ** 2, sp.sin(3 * x) * sp.cos(x),
                  1 / ((x + b) * (x + (c if c != b else c + 1))) if (c if c != b else c + 1) != 0 else 1 / (x * (x + 1)), (L) / (x ** 2 + k), x ** 2 / (x + b), 1 / (x ** 2 + k ** 2), (2 * x + b) / (x ** 2 + b * x + 30), 1 / (x ** 2 + 2 * x + 5),
                  x * sp.exp(x ** 2), x * sp.exp(-x ** 2 / 2), sp.log(x) / x, x ** k * sp.log(x), sp.log(x) ** 2, sp.exp(x) / (1 + sp.exp(x)), sp.cos(x) * sp.exp(sp.sin(x)), x * sp.sqrt(x + abs(b)), x / sp.sqrt(a * x + abs(b)), x * sp.sqrt(x ** 2 + 1), x / (x ** 2 + k),
                  sp.atan(x), x ** 2 * sp.sin(k * x), sp.exp(x) * sp.cos(k * x), (a * x + b) ** R.randint(3, 7), 1 / (a * x + b) ** 2, sp.sqrt(a * x + abs(b)), (x + b) / sp.sqrt(x), 1 / (x * (x + 1) ** 2), (x ** 2 + 1) / (x ** 3 - x), sp.cos(x) / sp.sin(x) ** 2])
    return f'integrate({typed(f)})', ('antiderivative', f)
def q_trigquadratic():
    f = R.choice(['sin', 'cos']); g = getattr(sp, f); v = [sp.Rational(t) for t in ('1/2', '-1/2', '1', '-1', '0', '2', '3')]; p, q = R.choice(v), R.choice(v); u = sp.Symbol('u')
    e = sp.expand((2 if sp.Rational(1, 2) in (abs(p), abs(q)) else 1) * (u - p) * (u - q) * (2 if abs(p) == abs(q) == sp.Rational(1, 2) else 1))
    ans = [sp.pi * sp.Rational(n, 12) for n in range(25) if sp.simplify(e.subs(u, g(sp.pi * sp.Rational(n, 12)))) == 0]
    if not ans or u not in e.free_symbols or not e.has(u ** 2): return q_trigquadratic()
    return typed(e).replace('u^2', f'{f}(x)^2').replace('*u', f'*{f}(x)').replace('u', f'{f}(x)') .replace('sf', 'f') + '=0', ('roots', ans)
def q_exponentialquadratic():
    b, n = R.choice([('e', sp.E), ('2', 2), ('3', 3)]); p, q = R.randint(1, 9), R.randint(-6, 9)
    if q == 0 or p == q: return q_exponentialquadratic()
    ans = sorted([sp.log(t) / sp.log(n) for t in (p, q) if t > 0], key=lambda t: float(t)); m, k = -(p + q), p * q
    return f'{b}^(2x){m:+d}*{b}^x{k:+d}=0'.replace('+0*' + b + '^x', ''), ('roots', ans)
def q_twobases():
    b, c = R.sample([2, 3, 5, 6, 7], 2); m, k, p, q = R.randint(1, 3), R.randint(-3, 3), R.randint(1, 3), R.randint(-3, 3); d = m * sp.log(b) - p * sp.log(c)
    return f'{b}^({typed(m*x+k)})={c}^({typed(p*x+q)})', ('roots', [(q * sp.log(c) - k * sp.log(b)) / d])
def q_logsum():
    p = R.randint(1, 6); a = R.randint(-p + 1, 6); b = R.randint(-p + 1, 6); f = R.choice(['ln', 'log']); c = (p + a) * (p + b)
    lhs = f'{f}({typed(x+a)})+{f}({typed(x+b)})'; ans = [t for t in sp.solve((x + a) * (x + b) - c, x) if t + a > 0 and t + b > 0]
    return f'{lhs}={f}({c})', ('roots', ans)
def q_radical():
    r = R.randint(1, 7); b = R.randint(-5, 5); a = (r + b) ** 2 - r; op = f'sqrt({typed(x+a)})={typed(x+b)}'
    ans = [t for t in sp.solve(x + a - (x + b) ** 2, x) if t + b >= 0]; return op, ('roots', sorted(ans))
def q_modulus():
    a, b, c = small(1, 5), small(), R.randint(1, 9); return f'abs({typed(a*x+b)})={c}', ('roots', sorted([(c - b) / a, (-c - b) / a]))
def q_rationalinequality():
    a, b = small(-6, 6), small(-6, 6)
    if a == b: return q_rationalinequality()
    op = R.choice(['<', '>', '<=', '>=']); return f'({typed(x+a)})/({typed(x+b)}){op}0', ('inequality', ((x + a) / (x + b), op))
def q_modulusinequality():
    a, b, c = small(1, 4), small(), R.randint(1, 9); op = R.choice(['<', '>', '<=', '>=']); return f'abs({typed(a*x+b)}){op}{c}', ('inequality', (sp.Abs(a * x + b) - c, op))
def q_system3():
    m = sp.Matrix(3, 3, lambda i, j: small(-4, 4)); v = sp.Matrix([small(-5, 5) for _ in range(3)])
    if m.det() == 0: return q_system3()
    w = m * v; return ', '.join(f'{typed(m[i,0]*x+m[i,1]*y+m[i,2]*z)}={w[i]}' for i in range(3)), ('triple', list(v))
def q_simplify():
    a, b, c = small(-6, 6), small(-6, 6), small(-6, 6); return R.choice([lambda: (f'({typed(sp.expand((x+a)*(x+b)))})/({typed(x+a)})', ('function', x + b)),
        lambda: (f'({typed(sp.expand((x+a)*(x+b)))})/({typed(sp.expand((x+a)*(x+c)))})', ('function', (x + b) / (x + c))), lambda: (f'1/({typed(x+a)})+1/({typed(x+b)})', ('function', 1 / (x + a) + 1 / (x + b))),
        lambda: (f'({typed(a*x+b)})^2-({typed(a*x+c)})^2', ('function', (a * x + b) ** 2 - (a * x + c) ** 2)), lambda: (f'{typed(a*x+b)}+3({typed(c*x+a)})', ('function', a * x + b + 3 * (c * x + a)))])()
def q_limit():
    k, m, a = R.randint(1, 5), R.randint(1, 5), small(-4, 4)
    f, at = R.choice([(sp.sin(k * x) / (m * x), 0), ((1 - sp.cos(k * x)) / x ** 2, 0), ((x ** 2 - a ** 2) / (x - a), a), ((sp.exp(k * x) - 1) / x, 0), ((k * x ** 2 + a * x) / (m * x ** 2 + 1), sp.oo), ((1 + sp.Integer(k) / x) ** x, sp.oo), (sp.log(1 + k * x) / x, 0), (sp.sqrt(x ** 2 + k * x) - x, sp.oo), (sp.tan(k * x) / x, 0), (sp.log(x) / x, sp.oo)])
    return f'limit({typed(f)},x,{"inf" if at == sp.oo else at})', ('value', sp.limit(f, x, at))
def q_series():
    n = R.randint(3, 30); f = R.choice([x, x ** 2, 2 * x + 1, x ** 3, 3 * x - 2, x * (x + 1)]); return f'sum(k,1,{n},{typed(f).replace("x","k")})', ('value', sum(f.subs(x, i) for i in range(1, n + 1)))
def q_geometric():
    a, b = sp.Integer(R.randint(1, 6)), sp.Rational(R.randint(1, 4), R.randint(5, 9)); return f'sum(n,0,inf,{a}*({b})^n)', ('value', a / (1 - b))
def q_vector():
    v, w = [[int(small(-6, 6)) for _ in range(3)] for _ in range(2)]; a, b = sp.Matrix(v), sp.Matrix(w); t = lambda u: '[' + ','.join(map(str, u)) + ']'
    return R.choice([(f'dot({t(v)},{t(w)})', ('value', a.dot(b))), (f'norm({t(v)})', ('value', a.norm())), (f'cross({t(v)},{t(w)})', ('matrix', a.cross(b).T))])
def q_tangentslope():
    f = R.choice([x ** 3 + small() * x, sp.sin(x), x ** 2 * sp.exp(x), sp.log(x), sp.sqrt(x), 1 / x, sp.cos(2 * x)]); a = R.choice([1, 2, 3, 4]) if not f.has(sp.sin, sp.cos) else R.choice([sp.pi / 3, sp.pi / 4, sp.pi / 6])
    return f'derivative({typed(f)},{typed(sp.sympify(a))})', ('value', sp.diff(f, x).subs(x, a))
def q_complexroots():
    p, q = small(-4, 4), small(1, 5); return f'{typed(sp.expand((x-p)**2+q**2))}=0', ('roots', [p + q * sp.I, p - q * sp.I])
def q_choice():
    n = R.randint(4, 12); k = R.randint(1, n - 1); return R.choice([(f'nCr({n},{k})', ('value', sp.binomial(n, k))), (f'nPr({n},{k})', ('value', sp.ff(n, k))), (f'{n}!/({k}!{n-k}!)', ('value', sp.binomial(n, k)))])
def q_percent():
    a, b = R.randint(2, 95), R.randint(10, 900); return R.choice([(f'{a}% of {b}', ('value', sp.Rational(a * b, 100))), (f'{b}+{a}%', ('value', b * (1 + sp.Rational(a, 100)))), (f'{b}-{a}%', ('value', b * (1 - sp.Rational(a, 100))))])
def q_expand():
    e = R.choice([(small(1, 4) * x + small()) * (small(1, 4) * x + small()), (x + small()) ** 3, (x + small()) * (x ** 2 + small() * x + small()), (small(2, 3) * x + small()) ** 2])
    return f'expand({typed(e)})', ('function', e)
def q_factor():
    e = sp.expand((x + small()) * (x + small()) * R.choice([1, 1, x + small(), 2, 3])); return f'factor({typed(e)})', ('factored', e)
def q_matrix():
    n = R.choice([2, 2, 3]); m = lambda: sp.Matrix(n, n, lambda i, j: small(-5, 6)); a, b = m(), m()
    show = lambda t: '[' + ','.join('[' + ','.join(map(str, t.row(i))) + ']' for i in range(n)) + ']'
    k = R.choice(['det', 'mul', 'add', 'inv'])
    if k == 'det': return f'det({show(a)})', ('value', a.det())
    if k == 'inv': return (f'inv({show(a)})', ('matrix', a.inv())) if a.det() != 0 else q_matrix()
    return (f'{show(a)}*{show(b)}', ('matrix', a * b)) if k == 'mul' else (f'{show(a)}+{show(b)}', ('matrix', a + b))
def q_statistics():
    v = [R.randint(1, 20) for _ in range(R.randint(3, 7))]; n = len(v); m = sp.Rational(sum(v), n); f = R.choice(['mean', 'varp', 'stdevp', 'var', 'median'])
    s = sum((t - m) ** 2 for t in v); w = {'mean': m, 'varp': s / n, 'stdevp': sp.sqrt(s / n), 'var': s / (n - 1), 'median': sp.Rational(sorted(v)[n // 2] + sorted(v)[(n - 1) // 2], 2)}[f]
    return f'{f}({",".join(map(str, v))})', ('value', w)


# A second set, of what a course goes on to.
def real(ans): return sorted({sp.nsimplify(t) if t.is_Rational else t for t in ans if abs(sp.im(sp.N(t))) < 1e-12}, key=lambda t: float(sp.re(sp.N(t))))
def turn(e, n=24): return [sp.pi * sp.Rational(k, n // 2) for k in range(n + 1) if sp.simplify(e.subs(x, sp.pi * sp.Rational(k, n // 2))) == 0]
def q_squares():
    a, b, c = R.choice([1, 1, 2, 3]), R.choice([0, 0, small(), small()]), R.randint(1, 40); L = typed(x + b); return f'{"" if a == 1 else a}{L if b == 0 else "(" + L + ")"}^2={c}', ('roots', real(sp.solve(a * (x + b) ** 2 - c, x)))
def q_doubleangle():
    l, r = R.choice([(sp.sin(2 * x), sp.cos(x)), (sp.sin(2 * x), sp.sin(x)), (sp.cos(2 * x), sp.cos(x)), (sp.cos(2 * x), sp.sin(x)), (2 * sp.sin(x) * sp.cos(x), sp.Rational(1, 2)), (2 * sp.cos(x) ** 2, 1 + sp.sin(x)), (sp.sin(x) + sp.cos(x), sp.Integer(1)),
                     (sp.sqrt(3) * sp.sin(x) + sp.cos(x), sp.Integer(1)), (sp.tan(x) ** 2, sp.Integer(3)), (sp.sin(x) * sp.cos(x), sp.Integer(0)), (sp.sin(x), sp.sqrt(3) * sp.cos(x)), (sp.cos(2 * x) + 3 * sp.sin(x), sp.Integer(2))])
    bad = [sp.pi / 2, 3 * sp.pi / 2] if (l - r).has(sp.tan) else []
    return f'{typed(l)}={typed(r)}', ('roots', [t for t in turn(l - r) if t not in bad])
def q_logbases():
    b = R.choice([2, 3]); k = R.randint(1, 3); return f'log(x,{b})+log(x,{b*b})={3*k}', ('roots', [sp.Integer(b) ** (2 * k)])
def q_reciprocal():
    p, q = R.randint(1, 5), R.randint(1, 5); v = sp.Rational(p, q); return f'x+{R.choice(["1"])}/x={typed(v + 1 / v)}', ('roots', sorted({v, 1 / v}))
def q_rationalsum():
    a, k, m = small(-5, 5), R.randint(1, 4), R.randint(1, 4); e = k / x + m / (x + a) - 1; return f'{k}/x+{m}/({typed(x+a)})=1', ('roots', real(sp.solve(sp.numer(sp.together(e)), x)))
def q_fractionalpower():
    r = R.randint(1, 5); b = small(-4, 4); return R.choice([(f'({typed(x+b)})^(1/3)={r}', ('roots', [sp.Integer(r ** 3 - b)])), (f'x^(3/2)={r**3}', ('roots', [sp.Integer(r ** 2)])), (f'({typed(x+b)})^(1/2)={r}', ('roots', [sp.Integer(r ** 2 - b)]))])
def q_exponentforms():
    b = R.choice([2, 3, 5]); p, q = small(-4, 4), small(-4, 4); return R.choice([lambda: (f'{b}^({typed(sp.expand((x-p)*(x-q)))})=1', ('roots', sorted({p, q}))), lambda: (f'e^({typed(2*x+p)})=e^({typed(x+q)})', ('roots', [q - p])),
        lambda: (f'{R.randint(2,5)}*{b}^x={R.randint(6,60)}', None), lambda: (f'{b}^x+{b}^(x+1)={(1+b)*b**2}', ('roots', [sp.Integer(2)]))])()
def q_othersides():
    a, b, c, d = small(1, 4), small(), small(1, 4), small()
    if a == c: a += 1
    return R.choice([(f'abs({typed(a*x+b)})=abs({typed(c*x+d)})', ('roots', sorted({(d - b) / (a - c), (-d - b) / (a + c)}))), (f'abs({typed(x+b)})={typed(2*x)}', ('roots', sorted({t for t in (b, -b / 3) if t >= 0 and abs(t + b) == 2 * t})))])
def q_cubicinequality():
    rs = sorted(R.sample(range(-5, 6), 3)); op = R.choice(['<', '>', '<=', '>=']); e = polynomial([sp.Integer(r) for r in rs]); return f'{typed(e)}{op}0', ('inequality', (e, op))
def q_twosided():
    a, b, c, d = small(1, 5), small(), small(-5, 5), small(); op = R.choice(['<', '>', '<=', '>='])
    if a == c: a += 1
    return R.choice([(f'{typed(a*x+b)}{op}{typed(c*x+d)}', ('inequality', (a * x + b - c * x - d, op))), (f'{b}/({typed(x+d)}){op}{abs(c)}', ('inequality', (b / (x + d) - abs(c), op)))])
def q_trigvalues():
    d = R.choice([15, 30, 45, 60, 75, 105, 120, 135, 150, 165, 210, 225, 240, 300, 315, 330]); r = sp.pi * d / 180; f = R.choice(['sin', 'cos', 'tan', 'sec', 'csc', 'cot'])
    return (f'{f}({d}°)' if R.random() < 0.5 else f'{f}({typed(r)})'), ('value', sp.simplify(getattr(sp, f)(r)))
def q_inverse():
    f, v = R.choice([(f, v) for f in ('asin', 'acos') for v in ('1/2', '-1/2', 'sqrt(3)/2', '-sqrt(2)/2', '1', '0')] + [('atan', v) for v in ('1', '-1', 'sqrt(3)', 'sqrt(3)/3')]); return f'{f}({v})', ('value', getattr(sp, f)(sp.sympify(v)))
def q_complexforms():
    a, b = small(-5, 5), small(-5, 5); z = a + b * sp.I; t = f'{a}{b:+d}i'.replace('+1i', '+i').replace('-1i', '-i'); n = R.randint(2, 7); k = R.choice([sp.Rational(1, 3), sp.Rational(1, 4), sp.Rational(2, 3), sp.Rational(5, 6), sp.Integer(1)])
    return R.choice([(f'({t})^{n}', ('value', sp.expand(z ** n))), (f'abs({t})', ('value', sp.Abs(z))), (f'(1+i)^{n+3}', ('value', sp.expand((1 + sp.I) ** (n + 3)))), (f'(sqrt(3)+i)^{n}', ('value', sp.expand((sp.sqrt(3) + sp.I) ** n))),
        (f'e^(i*{typed(k*sp.pi)})', ('value', sp.expand_complex(sp.exp(sp.I * k * sp.pi)))), (f'conj({t})/({t})', ('value', sp.expand(sp.radsimp(sp.conjugate(z) / z)))), (f'1/({t})', ('value', sp.radsimp(1 / z))), (f'sqrt({typed(a*a-b*b)}{2*a*b:+d}i)', ('value', z if a > 0 else -z))])
def q_definitehard():
    f, a, b = R.choice([(sp.sin(x) ** 2, 0, sp.pi), (sp.cos(x) ** 2, 0, sp.pi / 4), (x * sp.exp(x), 0, 1), (sp.log(x), 1, sp.E), (1 / (1 + x ** 2), 0, 1), (x * sp.sin(x), 0, sp.pi / 2), (1 / (x ** 2 + 4), 0, 2), (sp.tan(x), 0, sp.pi / 3), (x / (x ** 2 + 1), 0, 2),
        (1 / (x * (x + 1)), 1, 2), (x * sp.log(x), 1, 2), (sp.sqrt(2 * x + 1), 0, 4), (sp.exp(2 * x), 0, sp.log(3)), (x ** 2 * sp.exp(x), 0, 1), (sp.sin(x) * sp.cos(x), 0, sp.pi / 2), (1 / sp.sqrt(1 - x ** 2), 0, sp.Rational(1, 2)), (sp.exp(-x), 0, sp.oo), (1 / x ** 2, 1, sp.oo), (x * sp.exp(-x), 0, sp.oo)])
    return f'integrate({typed(f)},{typed(sp.sympify(a))},{"inf" if b == sp.oo else typed(sp.sympify(b)).replace("E", "e")})', ('value', sp.simplify(sp.integrate(f, (x, a, b))))
def q_limitforms():
    k = R.randint(2, 5); f, at = R.choice([((sp.exp(x) - 1 - x) / x ** 2, 0), (sp.tan(k * x) / x, 0), ((sp.sqrt(x + k ** 2) - k) / x, 0), (sp.log(x) / x, sp.oo), (x * sp.log(x), 0), (sp.log(1 + k * x) / x, 0), ((x ** 3 - k ** 3) / (x - k), k), ((sp.sin(x) - x) / x ** 3, 0),
        (sp.sin(k * x) / sp.sin(x), 0), (x ** 2 * sp.exp(-x), sp.oo), ((k * x + 1) / (x ** 2 + 1), sp.oo), ((sp.sqrt(x) - k) / (x - k ** 2), k * k), (sp.sqrt(x ** 2 + k * x) - x, sp.oo), ((1 - sp.cos(x)) / (x * sp.sin(x)), 0), ((1 + k * x) ** (1 / x), 0)])
    return f'limit({typed(f)},x,{"inf" if at == sp.oo else at})', ('value', sp.limit(f, x, at))
def q_bigexpand():
    a, b, n = small(1, 3), small(-3, 3), R.randint(4, 6); return f'expand(({typed(a*x+b)})^{n})', ('function', (a * x + b) ** n)
def q_wholes():
    a, b = R.randint(12, 400), R.randint(12, 400); return R.choice([(f'gcd({a},{b})', ('value', sp.gcd(a, b))), (f'lcm({a},{b})', ('value', sp.lcm(a, b))), (f'{a}/{b}+{b}/{R.randint(3, 40)}', None), (f'{a} mod {R.randint(3, 11)}', None), (f'(3/4+{a}/{b})*(5/6)', ('value', (sp.Rational(3, 4) + sp.Rational(a, b)) * sp.Rational(5, 6)))])
def q_words():
    a, b, c = R.randint(2, 9), R.randint(1, 20), R.randint(21, 60); n = a * a * R.choice([2, 3, 5])
    return R.choice([(f'solve {a}x+{b}={c}', ('roots', [sp.Rational(c - b, a)])), (f'derivative of x^{a} sin(x)', ('function', sp.diff(x ** a * sp.sin(x), x))), (f'integral of x^{a}+{b}', ('antiderivative', x ** a + b)), (f'square root of {n}', ('value', sp.sqrt(n))), (f'what is {a}/{c} of {b}', ('value', sp.Rational(a * b, c))), (f'factor x^2+{a+b}x+{a*b}', ('factored', (x + a) * (x + b))), (f'expand (x+{a})(x-{b})', ('function', (x + a) * (x - b)))])
def q_nestedderivative():
    k, m = R.randint(2, 5), R.randint(1, 5); f = R.choice([sp.sin(x ** 2 + m), sp.exp(sp.sin(k * x)), sp.sqrt(x ** 2 + m), (x ** 2 + m) ** k, sp.log(sp.sin(x)), sp.tan(k * x), (x + m) / (x ** 2 + 1), sp.asin(x), sp.atan(k * x), sp.sin(x) ** k, x ** x, sp.Integer(k) ** x, x * sp.exp(-x) * sp.cos(x), 1 / sp.cos(x), sp.log(x ** 2 + m) * x, sp.exp(-x ** 2 / 2)])
    return f'derivative({typed(f)})', ('function', sp.diff(f, x))
def q_algebraic():
    a, b, c = small(-5, 5), small(-5, 5), small(1, 5); return R.choice([(f'{c}/({typed(x+a)})-{b}/({typed(x+a)})', ('function', (c - b) / (x + a))), (f'x/({typed(x+a)})+{c}/x', ('function', x / (x + a) + c / x)), (f'(x^3{a**3:+d})/({typed(x+a)})', ('function', x ** 2 - a * x + a ** 2)), (f'(x^2{-a*a:+d})/x*(x/({typed(x+a)}))', ('function', x - a)), (f'(1/x+1/{c})/(x{c:+d})', ('function', 1 / (c * x)))])
def q_curves():
    p, q = sorted(R.sample(range(-4, 5), 2))
    if p + q == 0: return q_curves()   # y = 4 leaves only x to be found
    return f'y=x^2, y={typed(sp.expand((p+q)*x-p*q))}', ('points', [(p, p * p), (q, q * q)])
def q_circleline():
    a, b = R.choice([(3, 4), (4, 3), (6, 8), (5, 12)]); return f'x+y={a+b}, xy={a*b}', ('points', sorted([(a, b), (b, a)]))
def q_powersofi():
    n = R.randint(3, 60); return R.choice([(f'i^{n}', ('value', sp.I ** n)), (f'sqrt(-{n})', ('value', sp.sqrt(-n))), (f'(2i)^{n%7+2}', ('value', sp.expand((2 * sp.I) ** (n % 7 + 2))))])
def q_roots():
    n = R.choice([8, 27, 16, 81, 54, 24, 40, 250, 162]); k = R.choice([3, 3, 4]); v = sp.root(n, k)
    if v.is_Integer or v.as_coeff_Mul()[0] != 1 or sp.perfect_power(n): return f'root({n},{k})', ('value', v)
    return q_roots()   # in its simplest form as it is
def q_hyperbolic():
    n = R.randint(2, 5); return R.choice([(f'sinh(ln({n}))', ('value', (sp.Integer(n) - sp.Rational(1, n)) / 2)), (f'cosh(ln({n}))', ('value', (sp.Integer(n) + sp.Rational(1, n)) / 2)), (f'derivative(sinh({n}x))', ('function', n * sp.cosh(n * x))), (f'e^x-e^(-x)={typed(sp.Integer(n)-sp.Rational(1,n))}', ('roots', [sp.log(n)]))])

def q_oblique():
    p = sp.Poly([small(-4, 4), small(-5, 5), small(-6, 6)] if R.random() < 0.7 else [small(-3, 3), small(-4, 4), small(-4, 4), small(-5, 5)], x).as_expr()
    q = (small(1, 3) * x + small(-4, 4)) if sp.degree(p, x) == 2 else x ** 2 + small(-4, 4) * x + small(-5, 5); a, b = sp.div(p, q, x)
    if b == 0 or sp.gcd(p, q).has(x): return q_oblique()
    return f'y=({typed(p)})/({typed(q)})', ('asymptotes', (a, sorted(real(sp.solve(q, x)), key=float)))

KINDS = {n[2:]: f for n, f in globals().items() if n.startswith('q_')}

# ---------------------------------------------------------------- reading what is shown

SUP = str.maketrans('⁰¹²³⁴⁵⁶⁷⁸⁹⁻⁺ˣ', '0123456789-+x')
LOCAL = {'root': sp.root, 'e': sp.E, 'i': sp.I, 'π': sp.pi, 'pi': sp.pi, 'ln': sp.log, 'log': lambda a, b=10: sp.log(a) / sp.log(b), 'x': x, 'y': y, 'z': z, 'C': sp.Integer(0), 'c': sp.Integer(0),
         'asin': sp.asin, 'acos': sp.acos, 'atan': sp.atan, 'arcsin': sp.asin, 'arccos': sp.acos, 'arctan': sp.atan, 'sec': sp.sec, 'csc': sp.csc, 'cot': sp.cot, 'abs': sp.Abs, 'sqrt': sp.sqrt, 'cbrt': sp.cbrt,
         'deg': lambda a: a * sp.pi / 180, 'E': sp.E}

def read(s):
    """A line as it is shown, √3 i/2 and x²·sin(x), read by SymPy."""
    s = s.strip().lstrip('=≈').strip().replace('−', '-').replace('·', '*').replace('×', '*').replace('÷', '/').replace('π', ' pi ').replace('^', '**')
    s = re.sub(r'([⁰¹²³⁴⁵⁶⁷⁸⁹⁻⁺ˣ]+)', lambda m: '**(' + m[1].translate(SUP) + ')', s)
    s = re.sub(r'∛\(', 'cbrt(', s); s = re.sub(r'∛(\d+|[a-z])', r'cbrt(\1)', s)
    s = re.sub(r'∜(\d+)', r' root(\1,4)', s); s = re.sub(r'√\(', 'sqrt(', s); s = re.sub(r'√(\d+(?:\.\d+)?|[a-z])', r' sqrt(\1)', s)
    s = re.sub(r'(ln|log)\|([^|]+)\|', r'\1(abs(\2))', s); s = re.sub(r'\|([^|]+)\|', r'abs(\1)', s); s = re.sub(r'(\d)\s*°', r'\1*pi/180', s)
    s = re.sub(r'(?<=[0-9)])\s*(?=(?:sqrt|cbrt|abs|sin|cos|tan|sec|csc|cot|ln|log|pi|e\b|i\b|[xyz]\b|\())', '*', s)
    s = re.sub(r'(?<=[0-9)xyziI])\s+(?=[a-z(])', '*', s); s = re.sub(r'\bpi\s*(?=[a-z(])', 'pi*', s); s = re.sub(r'\bpi\s+(?=[0-9])', 'pi*', s)
    return parse_expr(s, local_dict=dict(LOCAL), transformations=standard_transformations + (implicit_multiplication_application,), evaluate=True)

def near(a, b, tol=1e-6):
    a, b = complex(sp.N(a, 20)), complex(sp.N(b, 20)); return abs(a - b) <= tol * max(1, abs(a), abs(b))

def same(f, g):
    """Two functions of x, at places neither is undefined."""
    ok = 0
    for t in (0.37, 1.23, 2.71, 4.4, 0.81, 7.3):
        try: a, b = complex(sp.N(sp.sympify(f).subs(x, t), 20)), complex(sp.N(sp.sympify(g).subs(x, t), 20))
        except Exception: continue
        if any(map(lambda c: math.isnan(c.real) or math.isinf(c.real), (a, b))): continue
        if abs(a - b) > 1e-5 * max(1, abs(a), abs(b)): return False
        ok += 1
    return ok > 0

def short(v):
    """Whether it has an exact form short enough to be wanted."""
    v = sp.nsimplify(sp.radsimp(sp.simplify(v))) if v.is_number else v
    s = str(v); nested = any(p.base.has(sp.Pow) and not p.exp.is_Integer for p in v.atoms(sp.Pow) if p.base.is_number and not p.base.is_Rational)
    return not nested and not v.has(sp.Function) and v.count_ops() <= 14 and max([abs(n.p) for n in v.atoms(sp.Rational)] + [1]) < 100000 and max([n.q for n in v.atoms(sp.Rational)] + [1]) <= 2000

def parts(line):
    line = re.sub(r'^[A-Za-zθ]\s*[=≈]\s*', '', line.strip()); out = []
    for p in re.split(r',\s+| or ', line):
        if '±' in p: out += [p.replace('±', '+'), p.replace('±', '-')]
        else: out.append(p)
    return out

def check(q, want, got):
    """What is wrong with what is shown: (kind of fault, more)."""
    kind, v = want
    if got.get('exact') is None: return 'silent', ''
    exact, steps = got['exact'], got.get('steps', [])
    try:
        if kind == 'value':
            if exact in ('Undefined', 'Too large'): return ('wrong', exact) if not v.has(sp.zoo, sp.nan) else None
            shown = exact.split(':')[-1]
            if not near(read(shown), v, 1e-4 if '≈' in exact else 1e-9): return 'wrong', f'{exact}, not {v}'
            if re.sub(r'[^a-z0-9/]', '', q) == re.sub(r'[^a-z0-9/]', '', str(v)): return None   # in its simplest form as typed
            if '≈' in exact and short(v): return 'inexact', f'{exact} for {sp.radsimp(sp.simplify(v))}'
            if re.search(r'\d\.\d', exact) and short(v) and not sp.nsimplify(sp.simplify(v)).is_rational: return 'inexact', f'{exact} for {sp.radsimp(sp.simplify(v))}'
            for s in steps:
                m = s['math'].strip(); m = '= ' + m[1:].split(' = ')[-1] if m.startswith('=') else m
                if any(c in m for c in '…∑∏') or 'P(' in m or 'C(' in m or '∑' in q: continue
                if m.startswith(('=', '≈')) and got['kind'] in ('Evaluating', 'Working with complex numbers'):
                    if not near(read(m), v, 1e-3 if '≈' in m or re.search(r'\d\.\d', m) else 1e-8): return 'broken', f"{s['label']}: {m}"
                    if '≈' not in m and re.search(r'\d\.\d', m) and short(v) and not sp.nsimplify(sp.simplify(v)).is_rational and '.' not in q: return 'inexact', f"in the working, {m}"
        elif kind == 'roots':
            if not v or all(not sp.im(sp.N(t)) == 0 for t in v):
                if 'i' not in exact and 'no real' not in (exact + got.get('approx', '')).lower(): return 'wrong', f'{exact}, not {v}'
            else:
                # More than the card has room for are all in the panel.
                shown = [read(p) for p in (parts(exact) if '…' not in exact else [re.split('[≈(]', s)[0] for s in (parts(l)[0] for l in got['solutions'])])]
                if len(shown) != len(v) or any(not any(near(s, t, 1e-4 if '≈' in exact else 1e-9) for s in shown) for t in v): return 'wrong', f'{exact}, not {v}'
                if '≈' in exact and all(short(t) for t in v): return 'inexact', f'{exact} for {v}'
        elif kind == 'pair':
            for name, t in zip('xy', v):
                m = re.search(name + r'\s*=\s*([^,]+)', exact)
                if not m or not near(read(m[1]), t, 1e-9): return 'wrong', f'{exact}, not {v}'
        elif kind == 'asymptotes':
            said = [l.replace(' asymptote: ', '|').split('|') for l in got.get('solutions', []) if ' asymptote: ' in l]; slant = [l for k, l in said if k == 'Oblique']; up = [read(l.split('=')[1]) for k, l in said if k == 'Vertical']
            if len(slant) != 1 or not same(read(slant[0].split('=')[1]), v[0]) or len(up) != len(v[1]) or any(not near(a, b, 1e-6) for a, b in zip(up, v[1])): return 'wrong', f'{said}, not {v}'
        elif kind == 'points':
            text = exact + ' ' + (got.get('approx') or '') + ' ' + ' '.join(got.get('solutions', [])); seen = {(sp.nsimplify(a), sp.nsimplify(b)) for a, b in re.findall(r'\(?x\s*=\s*(-?[\d./]+),\s*y\s*=\s*(-?[\d./]+)', text.replace('−', '-'))} | {(sp.nsimplify(a), sp.nsimplify(b)) for a, b in re.findall(r'\((-?[\d./]+),\s*(-?[\d./]+)\)', text.replace('−', '-'))}
            if not {(sp.Integer(a), sp.Integer(b)) for a, b in v} <= seen: return 'wrong', f'{exact}, not {v}'
        elif kind == 'triple':
            for name, t in zip('xyz', v):
                m = re.search(name + r'\s*=\s*([^,]+)', exact)
                if not m or not near(read(m[1]), t, 1e-9): return 'wrong', f'{exact}, not {v}'
        elif kind == 'function':
            if not same(read(exact.split('=')[-1]), v): return 'wrong', f'{exact}, not {v}'
        elif kind == 'factored':
            if not same(read(exact), v): return 'wrong', f'{exact}, not {v}'
            if '(' not in exact: return 'wrong', f'{exact} is not factorised'
        elif kind == 'antiderivative':
            if not same(sp.diff(read(exact), x), v): return 'wrong', f'{exact}'
        elif kind == 'inequality':
            e, op = v; f = lambda t: {'<': t < 0, '>': t > 0, '<=': t <= 0, '>=': t >= 0}[op]
            text = exact.replace('−', '-').replace('≤', '<=').replace('≥', '>=')
            for t in [sp.Rational(k, 4) for k in range(-60, 61)]:
                told = any(all(eval(re.sub(r'(?<![\d.])(-?\d+)/(\d+)', r'(\1/\2)', a.replace('x', f'({float(t)})')).replace('<=', '§').replace('>=', '¶').replace('§', '<=').replace('¶', '>='), {}) for a in p.split(' and ')) for p in text.split(' or ')) if text != 'All real x' else True
                at = e.subs(x, t)
                if told != (at.is_finite is not False and bool(f(at))): return 'wrong', f'{exact} at x = {t}'
        elif kind == 'matrix':
            shown = exact.replace('−', '-').lstrip('= '); rows = [[sp.nsimplify(c) for c in r.split(',')] for r in re.findall(r'\[([^\[\]]+)\]', shown)]
            if sp.Matrix(rows) != v: return 'wrong', f'{exact}, not {v.tolist()}'
    except (SyntaxError, TypeError, ValueError, AttributeError, NameError, IndexError, ZeroDivisionError, sp.SympifyError) as why:
        return 'unread', f'{exact} ({type(why).__name__}: {str(why)[:80]})'
    # The working, whatever it is of.
    busy = len(re.findall(r'[-+*/^]|sqrt|sin|cos|tan|ln|log|\)\(', q))
    lines = [s for s in steps if s['math'] or s['note']]
    if not lines and busy > 0: return 'thin', 'no working'
    if kind == 'value' and len(lines) <= 1 and busy >= 5 and got['kind'] in ('Evaluating', 'Working with complex numbers'): return 'thin', f"only: {lines[0]['label'] if lines else ''}"
    if kind in ('roots', 'antiderivative', 'function', 'inequality', 'pair') and len(lines) < 2 and busy >= 3 and 'expand' not in q: return 'thin', f"only: {lines[0]['label']}"
    if got.get('ms', 0) > 400: return 'slow', f"{got['ms']:.0f} ms"
    return None

class Late(BaseException): pass
def late(*_): raise Late
JOBS = []
def judge(i):
    """One question's fault. SymPy is given up on after a while, which is said and not passed over."""
    q, want, got = JOBS[i]
    if got.get('crash'): return 'crash', ''
    signal.signal(signal.SIGALRM, late); signal.alarm(15)
    try: return check(q, want, got)
    except Late: return 'unchecked', f"{got.get('exact')} (SymPy took too long)"
    finally: signal.alarm(0)

def main():
    p = argparse.ArgumentParser(); p.add_argument('binary'); p.add_argument('--seed', type=int, default=None); p.add_argument('--count', type=int, default=60)
    p.add_argument('--only', default=''); p.add_argument('--show', type=int, default=6); a = p.parse_args()
    seed = a.seed if a.seed is not None else random.randrange(10 ** 6); R.seed(seed)
    asked = []
    for name, make in KINDS.items():
        if a.only and name not in a.only.split(','): continue
        seen = set()
        for _ in range(a.count * 4):
            if len(seen) >= a.count: break
            try: q, want = make()
            except (ZeroDivisionError, TypeError, ValueError, RecursionError): continue
            if want is None:   # worked by SymPy from the question itself
                try: want = ('roots', real(sp.solve(read(q.split('=')[0]) - read(q.split('=')[1]), x))) if '=' in q else ('value', sp.sympify(eval(re.sub(r'(\d+)', r'sp.Integer(\1)', q.replace(' mod ', '%')))))
                except Exception: continue
            if want[0] == 'value': want = ('value', sp.sympify(want[1]))
            v = want[1]
            if q in seen or len(q) > 150 or (want[0] == 'value' and (v.has(sp.zoo, sp.nan, sp.oo) or not v.is_number or v.has(sp.Limit))): continue
            seen.add(q); asked.append((name, q, want))
    folder = tempfile.mkdtemp(); inputs, outputs = os.path.join(folder, 'in.txt'), os.path.join(folder, 'out.jsonl')
    rest, results = [q for _, q, _ in asked], {}
    while rest:
        open(inputs, 'w').write('\n'.join(rest)); subprocess.run([a.binary, inputs, outputs], stderr=subprocess.DEVNULL)
        done = [json.loads(l) for l in open(outputs) if l.endswith('\n')]
        for g in done: results[g['q']] = g
        if len(done) < len(rest): results[rest[len(done)]] = {'crash': True}
        rest = rest[len(done) + 1:]
    faults, totals = {}, {}
    JOBS[:] = [(q, want, results.get(q, {})) for _, q, want in asked]
    with multiprocessing.get_context('fork').Pool(max(1, (os.cpu_count() or 2) // 2)) as pool: found = pool.map(judge, range(len(JOBS)), chunksize=4)
    for (name, q, want), fault in zip(asked, found):
        totals[name] = totals.get(name, 0) + 1
        if fault: faults.setdefault(name, {}).setdefault(fault[0], []).append((q, fault[1]))
    bad = 0
    print(f'seed {seed}')
    for name in totals:
        f = faults.get(name, {}); n = sum(map(len, f.values())); bad += n
        print(f"{name:14} {totals[name] - n:4}/{totals[name]:<4}" + ''.join(f'  {k} {len(v)}' for k, v in f.items()))
        for k, v in f.items():
            for q, more in v[:a.show]: print(f'      {k:8} {q}   →  {more}'[:230])
    print(f'{len(asked) - bad} of {len(asked)} without a fault')
    sys.exit(1 if bad else 0)

main()
