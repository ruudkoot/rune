(* Typed Magma V2.30 algebra-with-involution facade (`H96`: `*`-algebras),
   wrapping `INV_ALG` Brooksbank-Wilson adjoint algebras, Taft decompositions,
   simple `*`-classification, and isometry groups.

   Area: Mathematics

   Equivalents: Magma V2.30 `H96` (`Algebras with Involution`), `StarAlgebra`,
   `AdjointAlgebra`, `Star`, `TaftDecomposition`, `RecogniseStarAlgebra`,
   `IsometryGroup`, `PseudoIsometryGroup`. *)
signature MAGMA_ALG_INV =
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

  (* Algebra with involution (`INV_ALG.t`, refined via `where type`). *)
  type 'k alg

  (* Element of a `*`-algebra (`INV_ALG.elt`, refined via `where type`). *)
  type 'k elt

  (* Taft `*`-invariant decomposition (`INV_ALG.taft_decomp`, refined via `where type`). *)
  type 'k taft_decomp

  (* Simple `*`-algebra type classification matching `INV_ALG.star_simple_type`. *)
  datatype star_type =
      SymplecticStar    (* Symplectic simple `*`-algebra. *)
    | OrthogonalStar    (* Orthogonal simple `*`-algebra. *)
    | UnitaryStar       (* Unitary simple `*`-algebra. *)
    | ExchangeStar      (* Exchange simple `*`-algebra `S (+) S^op`. *)

  (* ---- Construction, involution, Taft decomposition, and isometry groups ---- *)

  (* `StarAlgebra bdg (ctx, deg, gens, starFn)` spins a unital matrix `*`-algebra in `M_deg(K)`. *)
  val StarAlgebra :
      budget -> 'k RingCtx.field_ctx * int * 'k MatCtx.mat list * ('k MatCtx.mat -> 'k MatCtx.mat) -> 'k alg

  (* `AdjointAlgebra bdg (ctx, forms)` constructs the Brooksbank-Wilson adjoint `*`-algebra of `forms`. *)
  val AdjointAlgebra : budget -> 'k RingCtx.field_ctx * 'k MatCtx.mat list -> 'k alg

  (* `Dimension a` returns `dim_K(a)`. *)
  val Dimension : 'k alg -> int

  (* `Star (a, x)` applies the involution `x |-> x*`. *)
  val Star : 'k alg * 'k elt -> 'k elt

  (* `SymmetricSpace a` returns `{x in a : x* = x}`. *)
  val SymmetricSpace : 'k alg -> 'k VecSpace.t

  (* `SkewSymmetricSpace a` returns `{x in a : x* = -x}`. *)
  val SkewSymmetricSpace : 'k alg -> 'k VecSpace.t

  (* `TaftDecomposition bdg factorPoly a` computes a `*`-invariant Taft-Wedderburn decomposition of `a`. *)
  val TaftDecomposition : budget -> ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list) -> 'k alg -> 'k taft_decomp

  (* `RecogniseStarAlgebra bdg ffCtx (rng, a)` computes the Taft decomposition and simple `*`-types over `ffCtx`. *)
  val RecogniseStarAlgebra :
      budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k alg -> 'k taft_decomp * Random.gen

  (* `SimpleStarType bdg ffCtx (rng, a)` classifies simple `*`-algebra `a` over `ffCtx`. *)
  val SimpleStarType :
      budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k alg -> star_type * Random.gen

  (* `IsometryGroup bdg ffCtx (rng, forms)` returns generators of the common isometry group of `forms`. *)
  val IsometryGroup :
      budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k MatCtx.mat list -> 'k MatCtx.mat list * Random.gen

  (* `PseudoIsometryGroup bdg ffCtx (rng, forms)` returns generators of the pseudo-isometry group of `forms`. *)
  val PseudoIsometryGroup :
      budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k MatCtx.mat list -> 'k MatCtx.mat list * Random.gen
end
