(* Discrete valuation rings `Z_(p)` (localization of `Z` at prime `p`) and
   `K[t]_(f)` / `K[t]_(oo)` (localizations of univariate rational function
   fields), supporting exact valuations, uniformizers, Euclidean arithmetic,
   and `EuclideanCtx` adapters.

   Area: Mathematics

   Equivalents: Magma `ValuationRing`, `Valuation`, `UniformizingElement`,
   `EuclideanNorm`. *)
signature VAL_RING =
sig
  (* ---- Types ---- *)

  (* Discrete valuation ring over `Q` at finite prime `p`. *)
  type rat_vr

  (* Element of `Z_(p)` (exact rational with `v_p(x) >= 0`). *)
  eqtype rat_elt

  (* Discrete valuation ring of `K(t)` at irreducible `f(t)` or at infinity (`1/t`). *)
  type 'k fun_vr

  (* Element of a function-field valuation ring (numerator, denominator pair in lowest terms with `v >= 0`). *)
  type 'k fun_elt = 'k vector * 'k vector

  (* ---- Rational valuation rings `Z_(p)` ---- *)

  (* `ratInit p` constructs the localization `Z_(p) = {a/b in Q : p does not divide b}`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime.

     Equivalents: Magma `ValuationRing(Rationals(), p)`. *)
  val ratInit : IntInf.int -> rat_vr

  (* `ratPrime vr` returns the defining prime `p`. *)
  val ratPrime : rat_vr -> IntInf.int

  (* `ratUniformizer vr` returns the uniformizer `p` in `Z_(p)`. *)
  val ratUniformizer : rat_vr -> rat_elt

  (* `ratEmbed (vr, q)` embeds `q in Q` into `Z_(p)` if `v_p(q) >= 0`.

     Raises: `MathError.Error` with `Domain` if `v_p(q) < 0`. *)
  val ratEmbed : rat_vr * Rational.t -> rat_elt

  (* `ratToRational x` returns the underlying exact rational of `x`. *)
  val ratToRational : rat_elt -> Rational.t

  (* `ratValuation (vr, x)` returns `SOME v` (`v >= 0`) for nonzero `x`, or `NONE` for `0`. *)
  val ratValuation : rat_vr * rat_elt -> int option

  (* `ratDivRem (vr, a, b)` computes Euclidean `(q, r)` in `Z_(p)` with `a = q*b + r` and `r = 0` or `v_p(r) < v_p(b)`.

     Raises: `MathError.Error` with `DivByZero` if `b = 0`. *)
  val ratDivRem : rat_vr * rat_elt * rat_elt -> rat_elt * rat_elt

  (* `ratEuclideanCtx vr` exposes `Z_(p)` as a first-class `RingCtx.euclidean_ctx`. *)
  val ratEuclideanCtx : rat_vr -> rat_elt RingCtx.euclidean_ctx

  (* ---- Function-field valuation rings `K[t]_(f)` and `K[t]_(oo)` ---- *)

  (* `funInitAtPoly (kCtx, irredPoly)` constructs `K[t]_(irredPoly)`.

     Raises: `MathError.Error` with `NotIrreducible` if `irredPoly` is not irreducible over `kCtx`.

     Equivalents: Magma `ValuationRing(K(t), f)`. *)
  val funInitAtPoly : 'k RingCtx.field_ctx * 'k vector -> 'k fun_vr

  (* `funInitAtInf kCtx` constructs the valuation ring at infinity `{f/g in K(t) : deg f <= deg g}`.

     Equivalents: Magma `ValuationRing(K(t))`. *)
  val funInitAtInf : 'k RingCtx.field_ctx -> 'k fun_vr

  (* `funUniformizer vr` returns the canonical uniformizer of `vr` (`f` or `1/t`). *)
  val funUniformizer : 'k fun_vr -> 'k fun_elt

  (* `funValuation (vr, x)` returns `SOME v` (`v >= 0`) for nonzero `x`, or `NONE` for `0`. *)
  val funValuation : 'k fun_vr * 'k fun_elt -> int option

  (* `funEuclideanCtx vr` exposes `vr` as a first-class `RingCtx.euclidean_ctx`. *)
  val funEuclideanCtx : 'k fun_vr -> 'k fun_elt RingCtx.euclidean_ctx
end
