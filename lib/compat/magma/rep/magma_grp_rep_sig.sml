(* Typed Magma V2.30 abstract group representation facade (`H103`: `GrpRep`,
   new in V2.29), wrapping `GRP_REP` over arbitrary `RingCtx.group_ctx` and
   `RingCtx.field_ctx`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H103` (`Group Representations`), `Representation`,
   `Degree`, `Character`, `DirectSum`, `TensorProduct`, `Dual`,
   `ExteriorPower`, `SymmetricPower`, `Restriction`, `Induction`, `Inflation`,
   `IsIrreducible`, `IsEquivalent`, `Decomposition`, `HomomorphismSpace`. *)
signature MAGMA_GRP_REP =
sig
  (* ---- Types ---- *)

  (* Explicit algebra and representation budget matching `NCALG_BUDGET.t`. *)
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

  (* Group representation handle (`GRP_REP.t`, refined via `where type`). *)
  type ('g, 'k) rep

  (* ---- Construction, operations, hom spaces, and decomposition ---- *)

  (* `Representation (gCtx, fCtx, deg, gens, hom)` builds a degree-`deg` representation from `hom : G -> GL_deg(K)`. *)
  val Representation :
      'g RingCtx.group_ctx * 'k RingCtx.field_ctx * int * 'g list * ('g, 'k MatCtx.mat) MathMap.hom
      -> ('g, 'k) rep

  (* `TrivialRepresentation (gCtx, fCtx, gens)` constructs the 1-dimensional trivial representation. *)
  val TrivialRepresentation : 'g RingCtx.group_ctx * 'k RingCtx.field_ctx * 'g list -> ('g, 'k) rep

  (* `PermutationRepresentation (fCtx, deg, gens)` constructs the permutation representation on `K^deg`. *)
  val PermutationRepresentation : 'k RingCtx.field_ctx * int * Perm.t list -> (Perm.t, 'k) rep

  (* `Degree r` returns the representation degree `n`. *)
  val Degree : ('g, 'k) rep -> int

  (* `Evaluate (r, g)` evaluates `rho(g) in GL_n(K)`. *)
  val Evaluate : ('g, 'k) rep * 'g -> 'k MatCtx.mat

  (* `Character r` returns the trace function `g |-> tr(rho(g))`. *)
  val Character : ('g, 'k) rep -> 'g -> 'k

  (* `DirectSum reps` builds the block-diagonal direct sum `(+) reps`. *)
  val DirectSum : ('g, 'k) rep list -> ('g, 'k) rep

  (* `TensorProduct (r1, r2)` builds the Kronecker tensor product `r1 (x) r2`. *)
  val TensorProduct : ('g, 'k) rep * ('g, 'k) rep -> ('g, 'k) rep

  (* `Dual r` builds the contragredient dual representation `(rho(g)^-1)^T`. *)
  val Dual : ('g, 'k) rep -> ('g, 'k) rep

  (* `ExteriorPower bdg (r, k)` constructs `Lambda^k(r)`. *)
  val ExteriorPower : budget -> ('g, 'k) rep * int -> ('g, 'k) rep

  (* `SymmetricPower bdg (r, k)` constructs `Sym^k(r)`. *)
  val SymmetricPower : budget -> ('g, 'k) rep * int -> ('g, 'k) rep

  (* `Restriction (r, subCtx, subGens, embed)` restricts `r` along `embed : H -> G`. *)
  val Restriction : ('g, 'k) rep * 'h RingCtx.group_ctx * 'h list * ('h -> 'g) -> ('h, 'k) rep

  (* `Induction bdg (subRep, grpCtx, args)` induces `subRep` from subgroup coset transversals. *)
  val Induction :
      budget
      -> ('h, 'k) rep * 'g RingCtx.group_ctx
         * {groupGens : 'g list, cosetReps : 'g vector, inSub : 'g -> bool, toSub : 'g -> 'h}
      -> ('g, 'k) rep

  (* `Inflation (quotRep, grpCtx, grpGens, proj)` inflates `quotRep` along `proj : G -> Q`. *)
  val Inflation : ('q, 'k) rep * 'g RingCtx.group_ctx * 'g list * ('g -> 'q) -> ('g, 'k) rep

  (* `HomomorphismSpace bdg (r1, r2)` returns a matrix basis of `Hom_G(r1, r2)`. *)
  val HomomorphismSpace : budget -> ('g, 'k) rep * ('g, 'k) rep -> 'k MatCtx.mat list

  (* `IsIrreducibleFinite bdg ffCtx mode (rng, r)` decides irreducibility over finite field `ffCtx`. *)
  val IsIrreducibleFinite :
      budget -> 'k RingCtx.finite_field_ctx -> MathError.rand_mode
      -> Random.gen * ('g, 'k) rep
      -> bool MathError.verified * Random.gen

  (* `IsEquivalentFinite bdg ffCtx (rng, r1, r2)` returns `(true, SOME P, rng')` iff `r1` and `r2` are equivalent. *)
  val IsEquivalentFinite :
      budget -> 'k RingCtx.finite_field_ctx -> Random.gen * ('g, 'k) rep * ('g, 'k) rep
      -> bool * 'k MatCtx.mat option * Random.gen

  (* `DecompositionFinite bdg ffCtx (rng, r)` returns `(summands, basisMat, rng')` over finite field `ffCtx`. *)
  val DecompositionFinite :
      budget -> 'k RingCtx.finite_field_ctx -> Random.gen * ('g, 'k) rep
      -> ('g, 'k) rep list * 'k MatCtx.mat * Random.gen

  (* `DecompositionMaschke bdg factorPoly r` returns `(summands, basisMat)` for semisimple `r`. *)
  val DecompositionMaschke :
      budget -> ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list)
      -> ('g, 'k) rep -> ('g, 'k) rep list * 'k MatCtx.mat
end
