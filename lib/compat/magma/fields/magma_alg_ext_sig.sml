(* Magma V2.30 typed compatibility facades for Algebraically Closed Fields
   (`H44`), Valuation Rings (`H54`), and Galois Rings (`H55`).

   Wraps Pillar 0's `AlgClosure`, `ValRing`, and `GaloisRing` from
   `lib/math/algebra` and `PolyFactor` from `lib/math/poly`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H44` (`Algebraically Closed Fields`), `H54`
   (`Valuation Rings`), `H55` (`Galois Rings`). *)

(* Magma V2.30 Algebraically Closed Fields compatibility facade (`H44`).

   Area: Mathematics

   Equivalents: Magma V2.30 H44 `AlgebraicClosure`, `Roots`, `Factorization`,
   `Simplify`, `Prune`, `MinimalPolynomial`, `AbsoluteDegree`, `Conjugates`. *)
signature MAGMA_FLD_AC =
sig
  (* Immutable algebraic closure state (`AlgClosure.closure`). *)
  type 'k closure

  (* Algebraic closure element (`AlgClosure.elt`). *)
  type 'k elt

  (* Split result for inversion (`AlgClosure.split_result`). *)
  type ('k, 'a) split_result = ('k, 'a) AlgClosure.split_result

  (* `AlgebraicClosure (bdg, baseCtx)` constructs `Kbar` over `baseCtx`. *)
  val AlgebraicClosure : MathBudget.t * 'k RingCtx.field_ctx -> 'k closure

  (* `BaseField ac` returns the underlying base `RingCtx.field_ctx`. *)
  val BaseField : 'k closure -> 'k RingCtx.field_ctx

  (* `Zero ac` returns `0` in `ac`. *)
  val Zero : 'k closure -> 'k elt

  (* `One ac` returns `1` in `ac`. *)
  val One : 'k closure -> 'k elt

  (* `FromBase (ac, c)` embeds base element `c` into `ac`. *)
  val FromBase : 'k closure * 'k -> 'k elt

  (* `AdjoinRoot (ac, poly)` adjoins a formal root of monic `poly`. *)
  val AdjoinRoot : 'k closure * 'k elt vector -> 'k closure * 'k elt

  (* `Roots (ac, poly)` splits `poly` over `ac` into `(ac', [(root, mult)])`. *)
  val Roots : 'k closure * 'k elt vector -> 'k closure * ('k elt * int) list

  (* `Factorization (ac, poly)` splits `poly` into linear factors over `ac`. *)
  val Factorization :
      'k closure * 'k elt PolyCtx.poly
      -> 'k closure * ('k elt * ('k elt PolyCtx.poly * int) list)

  (* `Add (ac, a, b)` returns `a + b`. *)
  val Add : 'k closure * 'k elt * 'k elt -> 'k elt

  (* `Sub (ac, a, b)` returns `a - b`. *)
  val Sub : 'k closure * 'k elt * 'k elt -> 'k elt

  (* `Neg (ac, a)` returns `-a`. *)
  val Neg : 'k closure * 'k elt -> 'k elt

  (* `Mul (ac, a, b)` returns `a * b`. *)
  val Mul : 'k closure * 'k elt * 'k elt -> 'k elt

  (* `Inv (ac, a)` computes `a^-1`, splitting if `a` shares a factor with a modulus. *)
  val Inv : 'k closure * 'k elt -> ('k, 'k elt) split_result

  (* `IsZero (ac, a)` tests exact zero-equivalence of `a`. *)
  val IsZero : 'k closure * 'k elt -> 'k closure * bool

  (* `Equal (ac, a, b)` tests exact equality `a = b`. *)
  val Equal : 'k closure * 'k elt * 'k elt -> 'k closure * bool

  (* `Simplify ac` simplifies the triangular ideal of `ac`. *)
  val Simplify : 'k closure -> 'k closure

  (* `Prune ac` removes unused algebraic generators from `ac`. *)
  val Prune : 'k closure -> 'k closure

  (* `MinimalPolynomial (ac, a)` computes the monic minimal polynomial of `a` over `BaseField ac`. *)
  val MinimalPolynomial : 'k closure * 'k elt -> 'k closure * 'k vector

  (* `AbsoluteDegree (ac, a)` returns `[K(a) : K]`. *)
  val AbsoluteDegree : 'k closure * 'k elt -> 'k closure * int

  (* `Conjugates (ac, a)` returns all Galois conjugates of `a` over `BaseField ac`. *)
  val Conjugates : 'k closure * 'k elt -> 'k closure * 'k elt list

  (* `ToString (ac, a)` formats `a` in ASCII notation. *)
  val ToString : 'k closure * 'k elt -> string
end

(* Magma V2.30 Valuation Rings compatibility facade (`H54`).

   Area: Mathematics

   Equivalents: Magma V2.30 H54 `ValuationRing`, `Valuation`,
   `UniformizingElement`, `EuclideanNorm`. *)
signature MAGMA_RNG_VAL =
sig
  (* Rational valuation ring `Z_(p)` (`ValRing.rat_vr`). *)
  type rat_vr

  (* Element of `Z_(p)` (`ValRing.rat_elt`). *)
  eqtype rat_elt

  (* Function-field valuation ring (`ValRing.fun_vr`). *)
  type 'k fun_vr

  (* Element of a function-field valuation ring (`ValRing.fun_elt`). *)
  type 'k fun_elt = 'k vector * 'k vector

  (* `ValuationRingRat p` constructs `Z_(p)`. *)
  val ValuationRingRat : IntInf.int -> rat_vr

  (* `RatPrime vr` returns `p`. *)
  val RatPrime : rat_vr -> IntInf.int

  (* `RatUniformizer vr` returns uniformizer `p` in `Z_(p)`. *)
  val RatUniformizer : rat_vr -> rat_elt

  (* `RatEmbed (vr, q)` embeds `q in Q` with `v_p(q) >= 0` into `Z_(p)`. *)
  val RatEmbed : rat_vr * Rational.t -> rat_elt

  (* `RatToRational x` extracts the underlying exact rational of `x`. *)
  val RatToRational : rat_elt -> Rational.t

  (* `RatValuation (vr, x)` returns `SOME (v_p(x))` or `NONE` for `0`. *)
  val RatValuation : rat_vr * rat_elt -> int option

  (* `RatDivRem (vr, a, b)` computes Euclidean `(q, r)` in `Z_(p)`. *)
  val RatDivRem : rat_vr * rat_elt * rat_elt -> rat_elt * rat_elt

  (* `RatEuclideanContext vr` exposes `Z_(p)` as a `RingCtx.euclidean_ctx`. *)
  val RatEuclideanContext : rat_vr -> rat_elt RingCtx.euclidean_ctx

  (* `ValuationRingFunAtPoly (kCtx, irredPoly)` constructs `K[t]_(irredPoly)`. *)
  val ValuationRingFunAtPoly : 'k RingCtx.field_ctx * 'k vector -> 'k fun_vr

  (* `ValuationRingFunAtInfinity kCtx` constructs `K[t]_(oo)`. *)
  val ValuationRingFunAtInfinity : 'k RingCtx.field_ctx -> 'k fun_vr

  (* `FunUniformizer vr` returns the canonical uniformizer of `vr`. *)
  val FunUniformizer : 'k fun_vr -> 'k fun_elt

  (* `FunValuation (vr, x)` returns `SOME v` or `NONE` for `0`. *)
  val FunValuation : 'k fun_vr * 'k fun_elt -> int option

  (* `FunEuclideanContext vr` exposes `vr` as a `RingCtx.euclidean_ctx`. *)
  val FunEuclideanContext : 'k fun_vr -> 'k fun_elt RingCtx.euclidean_ctx
end

(* Magma V2.30 Galois Rings compatibility facade (`H55`).

   Area: Mathematics

   Equivalents: Magma V2.30 H55 `GaloisRing`, `TeichmullerSystem`,
   `FrobeniusImage`, `ResidueField`, `Trace`, `Norm`. *)
signature MAGMA_RNG_GAL =
sig
  (* Galois ring handle `GR(p^k, r)` (`GaloisRing.ring`). *)
  type ring

  (* Galois ring element (`GaloisRing.elt`). *)
  eqtype elt

  (* `GaloisRing (p, k, r)` constructs `GR(p^k, r)`. *)
  val GaloisRing : IntInf.int * int * int -> ring

  (* `GaloisRingFromPoly (p, k, coeffs)` constructs `(Z/p^k Z)[t]/(f)`. *)
  val GaloisRingFromPoly : IntInf.int * int * IntInf.int vector -> ring

  (* `Prime r` returns `p`. *)
  val Prime : ring -> IntInf.int

  (* `Precision r` returns `k`. *)
  val Precision : ring -> int

  (* `Degree r` returns `r`. *)
  val Degree : ring -> int

  (* `Order r` returns `p^(k*r)`. *)
  val Order : ring -> IntInf.int

  (* `DefiningPolynomial r` returns the defining polynomial coefficients mod `p^k`. *)
  val DefiningPolynomial : ring -> IntInf.int vector

  (* `ResidueField r` returns `F_{p^r}`. *)
  val ResidueField : ring -> FiniteField.field

  (* `Zero r` returns `0`. *)
  val Zero : ring -> elt

  (* `One r` returns `1`. *)
  val One : ring -> elt

  (* `Generator r` returns `t mod f(t)`. *)
  val Generator : ring -> elt

  (* `FromInt (r, n)` embeds integer `n` into `r`. *)
  val FromInt : ring * IntInf.int -> elt

  (* `IsUnit (r, x)` tests whether `x` is invertible in `r`. *)
  val IsUnit : ring * elt -> bool

  (* `Valuation (r, x)` returns `SOME v` or `NONE` if `x = 0`. *)
  val Valuation : ring * elt -> int option

  (* `Add (r, a, b)` returns `a + b`. *)
  val Add : ring * elt * elt -> elt

  (* `Sub (r, a, b)` returns `a - b`. *)
  val Sub : ring * elt * elt -> elt

  (* `Neg (r, a)` returns `-a`. *)
  val Neg : ring * elt -> elt

  (* `Mul (r, a, b)` returns `a * b`. *)
  val Mul : ring * elt * elt -> elt

  (* `InvOpt (r, a)` returns `SOME (a^-1)` if unit, else `NONE`. *)
  val InvOpt : ring * elt -> elt option

  (* `Pow (r, a, n)` computes `a^n`. *)
  val Pow : ring * elt * IntInf.int -> elt

  (* `ReduceToResidue (r, x)` projects `x` to `F_{p^r}`. *)
  val ReduceToResidue : ring * elt -> FiniteField.elt

  (* `TeichmullerLift (r, y)` lifts `y in F_{p^r}` to the Teichmuller representative in `r`. *)
  val TeichmullerLift : ring * FiniteField.elt -> elt

  (* `FrobeniusImage (r, x, e)` applies the `e`-th Frobenius power in `r`. *)
  val FrobeniusImage : ring * elt * int -> elt

  (* `Trace (r, x)` returns `Tr(x) mod p^k`. *)
  val Trace : ring * elt -> IntInf.int

  (* `Norm (r, x)` returns `N(x) mod p^k`. *)
  val Norm : ring * elt -> IntInf.int

  (* `ToString (r, varName, x)` formats `x` in ASCII notation. *)
  val ToString : ring * string * elt -> string

  (* `RingContext r` exposes `r` as a `RingCtx.ring_ctx`. *)
  val RingContext : ring -> elt RingCtx.ring_ctx
end
