(* Universal enveloping algebras `U(g)` (`H110`) with exact Poincare-Birkhoff-Witt
   (PBW) basis multiplication via Chevalley commutation, filtration, Casimir and
   central elements, and finite-dimensional Verma quotients.

   All PBW straightening enforces `#maxPbwDegree` from `LIE_BUDGET.t` to prevent
   unbounded degree growth inside a 16 MiB fixed-heap VM.

   Area: Mathematics

   Equivalents: Magma V2.30 `H110` (`Universal Enveloping Algebras`),
   `UniversalEnvelopingAlgebra`, `IntegralUEA`, `CasimirElement`, `Centre`,
   `HighestWeightModule`; GAP 4.12.1 `UniversalEnvelopingAlgebra`. *)
signature UEA =
sig
  (* ---- Types ---- *)

  (* Explicit Lie-theory resource budget matching `LIE_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxLieDim : int,
    maxRoots : int,
    maxWeylOrder : int,
    maxPbwDegree : int,
    maxWeightDim : int,
    maxKlLength : int,
    maxKmHeight : int
  }

  (* Lie algebra handle (`LIE_ALG.t`, refined via `where type`). *)
  type 'k lie_alg

  (* Canonical PBW monomial `x_{i_1}^{e_1} * ... * x_{i_k}^{e_k}` with strictly ascending 0-based `i_j` and `e_j > 0`. *)
  type pbw_mono = (int * int) list

  (* Universal enveloping algebra `U(g)` over `'k RingCtx.field_ctx`. *)
  type 'k t

  (* Element of `U(g)` stored as a canonical sparse PBW linear combination. *)
  type 'k elt

  (* Finite-dimensional irreducible Verma quotient `L(lambda) = U(g) / I_lambda` with explicit PBW action matrices. *)
  type 'k verma_quotient = {
    highestWeight : 'k vector,
    dim : int,
    basis : pbw_mono vector,
    actionMatrices : 'k MatCtx.mat vector
  }

  (* ---- Construction and inspection ---- *)

  (* `make bdg l` constructs the universal enveloping algebra `U(l)` using the ordered basis of `l`.

     Raises: `MathError.Error` with `Budget` if `dim l` exceeds `#maxLieDim bdg`.

     Equivalents: Magma V2.30 `UniversalEnvelopingAlgebra`. *)
  val make : budget -> 'k lie_alg -> 'k t

  (* `lieAlgebra u` returns the underlying Lie algebra `g` of `u`. *)
  val lieAlgebra : 'k t -> 'k lie_alg

  (* `field u` returns the base `RingCtx.field_ctx` of `u`. *)
  val field : 'k t -> 'k RingCtx.field_ctx

  (* `numGenerators u` returns `dim g`, the number of PBW generators of `u`. *)
  val numGenerators : 'k t -> int

  (* `zero u` returns the zero element `0` of `u`. *)
  val zero : 'k t -> 'k elt

  (* `one u` returns the multiplicative identity `1` of `u`. *)
  val one : 'k t -> 'k elt

  (* `fromScalar (u, c)` embeds base scalar `c` into `u`. *)
  val fromScalar : 'k t * 'k -> 'k elt

  (* `generator (u, i)` returns the `i`-th PBW basis generator `x_i` (`0 <= i < numGenerators u`).

     Raises: `MathError.Error` with `Domain` if `i` is out of bounds. *)
  val generator : 'k t * int -> 'k elt

  (* `fromLieElt (u, v)` embeds Lie algebra element `v` into degree `<= 1` of `u`.

     Raises: `MathError.Error` with `DimensionMismatch` if length of `v` differs from `numGenerators u`. *)
  val fromLieElt : 'k t * 'k vector -> 'k elt

  (* `fromTerms (u, terms)` builds a canonical PBW element from `(coeff, pbw_mono)` terms.

     Raises: `MathError.Error` with `Domain` if any monomial has non-positive exponent or out-of-range index. *)
  val fromTerms : 'k t * ('k * pbw_mono) list -> 'k elt

  (* `toTerms x` extracts canonical sorted nonzero `(coeff, pbw_mono)` pairs of `x`. *)
  val toTerms : 'k elt -> ('k * pbw_mono) list

  (* `isZero (u, x)` tests whether `x = 0` in `u`. *)
  val isZero : 'k t * 'k elt -> bool

  (* `equal (u, x, y)` tests exact PBW equality `x = y` in `u`. *)
  val equal : 'k t * 'k elt * 'k elt -> bool

  (* `filtrationDegree x` returns the PBW filtration degree `max sum e_j` (`~1` for zero). *)
  val filtrationDegree : 'k elt -> int

  (* `toString (u, x)` formats `x` in canonical ASCII PBW monomial notation. *)
  val toString : 'k t * 'k elt -> string

  (* ---- PBW arithmetic, Hopf antipode, Casimir, center, and Verma quotients ---- *)

  (* `add (u, x, y)` computes `x + y` in `u`. *)
  val add : 'k t * 'k elt * 'k elt -> 'k elt

  (* `sub (u, x, y)` computes `x - y` in `u`. *)
  val sub : 'k t * 'k elt * 'k elt -> 'k elt

  (* `neg (u, x)` computes `-x` in `u`. *)
  val neg : 'k t * 'k elt -> 'k elt

  (* `scale (u, c, x)` computes `c * x` in `u`. *)
  val scale : 'k t * 'k * 'k elt -> 'k elt

  (* `mul bdg (u, x, y)` multiplies `x * y` via exact PBW commutation straightening bounded by `#maxPbwDegree bdg`.

     Raises: `MathError.Error` with `Budget` if the resulting filtration degree exceeds `#maxPbwDegree bdg`. *)
  val mul : budget -> 'k t * 'k elt * 'k elt -> 'k elt

  (* `pow bdg (u, x, k)` computes `x^k` (`k >= 0`) in `u` bounded by `#maxPbwDegree bdg`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `k < 0` or degree exceeds budget. *)
  val pow : budget -> 'k t * 'k elt * int -> 'k elt

  (* `commutator bdg (u, x, y)` computes `[x, y] = x * y - y * x` in `u`. *)
  val commutator : budget -> 'k t * 'k elt * 'k elt -> 'k elt

  (* `antipode (u, x)` applies the Hopf algebra antipode `S(x_i) = -x_i`, `S(ab) = S(b)S(a)` in `u`. *)
  val antipode : 'k t * 'k elt -> 'k elt

  (* `casimirElement bdg u` computes the quadratic Casimir element `sum e_i * e^i` for semisimple `g` via dual Killing basis.

     Raises: `MathError.Error` with `Domain` or `Singular` if the Killing form of `g` is degenerate.

     Equivalents: Magma V2.30 `CasimirElement`. *)
  val casimirElement : budget -> 'k t -> 'k elt

  (* `isCentral bdg (u, x)` tests `[x, g_i] = 0` for all Lie generators `g_i` of `u`. *)
  val isCentral : budget -> 'k t * 'k elt -> bool

  (* `centerBasisUpToDegree bdg (u, maxDeg)` computes a basis of central elements in filtration degree `<= maxDeg`.

     Equivalents: Magma V2.30 `Centre`. *)
  val centerBasisUpToDegree : budget -> 'k t * int -> ('k elt list, 'k elt list) MathError.decision

  (* `vermaQuotient bdg (u, highestWeight)` builds the finite-dimensional irreducible quotient of Verma module `M(highestWeight)`.

     Requires `g` to be given in a Chevalley/triangular basis and enforces `#maxWeightDim bdg`. *)
  val vermaQuotient :
      budget -> 'k t * 'k vector -> ('k verma_quotient, int) MathError.decision

  (* `algebraCtx bdg u` exposes `u` as a first-class associative `RingCtx.algebra_ctx` guarded by `bdg`. *)
  val algebraCtx : budget -> 'k t -> ('k, 'k elt) RingCtx.algebra_ctx
end
