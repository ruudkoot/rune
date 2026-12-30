(* Magma V2.30 extensions (`H138`) to Roberts-Rodriguez-Villegas-Watkins
   hypergeometric motives (`Hgm`): wild/tame/bad prime classification, explicit
   wild-prime local conductor and Euler factor determination, elliptic curve
   and Artin representation identifications, repaired global L-functions, and
   Euler factor tables.

   Area: Mathematics

   Equivalents: Magma V2.30 H138 `WildPrimes`, `TamePrimes`, `BadPrimes`,
   `EulerFactor`, `EllipticCurve`, `ArtinRepresentation`, `LSeries`. *)
signature HGM_EXT =
sig
  (* ---- Types ---- *)

  (* Local Euler factor and conductor exponent data for `H(t)` at a rational prime `p`. *)
  type local_data = {
    conductorExp : int,          (* Local conductor exponent `f_p >= 0`. *)
    eulerFactor : RatPoly.t,     (* Local Euler polynomial `P_p(T) in Q[T]` with `P_p(0) = 1`. *)
    isWild : bool,               (* `true` iff `p` divides a cyclotomic parameter denominator of `H`. *)
    method : string              (* Method used (`"elliptic-tate"`, `"artin-ramification"`, `"hgm-direct"`, `"dokchitser-feq"`). *)
  }

  (* ---- Prime classification and wild-prime local data ---- *)

  (* `wildPrimes h` returns all primes dividing the denominators of the cyclotomic parameters of `h` in ascending order.

     Equivalents: Magma V2.30 H138 `WildPrimes`. *)
  val wildPrimes : Hgm.t -> IntInf.int list

  (* `tamePrimes (h, tVal)` returns all primes dividing numerator/denominator of `tVal` or `tVal - 1` not in `wildPrimes h`, in ascending order.

     Raises: `MathError.Error` with `Domain` if `tVal = 0` or `tVal = 1`.

     Equivalents: Magma V2.30 H138 `TamePrimes`. *)
  val tamePrimes : Hgm.t * Rational.t -> IntInf.int list

  (* `badPrimes (h, tVal)` returns the sorted ascending union of `wildPrimes h` and `tamePrimes (h, tVal)`.

     Raises: `MathError.Error` with `Domain` if `tVal = 0` or `tVal = 1`.

     Equivalents: Magma V2.30 H138 `BadPrimes`. *)
  val badPrimes : Hgm.t * Rational.t -> IntInf.int list

  (* `wildLocalData (h, tVal, p)` determines the local conductor exponent and Euler factor of `H(tVal)` at prime `p`.

     Uses Tate's algorithm when `H(tVal)` identifies with a rational elliptic curve, Dokchitser
     higher ramification groups when it identifies with an `ArtinRep.t`, direct tame/good formulas
     when `p` is non-wild, and Dokchitser functional-equation matching for general wild primes.

     Raises: `MathError.Error` with `Domain` if `tVal = 0` or `tVal = 1`, or `NotPrime` if `p` is not prime.

     Equivalents: Magma V2.30 H138 `EulerFactor`. *)
  val wildLocalData : Hgm.t * Rational.t * IntInf.int -> local_data

  (* ---- Explicit elliptic curve and Artin representation identifications ---- *)

  (* `identifyEllipticCurveOpt (h, tVal)` identifies a degree-2 weight-1 hypergeometric motive `H(tVal)` with its rational elliptic curve `E_t / Q`.

     Covers all classical degree-2 weight-1 families (including Legendre `([2,2],[1,1])`,
     Hesse `([3],[1,1])`, `([4],[1,1])`, `([6],[1,1])`, `([4],[3])`, `([6],[3])`, and their duals/twists),
     returning `SOME e` only after cross-verifying exact `Ell.ap (e, p) = Hgm.coef (h, tVal, p)` at good primes.

     Raises: `MathError.Error` with `Domain` if `tVal = 0` or `tVal = 1`.

     Equivalents: Magma V2.30 H138 `EllipticCurve`. *)
  val identifyEllipticCurveOpt : Hgm.t * Rational.t -> Ell.curve_q option

  (* `identifyArtinRepOpt (h, tVal)` identifies a weight-0 hypergeometric motive `H(tVal)` with its explicit `ArtinRep.t`.

     Covers weight-0 quadratic (`C_2`), degree-2 (`S_3`, `D_4`, `D_6`), degree-3 (`S_4`, `B_3`),
     and degree-4 (`S_5`) families, returning `SOME r` only after cross-verifying exact Euler factors
     against `Hgm.eulerFactor` at good primes.

     Raises: `MathError.Error` with `Domain` if `tVal = 0` or `tVal = 1`.

     Equivalents: Magma V2.30 H138 `ArtinRepresentation`. *)
  val identifyArtinRepOpt : Hgm.t * Rational.t -> ArtinRep.t option

  (* ---- Complete motivic L-functions and Euler factor tables ---- *)

  (* `lFunctionWithWildPrimes (h, tVal)` constructs the complete global `LFun.t` of `H(tVal)` with repaired wild-prime Euler factors and conductor.

     Uses exact elliptic-curve or Artin-representation identifications when available, falling back
     to `Hgm.toLFun` wild-prime functional-equation determination otherwise.

     Raises: `MathError.Error` with `Domain` if `tVal = 0` or `tVal = 1`.

     Equivalents: Magma V2.30 H138 `LSeries`. *)
  val lFunctionWithWildPrimes : Hgm.t * Rational.t -> LFun.t

  (* `eulerFactorTable (h, tVal, primeBound)` computes `[(p, P_p(T))]` for all primes `p <= primeBound` (including wild and tame bad primes).

     Raises: `MathError.Error` with `Domain` if `tVal = 0`, `tVal = 1`, or `primeBound < 0`.

     Equivalents: Magma V2.30 H138 `EulerFactor`. *)
  val eulerFactorTable : Hgm.t * Rational.t * IntInf.int -> (IntInf.int * RatPoly.t) list
end
