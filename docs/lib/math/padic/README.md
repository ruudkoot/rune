# p-adic Numbers and Local Fields

Arbitrary-precision `p`\-adic arithmetic over `Q_p`, Teichmuller lifts,
elementary and special functions, `p`\-adic polynomial factorization, local
field towers and arbitrary extensions with ramification filtrations,
Caruso-Roe-Vaccon `p`\-adic slope rings `S^nu`, and Dokchitser-Dokchitser
local Weil-Deligne Galois representations in pure Standard ML '97.

\#\# Modules

- [`Padic`](str/Padic.md) ([`PADIC`](sig/PADIC.md)): Canonical `Q_p` elements `p^v * (u + O(p^e))` and
  `O(p^v)`, exact relative precision tracking, rational lifting and embedding,
  quadratic Hensel `sqrtOpt` / `sqrtnOpt`, Newton `teichmuller` lifts,
  binary-splitting `exp` and argument-reduced `log`, Morita `gamma` (Dwork /
  Faulhaber), Diamond `lnGamma`, and `RingCtx.valued_field_ctx` adapters.
- [`PadicPoly`](str/PadicPoly.md) ([`PADIC_POLY`](sig/PADIC_POLY.md)): `p`\-adic Newton polygons (`newtonPoly`), Hensel
  root refinement (`padicAppr`), complete `Q_p` root finding (`rootsPadic`),
  Montes OM-factorization and single-factor lifting over `Q_p[x]`
  (`factorPadic`), Teichmuller polynomials (`polTeichmuller`), and
  Pauli-Roblot local field enumeration (`padicFields`).
- [`PadicExt`](str/PadicExt.md) ([`PADIC_EXT`](sig/PADIC_EXT.md), Magma V2.30 H49): Unramified Conway extensions
  `Q_{p^f}` and totally ramified Eisenstein extensions of `Q_p` / `Q_{p^f}`
  with fixed- and free-precision tracking, Teichmuller lifts, Frobenius,
  norm/trace/minPoly, Panayi roots and Hensel/Trager factorization, Hilbert
  symbols (including `p = 2`), norm groups, local Artin symbols, and
  `RingCtx` / valuation-ring adapters.
- [`LocalField`](str/LocalField.md) ([`LOCAL_FIELD`](sig/LOCAL_FIELD.md), Magma V2.30 H50): Arbitrary finite extensions
  `L = Q_p[x]/(f)` decomposed into canonical unramified plus Eisenstein towers
  via Round-2 `p`\-maximal orders, exact discriminant/different valuations and
  integral bases, automorphism groups with right-action `Perm.t` generators,
  lower/upper ramification filtrations with Herbrand `phi`/`psi`, subfields,
  Krasner isomorphism testing, and number field completions.
- [`SlopeRing`](str/SlopeRing.md) ([`SLOPE_RING`](sig/SLOPE_RING.md), Magma V2.30 H57): Caruso-Roe-Vaccon `p`\-adic
  slope rings `S^nu` converging on `v_p(x) >= nu`, Gauss valuation `v_nu`,
  Newton polygons, Weierstrass division (`g = q * f + r`), Weierstrass
  preparation (`f = u * P`), roots in the disc, and Hensel factorization.
- [`LocalGalRep`](str/LocalGalRep.md) ([`LOCAL_GAL_REP`](sig/LOCAL_GAL_REP.md), Magma V2.30 H58): Local Weil-Deligne
  representations `(W_{Q_p}, rho, N)` covering unramified, tame, and wild
  characters, principal series, Steinberg/special representations, quadratic
  dihedral/supercuspidal inductions, Galois character representations,
  Artin/Swan conductors, local Euler factors, and Deligne local root numbers
  and epsilon factors.

\#\# Quick start

```sml
(* Load via `rune --library rational --library math/algebra --library math/nt --library math/poly --library math/padic` *)
val f = Padic.makeField (IntInf.fromInt 5)
val x = Padic.fromInt (f, IntInf.fromInt 2, 4)
val w = Padic.teichmuller (f, x)
val k = PadicExt.unramified (IntInf.fromInt 5, 2, PadicExt.FreePrec 8)
val s = SlopeRing.make (IntInf.fromInt 5, Rational.zero, 6)
```

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`LOCAL_FIELD`](sig/LOCAL_FIELD.md) | General finite extensions `L / Q_p` defined by arbitrary irreducible polynomials, decomposed into maximal unramified plus totally ramified Eisenstein towers via Round-2 `p`\-maximal orders and Hensel lifting, with ramification filtrations (lower/upper numbering, Herbrand `phi`/`psi`), automorphism groups, subfields, Krasner isomorphism testing, and number field completions. |
| [`LOCAL_GAL_REP`](sig/LOCAL_GAL_REP.md) | Dokchitser-Dokchitser local Weil-Deligne representations `(W_{Q_p}, rho, N)` of `Gal(Q_p-bar / Q_p)`: unramified, tame, and wild 1D characters, principal series, Steinberg/special representations, dihedral/supercuspidal quadratic inductions, finite local Galois representations, tensor/dual/twist/det and Frobenius semisimplification, Artin and Swan conductors, local Euler factors, and Deligne local root numbers and epsilon factors. |
| [`MATH_PADIC_REPL`](sig/MATH_PADIC_REPL.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for [`Padic.field`](sig/PADIC.md#type-field) and [`Padic.t`](sig/PADIC.md#type-t). |
| [`PADIC`](sig/PADIC.md) | Arbitrary-precision p-adic numbers `Q_p`, Teichmuller lifts, and p-adic elementary and Morita Gamma functions. |
| [`PADIC_EXT`](sig/PADIC_EXT.md) | Unramified extensions `Q_{p^f}` (Conway lifts from `FiniteField`) and totally ramified Eisenstein extensions of `Q_p` / `Q_{p^f}` with exact fixed- and free-precision arithmetic, Teichmuller lifts, Frobenius, norm/trace/minPoly, Hensel roots/factorization, local CFT, and `RingCtx` adapters. |
| [`PADIC_POLY`](sig/PADIC_POLY.md) | p-adic polynomial operations: Newton polygons, Hensel root lifting, p-adic root finding, and Round-4 / Montes factorization over `Q_p[x]`. |
| [`SLOPE_RING`](sig/SLOPE_RING.md) | Caruso-Roe-Vaccon `p`\-adic slope rings `S^nu` of power series over `Q_p` converging on the closed disc `v_p(x) >= nu`, with Gauss valuation `v_nu`, slope-`nu` Newton polygons, Weierstrass preparation (`f = u * P`), Weierstrass division (`g = q * f + r`), Hensel factorization, and `RingCtx` adapters. |

---

<sub>Generated by runedoc; do not edit.</sub>
