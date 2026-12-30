(* Magma V2.30 typed compatibility facades for Basic Rings (`H18`-`H22`,
   `H26`), Dense Matrices (`H27`), and Sparse Matrices (`H28`).

   Wraps `RingCtx`, `Zn`, `FiniteField`, `Prime`, `FactorInt`, `ArithFn`,
   `ZnStar`, `RealBall`, `ComplexBall`, `IntMat`, `RatMat`, `MatCtx`,
   `BallLinAlg`, `SparseExactCore`, and `SparseMatBridge` with exact Magma
   V2.30 intrinsic names.

   Area: Mathematics

   Equivalents: Magma V2.30 `H18`-`H22`, `H26` (`Basic Rings`), `H27`
   (`Matrices`), `H28` (`Sparse Matrices`). *)

(* Magma V2.30 Basic Rings compatibility facade (`H18`-`H22`, `H26`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H18`-`H22`, `H26` (`Integers`, `IntegerRing`,
   `Rationals`, `RealField`, `ComplexField`, `FiniteField`, `GF`, `PrimeRing`,
   `Characteristic`, `IsPrime`, `Factorization`, `GCD`, `LCM`,
   `ExactQuotient`, `Modexp`, `PrimitiveElement`, `ConwayPolynomial`). *)
signature MAGMA_RING =
sig
  (* Certified real-field arithmetic handle backed by `RealBall` at fixed bit precision. *)
  type real_field = {
    prec : int,                                       (* Working bit precision. *)
    zero : RealBall.t,                                (* Exact zero ball. *)
    one : RealBall.t,                                 (* Exact one ball. *)
    fromInt : IntInf.int -> RealBall.t,               (* Embeds an exact integer as a ball. *)
    fromRat : Rational.t -> RealBall.t,               (* Encloses an exact rational at `prec` bits. *)
    add : RealBall.t * RealBall.t -> RealBall.t,      (* Certified ball addition at `prec` bits. *)
    sub : RealBall.t * RealBall.t -> RealBall.t,      (* Certified ball subtraction at `prec` bits. *)
    mul : RealBall.t * RealBall.t -> RealBall.t,      (* Certified ball multiplication at `prec` bits. *)
    divide : RealBall.t * RealBall.t -> RealBall.t,   (* Certified ball division at `prec` bits. *)
    sqrt : RealBall.t -> RealBall.t                   (* Certified real square root at `prec` bits. *)
  }

  (* Certified complex-field arithmetic handle backed by `ComplexBall` at fixed bit precision. *)
  type complex_field = {
    prec : int,                                             (* Working bit precision. *)
    zero : ComplexBall.t,                                   (* Exact complex zero ball. *)
    one : ComplexBall.t,                                    (* Exact complex one ball. *)
    i : ComplexBall.t,                                      (* Exact imaginary unit `i`. *)
    fromInt : IntInf.int -> ComplexBall.t,                  (* Embeds an exact integer as a complex ball. *)
    fromRat : Rational.t -> ComplexBall.t,                  (* Encloses a real rational as a complex ball. *)
    add : ComplexBall.t * ComplexBall.t -> ComplexBall.t,   (* Certified complex addition at `prec` bits. *)
    sub : ComplexBall.t * ComplexBall.t -> ComplexBall.t,   (* Certified complex subtraction at `prec` bits. *)
    mul : ComplexBall.t * ComplexBall.t -> ComplexBall.t,   (* Certified complex multiplication at `prec` bits. *)
    divide : ComplexBall.t * ComplexBall.t -> ComplexBall.t, (* Certified complex division at `prec` bits. *)
    conj : ComplexBall.t -> ComplexBall.t                   (* Exact complex conjugation. *)
  }

  (* Prime subring descriptor for an arbitrary `RingCtx.ring_ctx` (`Z` or `Z/mZ`). *)
  type prime_ring = {
    characteristic : IntInf.int,          (* Ring characteristic `0` or `m > 0`. *)
    isZeroChar : bool,                    (* `true` iff the prime subring is `Z`. *)
    intRing : IntInf.int RingCtx.ring_ctx, (* Canonical integer ring context `Z`. *)
    modRing : Zn.ring option              (* `SOME (Z/mZ)` when `characteristic > 0`, else `NONE`. *)
  }

  (* Finite field handle (`FiniteField.field`, refined via `where type`). *)
  type ff

  (* Finite field element (`FiniteField.elt`, refined via `where type`). *)
  eqtype ff_elt

  (* Finite field morphism (`FiniteField.morphism`, refined via `where type`). *)
  type ff_morphism

  (* Residue class ring `Z/nZ` (`Zn.ring`, refined via `where type`). *)
  type zn_ring

  (* Residue class element (`Zn.elem`, refined via `where type`). *)
  eqtype zn_elt

  (* Integer prime-power factorization result (`FactorInt.factorization`). *)
  type factorization = FactorInt.factorization

  (* `Integers ()` returns the Euclidean domain context for `Z`. *)
  val Integers : unit -> IntInf.int RingCtx.euclidean_ctx

  (* `IntegerRing ()` returns the ring context for `Z`. *)
  val IntegerRing : unit -> IntInf.int RingCtx.ring_ctx

  (* `IntegerRingMod n` constructs the residue class ring `Z/nZ` (`n >= 1`). *)
  val IntegerRingMod : IntInf.int -> zn_ring

  (* `ResidueRingContext r` exposes `Z/nZ` as a `RingCtx.ring_ctx`. *)
  val ResidueRingContext : zn_ring -> zn_elt RingCtx.ring_ctx

  (* `ResidueFieldContext r` exposes `Z/pZ` as a `RingCtx.field_ctx` when `p` is prime, else `NONE`. *)
  val ResidueFieldContext : zn_ring -> zn_elt RingCtx.field_ctx option

  (* `Rationals ()` returns the field context for `Q`. *)
  val Rationals : unit -> Rational.t RingCtx.field_ctx

  (* `OrderedRationals ()` returns the ordered field context for `Q`. *)
  val OrderedRationals : unit -> Rational.t RingCtx.ordered_field_ctx

  (* `RealField prec` constructs a certified real-ball field handle at `prec` bits. *)
  val RealField : int -> real_field

  (* `ComplexField prec` constructs a certified complex-ball field handle at `prec` bits. *)
  val ComplexField : int -> complex_field

  (* `FiniteField (p, n)` constructs `F_{p^n}` using Conway polynomials when available. *)
  val FiniteField : IntInf.int * int -> ff

  (* `GF (p, n)` constructs `F_{p^n}` (alias for `FiniteField`). *)
  val GF : IntInf.int * int -> ff

  (* `GFPrime p` constructs the prime field `F_p`. *)
  val GFPrime : IntInf.int -> ff

  (* `GFWithPoly (p, coeffs)` constructs `F_p[t]/(P)` from ascending monic irreducible `coeffs`. *)
  val GFWithPoly : IntInf.int * IntInf.int vector -> ff

  (* `GFWithHook hook (p, n)` constructs `F_{p^n}` consulting Conway lookup `hook`. *)
  val GFWithHook : FiniteField.conway_hook -> IntInf.int * int -> ff

  (* `FieldContext f` exposes finite field `f` as a `RingCtx.field_ctx`. *)
  val FieldContext : ff -> ff_elt RingCtx.field_ctx

  (* `FiniteFieldContext f` exposes finite field `f` as a `RingCtx.finite_field_ctx`. *)
  val FiniteFieldContext : ff -> ff_elt RingCtx.finite_field_ctx

  (* `PrimeRing ctx` returns the prime subring descriptor of `ctx` (`Z` or `Z/mZ`). *)
  val PrimeRing : 'a RingCtx.ring_ctx -> prime_ring

  (* `PrimeField f` returns the prime subfield `F_p` of finite field `f`. *)
  val PrimeField : ff -> ff

  (* `Characteristic ctx` returns the characteristic of ring context `ctx`. *)
  val Characteristic : 'a RingCtx.ring_ctx -> IntInf.int

  (* `IsPrime n` proves unconditionally whether integer `n > 1` is prime. *)
  val IsPrime : IntInf.int -> bool

  (* `IsPrimePower n` returns `SOME (p, k)` if `n = p^k` is a prime power, else `NONE`. *)
  val IsPrimePower : IntInf.int -> (IntInf.int * int) option

  (* `NextPrime n` returns the smallest prime `p >= n`. *)
  val NextPrime : IntInf.int -> IntInf.int

  (* `PreviousPrime n` returns `SOME p` for the largest prime `p <= n`, or `NONE` if `n < 2`. *)
  val PreviousPrime : IntInf.int -> IntInf.int option

  (* `Factorization n` computes the complete prime-power factorization of integer `n`. *)
  val Factorization : IntInf.int -> factorization

  (* `Divisors n` returns all positive divisors of `|n|` in ascending order. *)
  val Divisors : IntInf.int -> IntInf.int vector

  (* `EulerPhi n` computes Euler's totient `phi(|n|)`. *)
  val EulerPhi : IntInf.int -> IntInf.int

  (* `MoebiusMu n` computes the Mobius function `mu(n)` in `{~1, 0, 1}`. *)
  val MoebiusMu : IntInf.int -> int

  (* `KroneckerSymbol (a, b)` computes the Kronecker-Jacobi-Legendre symbol `(a / b)`. *)
  val KroneckerSymbol : IntInf.int * IntInf.int -> int

  (* `GCD (a, b)` computes the non-negative greatest common divisor of `a` and `b`. *)
  val GCD : IntInf.int * IntInf.int -> IntInf.int

  (* `XGCD (a, b)` returns `{g, u, v}` with `u * a + v * b = g = gcd (a, b)`. *)
  val XGCD : IntInf.int * IntInf.int -> {g : IntInf.int, u : IntInf.int, v : IntInf.int}

  (* `LCM (a, b)` computes the non-negative least common multiple of `a` and `b`. *)
  val LCM : IntInf.int * IntInf.int -> IntInf.int

  (* `ExactQuotient (a, b)` returns `a / b` when `b` divides `a` in `Z`, raising `MathError.Error` otherwise.

     Raises: `MathError.Error` with `Domain` if `b` does not divide `a` evenly. *)
  val ExactQuotient : IntInf.int * IntInf.int -> IntInf.int

  (* `ExactQuotientCtx ctx (a, b)` computes exact division `a / b` in Euclidean domain `ctx`, returning `NONE` if inexact. *)
  val ExactQuotientCtx : 'a RingCtx.euclidean_ctx -> 'a * 'a -> 'a option

  (* `DivRem (a, b)` returns Euclidean quotient and remainder `(q, r)` for integers `a, b`. *)
  val DivRem : IntInf.int * IntInf.int -> IntInf.int * IntInf.int

  (* `Modexp (a, e, m)` computes `a^e mod m` in `Z/mZ` (`m >= 1`). *)
  val Modexp : IntInf.int * IntInf.int * IntInf.int -> IntInf.int

  (* `CRT ((a1, m1), (a2, m2))` solves `x = a1 (mod m1)` and `x = a2 (mod m2)`, returning `SOME (x, lcm)` or `NONE`. *)
  val CRT : (IntInf.int * IntInf.int) * (IntInf.int * IntInf.int) -> (IntInf.int * IntInf.int) option

  (* `PrimitiveRoot n` returns the smallest primitive root modulo `n`, or `NONE` if `(Z/nZ)^*` is non-cyclic. *)
  val PrimitiveRoot : IntInf.int -> IntInf.int option

  (* `PrimitiveElement f` returns a multiplicative generator of `f^*`. *)
  val PrimitiveElement : ff -> ff_elt

  (* `ConwayPolynomial (p, n)` returns `SOME coeffs` for the Conway polynomial `C_{p,n}` when tabulated, else `NONE`. *)
  val ConwayPolynomial : IntInf.int * int -> IntInf.int vector option

  (* `ExistsConwayPolynomial (p, n)` returns `true` iff `C_{p,n}` is built-in for `(p, n)`. *)
  val ExistsConwayPolynomial : IntInf.int * int -> bool

  (* `DefiningPolynomial f` returns the ascending monic defining polynomial of `f` over `F_p`. *)
  val DefiningPolynomial : ff -> IntInf.int vector

  (* `Embed (src, dst)` constructs the canonical finite-field embedding `src -> dst`. *)
  val Embed : ff * ff -> ff_morphism

  (* `Frobenius (f, x, k)` computes `x^(p^k)` in finite field `f`. *)
  val Frobenius : ff * ff_elt * int -> ff_elt

  (* `Log (f, x, base)` computes discrete logarithm `e >= 0` with `base^e = x`, or `NONE`. *)
  val Log : ff * ff_elt * ff_elt -> IntInf.int option

  (* `ElementOrder (f, x)` computes the multiplicative order of nonzero `x` in `f^*`. *)
  val ElementOrder : ff * ff_elt -> IntInf.int

  (* `TraceFF (f, x)` computes the absolute trace `Tr_{f/F_p}(x)`. *)
  val TraceFF : ff * ff_elt -> IntInf.int

  (* `NormFF (f, x)` computes the absolute norm `N_{f/F_p}(x)`. *)
  val NormFF : ff * ff_elt -> IntInf.int

  (* `MinimalPolynomialFF (f, x)` computes the monic minimal polynomial of `x` over `F_p`. *)
  val MinimalPolynomialFF : ff * ff_elt -> IntInf.int vector
end

(* Magma V2.30 Dense Matrices compatibility facade (`H27`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H27` (`Matrix`, `IdentityMatrix`, `ZeroMatrix`,
   `Determinant`, `Trace`, `Rank`, `EchelonForm`, `HermiteForm`, `SmithForm`,
   `Kernel`, `Nullspace`, `Solution`, `CharacteristicPolynomial`,
   `MinimalPolynomial`, `Transpose`, `Inverse`). *)
signature MAGMA_MAT =
sig
  (* Generic dense row-major matrix over `'a` (`'a MatCtx.mat`). *)
  type 'a mat = 'a MatCtx.mat

  (* Exact dense integer matrix (`IntMat.t`, refined via `where type`). *)
  eqtype int_mat

  (* Exact dense rational matrix (`RatMat.t`, refined via `where type`). *)
  eqtype rat_mat

  (* Certified real-ball matrix (`BallLinAlg.real_mat`, refined via `where type`). *)
  type real_mat

  (* Certified complex-ball matrix (`BallLinAlg.complex_mat`, refined via `where type`). *)
  type complex_mat

  (* ---- Generic matrices over `RingCtx` / `EuclideanCtx` / `FieldCtx` ---- *)

  (* `Matrix rows` constructs a generic dense matrix from row vectors `rows`. *)
  val Matrix : 'a vector vector -> 'a mat

  (* `IdentityMatrix ctx n` builds the `n`-by-`n` identity matrix over `ctx`. *)
  val IdentityMatrix : 'a RingCtx.ring_ctx -> int -> 'a mat

  (* `ZeroMatrix ctx (r, c)` builds the `r`-by-`c` zero matrix over `ctx`. *)
  val ZeroMatrix : 'a RingCtx.ring_ctx -> int * int -> 'a mat

  (* `Add ctx (a, b)` returns `a + b` over `ctx`. *)
  val Add : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat

  (* `Sub ctx (a, b)` returns `a - b` over `ctx`. *)
  val Sub : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat

  (* `Mul ctx (a, b)` returns `a * b` over `ctx`. *)
  val Mul : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat

  (* `Transpose a` returns `a^T`. *)
  val Transpose : 'a mat -> 'a mat

  (* `DiagonalJoin ctx mats` forms the block-diagonal direct sum of `mats`. *)
  val DiagonalJoin : 'a RingCtx.ring_ctx -> 'a mat list -> 'a mat

  (* `KroneckerProduct ctx (a, b)` computes `a (x) b` over `ctx`. *)
  val KroneckerProduct : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat

  (* `Pfaffian ctx a` computes the exact Pfaffian of skew-symmetric square `a`. *)
  val Pfaffian : 'a RingCtx.ring_ctx -> 'a mat -> 'a

  (* `Trace ctx a` returns the trace of square matrix `a` over `ctx`. *)
  val Trace : 'a RingCtx.ring_ctx -> 'a mat -> 'a

  (* `Determinant ctx a` computes `det(a)` over field `ctx`. *)
  val Determinant : 'a RingCtx.field_ctx -> 'a mat -> 'a

  (* `Rank ctx a` computes `rank(a)` over field `ctx`. *)
  val Rank : 'a RingCtx.field_ctx -> 'a mat -> int

  (* `Inverse ctx a` computes `a^(-1)` over field `ctx`, or `NONE` if singular. *)
  val Inverse : 'a RingCtx.field_ctx -> 'a mat -> 'a mat option

  (* `EchelonForm ctx a` returns RREF `{echelon, transform, pivots, rank}` with `transform * a = echelon`. *)
  val EchelonForm : 'a RingCtx.field_ctx -> 'a mat -> {echelon : 'a mat, transform : 'a mat, pivots : int vector, rank : int}

  (* `HermiteForm ctx a` returns row HNF `{h, t}` (`t * a = h`) over Euclidean domain `ctx`. *)
  val HermiteForm : 'a RingCtx.euclidean_ctx -> 'a mat -> {h : 'a mat, t : 'a mat}

  (* `SmithForm ctx a` returns ascending SNF `{u, v, d}` (`u * a * v = diag(d)`) over Euclidean domain `ctx`. *)
  val SmithForm : 'a RingCtx.euclidean_ctx -> 'a mat -> {u : 'a mat, v : 'a mat, d : 'a vector}

  (* `Kernel ctx a` returns a row basis of the left kernel `{v : v * a = 0}` over field `ctx`. *)
  val Kernel : 'a RingCtx.field_ctx -> 'a mat -> 'a mat

  (* `Nullspace ctx a` returns a row basis of the left nullspace `{v : v * a = 0}` over field `ctx`. *)
  val Nullspace : 'a RingCtx.field_ctx -> 'a mat -> 'a mat

  (* `RowSpace ctx a` returns a row basis of `im(v |-> v * a)` over field `ctx`. *)
  val RowSpace : 'a RingCtx.field_ctx -> 'a mat -> 'a mat

  (* `Solution ctx (a, b)` finds one `X` with `X * a = b` over field `ctx`, or `NONE` if inconsistent. *)
  val Solution : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat option

  (* `CharacteristicPolynomial ctx a` computes `det(x * I - a)` over field `ctx`. *)
  val CharacteristicPolynomial : 'a RingCtx.field_ctx -> 'a mat -> 'a PolyCtx.poly

  (* `MinimalPolynomial ctx a` computes the monic minimal polynomial of `a` over field `ctx`. *)
  val MinimalPolynomial : 'a RingCtx.field_ctx -> 'a mat -> 'a PolyCtx.poly

  (* `FrobeniusForm ctx a` computes the rational canonical form of `a` over field `ctx`. *)
  val FrobeniusForm : 'a RingCtx.field_ctx -> 'a mat -> {form : 'a mat, basis : 'a mat, invariantFactors : 'a PolyCtx.poly list}

  (* `PrimaryRationalForm ctx factorPoly a` computes primary rational canonical form over `ctx`. *)
  val PrimaryRationalForm :
      'a RingCtx.field_ctx
      -> ('a PolyCtx.poly -> ('a PolyCtx.poly * int) list)
      -> 'a mat
      -> {form : 'a mat, basis : 'a mat, elementaryDivisors : ('a PolyCtx.poly * int) list}

  (* `JordanForm ctx factorPoly a` computes Jordan canonical form if `charPoly a` splits over `ctx`, else `NONE`. *)
  val JordanForm :
      'a RingCtx.field_ctx
      -> ('a PolyCtx.poly -> ('a PolyCtx.poly * int) list)
      -> 'a mat
      -> {form : 'a mat, basis : 'a mat, blocks : ('a * int) list} option

  (* `HowellForm (a, d)` computes the row Howell normal form of integer matrix `a` modulo `d`. *)
  val HowellForm : int_mat * IntInf.int -> int_mat

  (* ---- Specialized integer matrices (`IntMat`) ---- *)

  (* `IntMatrix rows` constructs a validated dense integer matrix. *)
  val IntMatrix : IntInf.int vector vector -> int_mat

  (* `IntIdentityMatrix n` returns the `n`-by-`n` integer identity matrix. *)
  val IntIdentityMatrix : int -> int_mat

  (* `IntZeroMatrix (r, c)` returns the `r`-by-`c` integer zero matrix. *)
  val IntZeroMatrix : int * int -> int_mat

  (* `IntDeterminant a` computes exact `det(a)` over `Z`. *)
  val IntDeterminant : int_mat -> IntInf.int

  (* `IntTrace a` computes the trace of square integer matrix `a`. *)
  val IntTrace : int_mat -> IntInf.int

  (* `IntRank a` returns the exact rank of integer matrix `a`. *)
  val IntRank : int_mat -> int

  (* `IntTranspose a` returns `a^T`. *)
  val IntTranspose : int_mat -> int_mat

  (* `IntHermiteForm a` returns `{h, t}` with unimodular `t * a = h` in row HNF. *)
  val IntHermiteForm : int_mat -> {h : int_mat, t : int_mat}

  (* `IntSmithForm a` returns `{u, v, d}` with unimodular `u * a * v = diag(d)` and ascending `d`. *)
  val IntSmithForm : int_mat -> {u : int_mat, v : int_mat, d : IntInf.int vector}

  (* `IntElementaryDivisors a` returns the positive ascending invariant factors of `a`. *)
  val IntElementaryDivisors : int_mat -> IntInf.int list

  (* `IntKernel a` returns an LLL-reduced Z-basis of the left integer kernel of `a`. *)
  val IntKernel : int_mat -> int_mat

  (* `IntCharacteristicPolynomial a` computes `det(x * I - a)` in `Z[x]`. *)
  val IntCharacteristicPolynomial : int_mat -> IntPoly.t

  (* `IntMinimalPolynomial a` computes the monic minimal polynomial of `a` in `Z[x]`. *)
  val IntMinimalPolynomial : int_mat -> IntPoly.t

  (* ---- Specialized rational matrices (`RatMat`) ---- *)

  (* `RatMatrix rows` constructs a validated dense rational matrix. *)
  val RatMatrix : Rational.t vector vector -> rat_mat

  (* `RatIdentityMatrix n` returns the `n`-by-`n` rational identity matrix. *)
  val RatIdentityMatrix : int -> rat_mat

  (* `RatDeterminant a` computes exact `det(a)` in `Q`. *)
  val RatDeterminant : rat_mat -> Rational.t

  (* `RatRank a` returns `rank(a)` over `Q`. *)
  val RatRank : rat_mat -> int

  (* `RatInverse a` computes `a^(-1)` in `Q`, or `NONE` if singular. *)
  val RatInverse : rat_mat -> rat_mat option

  (* `RatEchelonForm a` returns RREF `{echelon, transform, pivots, rank}` over `Q`. *)
  val RatEchelonForm : rat_mat -> {echelon : rat_mat, transform : rat_mat, pivots : int vector, rank : int}

  (* `RatKernel a` returns a row basis of the left kernel of `a` over `Q`. *)
  val RatKernel : rat_mat -> rat_mat

  (* `RatSolution (a, b)` finds one `X` with `X * a = b` over `Q`, or `NONE`. *)
  val RatSolution : rat_mat * rat_mat -> rat_mat option

  (* `RatCharacteristicPolynomial a` computes `det(x * I - a)` in `Q[x]`. *)
  val RatCharacteristicPolynomial : rat_mat -> RatPoly.t

  (* `RatMinimalPolynomial a` computes the monic minimal polynomial of `a` in `Q[x]`. *)
  val RatMinimalPolynomial : rat_mat -> RatPoly.t

  (* `RatFrobeniusForm a` computes Frobenius rational canonical form over `Q`. *)
  val RatFrobeniusForm : rat_mat -> {form : rat_mat, basis : rat_mat, invariantFactors : RatPoly.t list}

  (* `RatJordanForm a` computes rational Jordan form if eigenvalues lie in `Q`, else `NONE`. *)
  val RatJordanForm : rat_mat -> {form : rat_mat, basis : rat_mat, blocks : (Rational.t * int) list} option

  (* ---- Certified real and complex ball matrices (`BallLinAlg`) ---- *)

  (* `RealMatrix rows` constructs a certified real-ball matrix. *)
  val RealMatrix : RealBall.t vector vector -> real_mat

  (* `RealDeterminant prec a` computes a certified enclosure of `det(a)`. *)
  val RealDeterminant : int -> real_mat -> RealBall.t

  (* `RealEigenvaluesSym prec a` computes certified eigenvalue enclosures of symmetric `a`. *)
  val RealEigenvaluesSym : int -> real_mat -> RealBall.t list

  (* `ComplexMatrix rows` constructs a certified complex-ball matrix. *)
  val ComplexMatrix : ComplexBall.t vector vector -> complex_mat

  (* `ComplexDeterminant prec a` computes a certified enclosure of `det(a)`. *)
  val ComplexDeterminant : int -> complex_mat -> ComplexBall.t

  (* `ComplexEigenvalues prec a` computes certified eigenvalue enclosures of square `a`. *)
  val ComplexEigenvalues : int -> complex_mat -> ComplexBall.t list
end

(* Magma V2.30 Sparse Matrices compatibility facade (`H28`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H28` (`SparseMatrix`, `NumberOfNonZeroEntries`,
   `Density`, `Rank`, `EchelonForm`, `HermiteForm`, `SmithForm`, `Solution`,
   `Nullspace`, `RowSpace`, `ModularSolution`). *)
signature MAGMA_SMAT =
sig
  (* Exact sparse CSR matrix (`'a SparseExactCore.csr`, refined via `where type`). *)
  type 'a smat

  (* Resource budget for sparse exact algorithms (`SparseExactCore.budget`). *)
  type budget = SparseExactCore.budget

  (* Sparse Markowitz LU result (`'a SparseExactCore.lu_result`). *)
  type 'a lu_result = 'a SparseExactCore.lu_result

  (* Default sparse exact resource budget (`SparseExactCore.defaultBudget`). *)
  val DefaultBudget : budget

  (* `SparseMatrix ctx spec` builds a canonical CSR matrix from `{rows, cols, entries}` over `ctx`. *)
  val SparseMatrix : 'a RingCtx.ring_ctx -> {rows : int, cols : int, entries : (int * int * 'a) list} -> 'a smat

  (* `FromDense ctx m` converts dense `'a MatCtx.mat` `m` into CSR format. *)
  val FromDense : 'a RingCtx.ring_ctx -> 'a MatCtx.mat -> 'a smat

  (* `FromIntMat m` converts dense `IntMat.t` into sparse integer CSR format. *)
  val FromIntMat : IntMat.t -> IntInf.int smat

  (* `FromRatMat m` converts dense `RatMat.t` into sparse rational CSR format. *)
  val FromRatMat : RatMat.t -> Rational.t smat

  (* `Matrix ctx a` converts sparse CSR matrix `a` back to dense `'a MatCtx.mat`. *)
  val Matrix : 'a RingCtx.ring_ctx -> 'a smat -> 'a MatCtx.mat

  (* `ToIntMat a` converts sparse integer CSR matrix `a` to dense `IntMat.t`. *)
  val ToIntMat : IntInf.int smat -> IntMat.t

  (* `ToRatMat a` converts sparse rational CSR matrix `a` to dense `RatMat.t`. *)
  val ToRatMat : Rational.t smat -> RatMat.t

  (* `NumberOfRows a` returns the row count of `a`. *)
  val NumberOfRows : 'a smat -> int

  (* `NumberOfColumns a` returns the column count of `a`. *)
  val NumberOfColumns : 'a smat -> int

  (* `NumberOfNonZeroEntries a` returns the number of stored nonzero entries in `a`. *)
  val NumberOfNonZeroEntries : 'a smat -> int

  (* `Density a` returns the exact rational fill density `nnz / (rows * cols)`. *)
  val Density : 'a smat -> Rational.t

  (* `Entry ctx (a, i, j)` returns entry `(i, j)` (0-based) of `a`. *)
  val Entry : 'a RingCtx.ring_ctx -> 'a smat * int * int -> 'a

  (* `Triplets a` extracts all stored `(row, col, value)` triplets in row-major order. *)
  val Triplets : 'a smat -> (int * int * 'a) list

  (* `ZeroMatrix ctx (r, c)` constructs an `r`-by-`c` zero CSR matrix. *)
  val ZeroMatrix : 'a RingCtx.ring_ctx -> int * int -> 'a smat

  (* `ScalarMatrix ctx n` constructs the `n`-by-`n` sparse identity matrix. *)
  val ScalarMatrix : 'a RingCtx.ring_ctx -> int -> 'a smat

  (* `DiagonalMatrix ctx ds` constructs a sparse diagonal matrix from `ds`. *)
  val DiagonalMatrix : 'a RingCtx.ring_ctx -> 'a vector -> 'a smat

  (* `Transpose a` returns `a^T` in CSR format. *)
  val Transpose : 'a smat -> 'a smat

  (* `Add ctx (a, b)` returns `a + b`. *)
  val Add : 'a RingCtx.ring_ctx -> 'a smat * 'a smat -> 'a smat

  (* `Sub ctx (a, b)` returns `a - b`. *)
  val Sub : 'a RingCtx.ring_ctx -> 'a smat * 'a smat -> 'a smat

  (* `Scale ctx (c, a)` returns `c * a`. *)
  val Scale : 'a RingCtx.ring_ctx -> 'a * 'a smat -> 'a smat

  (* `Mul ctx (a, b)` computes exact sparse product `a * b`. *)
  val Mul : 'a RingCtx.ring_ctx -> 'a smat * 'a smat -> 'a smat

  (* `DiagonalJoin ctx mats` forms the sparse block-diagonal direct sum of `mats`. *)
  val DiagonalJoin : 'a RingCtx.ring_ctx -> 'a smat list -> 'a smat

  (* `KroneckerProduct ctx (a, b)` computes exact sparse `a (x) b`. *)
  val KroneckerProduct : 'a RingCtx.ring_ctx -> 'a smat * 'a smat -> 'a smat

  (* `VerticalJoin ctx mats` stacks sparse matrices with equal column count vertically. *)
  val VerticalJoin : 'a RingCtx.ring_ctx -> 'a smat list -> 'a smat

  (* `HorizontalJoin ctx mats` concatenates sparse matrices with equal row count horizontally. *)
  val HorizontalJoin : 'a RingCtx.ring_ctx -> 'a smat list -> 'a smat

  (* `Submatrix ctx (a, spec)` extracts the submatrix defined by `spec`. *)
  val Submatrix :
      'a RingCtx.ring_ctx
      -> 'a smat * {rowStart : int, numRows : int, colStart : int, numCols : int}
      -> 'a smat

  (* `Determinant bdg ctx a` computes exact `det(a)` of square sparse `a` over field `ctx`. *)
  val Determinant : budget -> 'a RingCtx.field_ctx -> 'a smat -> 'a

  (* `Rank bdg ctx a` computes the exact rank of `a` over field `ctx`. *)
  val Rank : budget -> 'a RingCtx.field_ctx -> 'a smat -> int

  (* `EchelonForm bdg ctx a` computes sparse RREF `{echelon, pivots, rank}` over field `ctx`. *)
  val EchelonForm : budget -> 'a RingCtx.field_ctx -> 'a smat -> {echelon : 'a smat, pivots : int vector, rank : int}

  (* `RowSpace bdg ctx a` returns a canonical RREF CSR basis of the row space of `a`. *)
  val RowSpace : budget -> 'a RingCtx.field_ctx -> 'a smat -> 'a smat

  (* `Nullspace bdg ctx a` returns a CSR row basis of the left kernel `{v : v * a = 0}` over field `ctx`. *)
  val Nullspace : budget -> 'a RingCtx.field_ctx -> 'a smat -> 'a smat

  (* `NullspaceVectors bdg ctx a` returns basis vectors of the left kernel `{v : v * a = 0}` over field `ctx`. *)
  val NullspaceVectors : budget -> 'a RingCtx.field_ctx -> 'a smat -> 'a vector list

  (* `Solution bdg ctx (a, b)` solves `x * a = b` over field `ctx`, returning `SOME x` or `NONE`. *)
  val Solution : budget -> 'a RingCtx.field_ctx -> 'a smat * 'a vector -> 'a vector option

  (* `SolutionAll bdg ctx (a, b)` returns `{particular, nullBasis}` for `x * a = b`, or `NONE`. *)
  val SolutionAll :
      budget -> 'a RingCtx.field_ctx -> 'a smat * 'a vector
      -> {particular : 'a vector, nullBasis : 'a vector list} option

  (* `SolutionMatrix bdg ctx (a, b)` solves `X * a = b` for sparse right-hand side `b`. *)
  val SolutionMatrix : budget -> 'a RingCtx.field_ctx -> 'a smat * 'a smat -> 'a smat option

  (* `HermiteForm bdg a` computes exact row HNF of sparse integer matrix `a`. *)
  val HermiteForm : budget -> IntInf.int smat -> IntInf.int smat

  (* `SmithForm bdg a` computes ascending positive Smith elementary divisors of sparse integer `a`. *)
  val SmithForm : budget -> IntInf.int smat -> IntInf.int list

  (* `ElementaryDivisors bdg a` returns ascending positive Smith elementary divisors of sparse integer `a`. *)
  val ElementaryDivisors : budget -> IntInf.int smat -> IntInf.int list

  (* `NullspaceInt bdg a` returns a saturated Z-basis (as CSR rows) of `{v in Z^m : v * a = 0}`. *)
  val NullspaceInt : budget -> IntInf.int smat -> IntInf.int smat

  (* `ModularSolution bdg (a, b, m)` solves `x * a = b (mod m)` for sparse integer matrix `a`. *)
  val ModularSolution : budget -> IntInf.int smat * IntInf.int vector * IntInf.int -> IntInf.int vector option
end
