(* Finitely presented associative algebras (`H91`): free associative algebras
   `K<x_1, ..., x_n>`, Bergman non-commutative Groebner bases, PBW/G-algebras,
   and exterior algebras `Lambda(V)`.

   Non-commutative Groebner basis completion is strictly degree- and overlap-
   bounded under `NCALG_BUDGET.t`, returning explicit `MathError.decision`
   values with partial bases on budget exhaustion, plus graded Hilbert series
   and finite-dimensional quotient extraction to multiplication tables.

   Area: Mathematics

   Equivalents: Magma V2.30 `H91` (`Finitely Presented Algebras`),
   `FreeAlgebra`, `quo`, `GroebnerBasis`, `NormalForm`, `HilbertSeries`,
   `PBWAlgebra`, `ExteriorAlgebra`, `Dimension`; Singular `Letterplace`,
   `Plural`. *)
signature FP_ALG =
sig
  (* ---- Types ---- *)

  (* Explicit algebra resource budget matching `NCALG_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxAlgDim : int,
    maxGbDegree : int,
    maxGbPolys : int,
    maxGbOverlaps : int,
    maxResolutionDeg : int,
    maxCliffordDim : int,
    maxGroupOrder : int
  }

  (* Non-commutative monomial word over 0-based generator indices (`#[]` denotes `1`). *)
  type word = int vector

  (* Admissible monomial order on non-commutative words. *)
  datatype nc_order =
      DegLex                    (* Degree-lexicographic order (shortlex). *)
    | DegRevLex                 (* Degree reverse-lexicographic order. *)
    | Lex                       (* Pure lexicographic order (not well-founded without degree bound). *)
    | WeightedDegLex of int vector (* Positive weight vector followed by lexicographic tie-break. *)

  (* Free associative algebra `K<x_0, ..., x_{n-1}>` over `'k RingCtx.field_ctx`. *)
  type 'k free_alg

  (* Canonical sparse non-commutative polynomial in `'k free_alg` sorted descending by `nc_order`. *)
  type 'k nc_poly

  (* Quotient algebra `K<x_0, ..., x_{n-1}> / <R>` carrying its immutable Groebner basis. *)
  type 'k fp_alg

  (* Complete Bergman non-commutative Groebner basis output. *)
  type 'k gb_result = {
    basis : 'k nc_poly list,      (* Canonical monic Groebner basis polynomials. *)
    maxDegreeReached : int,       (* Highest total word degree encountered during completion. *)
    overlapsProcessed : int,      (* Total Bergman overlap ambiguities reduced. *)
    isReduced : bool              (* `true` iff the returned basis is fully interreduced. *)
  }

  (* Partial witness returned inside `MathError.Undetermined` when a Bergman budget ceiling is hit. *)
  type 'k gb_partial = {
    partialBasis : 'k nc_poly list,
    degreeReached : int,
    overlapsProcessed : int
  }

  (* Specification of a PBW / G-algebra with relations `x_j * x_i = q_{ij} * x_i * x_j + tail_{ij}` for `j > i`. *)
  type 'k pbw_spec = {
    vars : string vector,
    order : nc_order,
    qScalars : 'k MatCtx.mat,          (* Nonzero commutation scalars `q_{ji}` for `j > i`. *)
    tails : 'k nc_poly vector vector   (* Lower-order tail polynomials `d_{ji}` strictly below `x_i * x_j`. *)
  }

  (* Validated Poincare-Birkhoff-Witt (PBW / G-algebra) ring over `'k RingCtx.field_ctx`. *)
  type 'k pbw_alg

  (* Exterior (Grassmann) algebra `Lambda(K^n)` of dimension `2^n`. *)
  type 'k exterior_alg

  (* Graded Hilbert series summary up to a requested truncation degree. *)
  type hilbert_series = {
    dims : int vector,                                 (* Dimensions `[dim A_0, dim A_1, ..., dim A_d]`. *)
    rationalOpt : (IntPoly.t * IntPoly.t) option,      (* Exact rational generating function `P(t) / Q(t)` when finite-state. *)
    isFiniteDim : bool                                 (* `true` iff the Ufnarovskii word-graph is acyclic. *)
  }

  (* Extracted finite-dimensional quotient algebra ready for `STRUCT_CONST_ALG` or `ASSOC_ALG_EXT`. *)
  type 'k finite_quotient = {
    dim : int,
    monomialBasis : word vector,
    mulTables : 'k MatCtx.mat vector,
    oneCoords : 'k vector,
    toCoords : 'k nc_poly -> 'k vector,
    fromCoords : 'k vector -> 'k nc_poly
  }

  (* ---- Free associative algebra and polynomial arithmetic ---- *)

  (* `freeAlgebra (ctx, vars, order)` constructs `K<vars>` over field `ctx` with monomial order `order`.

     Raises: `MathError.Error` with `Domain` if weighted order has wrong length or non-positive weight.

     Equivalents: Magma V2.30 `FreeAlgebra`. *)
  val freeAlgebra : 'k RingCtx.field_ctx * string vector * nc_order -> 'k free_alg

  (* `freeField fa` returns the base `RingCtx.field_ctx`. *)
  val freeField : 'k free_alg -> 'k RingCtx.field_ctx

  (* `freeNumVars fa` returns the number of free generators `n`. *)
  val freeNumVars : 'k free_alg -> int

  (* `freeVarNames fa` returns the generator names vector. *)
  val freeVarNames : 'k free_alg -> string vector

  (* `freeOrder fa` returns the active `nc_order`. *)
  val freeOrder : 'k free_alg -> nc_order

  (* `zero fa` returns the zero polynomial in `fa`. *)
  val zero : 'k free_alg -> 'k nc_poly

  (* `one fa` returns the unit polynomial `1` in `fa`. *)
  val one : 'k free_alg -> 'k nc_poly

  (* `var (fa, i)` returns generator `x_i` (`0 <= i < freeNumVars fa`).

     Raises: `MathError.Error` with `Domain` if `i` is out of range. *)
  val var : 'k free_alg * int -> 'k nc_poly

  (* `const (fa, c)` embeds scalar `c` into `fa`. *)
  val const : 'k free_alg * 'k -> 'k nc_poly

  (* `fromTerms (fa, terms)` constructs a canonical polynomial summing duplicate words and dropping zeros.

     Raises: `MathError.Error` with `Domain` if any generator index in any word is out of range. *)
  val fromTerms : 'k free_alg * (word * 'k) list -> 'k nc_poly

  (* `toTerms p` returns canonical `(word, coeff)` pairs in strictly descending monomial order. *)
  val toTerms : 'k nc_poly -> (word * 'k) list

  (* `isZero p` returns `true` iff `p` has no nonzero terms. *)
  val isZero : 'k nc_poly -> bool

  (* `degree p` returns the maximum word length occurring in `p` (`~1` for zero). *)
  val degree : 'k nc_poly -> int

  (* `leadingTermOpt p` returns `SOME (word, coeff)` for nonzero `p`, else `NONE`. *)
  val leadingTermOpt : 'k nc_poly -> (word * 'k) option

  (* `monic (fa, p)` scales nonzero `p` to have leading coefficient `1`. *)
  val monic : 'k free_alg * 'k nc_poly -> 'k nc_poly

  (* `add (fa, p, q)` computes `p + q`. *)
  val add : 'k free_alg * 'k nc_poly * 'k nc_poly -> 'k nc_poly

  (* `sub (fa, p, q)` computes `p - q`. *)
  val sub : 'k free_alg * 'k nc_poly * 'k nc_poly -> 'k nc_poly

  (* `neg (fa, p)` computes `-p`. *)
  val neg : 'k free_alg * 'k nc_poly -> 'k nc_poly

  (* `scale (fa, c, p)` computes `c * p`. *)
  val scale : 'k free_alg * 'k * 'k nc_poly -> 'k nc_poly

  (* `mul (fa, p, q)` computes the non-commutative product `p * q`. *)
  val mul : 'k free_alg * 'k nc_poly * 'k nc_poly -> 'k nc_poly

  (* `pow (fa, p, k)` computes `p^k` for `k >= 0`.

     Raises: `MathError.Error` with `Domain` if `k < 0`. *)
  val pow : 'k free_alg * 'k nc_poly * int -> 'k nc_poly

  (* `commutator (fa, p, q)` computes `p * q - q * p`. *)
  val commutator : 'k free_alg * 'k nc_poly * 'k nc_poly -> 'k nc_poly

  (* `evalMatrix (fa, mats, p)` evaluates `p` substituting square matrices `mats[i]` for `x_i`.

     Raises: `MathError.Error` with `DimensionMismatch` if `mats` has wrong length or shapes. *)
  val evalMatrix : 'k free_alg * 'k MatCtx.mat vector * 'k nc_poly -> 'k MatCtx.mat

  (* `toString (fa, p)` formats `p` in readable ASCII notation. *)
  val toString : 'k free_alg * 'k nc_poly -> string

  (* ---- Bergman non-commutative Groebner bases and FP quotients ---- *)

  (* `normalForm (fa, basis, p)` reduces `p` modulo two-sided ideal generators `basis` to canonical remainder.

     Equivalents: Magma V2.30 `NormalForm`. *)
  val normalForm : 'k free_alg * 'k nc_poly list * 'k nc_poly -> 'k nc_poly

  (* `interreduce (fa, gens)` computes an interreduced monic basis from `gens`. *)
  val interreduce : 'k free_alg * 'k nc_poly list -> 'k nc_poly list

  (* `isGroebnerBasis (fa, basis)` checks whether all overlap ambiguities among `basis` reduce to zero. *)
  val isGroebnerBasis : 'k free_alg * 'k nc_poly list -> bool

  (* `groebnerBasis bdg (fa, gens)` runs Bergman's non-commutative Buchberger completion under `bdg`.

     Returns `MathError.Decided` when complete, or `MathError.Undetermined` with partial basis when a degree,
     polynomial-count, or overlap ceiling of `bdg` is reached.

     Equivalents: Magma V2.30 `GroebnerBasis`; Singular `Letterplace`. *)
  val groebnerBasis : budget -> 'k free_alg * 'k nc_poly list -> ('k gb_result, 'k gb_partial) MathError.decision

  (* `groebnerBasisToDegree bdg (fa, gens, degBound)` computes the truncated non-commutative Groebner basis up to total degree `degBound`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `degBound < 0` or exceeds `#maxGbDegree bdg`. *)
  val groebnerBasisToDegree : budget -> 'k free_alg * 'k nc_poly list * int -> 'k gb_result

  (* `fpAlgebra bdg (fa, rels)` builds the quotient `fa / <rels>` by completing its Groebner basis within `bdg`.

     Equivalents: Magma V2.30 `quo` on `AlgFr`. *)
  val fpAlgebra : budget -> 'k free_alg * 'k nc_poly list -> ('k fp_alg, 'k gb_partial) MathError.decision

  (* `fpAlgebraFromBasis (fa, gb)` constructs a quotient handle directly from an already computed Groebner basis `gb`. *)
  val fpAlgebraFromBasis : 'k free_alg * 'k nc_poly list -> 'k fp_alg

  (* `fpFreeAlg alg` returns the ambient free algebra of `alg`. *)
  val fpFreeAlg : 'k fp_alg -> 'k free_alg

  (* `fpBasis alg` returns the Groebner basis of the defining ideal of `alg`. *)
  val fpBasis : 'k fp_alg -> 'k nc_poly list

  (* `fpReduce (alg, p)` reduces `p` to its canonical normal form in `alg`. *)
  val fpReduce : 'k fp_alg * 'k nc_poly -> 'k nc_poly

  (* `fpEqual (alg, p, q)` tests whether `p` and `q` represent the same element of `alg`. *)
  val fpEqual : 'k fp_alg * 'k nc_poly * 'k nc_poly -> bool

  (* `fpMul (alg, p, q)` multiplies `p` and `q` and reduces modulo the Groebner basis of `alg`. *)
  val fpMul : 'k fp_alg * 'k nc_poly * 'k nc_poly -> 'k nc_poly

  (* `isFiniteDimensional alg` decides whether `alg` has finite `K`-dimension via the Ufnarovskii graph.

     Equivalents: Magma V2.30 `IsFiniteDimensional`. *)
  val isFiniteDimensional : 'k fp_alg -> bool

  (* `hilbertSeries bdg (alg, maxDeg)` computes graded dimensions up to `maxDeg` and the rational Hilbert series.

     Equivalents: Magma V2.30 `HilbertSeries`. *)
  val hilbertSeries : budget -> 'k fp_alg * int -> hilbert_series

  (* `monomialBasis bdg alg` enumerates all normal words spanning finite-dimensional `alg`, or `NONE` if infinite-dimensional.

     Raises: `MathError.Error` with `Budget` if the dimension exceeds `#maxAlgDim bdg`. *)
  val monomialBasis : budget -> 'k fp_alg -> word vector option

  (* `toFiniteQuotient bdg alg` extracts multiplication tables and coordinate maps for finite-dimensional `alg`, or `NONE` if infinite-dimensional.

     Raises: `MathError.Error` with `Budget` if dimension exceeds `#maxAlgDim bdg`. *)
  val toFiniteQuotient : budget -> 'k fp_alg -> 'k finite_quotient option

  (* ---- PBW / G-algebras and exterior algebras ---- *)

  (* `pbwAlgebra (ctx, spec)` validates the Levandovskyy-Schoenemann non-degeneracy conditions and constructs a PBW G-algebra.

     Raises: `MathError.Error` with `Domain` if any `q_{ji} = 0`, any tail violates ordering, or Jacobi overlap fails.

     Equivalents: Magma V2.30 `PBWAlgebra`; Singular `Plural`. *)
  val pbwAlgebra : 'k RingCtx.field_ctx * 'k pbw_spec -> 'k pbw_alg

  (* `weylAlgebra (ctx, n)` constructs the `n`-th Weyl algebra `A_n(K)` generated by `x_1..x_n, d_1..d_n` with `[d_i, x_i] = 1`.

     Raises: `MathError.Error` with `Domain` if `n < 1`. *)
  val weylAlgebra : 'k RingCtx.field_ctx * int -> 'k pbw_alg

  (* `pbwFreeAlg alg` returns the underlying ordered free algebra of `alg`. *)
  val pbwFreeAlg : 'k pbw_alg -> 'k free_alg

  (* `pbwNormalize (alg, p)` rewrites arbitrary `p` into canonical ordered PBW monomial form. *)
  val pbwNormalize : 'k pbw_alg * 'k nc_poly -> 'k nc_poly

  (* `pbwMul (alg, p, q)` computes the PBW product of `p` and `q` in canonical ordered form. *)
  val pbwMul : 'k pbw_alg * 'k nc_poly * 'k nc_poly -> 'k nc_poly

  (* `pbwLeftGroebnerBasis bdg (alg, gens)` computes a left Groebner basis in PBW algebra `alg` under `bdg`. *)
  val pbwLeftGroebnerBasis : budget -> 'k pbw_alg * 'k nc_poly list -> ('k gb_result, 'k gb_partial) MathError.decision

  (* `exteriorAlgebra bdg (ctx, n)` constructs the exterior algebra `Lambda(K^n)` of dimension `2^n`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `n < 0` or `n > #maxCliffordDim bdg`.

     Equivalents: Magma V2.30 `ExteriorAlgebra`. *)
  val exteriorAlgebra : budget -> 'k RingCtx.field_ctx * int -> 'k exterior_alg

  (* `exteriorRank ea` returns the number of degree-1 generators `n`. *)
  val exteriorRank : 'k exterior_alg -> int

  (* `exteriorDim ea` returns `2^n`. *)
  val exteriorDim : 'k exterior_alg -> int

  (* `exteriorWedge (ea, x, y)` computes the wedge product `x /\ y` of bitmask coordinate vectors in `Lambda(K^n)`. *)
  val exteriorWedge : 'k exterior_alg * 'k vector * 'k vector -> 'k vector

  (* `exteriorGradePart (ea, x, k)` projects `x` onto its homogeneous degree-`k` component `Lambda^k(K^n)`. *)
  val exteriorGradePart : 'k exterior_alg * 'k vector * int -> 'k vector

  (* `exteriorToMulTables ea` returns the `2^n` right-multiplication matrices of `ea`. *)
  val exteriorToMulTables : 'k exterior_alg -> 'k MatCtx.mat vector
end
