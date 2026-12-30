# p-adic Numbers and Local Fields

<!-- Area: Mathematics -->

Arbitrary-precision `p`-adic arithmetic over `Q_p`, Teichmuller lifts,
elementary and special functions, `p`-adic polynomial factorization, local
field towers and arbitrary extensions with ramification filtrations,
Caruso-Roe-Vaccon `p`-adic slope rings `S^nu`, and Dokchitser-Dokchitser
local Weil-Deligne Galois representations in pure Standard ML '97.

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
- `PadicExt` (`PADIC_EXT`, Magma V2.30 H49): Unramified Conway extensions
  `Q_{p^f}` and totally ramified Eisenstein extensions of `Q_p` / `Q_{p^f}`
  with fixed- and free-precision tracking, Teichmuller lifts, Frobenius,
  norm/trace/minPoly, Panayi roots and Hensel/Trager factorization, Hilbert
  symbols (including `p = 2`), norm groups, local Artin symbols, and
  `RingCtx` / valuation-ring adapters.
- `LocalField` (`LOCAL_FIELD`, Magma V2.30 H50): Arbitrary finite extensions
  `L = Q_p[x]/(f)` decomposed into canonical unramified plus Eisenstein towers
  via Round-2 `p`-maximal orders, exact discriminant/different valuations and
  integral bases, automorphism groups with right-action `Perm.t` generators,
  lower/upper ramification filtrations with Herbrand `phi`/`psi`, subfields,
  Krasner isomorphism testing, and number field completions.
- `SlopeRing` (`SLOPE_RING`, Magma V2.30 H57): Caruso-Roe-Vaccon `p`-adic
  slope rings `S^nu` converging on `v_p(x) >= nu`, Gauss valuation `v_nu`,
  Newton polygons, Weierstrass division (`g = q * f + r`), Weierstrass
  preparation (`f = u * P`), roots in the disc, and Hensel factorization.
- `LocalGalRep` (`LOCAL_GAL_REP`, Magma V2.30 H58): Local Weil-Deligne
  representations `(W_{Q_p}, rho, N)` covering unramified, tame, and wild
  characters, principal series, Steinberg/special representations, quadratic
  dihedral/supercuspidal inductions, Galois character representations,
  Artin/Swan conductors, local Euler factors, and Deligne local root numbers
  and epsilon factors.

## Quick start

    (* Load via `rune --library rational --library math/algebra --library math/nt --library math/poly --library math/padic` *)
    val f = Padic.makeField (IntInf.fromInt 5)
    val x = Padic.fromInt (f, IntInf.fromInt 2, 4)
    val w = Padic.teichmuller (f, x)
    val k = PadicExt.unramified (IntInf.fromInt 5, 2, PadicExt.FreePrec 8)
    val s = SlopeRing.make (IntInf.fromInt 5, Rational.zero, 6)
