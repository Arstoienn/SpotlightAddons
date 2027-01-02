# Spotlight Add-ons

Type an equation into Spotlight and the answer appears on a glass card just above it, as you type,
the way Spotlight's own calculator answers 2+2. The card first shows what was typed as it was
understood, typeset, fractions stacked and the values given after it, and the answer beneath, so
that a slip in what was typed is seen before the answer is trusted. Bring the pointer to the card and it grows into a
panel with the working, every solution and a graph; move the pointer off and it shrinks back.

Opening Spotlight Add-ons itself, from Spotlight or Finder, opens the preferences; there is no second app.

## What it does

- **Equations**: one unknown or several, exactly where that can be done, with the working and a graph:
  linear, quadratic and higher, exponential, logarithmic and trigonometric (in radians and in degrees, over
  one turn or a range you give), rational (`1/x+1/(x+1)=1`), systems, and formulas turned round or with
  values given. A quadratic with no real root gives its complex roots.
- **Curves**: one equation in x and y alone, or a function written with its name, is drawn: `y = x^2`,
  `f(x) = sin x`, `x^2 + y^2 = 5`. The card says what it is (a straight line with its gradient and intercept,
  a parabola with its vertex, a circle with its centre and radius, an ellipse with its semi-axes, or a curve
  with its turning points), and the working finds where it crosses the axes. Other letters make it a formula,
  which is turned round instead; where one of them is only ever an angle, `csc(theta) = x`, `r = 2cos(theta) + 1`,
  it is drawn as well, the angle across. `sinx` by itself is drawn as y = sin x.
- **Inequalities** in one letter, alone or together: `x^2>4`, `1<x<5`, `x>1 && x<5`.
- **Arithmetic**, with the functions of a calculator, percentages, whole numbers written out in full,
  complex numbers, statistics and distributions, matrices and vectors, and sequences.
- **Uncertainties**, `(5.0±0.1)*(2.0±0.05)`, **dates and times**, `days until 1 May`, `3pm London in Taipei`, and a
  **line of best fit**, `fit (1,2),(2,4.1),(3,6.2)`, drawn through its points.
- **Units, bases and money**: `5 km to miles`, `255 in hex`, `0.75 to fraction`, `2024 to roman`, `750 USD to NTD`.
- **Algebra by name**: `expand`, `factor`, `derivative`, `integrate`, `limit`; and trigonometric
  identities, `sin(x)^2+cos(x)^2` as 1. A sum to a power is multiplied out as it is typed: `(a+b)^2`.
- **True or false** for statements with numbers alone, joined with `&&`, `||` and `not`.
- **Digests**, a **path** to a file, `ans` for the last answer and `clip` for the clipboard.
- A **command for Terminal**, typed after `>`: `> top` is typed at the prompt in a new Terminal window when its card is clicked, and runs when you press Return there. Return over Spotlight types it too. Off unless chosen in the settings.
- **Astronomy**, typed after `@`: `@ escape_velocity(earth)`, `@ orbital_period(1 AU, sun)`, `@ wien_peak(5778 K)`,
  with a list of functions, bodies and units completing what is typed (see [Astronomy mode](#astronomy-mode)).
- **LaTeX** is read for all of it, as it is usually copied.
- An **expression by itself**, `2x` or `2x+3`, is read back with its products written out, 2 · x, what it still wants, a few
  values tried and its graph. `5g`, `4k` and `f/2`, which are names of things, are not.
- What is no mathematics is left alone: `r2d2`, `wi-fi 6`, `5 ft 10`, `$100`, `2026-10-06`, `007`.

The next section is every syntax there is, each with its LaTeX where it has one.

## Syntax

Everything is typed into Spotlight's search field. Each row gives what is typed, and the same in LaTeX.

### Numbers and arithmetic

| Asked | Typed | LaTeX |
| --- | --- | --- |
| Sum, product, quotient | `2+3*4`, `10/4`, `5 x 5`, `5×5`, `5÷5` | `2+3\times 4`, `\frac{10}{4}`, `5\cdot 5`, `5\div 5` |
| Power, root | `2^10`, `2**8`, `x²`, `x⁴`, `sqrt(2)`, `√2`, `cbrt(27)`, `root(27,3)` | `2^{10}`, `\sqrt{2}`, `\sqrt[3]{27}` |
| Brackets, juxtaposition | `2(3+4)`, `(x+1)(x-1)`, `3sin x` | `\left( \right)` |
| Factorial | `5!`, `(n-1)!`, `10!/(3!7!)` | `5!` |
| Percentage | `10*10%`, `200+10%`, `200-10%`, `15% of 80`, `20% off 80` | `10\%`, `15\% \text{ of } 80` |
| Remainder | `17%5`, `17 mod 5`, `mod(17,5)` | `17 \bmod 5`, `17 \pmod{5}` |
| Scientific notation | `5.97e24`, `1.6E-19`, `3e8*2` | the same |
| Grouped digits | `1,000+250` | |
| Money | `$12.50*3`, `€10+5` | |
| Constants | `pi`, `π`, `e^2`; `g`, `G`, `c` and constants of your own when another letter is the unknown | `\pi`, `e^{2}` |
| Degrees and radians | `sin(30°)`, `sin(x deg)`, `sin(x rad)`; radians where nothing is said | `\sin 30^\circ` |
| Rounding | `floor(3.7)`, `ceil(3.2)`, `round(3.14159,2)`, `trunc(3.9)`, `frac(3.75)`, `sign(-5)` | `\lfloor 3.7 \rfloor`, `\lceil 3.2 \rceil` |
| Size | `abs(-5)`, `\|3-7\|` | `\left\| 3-7 \right\|`, `\lvert x \rvert` |
| Greatest, least | `max(3,5,9)`, `min(3,5)` | `\max(3,5,9)` |
| Divisors | `gcd(12,18)`, `lcm(4,6)`, `totient(36)`, `nextprime(100)`, `fib(10)` | `\gcd(12,18)`, `\operatorname{lcm}(4,6)` |
| Choosing, arranging | `nCr(5,2)`, `5C2`, `C(5,2)`, `c(5,2)`, `comb(5,2)`, `nPr(5,2)`, `5P2`, `p(5,2)`; any n, as a binomial expansion has it: `nCr(1/2,3)` is 1/16, and `nCr(8,3)(2x)^3` is 448x³. With letters, by the definition: `C(n,2)` and `nC2` are n(n − 1)/2, `P(n,3)` is n(n − 1)(n − 2), `c(r,r+1)` is 0, `P(n,n)` is n!, `C(n,r)` is n!/(r!(n − r)!), and `C(n+1,2)+C(n,2)` is n² | `\binom{5}{2}`, `{5 \choose 2}`, `\binom{n}{2}` |
| Bits | `1<<4`, `256>>2`, `12&10`, `xor(12,10)`, `bor(12,10)`, `0xFF`, `0b1010` | |
| Logarithms | `ln(e)`, `log(1000)`, `log(8,2)`, `log2(8)`, `log10(1000)`, `lg(8)`, `lb(8)` | `\ln e`, `\log 1000`, `\log_2 8`, `\log_{10} 1000` |
| Trigonometry | `sin`, `cos`, `tan`, `sec`, `csc`, `cot`, `asin`/`arcsin`/`sin^-1`, `sinh`, `asinh`, `atan2(1,1)`, `hypot(3,4)` | `\sin`, `\sec`, `\arcsin`, `\tan^{-1}`, `\sinh` |
| Exponential | `exp(2)`, `e^x` | `\exp(2)`, `e^{x}` |
| Sum, product | `sum(k,1,10,k^2)`, `prod(k,1,5,k)` | `\sum_{k=1}^{10} k^2`, `\prod_{k=1}^{5} k` |
| Whole numbers in full | `2^64`, `20!`, `30!`, `3^50` are written out to 60 figures | |
| Mixed numbers | `1 1/2 + 2 3/4` | |
| A run of terms | `1+2+...+100`, `2+4+6+…+20`, `1*2*...*5`, `sum of 1 to 100` | |
| Words in front | `solve 2x+3=7`, `find x: 2x=6`, `2x+3=7 solve for x`, `what is 15% of 80`, `calculate 5*5` | |
| Function names | `SIN(30°)`, `Sqrt(16)`, `NCR(5,2)` are the same in capitals | |
| The last answer, the clipboard | `ans`, `ans1`, `ans2`, `clip` | |

### Equations and inequalities

| Asked | Typed | LaTeX |
| --- | --- | --- |
| One unknown | `2n^2=10`, `x^2-5x+6=0`, `2^x=8`, `log(n)=2`, `sqrt(x)=3`, `20=0.5g*t^2`; with the unknown in a denominator, `1/x+1/(x+1)=1` (exact, and what makes a denominator zero struck out); in a choice, `nCr(n,2)=10` is n = 5 (n = −4 counts nothing, and is rejected), `C(n,3)=C(n,2)` is n = 5, and `nCr(10,r)=45` is r = 2, 8, each whole number being tried | `\frac{x}{2}+1=3`, `x^{2}-5x+6=0` |
| Trigonometric | `sin(x)=0.5`, `2sin(3x+1)=1`, `sin(x deg)=0.5`; answered from 0 to 2π, in radians and in degrees | `\sin x=\frac12` |
| In a range | `sin(x)=sqrt(3)/2, 0°<=x<360°`, `cos(x)=1/2, x in [0,2π)` (or `x∈[0,2π)`), `x^2=4, x>0`; degrees where the range is in them | `\sin x=\frac{\sqrt{3}}{2},\quad 0^\circ\le x<360^\circ`, `x\in[0,2\pi)` |
| Systems | `x+y=3, x-y=1`; nonlinear ones too; with values given, `5.05=f*1.6, f=mgcos(25deg)*mu, m=1.3`, where g is 9.8 as there are more letters than equations | `\begin{cases} x+y=3 \\ x-y=1 \end{cases}` |
| A sequence from some terms | nothing is said until it is asked: `u_1=12, u_5=29, d` gives the common difference, `…, r` the common ratio (`±√2`, `±(29/12)^(1/4)`), and `u_1=12, u_5=29, u_10=?` or `S_5=?` a term or a sum; `u_1=2, d=3, u_10=?`, `u_1=2, r=3, S_5=?`. The `=?` may be left out: `u_1=3, d=4, S_10`. A slip for the subscript, `u+1`, `u1`, is read as `u_1` beside `u_5`. The panel draws the terms | `u_{1}=12, u_{5}=29, d` |
| A formula with values given | `v=u+at, u=2, a=3, t=4`, `E=1/2*m*v^2, m=2, v=3`, `PV=nRT, P=2, V=3, n=1, R=8.314`; an expression is worked out, `mg*1.2+1/2mv^2, m=55, v=0.9`, and one with letters left is tidied, `x+y, x=2` being y + 2 and `n(n-1)(n-2)/3!*(-2x)^3, n=1/2` being −x³/2; an angle keeps its unit, `12=1.8+4vcos(theta), theta=30°` (or `30deg`, `pi/6`), and a bare `theta=30` is in radians unless degrees are chosen, the card saying which | |
| Letters that stand together | one equation in several letters that are only ever multiplied together gives them together: `12=1.8+4vcos(theta)` gives v cos(θ) = 2.55, `0.5mv^2=100` gives mv² = 200 | |
| A formula turned round | `1/(7b)=11x/y`, `F=ma, a=?`, `F=kq/r^2, r=?` | `\frac{1}{7b}=\frac{11x}{y}, x=?` |
| Which letter | the unknown is the one letter; `!c` reads c the other way round; Greek names, `theta`, `omega`, …, and subscripts, `F_n`, are letters | `\theta`, `F_{n}` |
| Inequalities | `x^2>4`, `x^2-4<=0`, `x^3-x>0`, `x^2 != 4`, `\|2x+1\|<3`, `exp(x)>1`; together, `1<x<5`, `x>1 && x<5`, `x<1 or x>5`, `x^2>4 && x<10` | `x^2 \ge 4`, `x \ne 2`, `\left\| x \right\| < 3` |
| Complex roots | `x^2+x+1=0` gives x = (−1 ± √3 i)/2; `z^3=8` gives 2, and −1 ± √3 i beneath it, by de Moivre's theorem; so does a polynomial that comes down to a quadratic once its real roots are divided out, `x^3-3x^2+4x-2=0`. A formula with values given, and a range of x, have real roots only | |
| A value of a function | `f(x)=2x+1, f(3)` or `f(x)=2x+1, x=3` is 7; with letters given, `f(x)=ax+b, a=2, b=1, x=3`; with another function, `f(x)=2x+1, g(x)=x^2, f(g(2))` or `f(3)-g(2)`; where it has a value, `f(x)=2x+1, f(x)=7`, or equals another, `f(x)=g(x)` | |
| Tidying | `2x+3x`, `xb+xc`, `(m^4q^4z^-1)(mq^5z^3)`, `x^12/x^3`; coefficients exact, `35x^4/2048`, and a function of the letters as one thing, `2sin(x)+3sin(x)`; a sum to a power, or sums multiplied, is multiplied out: `(a+b)^2`, `(x+1)(x-1)`, `(a+b)^10` | |
| Trigonometric identities | `sin(x)^2+cos(x)^2` is 1, `sin(x)/cos(x)` is tan(x), `2sin(x)cos(x)` is sin(2x), `1-2sin(x)^2` is cos(2x), `1+tan(x)^2` is sec(x)² | `\sin^2 x + \cos^2 x`, `\frac{\sin x}{\cos x}` |

Answers are exact wherever they can be: `sqrt(12)+sqrt(27)` is 5√3, `root(24,3)` is 2∛3, `sin(75°)` is (√6 + √2)/4, and
roots, sines, logarithms, π, e and i are carried through a whole expression, denominators rationalised, with the decimal
beneath. Equations are worked by methods that hold for a whole kind of them rather than for one: undone from the outside in
where the unknown is in one place; a substitution where the same thing is wherever it is (`e^(2x)-5e^x+6=0`,
`2sin(x)^2-sin(x)-1=0`); logarithms combined or brought to one base; roots squared and moduli split, what does not satisfy the
equation being rejected; `a sin x + b cos x = c` as a single sine; the factor theorem; and inequalities of fractions by the signs
between their zeros. Integrals go by the rules (parts, substitution, partial fractions, powers of sines), to infinity
as well, `integrate(x*e^(-x), 0, inf)`. Every step is checked numerically against the question as it is made, every root is put
back, and every antiderivative is differentiated.

### Statistics

`mean`, `median`, `mode`, `stdev` (sample), `stdevp`, `var`, `varp`, `geomean`, `rms`, `range`, `total`,
each of a list: `mean(1,2,3,4)` or `mean([1,2,3,4])`; `quartile([…],1)`, `percentile([…],90)`, `iqr([…])`,
`corr([…],[…])`, `cov([…],[…])`, `linreg([…],[…])` (the line, y = 2x + 1; see below), `zscore(x,mu,sigma)`. Distributions: `binompdf(n,p,k)`, `binomcdf(n,p,k)`,
`normpdf(x[,mu,sigma])`, `normcdf(x[,mu,sigma])`, `normalcdf(lo,hi[,mu,sigma])`, `invnorm(p[,mu,sigma])`,
`poissonpdf(λ,k)`, `poissoncdf(λ,k)`. In LaTeX, `\operatorname{mean}(1,2,3,4)`.
A frequency table is two lists, the values and how often each comes: `mean([1,2,3],[2,1,1])`, and so
`median`, `var`, `varp`, `stdev`, `stdevp` and `total`, each worked through from Σfx and n.

### Lines of best fit

`fit (1,2.1),(2,3.9),(3,6.2)`, three points or more by themselves, `fit [1,2,3],[2.1,3.9,6.2]`, or two columns pasted
from a spreadsheet, `fit 1 2.1 2 3.9 3 6.2`, read in pairs. While a value is still wanting, as in `fit 1,2,3`, the card says which. By least squares: the line, R² and r, the gradient and the
intercept with their standard errors, and the points drawn with the line through them.
A table copied with its headings needs no `fit` before it, in columns (`x y 1 3 2 5 3 6`) or in rows
(`x 1 2 3 y 3 5 6`); headings of more than a letter, Time (s), are read where the table has its tabs, and name the axes.

Beside it, the **exact fit**: the simplest curve through every point. A line is tried first; then the other curves
with two constants, y = abˣ, y = axⁿ, y = a log x + b and y = a/x + b; then a quadratic, y = abˣ + c, a cubic and
upwards, to degree 10. So `fit (1,2),(2,4),(3,8)` gives the line and y = 2ˣ. `exact fit …`, or `absolute fit …`, gives the
curve first. It is worked in fractions and meets the points as they are typed, so that measurements, which are
rounded, are usually met only by a polynomial.

### Casts

`(int) 7/2` is 3, by the rules of C and the languages after it: a cast is of what stands straight after it, and a whole
number divided by a whole number loses its fraction. So `(int) 7.9/2.0` is 3.5, `(int)(7.9/2.0)` is 3 and `(float) 7/2`
is 3.5. The types are `int`, `long`, `float` and `double`; the working gives each cast and each division. `int(7/2)` is 3 too.

### Uncertainties

| Asked | Typed | LaTeX |
| --- | --- | --- |
| A measurement | `5.0±0.1`, `5.0+/-0.1`, `50±2%`, `30±1°` | `5.0\pm 0.1` |
| Worked with | `(5.0±0.1)*(2.0±0.05)` is 10.0 ± 0.5, `(3.0±0.1)^2` is 9.0 ± 0.6, `sqrt(16±0.8)`, `sin(30±1°)` | `(5.0\pm 0.1)\times(2.0\pm 0.05)` |

As in IB Physics: absolute uncertainties add in a sum or a difference, percentage ones in a product or a quotient, a power
multiplies the percentage, and any other function takes half its range. The uncertainty is given to one significant figure,
and what combining in quadrature would give is noted beneath. `±` holds more tightly than any operation; `5+-3` is still 2.

### Dates and times

| Asked | Typed |
| --- | --- |
| Days between | `days until 2027-05-01`, `days until christmas`, `days since 1 Dec`, `weeks until 1 May`, `days between 2024-02-01 and 2024-03-01`, `2027-05-01 - 2026-12-29` |
| A date from another | `today + 90 days`, `3 weeks after 1 March 2027`, `2 weeks ago` |
| The day of the week | `what day is 2027-05-01` |
| The time elsewhere | `3pm London in Taipei`, `3pm in Tokyo` (what that is here), `time in London`, `9am new york to london on 2027-07-01` |

A place is any of the cities astronomy knows, in English or Chinese, a country with one time, or `UTC`, `EST`, `JST` and
the like. A date by itself is still left alone, and one such as 5/1/2027 is not read, being two dates.

### Complex numbers

`i` stands by itself in a sum: `(1+2i)*(3-i)`, `i^2`, `e^(i*pi)`, `|3+4i|`, `conj(3+4i)`, `arg(1+i)`,
`sqrt(-4)`, `ln(-1)`. So have the inverse functions of what no real angle has: `sin^-1(2)` is π/2 − 1.31696i, by the
principal logarithm, arcsin z = −i ln(iz + √(1 − z²)), worked through in the panel. The sine, cosine or tangent of an imaginary angle is worked as the hyperbolic one it is, sin(iy) = i sinh y, with that curve and the
point on it, `sin(2i)` or `sin(2deg i)`; and of an angle with a real part too, `sin(1+2i)`, by its two parts. In LaTeX: `(1+2i)(3-i)`, `e^{i\pi}`, `\overline{3+4i}`.

### Matrices and vectors

`[[1,2],[3,4]]` is a matrix and `[1,2,3]` a vector: `det([[1,2],[3,4]])`, `inv(…)`, `transpose(…)`,
`trace(…)`, `rank(…)`, `identity(3)`, `dot([1,2,3],[4,5,6])`, `cross([1,0,0],[0,1,0])`, `norm([3,4])`,
`[[1,2],[3,4]]*[[0,1],[1,0]]`, `[[1,2],[3,4]]+[[1,1],[1,1]]`, `2*[[1,2],[3,4]]`, `[[1,2],[3,4]]^2`,
`[[1,2],[3,4]]^-1`, `[[1,2],[3,4]]*[1,1]`. In LaTeX, `\begin{pmatrix} 1 & 2 \\ 3 & 4 \end{pmatrix}`
(also `bmatrix`; `vmatrix` is its determinant), `\det`, `^{-1}`, `^T`, `\left\| v \right\|`.

### Colours

A colour by itself, as CSS writes it or by its CSS name: `red`, `#FF5733`, `#f53`, `rgb(255, 87, 51)`,
`rgb(255 87 51 / 50%)`, `hsl(11, 100%, 60%)`, `hsb( )`, `cmyk( )`; or beyond sRGB, `color(display-p3 1 0 0)`,
`color(rec2020 0 1 0)`, `lab( )`, `lch( )`, `oklab( )`, `oklch(70% 0.3 150)`, and by its CIE coordinates,
`xyY(0.17, 0.75, 0.4)`. The card shows it beside the answer, which is the colour written another way, or the way asked
for: `#FF5733 to hsl`, `tomato in cmyk`, `#FF5733 to oklch`, `#FF5733 to xyy`, `#FF00FF to name`. A colour beyond sRGB
is said to be so, and in which gamut it lies; its hex is the nearest sRGB can show. The working converts it into each
way step by step, gives its CIE xyY, the nearest named colour and its contrast with white and black. The `#` may be left
out where what is typed can be nothing else: `FF5733` is a colour, `100000 + 200000` a sum.

| Typed | Gives |
| --- | --- |
| `red + blue`, `#FF0000 + #0000FF`, `FF0000 + 0000FF` | light added in linear light, as light adds: `#FF00FF` |
| `white - red` | light taken away in linear light, no less than 0: `#00FFFF` |
| `red * 2`, `red / 2`, `(red + blue) / 2` | the light scaled in linear light, brighter or dimmer: `(red + blue) / 2` is `#BC00BC`, half the light, not `#800080` |
| `red * blue` | the channels multiplied, as light through two filters |
| `red / blue` | refused: dividing by a colour has no meaning in light |
| `mix(#FF0000, #0000FF)`, `mix(a, b, 25%)` | the two mixed, half and half or the first's share given, as Sass's `mix( )`: `#800080` |
| `gradient(a, b, 5)`, `interpolate(a, b, 25%)` | the colours evenly between, or the one a quarter of the way along |
| `deltaE(a, b)` | how far apart they look, ΔE 1976 in CIELAB (D50, as CSS has it) |
| `contrast(#FFFFFF, #767676)` | the WCAG 2 ratio, 4.54 : 1, and the levels it meets |

Below the working is the CIE 1931 chromaticity diagram, in place of a graph: each colour where it truly lies, beyond the
screen's gamut or not, labelled A, B and Result, with lines from the colours added or multiplied to what they make,
and the path a mixture or gradient goes along. The triangles of sRGB (solid), Display P3 (dashed) and Rec. 2020
(dotted) show what each kind of screen can show; a colour beyond sRGB has a dashed ring. A colour typed can be dragged
about the diagram, keeping its luminance, sliding along the edge of the horseshoe where the pointer goes beyond it, and
what it makes moves with it; the result of a mixture can be dragged along its path, or moved with the slider; As typed
glides them back. Clicking a colour gives its x, y and Y exactly. As the graph does, the diagram zooms with a pinch
or + and −, while the wheel and two-finger scrolling scroll the panel; it moves about when dragged elsewhere, and goes back
to the whole with a double-click.

The flat diagram says which colour and not how light: red and dark red are one point on it. The cube under it stands it up:
the diagram tips over onto the ground, and luminance, Y, is the height above it, with each colour over its place and
everything the screen can show as a solid of glass. Drag to turn it, pinch to zoom; the square lays it flat again.

### Units and bases

`5 km to miles`, `5 km in mi`, `100 F to C`, `72 kg to lb`, `60 mph to km/h`, `1 GiB to MB`,
`1 atm to psi`: length, mass, volume, time, speed, area, data, energy, power, pressure, force, angle,
frequency and temperature. `255 in hex` (FF), `3 in binary` (11), `255 to octal`, `255 in base 7`, `hex(255)`,
`bin(10)`, `oct(64)`: the same number written in base 16, 2, 8 or another; the prefixes 0x, 0b, 0o are only
added where the setting for them is on, and are always understood when typed (`0xFF + 1`). Sums of quantities, `5 km + 300 m`, `5 ft 10 in`, `1 h 30 min to s`; times as they are said, `1h 20m + 45m` (2 h 5 min), where m beside hours is minutes.
Quantities multiplied and divided, `10 m / 2 s` (5 m/s), `5 kg * 9.8 m/s^2` (49 N), `6 V / 2 A` (3 Ω), `60 km/h * 30 min` (30 km), `100 km / 2 h to m/s`: units of one kind are made the same, and
the unit is named where it has a name. A space before the unit says that it is one: `10m/2s` is algebra, unless something in it can only be a unit, `100km/2h`. A height in feet and inches, `5'7` (in metres), `5'7" to cm`, `6'`. Other forms of a number,
`0.75 to fraction`, `1/3 to decimal`, `12345 to scientific`, `0.25 to percent`, `2024 to roman`, `MCMXCIV to number`. In LaTeX, `5\,\mathrm{km} \text{ to } \mathrm{mi}`.

### Money

`750 USD to NTD`, `750USD=NTD?`, `jpy 10 to ntd`, `$20 in yen`, `100 euro to gbp`, `usd to twd` (one dollar): an amount in
another currency. Every currency the source has (about 160) may be named by its code, in any case (`usd`, `Usd`, `USD`,
since a currency has one name whatever the case), before the amount or after it, or by a symbol (`$`, `€`, `£`, `¥`, `₩`,
`₹`, `NT$`, `R$` and the like) or a name (`yen`, `sterling`, `ntd`). The amount may be a sum, `750*2 usd to ntd`, with
commas between the thousands. `=` is read as "to" only between an amount of money and a currency.

Coins and metals are the same: `0.5 btc to usd`, `1 eth to btc`, `₿1 to ntd`, `100 usd to btc`; `2 oz gold to usd`,
`1 xau to jpy`, `10 g gold to ntd`, `1 kg of silver to usd`. A metal (gold, silver, platinum, palladium; XAU, XAG, XPT,
XPD) is priced by the troy ounce, of 31.1035 g. The coins are the hundred or so best known (BTC, ETH, USDT, USDC, BNB, XRP,
SOL, ADA, DOGE, DOT, LTC, XMR, TRX, NEAR, ARB, OP, and so on), named by their codes, and a few also by name (`bitcoin`,
`monero`, `chainlink`); `10 usdt to xmr`. A coin whose code is also a unit, a number or a letter (TON, GRAM, PI, THETA) is
left out, as is one whose code is a word that might be meant otherwise (SUN, OHM, RAIN).

The rates are fetched as the card is made, in the background, each against the US dollar, and the card is made again
when they arrive: currencies from open.er-api.com (they are those of the day, as that is the finest it gives, and are asked for no oftener than once an hour, which is what the source asks), coins from
api.coinbase.com (and those it does not have, such as XMR, TRX, KAS and OKB, from api.kraken.com) and metals from api.gold-api.com (as they trade). Where Coinbase cannot be reached, as on a network that blocks it, its coins are had from Kraken instead, and Preferences says so; Kraken does not list BSV, EOS, IOTX, MATIC, MKR or ZEN. The last rates had are kept, and with no connection they
are used, and the card then says when they were recorded: `1 BTC = 82645.1 USD · offline, rates of 8 Oct 2026, 14:01`.
With a connection it says nothing of the time. With neither a connection nor rates saved, there is no value to give, and
the card says so.

Currency rates are [Rates By Exchange Rate API](https://www.exchangerate-api.com), used under its terms for the open access
endpoint, which require this credit; the card's panel says so too. Coins are from Coinbase's public exchange-rates endpoint and Kraken's public
ticker, and metals from gold-api.com. Nothing is sent to them but the request: no part of what is typed.

### Algebra, asked for by name

| Asked | Typed | LaTeX |
| --- | --- | --- |
| Multiply out | `expand((x+1)^2)`, `expand (x+1)(x-1)` | |
| Factorise | `factor(x^2-5x+6)`, `factor 360` | |
| Differentiate | `derivative(x^3+2x)`, `d/dx sin(x)`, `diff(x^2, 3)`, `derivative(x^3) at 2`; higher, `d2/dx2 x^3`, `second derivative of x^3` | `\frac{d}{dx}\left( x^3 \right)`, `\frac{\mathrm{d}}{\mathrm{d}x} \sin x` |
| Integrate | `integrate(x^2)`, `integrate(x^2, 0, 1)`, `∫ x^2 dx`, `∫_0^1 x^2 dx` | `\int_0^1 x^2 \, dx`, `\int x^2 \, \mathrm{d}x` |
| Limit | `limit(sin(x)/x, x, 0)`, `limit((1+1/x)^x, x, inf)`, `limit(1/x, x, 0+)` | `\lim_{x \to 0} \frac{\sin x}{x}`, `\lim_{x \to \infty}`, `\lim_{x \to 0^+}` |
| Euler's method | `euler(x+y, 0, 1, 0.1, 3)`: dy/dx = x + y from y(0) = 1, three steps of 0.1, each written out | |
| Prove an identity | `sin(A+B)=sin(A)cos(B)+cos(A)sin(B)`, `cos(2x)=1-2sin(x)^2`: shown to hold for every angle, by the compound-angle formulas | |

### Letters and constants

- The unknown is the one letter in an equation. Capitals are letters of their own: `G` is not `g`, and `E`
  is a letter where `e` is Euler's number. So is a letter with a subscript, `F_n` or `v_0`.
- `theta`, `omega`, `lambda`, `alpha`, `beta`, `phi`, `rho`, `tau`, `mu`, `epsilon` and `sigma` are each one unknown, shown as θ, ω
  and so on; pasted as themselves or as `\theta` they are too.
- `g`, `G` and `c` are the physical constants (9.8, 6.67×10⁻¹¹ and 3.00×10⁸) whenever the equation has
  another letter to solve for: `h=0.5g*3^2` gives `h ≈ 44.1` and `x=2g` gives 19.6, while `2g=10` is still solved
  for `g`. The card says what was taken, and the working writes it in. Each value may be typed over in the
  settings: g as 10, as many a question gives it.
- Constants of your own, added in the settings, are read the same way: with `R` as 8.314,
  `PV=nRT, P=2, V=3, n=1` gives `T ≈ 0.721674`. A name is one letter, which may have a subscript: `R`, `k_e`, `mu_0`.
- A `!` before one of these letters, or one of your own (`!k_e`), reads it the other way round: `9e16=!c^2` is True, where `9e16=c^2` is
  solved for `c`; and `c=2*!g` is solved for `g`, where `c=2g` takes `g` as 9.8.
- `h` is the Planck constant, 6.63×10⁻³⁴ J s, only where it is marked, since unmarked it is far more often a height:
  `E=!h*5e14` is 3.315×10⁻¹⁹, and `!h=0.5g*3^2` is False, where `h=0.5g*3^2` is 44.1. The other letters stay as
  they were, and a marked constant among several equations, `x=!c*f, f=2`, is that constant in each.
- Implicit multiplication reads as on paper: `2n`, `2(x+1)`, `(x+1)(x-1)`, `3sin x`. A function written
  without brackets is of what follows it, `sin 2x` of 2x; `sin^2 x` is its square, and `tan^-1 x`, as
  `\tan^{-1}` comes from LaTeX, is the angle whose tangent is x.
- Angles are in radians unless marked `deg` or `°`: `cos(35°)` is of 35 degrees, and `sin(x deg)=0.5` is
  answered in degrees, `x = 30°, 150°`.

### Reading what is typed

- A bracket that closes what was never opened, `29-12)/5`, is read as if it had been opened at the start,
  `(29-12)/5`. One left open is not closed: it is not finished.
- Spaces do not matter, and the full-width characters a Chinese input method types, `（ｘ＋１）＾２`, are read as
  the ordinary ones.
- A name given a value, `cost = 12*3+4`, is worked out and not solved. A number by itself is given as its primes,
  or as a fraction if it has a decimal point.
- Words, prices and dates by themselves are left alone.

### Notations of its own

Some of what is typed is not standard mathematics, but short to type. All of it is listed here, and each is
explained where it belongs above.

| Typed | Means |
| --- | --- |
| `1/3~=0.3333`, `≈` | approximately equal: within a tenth of a percent |
| `1/3===1/3` | exactly equal, as fractions; `1/3===0.3333333333333333` is False |
| `==` | the same as `=` |
| `5 != 120`, `≠` | not equal; with a space before it, since `5!=120` is five factorial |
| `<=`, `>=`, `≤`, `≥` | at most, at least |
| `&&` or `and`, `\|\|` or `or`, `!( )` or `not` | both, either, not, for statements |
| `x=?`, `F=ma, a=?` | the letter asked for, after a formula |
| `!c` | read the letter c the other way round: the unknown, not the speed of light |
| `x deg`, `35°`, `x rad` | an angle in degrees, or in radians |
| `5C2`, `5P2` | the ways of choosing, and of arranging |
| `1+2+...+100`, `1*2*...*5`, `sum of 1 to 100` | a run of terms, written with dots |
| `20% off 80`, `15% of 80`, `200+10%` | percentages as people say them; the last is of the 200 |
| `17 mod 5`, `17%5` | the remainder |
| `d/dx x^3`, `d2/dx2 x^3`, `second derivative of x^3` | the derivative, and higher ones |
| `limit(1/x, x, 0+)` | a limit from the right; `0-` from the left; `inf` for infinity |
| `u_1=12, u_5=29, d` | the common difference of a sequence; `r` its ratio; `u+1` and `u1` slips for `u_1` |
| `x in [0,2π)`, `x∈[0,2π)` | how far x goes, with `[` including the end and `(` leaving it out |
| `u_5`, `F_n`, `v_0` | one letter with a subscript |
| `29-12)/5` | a bracket that closes what was never opened: `(29-12)/5` |
| `solve …`, `find x: …`, `what is …` | words in front, which are ignored |
| `ans`, `ans1`, `clip` | the last answer, the several answers of the last, the clipboard |
| `> top` | a line for Terminal, typed there when its card is clicked, to be run with Return (where the setting for it is on) |

### True or false

`2^2=4` is True and `1/3=0.3333` is False (equal to within rounding); `1/3~=0.3333` or `≈` is True, allowing a
tenth of a percent; `1/3===0.3333333333333333` is False however many threes are written, `===` being
exact, and `0.5===1/2` is True. `==` is the same as `=`. Also `!=`, `<`, `>`, `<=`, `>=` and `≠`, `≤`, `≥`.
(`5!=120` is five factorial; not equal is written with a space before it, `5 != 120`.) Statements join with
`&&` or `and`, `||` or `or`, and are negated with `!( )` or `not`, with brackets to group: `3+1=4 || 3=1` is
True, `&&` going first, and `not (1=1 and 2=3)` is True. In LaTeX: `\approx`, `\ne`, `\le`, `\ge`, `\land`, `\lor`, `\lnot`.

### Logic circuits

Equations of a circuit, one to a line or between commas, in words, in symbols or in LaTeX:

```
s0 = a0 xor b0, c1 = a0 and b0, s1 = a1 xor b1 xor c1, Cout = (a1 and b1) or (c1 and (a1 xor b1))
\begin{aligned} s_0 &= a_0\oplus b_0 \\ c_1 &= a_0\land b_0 \\ … \end{aligned}
```

The card names the inputs and the outputs; the working gives the rows where each output is 1, each in its simplest
sum of products (by the Quine–McCluskey method), the truth table, and the circuit drawn with its gates, a signal used
twice made once and branching. One expression, `A and not B or C`, `A xor B`, `p implies q`, has its output called
Q, and the card gives the rows where it is 1 (`Q = Σm(1, 2)`), or says it is always 1 or always 0. Two expressions
said to be equal, `not (A and B) = not A or not B`, are compared row by row: True, or False and where they differ.

| Written | Means |
| --- | --- |
| `and`, `&&`, `∧`, `\land`, `\wedge`, `·`, `*`, two side by side (`AB`) | and |
| `or`, `\|\|`, `∨`, `\lor`, `\vee`, `+` | or |
| `xor`, `⊕`, `\oplus`, `^` | exclusive or |
| `not`, `!`, `~`, `¬`, `\lnot`, `\neg`, `\overline{ }`, `A'` | not |
| `nand`, `nor`, `xnor`, `↑`, `↓`, `⊙` | the gates with a circle on their output |
| `implies`, `→`, `\implies`; `iff`, `↔`, `\iff` | if, and if and only if |

A gate may also be written as a function of its inputs, as simulators write it: `NAND(A, B)`, `AND(A, NOT(B))`,
`XOR(A, B, C)`, `\operatorname{NAND}(A,B)`. With three inputs or more, NAND, NOR and XNOR are the negation of the AND,
OR and XOR of them all. LaTeX may be wrapped in `\[ \]`, `\( \)` or `$ $`, as it is copied.

`¬` binds tightest, then `∧`, `⊕`, `∨`, and `→` loosest. `a0` is a with 0 below it, as `a_0` is. The marks that are
arithmetic too (`+`, `*`, `^`, `!`, `'`) are read as logic only beside a word or a sign that says it is logic, or after
`truth table`: `truth table A'B + AB'`. A circuit with feedback, as a latch has, is not worked through.

A name with a prime that is given an equation, `b0' = b0 xor M` or `b'_0 &= b_0\oplus M`, is a signal of its own, and
`b0'` after it is that signal, not "not b0". In LaTeX, what is before `&=` is the output's label however it is written:
`A>B &= …`, `A=B &= …`; and an equation may run over two lines, a row ending only at `\\`. Inputs numbered as bits,
a1 a0 b1 b0, are put in the order a number is read, so that a row's number is the numbers it holds written together.

The circuit drawn works: each input and output shows its 0 or 1, and every wire carrying a 1 is lit. Clicking an input
switches it; clicking a row of the truth table sets every input as that row has it, and that row is marked.

### Systems

Equations separated by commas, `2x+y=5, x-y=1`. Linear ones are solved by elimination, written out as by
hand; nonlinear ones (`x^2+y^2=25, x+y=7`) numerically, with simple values written exactly (`1 − √2`).

### Digests, paths, commands, the answer before

- `3x^2+14x+8+3y^2`, an expression in x and y, completes the square, 3(x + 7/3)² + 3y² − 25/3, with its least or greatest value and the
  circle, ellipse, hyperbola or parabola it is when set equal to 0. In one letter, `complete the square x^2+6x+5` does the
  same; by itself that is factorised.
- `sin(pi/4)`, `cos(210°)`, `tan(pi/3)`, `arcsin(1/2)`: an angle whose values are known exactly has the unit circle in the
  panel, with its radius, its sine and cosine as the sides of a triangle, and the one asked for in colour; a tangent is measured
  on the line x = 1. Any other, `sin(1/2)`, has the curve with its point on it, and one function of another, `2sin(tan(4))`, the
  curve of the whole, y = 2sin(tan x). `tan(pi/2)` is undefined, and the circle
  shows why.
- `3+4i`, `|3+4i|`, `modulus(3+4i)`, `argument(1+i)`, `Re(3-4i)`, `conj(3+4i)`: the number on an Argand diagram, the line to it as long
  as its modulus, its argument the angle of that, and its real and imaginary parts the sides under it; what was asked for is
  in colour.
- `base64(hello)` and `hello to base64` write text in base 64; `unbase64(aGVsbG8=)` and `base64 decode aGVsbG8=` read it back.
- `unix 1735530000` and `1735530000 to date` give the date and time, here and in UTC, in seconds, milliseconds or microseconds as the
  figures say; `unix time` gives the present one, and `2026-12-30 14:00 to unix` that of a date.
- `U+1F600` and `unicode é` give a character, its name, and how it is written in UTF-8, UTF-16 and HTML.
- `ip` gives this Mac’s addresses, IPv4 and IPv6, and which connection it is using; nothing is sent for the card. `public ip` gives
  the one others see, which only they can know: it is asked of Cloudflare’s 1.1.1.1, once over IPv4 and once over IPv6, when
  that is typed, or when the panel of either is opened. The panel has it on a map, dragged and pinched as a graph is. The place is
  approximate: the country Cloudflare takes the address to be of, and in it the responding data centre. Apple’s Maps draws
  the map and finds the data centre by its code; it is not told the address by the app.
- `japan`, `日本`, `uk` or `country jpn` gives a country or territory: where it is, on the same map and to its whole extent, its
  name there, the time now, its currency and its code. `country gui` lists what fits, and Tab completes it. All but the map is
  from macOS itself; Apple’s Maps is asked where the country is when the panel is opened.
- `top` shows what this Mac is busy with, counted anew each second and added up by app, a program kept inside an app that is not open, as the Swift compiler is in Xcode, going by its own name; `top memory` or `vram` puts what uses the most
  memory first. It is macOS’s own `top` that counts, from when the card comes up until it goes. Beneath the total is the whole memory as one
  rectangle, cut into what the graphics processor has in use, what everything else has, and what is free: Apple silicon has one memory for both, and no VRAM apart. macOS
  gives the graphics figure for the whole Mac only, and not for each app. `> top` shows the same where
  lines for Terminal are turned on, and Return types it there as ever. The card has only names and figures. Opened, it
  lists twenty, each with its PID, its processes, threads and the processor time it has had; the app it is at work for, as WebKit is
  for Safari; and, of what is part of macOS, what its manual calls it. A click on one copies its PID.
- `brew ffmpeg` says what a [Homebrew](https://brew.sh) package is and gives the command for it: to install it, to bring it up to
  date, or, on a Mac without Homebrew, to install that first; where another package already provides the command, it says
  which. In the panel are what it is, its form, and the options people do use, with a line on each and a switch as a logic
  circuit's input has: what is on is written into the command along the panel's foot, with what it is given, and a click there
  copies it. Of `git` and the like, whose uses are commands of their own, one is chosen. Names are offered as they are typed, by what an app is called too (`brew vs code`),
  and a package is found by a program it has (`brew rg` is ripgrep). Tab takes one; Return goes on searching in Spotlight,
  until one is chosen with the arrows. Everything about a package is read from the list Homebrew keeps on this Mac, and Homebrew is not run. Nothing in the app is written of any program. Which options matter is from
  [tldr-pages](https://tldr.sh) (CC BY 4.0); what they do from the completions the package brings, [fish](https://fishshell.com)'s and zsh's, and its manual.
  An installed program of which none of these says anything is asked itself, with `--help`: it is run shut in, unable to
  write a file or reach the network, and ended after two seconds. For one not installed there is at least the command
  Homebrew tests it with. What is had from GitHub tells it the program’s name, and is kept; how often packages are installed,
  which orders the names, is had whole from formulae.brew.sh once a week. A command is copied, or typed in Terminal where
  commands are turned on, and never run.
- `SHA256("hello")`, `SHA1`, `SHA384`, `SHA512`, `MD5`, in capitals or not, give the digest of the text (its start on the
  card, all of it in the panel and copied, with its fingerprint and drunken bishop as ssh-keygen prints them in a terminal, to be held against one) in
  hexadecimal; `sha256("hello", decimal)` and `sha256("hello", binary)` give it as a whole number, which,
  unlike the hexadecimal, can go into a sum.
- An absolute path that exists, `/Users/me/Code/app.jar`, brings up a card with the name and where it is.
  Clicking the card's folder sign, or Return with the pointer on it, shows the file selected in Finder; a
  folder is opened. A path from the home folder, `~/Code`, is left to Spotlight. macOS may ask once for
  access to Desktop, Documents or Downloads.
- A line after `>`, `> top` or `>ls -la`, brings up a card with the line exactly as it was typed, where the
  setting for it is on (it is off at first). Return, or clicking the card's button, types the line at the
  prompt in a new Terminal window, and leaves it there: it runs only when Return is pressed in Terminal,
  which is yours to decide. Return does this wherever the pointer is, a line after `>` being no search; a
  setting under it turns that off, and Return then does so only with the pointer moved onto the card. Once
  the line is in Terminal, Spotlight's search field is emptied, and Spotlight closes as Terminal comes to
  the front. Spotlight Add-ons never runs the line itself; it runs in Terminal, with Terminal's
  permissions and a terminal of its own, as `top` needs. This needs zsh, the shell
  macOS starts with: no other shell can be given a line to wait at its prompt, and with one the card says
  so. The first time, macOS asks whether Spotlight Add-ons may control Terminal.
- `ans` is the last answer, once it has been copied or Spotlight closed on it, so `ans*2` carries on from it.
  After an equation with several answers they are `ans1`, `ans2` and so on. `clip` is the number on the
  clipboard, as in `20*clip`.

### LaTeX commands read

`\frac \dfrac \tfrac \sqrt \sqrt[n] \binom \choose \sum \prod \int \lim \left \right \cdot \times \div \pi \theta
(and the other Greek letters) \sin \cos \tan \sec \csc \cot \arcsin \arccos \arctan \sinh \cosh \tanh \ln \log
\log_b \exp \lg \max \min \gcd \det \arg \lfloor \rfloor \lceil \rceil \lvert \rvert \| \overline \bar \vec \hat
\mathrm \mathbf \operatorname \text (a unit, or to, in, of, off) \circ \% \le \ge \ne \approx \leqslant \geqslant
\land \lor \lnot \bmod \pmod \infty \to \begin{cases} \begin{aligned} \begin{array} \begin{pmatrix}
\begin{bmatrix} \begin{vmatrix}`, with `^{…}` and `_{…}` for powers and subscripts, and spacing
commands (`\,` `\;` `\quad`) ignored.

## Astronomy mode

Type `@` to choose among **31 everyday astronomy methods**: bodies (mass, radius, density, gravity, escape velocity, rotation, tilt, luminosity, comparisons), distances and light time, orbits and Kepler's third law, stars (luminosity, Wien's peak, blackbody spectrum, H–R position), Schwarzschild radius, Lorentz factor, rest energy, redshift, magnitudes and parallax, the Moon's phase and a sky map. [AstronomyMethods.md](AstronomyMethods.md) lists every signature, runnable example, formula, model, output type and source.

```text
@ schwarzschild_radius(10 M_sun)
@ escape_velocity(earth)
@ eccentricity(orbit(earth,sun,at="2026-11-11"))
@ redshift(500 nm,600 nm)                       # dimensionless z = 0.2
@ blackbody_spectrum(5772 K)
@ hr_position(sun)
@ sky_map(london,"2026-11-11T21:00:00")          # a city, or {longitude:-0.13 deg,latitude:51.51 deg}; UTC
@ sky_map(taipei, 8pm)                         # now, tonight, 20:00, tomorrow 9pm: the city's own time
@ cosmic_age(3,model="Planck18")
@ transit_light_curve(jupiter,sun,{a:0.05 AU,central_mass:sun},{start:-0.2 day,stop:0.2 day,count:300})
```

**Completion.** Functions, aliases, bodies, units and example arguments share the executable registry in `Resources/Astronomy/methods.json`. Loose matching finds `escape vel`, `schw`, `gravity`, `blackbody` and `earth escape speed`. ↑/↓ select, Tab/Return insert, Escape dismisses. The first argument placeholder is selected; nested calls, named optional arguments, arrays, quoted paths and UTF-16 caret positions are supported. Frequent choices rank first among equally good matches; Reset All Settings clears the counts. Return opens the working, including when a background calculation is still finishing.

**Working and diagrams.** Results show physical formulas, numerical inputs and unit conversions, model assumptions and sources. Views include ellipses with equal axis scales, H–R diagrams, Schwarzschild/Kerr structure, spectra, sky maps, transit/RV curves, cosmological distance curves, potential maps, image previews and quantity/data panels. Transit radius and inclination controls recompute the limb-darkened model. Structured results copy as JSON.

**Data and precision.** A persistent local worker uses Astropy, SciPy, photutils and batman. The app bundles JPL DE440s and pinned IERS tables for offline ephemerides, UTC/TT/TDB and coordinate transformations. Results identify frame, epoch, model and warnings. The default epoch is J2000. Bare quantities use SI/radians except parallax, whose bare values are arcseconds; explicit units are preferred. Cosmology defaults to explicitly reported Planck18, with Planck15, WMAP9 and custom flat ΛCDM options.

FITS/CSV images and CSV time/flux columns are read only; see the reference for input object schemas. Model approximations stay visible: geometric eclipse screening does not certify contact times, fuel-scaled stellar lifetimes do not include metallicity-dependent evolutionary tracks, and quadrupole waveforms/ISCO proxies do not claim full GR merger physics. Uncertainty is reported where computed; catalogue and model error bars are not invented. Distinct legacy IB-style operations remain available. The Astronomy switch is under Cards in preferences.

**Build and verification.** `./setup-astronomy.sh` prepares pinned portable CPython, scientific libraries and the checksummed JPL kernel inside `build/`. Setup needs network access once; normal calculations work offline. `./build.sh --no-install` builds and signs `build/Spotlight Add-ons.app` inside the worktree. `./build.sh` retains the original install/restart behavior.

`./test.sh` runs every registered example, numerical invariants and data-file acceptance tests, followed by the Swift solver/completion/integration suite. `./test.sh --visual` additionally renders 12 representative diagrams to `build/astronomy-previews/`. Background calculations have a 60-second limit and a bounded cache.

## The panel

The card's sign, on its left, says what kind of answer it is: ±/ for something worked out, # for a number by itself,
x√ for an equation or formula solved, < for an inequality, ƒ(x) for a derivative, integral, limit or series, ( ) for an
expression factorised or tidied, a grid for matrices, a numbered list for a sequence, ⇄ for a conversion, a banknote
for money, ✓ or ✗ for a statement judged, a lock for a digest, a folder or a page for a path, and a terminal for a command.

The top of the panel is the card itself, so opening it moves nothing. Below it:

- **Working**: the key steps, typeset in SF Pro: stacked fractions, roots under a bar, raised
  powers, each line straight on the glass as Spotlight's results are. The line under the pointer
  is lit, with the copy sign at its end: click it to copy it, as LaTeX or as it is shown (the
  Clipboard page says which; LaTeX unless changed), and right-click it for the other. The first line is what was typed, as
  it was read, so `(20/3)` copies as `\left(\frac{20}{3}\right)`: brackets round a fraction or a sum are drawn tall, and copied with `\left` and `\right`.
- **Copying the whole of it**: *Copy Working*, at the foot of the panel, copies what was typed, every step with its
  name and note, and the answers. As LaTeX it is Markdown with the mathematics between `$$`, which Obsidian typesets when
  it is pasted; as text, each line is as it is shown. Of astronomy it copies every page.
- **Copying the answer**: the button at the end of the card copies the answer as a number,
  2.5 for `10/4` and for `4x=10`. So does Return, while the pointer rests on the card or the
  panel, and on a line of the working it copies that line; at any other time Return is Spotlight's.
- **Solutions**: exact and decimal, each copied by a click, as the working is.
- **Graph**: each side of an equation, or each equation of a system, as its own line, crossing at
  the solutions; a curve with its intercepts, turning points and centre marked, and its asymptotes, vertical, horizontal and
  oblique, as fine dashed lines, found in the working by dividing it out: `y=(x^2+1)/x` nears y = x. Where there are several, each has a dash of its own and its name written beside it. Lines too close together to be told apart fade into the region they cover. Drag to move, pinch or use + and − to zoom, double-click to reset; scrolling scrolls the panel.

The card takes the look of the Spotlight it is over. Over the usual one it is the same frosted glass, light or dark with
the Mac; over the pill macOS 27 has with the new Siri on, it is obsidian as that is, black at the top, clearing downwards
and lit along its bottom edge, on a light Mac too.

### Design rules

The card and its panel keep to these throughout, so that every kind of answer reads and works alike:

- **What was typed comes first, typeset**: as mathematics for an equation, as the call it reads as for Astronomy
  (Escape velocity (Earth)), never as raw code.
- **Formal English**: step titles are gerunds, the conclusion is "Hence", notes are sentences, headings are in sentence
  case with the hyphens English gives them (Semi-major axis), bodies by their names (the Earth), British spelling.
- **The answer's heading names what it is**: Solution or Solutions for an equation, Features for a curve; on a working
  with pages, the page's own name (Result) and no heading repeating it.
- **One kind of row**: a small grey name above its value; every row shades under the pointer and copies on a click.
- **Choosing**: what the keyboard chooses is in Spotlight's own blue, as in the @ list; what the pointer rests on, and
  the page shown, are grey.
- **Pages or one page**: a working whose parts are different kinds of thing (a result, a picture, the method, the source)
  has pages, as Astronomy's does; one that reads as a single argument from the top (an equation) is one page.
- **Graphs and drawings** sit in the same grey rounded card; colour appears only where it carries meaning (a colour's
  place on the chromaticity diagram, a star's temperature, a wavelength), and a line's name is written beside it, not in a key. Every one zooms the same way, with the
  same buttons under it at the right, where they cover nothing: drag to move, pinch or + and − to zoom, double-click to go
  back.
- **Nothing is drawn again that has not changed**: the light on the glass, its shadow and each line of mathematics are drawn
  once and kept, and not at every step of the panel's opening, closing and scrolling.
- **The answer is never the smallest thing on the card**: one too long for its line is said more shortly, or goes on two.
- **Every line begins at the same place**, the typeset ones and the plain; what is under the answer adds to it and does not
  repeat it.
- **The pointer is asked how fast it is going**: one in a hurry is on its way somewhere else, and neither opens a card it
  crosses nor closes a panel it leaves; where it slows is where it was going, and that is answered at once. One thrown
  to and fro is slow each time it turns round, but its speed is then changing fastest: it has to be slow and steady. The panel is made ready
  while that is being seen, so that it begins to open as soon as it is known.
- **Movement** never overshoots and can be turned round: the pointer brought back while the panel closes opens it again from
  where it is. A press shows as the button goes down. A graph let go of while still being dragged carries on and slows to
  a stop, and gives way at once when it is taken hold of.
- **The Mac's accessibility settings are kept to**: with motion reduced the panel fades in and out at its full size, with
  transparency reduced its background is solid, and with contrast increased it has a clear edge.

The card follows Spotlight when it is dragged, and goes when Spotlight closes. Nothing takes the
keyboard, so typing carries on going to Spotlight.

## Preferences

Opening **Spotlight Add-ons** from Spotlight or Finder (or the gear at the foot of the panel) opens the preferences,
with four pages in its toolbar: **General**, **Answers**, **Cards** and **Constants**. Each setting has a line saying what
it does, or an example of what is typed for it. Opened by the login, the app keeps quiet. A trackpad with haptics gives
one light tap when a switch is turned or a choice is made, and nothing else. The page last looked at is the one it
opens on.

- **Updates**, in General: the version there is, and a button that asks GitHub for the latest release; it is asked once a
  day too, unless that is turned off, and a notification says when there is one. **Update** downloads it, checks it against the
  digest GitHub gives and that it is signed by the same developer as this copy, and puts it in place of this one, which is
  put back should the new one not open. Nothing is installed without that click, and nothing is sent but the request. A copy
  built from source without a developer's signature cannot be verified against, and is updated by hand.
- **General**: whether it may read Spotlight (with a button to the Accessibility pane of System Settings when it may
  not), opening at login, the note shown when it is opened, each source of exchange rates (national currencies, digital currencies, metals) with
  when it was last updated and a button to refresh it, the log, with a button to show it in Finder (a crash is always written in it, with
  where macOS's report says it failed, and a notification says so; after one the app opens again by itself), resetting every setting, and a button to quit.
- **Answers**: angles in radians or degrees; how many significant figures a decimal is given to, from three to ten;
  whether an answer is exact where it can be (5/2, √5, π/6); whether a sum is shown first as a decimal (`10/4` gives
  2.5, with 5/2 beneath: the default) or as a fraction; whether a base is marked 0x, 0b, 0o; what the copy button and
  a line of the working copy; and whether Return copies while the pointer is on the card.
- **Cards**: the appearance of the card and its panel, which is Spotlight's own as it is found to be, unless Classic (frosted
  glass) or Siri (dark, clear glass with a lit edge) is chosen; how fast the card opens into its panel and closes again, in five
  steps, the second unless changed; whether arithmetic with no equals sign has a card, as Spotlight's own calculator answers it too; a path
  to a file, a command for Terminal (off at first), and whether Return types the command from anywhere; and
  Astronomy mode after `@`. Everything else that is mathematics always has its card.
- **Constants**: g, G and c, each with its value, which may be typed over (g as 10), and a switch; under them,
  constants of your own, added on the last row with a name, a value and a unit.

## How it reads Spotlight

There is no public way to give Spotlight an answer that changes with each key. Spotlight Add-ons runs
in the background and reads Spotlight's search field through Accessibility, so it needs that
permission: System Settings ›
Privacy & Security › Accessibility. It never types into Spotlight or presses a key. It changes what is
in it, through Accessibility, in two ways only: it empties the search field once a line typed after `>`
has gone to Terminal, so that Spotlight opens on nothing next time; and in Astronomy mode it writes a
completion chosen from the list into the field, and selects the placeholder to be typed over.

While a card is up it watches for Return: Return copies the answer when the pointer is on the card,
types a line after `>` in Terminal, opens the working after `@`, and at any other time is Spotlight's.
While a list of completions is on the card, and only then, it takes ↑, ↓, Tab, Return and Escape for the
list; every other key, and these at any other time, reach Spotlight untouched.

## Build and install

```bash
./build.sh   # builds, signs, installs into /Applications and restarts it
./build.sh --release   # packs it for a release on GitHub, as the updater expects it
./test.sh    # the solver's tests
./test.sh --booklets   # every question in Tests/booklets.json, from the IB formula and data booklets
./test.sh --nonsense   # half-typed and mangled questions, for what crashes the solver or never ends; --seconds, --seed
./test.sh --fuzz   # questions made up at random, of 65 kinds, answers and working checked by SymPy; --seed, --count, --only
```

Requires macOS 26 (it uses Liquid Glass), Swift 6 and Xcode's command-line tools.
It is signed with your Apple Development identity when there is one, so the Accessibility
permission survives a rebuild.

Built and used on macOS 26.5.1 (25F80), and on macOS 27.3.1 (26C91) with the new Siri on, where
Spotlight's panel belongs to the Siri app, on Apple silicon. It has not been tried on anything else.
It leans on how Spotlight happens to behave in those versions: the app that holds it, the window it
draws itself in and the search field as Accessibility gives it. A later macOS may change any of them,
and the card would then need looking at again.

Spotlight's own calculator answers arithmetic as well. With both on, a sum gets two answers; turn
one off, Spotlight's in System Settings › Spotlight, or this one's in its settings.

## License

MIT; see [LICENSE](LICENSE).
