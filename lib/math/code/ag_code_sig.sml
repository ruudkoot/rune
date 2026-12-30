(* Algebraic-geometric Goppa codes `C_L(D, G)` and differential residue codes
   `C_Omega(D, G)` over global algebraic function fields `F / F_q`, following
   Magma V2.30 Chapter `H166`.

   Builds evaluation and differential codes directly over `AlgFunField`,
   `Places`, `Divisor`, `RiemannRoch`, and `LinCode`, certifies exact duality
   `C_L(D, G)^perp = C_Omega(D, G)` via the Residue Theorem, provides built-in
   Hermitian, elliptic, and genus-0 rational (GRS) AG code families, and
   implements Skorobogatov-Vladut algebraic error-locator decoding up to
   `floor((d* - 1 - g) / 2)` errors.

   Area: Mathematics

   Equivalents: Magma V2.30 `H166`, `AlgebraicGeometricCode`, `AGCode`,
   `AlgebraicGeometricDualCode`, `AGDualCode`, `HermitianCode`,
   `DesignedMinimumDistance`, `GoppaDecode`, `Curve`, `Divisor`, `Places`. *)
signature AG_CODE =
sig
  (* ---- Types ---- *)

  (* Immutable algebraic-geometric code `C_L(D, G)` or `C_Omega(D, G)` over `FiniteField.field`. *)
  type t

  (* Distinguishes Goppa evaluation codes `C_L(D, G)` from differential residue codes `C_Omega(D, G)`. *)
  datatype kind =
      EvalCode (* Evaluation AG code `C_L(D, G) = {(f(P_1), ..., f(P_n)) : f in L(G)}`. *)
    | DiffCode (* Differential AG code `C_Omega(D, G) = {(res_{P_1}(w), ..., res_{P_n}(w)) : w in Omega(G - D)}`. *)

  (* Row-vector codeword of length `n` over `FiniteField.elt`. *)
  type codeword = FiniteField.elt vector

  (* Exact diagnostic witness returned by Skorobogatov-Vladut algebraic decoding. *)
  type decode_result = {
    codeword : codeword,                               (* Decoded codeword `c` belonging to the AG code. *)
    error : codeword,                                  (* Recovered error vector `e = received - c`. *)
    errorPositions : int list,                         (* Sorted 0-based coordinates where `e_i <> 0`. *)
    locator : FiniteField.elt AlgFunField.elt option,  (* Error-locator function `f in L(F)` when errors occurred. *)
    auxDivisor : FiniteField.elt Divisor.divisor option (* Auxiliary divisor `F` used to locate errors. *)
  }

  (* ---- General AG code constructions ---- *)

  (* `evalCode {field, places, divisor}` constructs the evaluation AG code `C_L(D, G)` over `field`.

     Requires `places` to be a non-empty vector of pairwise distinct rational
     places of degree `1` over `field` whose support `D` is disjoint from
     `divisor`, on a separable global function field over `field`.

     Raises: `MathError.Error` with `Domain`, `RingMismatch`, `Unsupported`, or `Budget` on invalid inputs.

     Equivalents: Magma V2.30 `H166`, `AlgebraicGeometricCode`, `AGCode`. *)
  val evalCode : {
    field : FiniteField.field,
    places : FiniteField.elt Places.place vector,
    divisor : FiniteField.elt Divisor.divisor
  } -> t

  (* `diffCode {field, places, divisor}` constructs the differential AG code `C_Omega(D, G)` over `field`.

     Computes `Omega(G - D)` via `RiemannRoch.differentialSpace` and evaluates
     local residues at each place via `Divisor.residue`, yielding the exact
     orthogonal dual of `evalCode {field, places, divisor}`.

     Raises: `MathError.Error` with `Domain`, `RingMismatch`, `Unsupported`, or `Budget` on invalid inputs.

     Equivalents: Magma V2.30 `H166`, `AlgebraicGeometricDualCode`, `AGDualCode`. *)
  val diffCode : {
    field : FiniteField.field,
    places : FiniteField.elt Places.place vector,
    divisor : FiniteField.elt Divisor.divisor
  } -> t

  (* `dualCode c` returns the complementary geometric dual AG code (`DiffCode` for `EvalCode` and vice versa).

     By the Residue Theorem, `toLinCode (dualCode c)` equals `LinCode.dual (toLinCode c)`.

     Equivalents: Magma V2.30 `H166`, `Dual`, `AGDualCode`. *)
  val dualCode : t -> t

  (* ---- Built-in classical AG code families ---- *)

  (* `hermitianCode (q, m)` constructs the Hermitian code `C_L(D, m * P_oo)` on `y^q + y = x^(q+1)` over `F_(q^2)`.

     Requires `q >= 2` to be a prime power; uses all `n = q^3` affine rational
     places as `D` and the unique infinite place `P_oo` (genus `g = q*(q-1)/2`).

     Raises: `MathError.Error` with `Domain` if `q` is not a prime power `>= 2` or `Budget` if `q^3` exceeds limits.

     Equivalents: Magma V2.30 `H166`, `HermitianCode`. *)
  val hermitianCode : int * int -> t

  (* `hermitianDualCode (q, m)` constructs the Hermitian differential code `C_Omega(D, m * P_oo)` over `F_(q^2)`.

     Uses all `n = q^3` affine rational places of `y^q + y = x^(q+1)` over
     `F_(q^2)` and satisfies `hermitianDualCode (q, m) = dualCode (hermitianCode (q, m))`.

     Raises: `MathError.Error` with `Domain` if `q` is not a prime power `>= 2` or `Budget` if `q^3` exceeds limits.

     Equivalents: Magma V2.30 `H166`, `HermitianCode`, `AGDualCode`. *)
  val hermitianDualCode : int * int -> t

  (* `ellipticCode spec` constructs the one-point elliptic AG code `C_L(D, m * P_oo)` on a smooth Weierstrass curve.

     Models `y^2 + a1*x*y + a3*y = x^3 + a2*x^2 + a4*x + a6` over `field` in any
     characteristic, evaluating at all affine rational places with `G = m * P_oo`.

     Raises: `MathError.Error` with `Singular`, `Domain`, or `Budget` if singular or lacking affine rational places.

     Equivalents: Magma V2.30 `H166`, `AlgebraicGeometricCode` (elliptic curve). *)
  val ellipticCode : {
    field : FiniteField.field,
    a1 : FiniteField.elt,
    a2 : FiniteField.elt,
    a3 : FiniteField.elt,
    a4 : FiniteField.elt,
    a6 : FiniteField.elt,
    m : int
  } -> t

  (* `ellipticShortCode {field, a, b, m}` constructs the elliptic AG code `C_L(D, m * P_oo)` on `y^2 = x^3 + a*x + b`.

     Delegates to `ellipticCode` with `a1 = a2 = a3 = 0`, `a4 = a`, and `a6 = b`.

     Raises: `MathError.Error` with `Singular`, `Domain`, or `Budget` if singular or lacking affine rational places. *)
  val ellipticShortCode : {
    field : FiniteField.field,
    a : FiniteField.elt,
    b : FiniteField.elt,
    m : int
  } -> t

  (* `rationalAgCode spec` constructs a genus-0 AG code over `F_q(x)` realizing Generalized Reed-Solomon codes.

     Evaluates at finite places `P_alpha` for distinct `evalPoints` with
     `G = (dimension - 1) * P_oo` (plus a principal interpolation divisor when
     nonzero `multipliers` are given).

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` on duplicate points, zero multipliers, or bad dimension.

     Equivalents: Magma V2.30 `H166`, `AlgebraicGeometricCode`, `GRSCode`. *)
  val rationalAgCode : {
    field : FiniteField.field,
    evalPoints : FiniteField.elt vector,
    multipliers : FiniteField.elt vector option,
    dimension : int
  } -> t

  (* ---- Inspection and LinCode projection ---- *)

  (* `kindOf c` returns whether `c` is an `EvalCode` (`C_L`) or a `DiffCode` (`C_Omega`). *)
  val kindOf : t -> kind

  (* `field c` returns the underlying finite field `FiniteField.field` of `c`. *)
  val field : t -> FiniteField.field

  (* `funField c` returns the underlying global algebraic function field `F / F_q`.

     Equivalents: Magma V2.30 `H166`, `FunctionField`. *)
  val funField : t -> FiniteField.elt AlgFunField.field

  (* `places c` returns the ordered vector of distinct rational evaluation places `P_1, ..., P_n`.

     Equivalents: Magma V2.30 `H166`, `Places`. *)
  val places : t -> FiniteField.elt Places.place vector

  (* `supportDivisor c` returns the support divisor `D = P_1 + ... + P_n`. *)
  val supportDivisor : t -> FiniteField.elt Divisor.divisor

  (* `divisor c` returns the defining divisor `G` of `c`.

     Equivalents: Magma V2.30 `H166`, `Divisor`. *)
  val divisor : t -> FiniteField.elt Divisor.divisor

  (* `genus c` returns the geometric genus `g` of the underlying function field.

     Equivalents: Magma V2.30 `H166`, `Genus`. *)
  val genus : t -> int

  (* `length c` returns the block length `n` of `c`.

     Equivalents: Magma V2.30 `H166`, `Length`. *)
  val length : t -> int

  (* `dimension c` returns the `F_q`-dimension `k` of `c`.

     Equivalents: Magma V2.30 `H166`, `Dimension`. *)
  val dimension : t -> int

  (* `designedMinimumDistance c` returns the Goppa designed minimum distance `d*` of `c`.

     Returns `0` when `dimension c = 0`, `max(1, n - deg(G))` for `EvalCode`,
     and `max(1, deg(G) - 2*g + 2)` for `DiffCode`.

     Equivalents: Magma V2.30 `H166`, `DesignedMinimumDistance`. *)
  val designedMinimumDistance : t -> int

  (* `decodingRadius c` returns the Skorobogatov-Vladut error-correction radius `max(0, floor((d* - 1 - g) / 2))`. *)
  val decodingRadius : t -> int

  (* `toLinCode c` returns the underlying canonical `LinCode.t` of `c`. *)
  val toLinCode : t -> LinCode.t

  (* `generatorMatrix c` returns the canonical RREF generator matrix of `c`.

     Equivalents: Magma V2.30 `H166`, `GeneratorMatrix`. *)
  val generatorMatrix : t -> FiniteField.elt MatCtx.mat

  (* `parityCheckMatrix c` returns the canonical RREF parity-check matrix of `c`.

     Equivalents: Magma V2.30 `H166`, `ParityCheckMatrix`. *)
  val parityCheckMatrix : t -> FiniteField.elt MatCtx.mat

  (* `member (c, v)` tests whether row vector `v` is a codeword of `c`.

     Equivalents: Magma V2.30 `H166`, `in`. *)
  val member : t * codeword -> bool

  (* `encode (c, msg)` maps an information vector `msg` of length `dimension c` to a codeword of `c`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length msg <> dimension c`. *)
  val encode : t * codeword -> codeword

  (* `evalFunction (c, f)` evaluates function `f` at `places c` to produce a length-`n` vector over `field c`.

     Raises: `MathError.Error` with `DivByZero` if `f` has a pole at any place in `places c`. *)
  val evalFunction : t * FiniteField.elt AlgFunField.elt -> codeword

  (* `residueDifferential (c, w)` computes `(res_{P_1}(w), ..., res_{P_n}(w))` via `Divisor.residue`. *)
  val residueDifferential : t * FiniteField.elt Divisor.differential -> codeword

  (* ---- Algebraic decoding (Skorobogatov-Vladut error-locator algorithm) ---- *)

  (* `decode (c, received)` decodes `received` via the Skorobogatov-Vladut algorithm up to `decodingRadius c` errors.

     Automatically selects an auxiliary divisor `F` disjoint from `D` of degree
     `>= decodingRadius c + genus c`, solves for an error-locator function in
     `L(F)`, and recovers exact error values from parity-check syndromes.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length received <> length c`.

     Equivalents: Magma V2.30 `H166`, `GoppaDecode`, `Decode`. *)
  val decode : t * codeword -> codeword option

  (* `decodeWithInfo (c, received)` decodes `received` and returns codeword, error vector, positions, locator, and auxiliary divisor.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length received <> length c`.

     Equivalents: Magma V2.30 `H166`, `GoppaDecode`. *)
  val decodeWithInfo : t * codeword -> decode_result option

  (* `decodeWithDivisor (c, auxDiv, received)` runs Skorobogatov-Vladut decoding using explicit auxiliary divisor `auxDiv`.

     Requires `auxDiv` to be a divisor of `funField c` whose support is disjoint
     from `places c`.

     Raises: `MathError.Error` with `DimensionMismatch`, `RingMismatch`, or `Domain` on invalid inputs.

     Equivalents: Magma V2.30 `H166`, `GoppaDecode`. *)
  val decodeWithDivisor : t * FiniteField.elt Divisor.divisor * codeword -> decode_result option
end
