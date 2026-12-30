(* William Stein's modular abelian varieties `J_0(N)`, `J_1(N)`, and `A_f`
   backed by `ModSym` homology lattices: isogeny decomposition, Hecke and
   Atkin-Lehner operators, endomorphisms, torsion bounds, component groups,
   modular degree, and L-series.

   Area: Mathematics

   Equivalents: Magma V2.30 H148 `JZero`, `JOne`, `ModularAbelianVariety`,
   `Dimension`, `Level`, `Decomposition`, `HeckeOperator`,
   `AtkinLehnerOperator`, `EndomorphismAlgebra`, `TorsionMultiple`,
   `TorsionLowerBound`, `ComponentGroupOrder`, `TamagawaNumber`,
   `ModularDegree`, `LSeries`. *)
signature MOD_AB_VAR =
sig
  (* ---- Types ---- *)

  (* Modular abelian variety over `Q` (`J_0(N)`, `J_1(N)`, or an optimal quotient `A_f`). *)
  type t

  (* Simple factor and multiplicity `(factor, mult)` in an isogeny decomposition `A ~ prod A_i^{e_i}`. *)
  type isogeny_factor = {
    variety : t,                    (* Simple modular abelian variety factor `A_f`. *)
    multiplicity : int,             (* Isogeny multiplicity `e_i >= 1` (e.g. from oldforms). *)
    newLevel : int                  (* Exact conductor level `M | N` of the attached newform `f`. *)
  }

  (* L-series invariants and analytic `LSeries.spec` attached to a modular abelian variety. *)
  type l_series_data = {
    conductor : IntInf.int,         (* Analytic conductor `N(A) = prod N_i^{m_i * d_i}`. *)
    degree : int,                   (* Motivic L-function degree `2 * dim(A)`. *)
    rootNumber : int option,        (* Global sign in `{~1, 1}` when determined by Atkin-Lehner. *)
    spec : LSeries.spec             (* Analytic Dokchitser `LSeries.spec` for `L(A, s)`. *)
  }

  (* ---- Constructors ---- *)

  (* `jZero level` constructs the modular Jacobian `J_0(level)` backed by `ModSym` homology lattices.

     Raises: `MathError.Error` with `Domain` if `level < 1`.

     Equivalents: Magma V2.30 H148 `JZero`. *)
  val jZero : int -> t

  (* `jOne level` constructs the modular Jacobian `J_1(level)` over `Q` across all even Nebentypus orbits.

     Raises: `MathError.Error` with `Domain` if `level < 1`.

     Equivalents: Magma V2.30 H148 `JOne`. *)
  val jOne : int -> t

  (* `fromNewform (ms, eigSub)` constructs the optimal quotient `A_f` attached to a Hecke-irreducible cuspidal eigenspace `eigSub` of `ms`.

     Requires `ModSym.getWeight ms = 2` and `ModSym.getSign ms = 1`.

     Raises: `MathError.Error` with `Domain` if `ms` does not have weight `2` and sign `+1` or `eigSub` is zero.

     Equivalents: Magma V2.30 H148 `ModularAbelianVariety`. *)
  val fromNewform : ModSym.space * ModSym.subspace -> t

  (* ---- Basic invariants, homology, and operators ---- *)

  (* `dimension a` returns the dimension `g = dim(a)` of modular abelian variety `a`.

     Equivalents: Magma V2.30 H148 `Dimension`. *)
  val dimension : t -> int

  (* `level a` returns the ambient modular level `N` of `a`.

     Equivalents: Magma V2.30 H148 `Level`. *)
  val level : t -> int

  (* `isSimple a` returns `true` iff `a` is simple over `Q` (non-zero and indecomposable up to isogeny).

     Equivalents: Magma V2.30 H148 `IsSimple`. *)
  val isSimple : t -> bool

  (* `integralHomology a` returns a canonical saturated integral basis of `H_1(a, Z)^+` when `a` is a `J_0`-variety.

     Raises: `MathError.Error` with `Unsupported` if `a` has nontrivial Nebentypus (`J_1` non-`J_0` part). *)
  val integralHomology : t -> IntMat.t

  (* `isogenyDecomposition a` splits `a` into simple modular abelian varieties `A_f` with multiplicities.

     Equivalents: Magma V2.30 H148 `Decomposition`. *)
  val isogenyDecomposition : t -> isogeny_factor list

  (* `heckeOperator (a, m)` returns the `dim(a)`-by-`dim(a)` rational matrix of Hecke operator `T_m` (`m >= 1`) on `a`.

     Raises: `MathError.Error` with `Domain` if `m < 1`.

     Equivalents: Magma V2.30 H148 `HeckeOperator`. *)
  val heckeOperator : t * int -> RatMat.t

  (* `atkinLehner (a, q)` returns the Atkin-Lehner involution `W_q` on `a` for exact Hall divisor `q || level a`.

     Raises: `MathError.Error` with `Domain` or `Unsupported` if `q` is not a Hall divisor or `a` is not a `J_0`-variety.

     Equivalents: Magma V2.30 H148 `AtkinLehnerOperator`. *)
  val atkinLehner : t * int -> RatMat.t

  (* `endomorphismAlgebraDim a` returns `dim_Q End_Q^0(a) = sum m_i^2 * dim(A_{f_i})`.

     Equivalents: Magma V2.30 H148 `EndomorphismAlgebra`. *)
  val endomorphismAlgebraDim : t -> int

  (* ---- Torsion, component groups, Tamagawa numbers, modular degree, and L-series ---- *)

  (* `frobeniusCard (a, ell)` computes `#a(F_ell) = det(1 - T_ell + ell * <ell>)` at good prime `ell` not dividing `level a`.

     Raises: `MathError.Error` with `NotPrime` or `Domain` if `ell` is not a good prime for `a`. *)
  val frobeniusCard : t * int -> IntInf.int

  (* `torsionMultiple (a, primeBound)` computes a proven upper multiple of `|a(Q)_tors|` via odd good Frobenius traces up to `primeBound`.

     Raises: `MathError.Error` with `Domain` if `primeBound < 3`.

     Equivalents: Magma V2.30 H148 `TorsionMultiple`. *)
  val torsionMultiple : t * int -> IntInf.int

  (* `cuspidalTorsionOrder a` returns the exact Ogg-Mazur / rational cuspidal torsion lower bound on `|a(Q)_tors|`.

     For `J_0(p)` with prime `p`, returns `numerator((p - 1) / 12)`.

     Equivalents: Magma V2.30 H148 `TorsionLowerBound`. *)
  val cuspidalTorsionOrder : t -> IntInf.int

  (* `componentGroup (a, p)` computes the geometric and `F_p`-rational component groups and Tamagawa number `c_p` at `p || level a`.

     Uses the Mestre-Oesterle / Ribet / Conrad-Stein monodromy pairing on `ModSS`.

     Raises: `MathError.Error` with `NotPrime`, `Domain`, or `Unsupported` if `p` does not exactly divide `level a` or `a` is not a `J_0`-variety.

     Equivalents: Magma V2.30 H148 `ComponentGroupOrder`, `TamagawaNumber`. *)
  val componentGroup : t * IntInf.int -> ModSS.component_group_data

  (* `modularDegree a` computes the exact algebraic modular degree of optimal quotient `a` of `J_0(N)`.

     Computed as the Pfaffian of the unimodular intersection pairing restricted to the saturated integral homology `H_1(a^v, Z)`.

     Raises: `MathError.Error` with `Domain` or `Unsupported` if `a` is zero or not a `J_0`-variety.

     Equivalents: Magma V2.30 H148 `ModularDegree`. *)
  val modularDegree : t -> IntInf.int

  (* `lSeriesData a` builds the analytic conductor, degree, root number, and Dokchitser `LSeries.spec` of `L(a, s)`.

     Equivalents: Magma V2.30 H148 `LSeries`. *)
  val lSeriesData : t -> l_series_data
end
