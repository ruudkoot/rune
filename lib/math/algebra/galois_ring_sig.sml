(* Finite Galois rings `GR(p^k, r) = (Z/p^k Z)[t]/(f(t))` where `f` is monic
   of degree `r` and irreducible modulo `p`, including Teichmuller lifts,
   Frobenius automorphisms, trace/norm, and residue-field reduction.

   Area: Mathematics

   Equivalents: Magma `GaloisRing`, `TeichmullerSystem`, `FrobeniusImage`,
   `ResidueField`; SageMath `GaloisRing`. *)
signature GALOIS_RING =
sig
  (* ---- Types ---- *)

  (* Handle for Galois ring `GR(p^k, r)`. *)
  type ring

  (* Element of `GR(p^k, r)`. *)
  eqtype elt

  (* ---- Construction and inspection ---- *)

  (* `init (p, k, r)` constructs `GR(p^k, r)` using a canonical lift of the Conway/irreducible polynomial of degree `r` over `F_p`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime or `Domain` if `k < 1` or `r < 1`.

     Equivalents: Magma `GaloisRing(p, k, r)`. *)
  val init : IntInf.int * int * int -> ring

  (* `fromPoly (p, k, coeffs)` constructs `(Z/p^k Z)[t]/(f)` from monic ascending `coeffs` irreducible modulo `p`.

     Raises: `MathError.Error` with `NotPrime`, `NotIrreducible`, or `Domain`. *)
  val fromPoly : IntInf.int * int * IntInf.int vector -> ring

  (* `prime r` returns the prime `p`. *)
  val prime : ring -> IntInf.int

  (* `precision r` returns the exponent `k` (`characteristic = p^k`). *)
  val precision : ring -> int

  (* `degree r` returns the extension degree `r`. *)
  val degree : ring -> int

  (* `order r` returns the cardinality `p^(k*r)`. *)
  val order : ring -> IntInf.int

  (* `modulusPoly r` returns the defining monic polynomial coefficients modulo `p^k` (ascending). *)
  val modulusPoly : ring -> IntInf.int vector

  (* `residueField r` returns the residue finite field `GR(p^k, r) / (p) = F_{p^r}`. *)
  val residueField : ring -> FiniteField.field

  (* ---- Element arithmetic and structure ---- *)

  (* `zero r` returns `0` in `r`. *)
  val zero : ring -> elt

  (* `one r` returns `1` in `r`. *)
  val one : ring -> elt

  (* `gen r` returns the canonical generator `t mod f(t)`. *)
  val gen : ring -> elt

  (* `ofInt (r, n)` embeds integer `n` into `r`. *)
  val ofInt : ring * IntInf.int -> elt

  (* `fromCoeffs (r, cs)` creates an element from ascending integer coefficients reduced modulo `(p^k, f)`. *)
  val fromCoeffs : ring * IntInf.int vector -> elt

  (* `toCoeffs (r, x)` extracts canonical ascending coefficients in `[0, p^k)`. *)
  val toCoeffs : ring * elt -> IntInf.int vector

  (* `isZero x` tests whether `x = 0`. *)
  val isZero : elt -> bool

  (* `isUnit (r, x)` tests whether `x` is invertible in `r` (nonzero modulo `p`). *)
  val isUnit : ring * elt -> bool

  (* `valuation (r, x)` returns `SOME v` (`0 <= v < k`) with `p^v || x`, or `NONE` if `isZero x`. *)
  val valuation : ring * elt -> int option

  (* `add (r, a, b)` computes `a + b` in `r`. *)
  val add : ring * elt * elt -> elt

  (* `sub (r, a, b)` computes `a - b` in `r`. *)
  val sub : ring * elt * elt -> elt

  (* `neg (r, a)` computes `-a` in `r`. *)
  val neg : ring * elt -> elt

  (* `mul (r, a, b)` computes `a * b` in `r`. *)
  val mul : ring * elt * elt -> elt

  (* `invOpt (r, a)` returns `SOME (a^-1)` if `a` is a unit, else `NONE`. *)
  val invOpt : ring * elt -> elt option

  (* `pow (r, a, n)` computes `a^n` (`n < 0` requires unit `a`).

     Raises: `MathError.Error` with `DivByZero` if `n < 0` and `a` is not a unit. *)
  val pow : ring * elt * IntInf.int -> elt

  (* `reduceToResidue (r, x)` projects `x` to `residueField r`. *)
  val reduceToResidue : ring * elt -> FiniteField.elt

  (* `teichmullerLift (r, y)` lifts `y in F_{p^r}` to the unique `(p^r - 1)`-th root of unity (or `0`) in `r`.

     Equivalents: Magma `TeichmullerSystem`. *)
  val teichmullerLift : ring * FiniteField.elt -> elt

  (* `frobenius (r, x, e)` applies the `e`-th power of the Frobenius automorphism of `GR(p^k, r)` over `Z/p^k Z`.

     Equivalents: Magma `FrobeniusImage`. *)
  val frobenius : ring * elt * int -> elt

  (* `trace (r, x)` returns `Tr_{GR(p^k,r)/(Z/p^k Z)}(x)` as an integer in `[0, p^k)`. *)
  val trace : ring * elt -> IntInf.int

  (* `norm (r, x)` returns `N_{GR(p^k,r)/(Z/p^k Z)}(x)` as an integer in `[0, p^k)`. *)
  val norm : ring * elt -> IntInf.int

  (* `toString (r, varName, x)` renders `x` as a canonical polynomial string in `varName`. *)
  val toString : ring * string * elt -> string

  (* `ringCtx r` exposes `r` as a first-class commutative `RingCtx.ring_ctx`. *)
  val ringCtx : ring -> elt RingCtx.ring_ctx
end
