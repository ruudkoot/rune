# p-adic Numbers and Local Fields

<!-- Area: Mathematics, time, and finance -->

Arbitrary-precision `p`-adic arithmetic over `Q_p`, Teichmuller lifts,
elementary and special functions, and `p`-adic polynomial factorization and
local field enumeration in pure Standard ML '97 over Rune's GMP-backed
`IntInf`, `lib/rational`, `lib/math/algebra`, `lib/math/nt`, and
`lib/math/poly`.

## Modules

- `Padic` (`PADIC`): Canonical `Q_p` elements `p^v * (u + O(p^e))` and
  `O(p^v)`, exact relative precision tracking, rational lifting and embedding,
  quadratic Hensel `sqrtOpt` / `sqrtnOpt`, Newton `teichmuller` lifts,
  binary-splitting `exp` and argument-reduced `log`, Morita `gamma` (Dwork /
  Faulhaber), Diamond `lnGamma`, and `RingCtx.valued_field_ctx` adapters.
- `PadicPoly` (`PADIC_POLY`): `p`-adic Newton polygons (`newtonPoly`), Hensel
  root refinement (`padicAppr`), complete `Q_p` root finding (`rootsPadic`),
  Montes OM-factorization and single-factor lifting over `Q_p[x]`
  (`factorPadic`), Teichmuller polynomials (`polTeichmuller`), and
  Pauli-Roblot local field enumeration (`padicFields`).

## Quick start

    (* Load via `rune --library rational --library math/algebra --library math/nt --library math/poly --library math/padic` *)
    val f = Padic.makeField (IntInf.fromInt 5)
    val x = Padic.fromInt (f, IntInf.fromInt 2, 4)
    val w = Padic.teichmuller (f, x)
    val p = IntPoly.fromDescCoeffs (List.map IntInf.fromInt [1, 0, 1])
    val rs = PadicPoly.rootsPadic (f, p, 4)
