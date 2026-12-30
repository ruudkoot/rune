(* Runtime-context multivariate Groebner and standard bases over arbitrary
   `RingCtx.field_ctx` and `RingCtx.euclidean_ctx` (including Kandri-Rody-Kapur
   strong Groebner bases over `Z` via D-polynomials and S-polynomials).

   Supports global (`Lex`, `GrLex`, `GrevLex`, `Block`, `ProductOrder`,
   `Weighted`), local (`NegLex`, `NegGrevLex`), and general `MatrixOrder`
   monomial orderings, using Gebauer-Moeller + Sugar Buchberger on global
   orders and Mora ecart-ordered standard bases on local/mixed orders, with
   explicit `MathBudget.t` ceilings returning `MathError.decision`.

   Area: Mathematics

   Equivalents: Magma `GroebnerBasis`, `NormalForm`, `EliminationIdeal`;
   Singular `std`, `groebner`, `NF`; SymPy `groebner`. *)
signature GROEBNER_CTX =
sig
  (* ---- Types ---- *)

  (* Monomial exponent tuple shared directly with `MPoly.mono`. *)
  type mono = MPoly.mono

  (* Global, local, product, weighted, and matrix monomial orderings over `n` variables. *)
  datatype mono_order =
      Lex                                     (* Global lexicographic (`x_0 > x_1 > ...`). *)
    | GrLex                                   (* Global graded lexicographic. *)
    | GrevLex                                 (* Global graded reverse lexicographic. *)
    | NegLex                                  (* Local negative lexicographic (`1 > x_0, x_1, ...`). *)
    | NegGrevLex                              (* Local negative graded reverse lexicographic (Singular `ds`). *)
    | Block of int * mono_order * mono_order  (* Elimination block order over first `k` variables. *)
    | ProductOrder of (int * mono_order) list (* Product of block orders `(k_i, ord_i)` summing to `n`. *)
    | Weighted of int vector * mono_order     (* Weight vector with tie-breaking order. *)
    | MatrixOrder of IntInf.int vector vector (* Full-column-rank integer matrix order `M * a` compared lex. *)

  (* Polynomial ring descriptor pairing `MPoly.ring_spec` variables with a monomial order. *)
  type ring = {spec : MPoly.ring_spec, order : mono_order}

  (* Sparse canonical multivariate polynomial sorted descending by `mono_order`. *)
  type 'a poly

  (* Explicit resource ceilings paired with `MathBudget.t`. *)
  type budget = {
    math : MathBudget.t,
    maxSPolys : int,
    maxBasisSize : int,
    maxDegree : int,
    maxTerms : int
  }

  (* Checkable division certificate `dividend = sum_i q_i * g_i + remainder`. *)
  type 'a cofactor_cert = {
    dividend : 'a poly,
    divisors : 'a poly list,
    quotients : 'a poly list,
    remainder : 'a poly
  }

  (* Completed reduced Groebner or standard basis statistics. *)
  type 'a basis_info = {
    basis : 'a poly list,
    sPolysReduced : int,
    dPolysReduced : int,
    pairsSkipped : int
  }

  (* Partial witness returned cleanly when a budget ceiling is reached. *)
  type 'a partial_info = {
    partialBasis : 'a poly list,
    sPolysReduced : int,
    dPolysReduced : int
  }

  (* ---- Budgets and monomial order inspection ---- *)

  (* Default workstation budget. *)
  val defaultBudget : budget

  (* Tight budget proven safe inside a 16 MiB fixed-heap VM. *)
  val strict16MiBBudget : budget

  (* `fromMathBudget mb` derives a `GroebnerCtx.budget` bounded by `mb`. *)
  val fromMathBudget : MathBudget.t -> budget

  (* `isGlobalOrder (n, ord)` returns `true` iff `x_i > 1` for all `0 <= i < n` under `ord`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `ord` is invalid for `n`. *)
  val isGlobalOrder : int * mono_order -> bool

  (* `isLocalOrder (n, ord)` returns `true` iff `x_i < 1` for all `0 <= i < n` under `ord`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `ord` is invalid for `n`. *)
  val isLocalOrder : int * mono_order -> bool

  (* `compareMono (n, ord) (a, b)` compares exponent vectors `a` and `b` under `ord`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` on invalid inputs. *)
  val compareMono : int * mono_order -> mono * mono -> order

  (* ---- Polynomial construction, inspection, and ring arithmetic ---- *)

  (* `ringOf p` returns the ring descriptor of `p`. *)
  val ringOf : 'a poly -> ring

  (* `fromMPoly ctx (r, p)` converts an `MPoly.mpoly` into `poly` ordered under `r`.

     Raises: `MathError.Error` with `RingMismatch` or `Domain` if specs disagree or `r` is invalid. *)
  val fromMPoly : 'a RingCtx.ring_ctx -> ring * 'a MPoly.mpoly -> 'a poly

  (* `toMPoly ctx p` converts `p` back to an `MPoly.mpoly` over `ctx`. *)
  val toMPoly : 'a RingCtx.ring_ctx -> 'a poly -> 'a MPoly.mpoly

  (* `fromTerms ctx (r, terms)` builds a canonical sorted polynomial in `r`.

     Raises: `MathError.Error` with `DimensionMismatch` or `Domain` on invalid monomials or order. *)
  val fromTerms : 'a RingCtx.ring_ctx -> ring * ('a * mono) list -> 'a poly

  (* `toTerms p` extracts descending `(coeff, mono)` pairs. *)
  val toTerms : 'a poly -> ('a * mono) list

  (* `zero r` returns the zero polynomial in `r`. *)
  val zero : ring -> 'a poly

  (* `one ctx r` returns the multiplicative identity polynomial in `r`. *)
  val one : 'a RingCtx.ring_ctx -> ring -> 'a poly

  (* `isZero p` returns `true` iff `p` has no nonzero terms. *)
  val isZero : 'a poly -> bool

  (* `leadTerm p` returns `SOME (lc, lm)` for nonzero `p`, or `NONE` for zero. *)
  val leadTerm : 'a poly -> ('a * mono) option

  (* `leadCoeff ctx p` returns the leading coefficient (`#zero ctx` for zero). *)
  val leadCoeff : 'a RingCtx.ring_ctx -> 'a poly -> 'a

  (* `leadMono p` returns `SOME lm` for nonzero `p`, or `NONE` for zero. *)
  val leadMono : 'a poly -> mono option

  (* `equal ctx (a, b)` tests equality of `a` and `b` in the same ring. *)
  val equal : 'a RingCtx.ring_ctx -> 'a poly * 'a poly -> bool

  (* `add ctx (a, b)` returns `a + b`.

     Raises: `MathError.Error` with `RingMismatch` if rings differ. *)
  val add : 'a RingCtx.ring_ctx -> 'a poly * 'a poly -> 'a poly

  (* `sub ctx (a, b)` returns `a - b`.

     Raises: `MathError.Error` with `RingMismatch` if rings differ. *)
  val sub : 'a RingCtx.ring_ctx -> 'a poly * 'a poly -> 'a poly

  (* `neg ctx a` returns `-a`. *)
  val neg : 'a RingCtx.ring_ctx -> 'a poly -> 'a poly

  (* `scale ctx (c, a)` returns `c * a`. *)
  val scale : 'a RingCtx.ring_ctx -> 'a * 'a poly -> 'a poly

  (* `mul ctx (a, b)` returns `a * b`.

     Raises: `MathError.Error` with `RingMismatch` if rings differ. *)
  val mul : 'a RingCtx.ring_ctx -> 'a poly * 'a poly -> 'a poly

  (* `toString ctx p` formats `p` in canonical ASCII notation. *)
  val toString : 'a RingCtx.ring_ctx -> 'a poly -> string

  (* ---- Field Groebner and standard bases ---- *)

  (* `divModField fctx (f, gs)` performs certified global multivariate division over `fctx`.

     Raises: `MathError.Error` with `RingMismatch` or `Domain` if rings differ or order is non-global. *)
  val divModField : 'a RingCtx.field_ctx -> 'a poly * 'a poly list -> 'a cofactor_cert

  (* `normalFormField fctx (f, gs)` computes normal form over `fctx` (exact division for global orders, Mora ecart normal form for local/mixed orders).

     Raises: `MathError.Error` with `RingMismatch` if rings differ. *)
  val normalFormField : 'a RingCtx.field_ctx -> 'a poly * 'a poly list -> 'a poly

  (* `verifyCofactor ctx cert` independently checks `dividend = sum_i q_i * g_i + remainder`. *)
  val verifyCofactor : 'a RingCtx.ring_ctx -> 'a cofactor_cert -> bool

  (* `groebnerField bdg fctx (r, gens)` computes a reduced Groebner basis (global orders) or Mora standard basis (local/mixed orders) over `fctx`.

     Raises: `MathError.Error` with `RingMismatch` or `Domain` on invalid inputs.

     Equivalents: Magma `GroebnerBasis`; Singular `std`, `groebner`. *)
  val groebnerField :
      budget -> 'a RingCtx.field_ctx -> ring * 'a poly list
      -> ('a basis_info, 'a partial_info) MathError.decision

  (* `isMemberField fctx (gb, f)` tests ideal membership `f in <gb>` over `fctx`. *)
  val isMemberField : 'a RingCtx.field_ctx -> 'a poly list * 'a poly -> bool

  (* `eliminateField bdg fctx (r, gens, elimCount)` computes the elimination ideal `<gens> intersect K[x_elimCount, ..., x_{n-1}]`.

     Raises: `MathError.Error` with `RingMismatch` or `Domain` on invalid inputs.

     Equivalents: Magma `EliminationIdeal`; Singular `eliminate`. *)
  val eliminateField :
      budget -> 'a RingCtx.field_ctx -> ring * 'a poly list * int
      -> ('a basis_info, 'a partial_info) MathError.decision

  (* ---- Euclidean-domain strong Groebner bases (D-polynomials / Kandri-Rody-Kapur) ---- *)

  (* `divModEuclidean ectx (f, gs)` performs strong Euclidean multivariate division over `ectx`.

     Raises: `MathError.Error` with `RingMismatch` or `Domain` if rings differ or order is non-global. *)
  val divModEuclidean : 'a RingCtx.euclidean_ctx -> 'a poly * 'a poly list -> 'a cofactor_cert

  (* `normalFormEuclidean ectx (f, gs)` computes strong Euclidean normal form over `ectx`.

     Raises: `MathError.Error` with `RingMismatch` or `Domain` if rings differ or order is non-global. *)
  val normalFormEuclidean : 'a RingCtx.euclidean_ctx -> 'a poly * 'a poly list -> 'a poly

  (* `groebnerEuclidean bdg ectx (r, gens)` computes a minimal strong Groebner basis over Euclidean domain `ectx` (such as `Z`) via Kandri-Rody-Kapur D- and S-polynomials.

     Raises: `MathError.Error` with `RingMismatch` or `Domain` if inputs are invalid or order is non-global.

     Equivalents: Magma `GroebnerBasis` over `Z`; Singular `std` over `integer`. *)
  val groebnerEuclidean :
      budget -> 'a RingCtx.euclidean_ctx -> ring * 'a poly list
      -> ('a basis_info, 'a partial_info) MathError.decision

  (* `isMemberEuclidean ectx (gb, f)` tests ideal membership `f in <gb>` given strong Groebner basis `gb` over `ectx`. *)
  val isMemberEuclidean : 'a RingCtx.euclidean_ctx -> 'a poly list * 'a poly -> bool

  (* `verifyStrongBasisEuclidean ectx gb` certifies Kandri-Rody-Kapur's criterion: every S-polynomial and D-polynomial of `gb` strongly reduces to zero. *)
  val verifyStrongBasisEuclidean : 'a RingCtx.euclidean_ctx -> 'a poly list -> bool
end
