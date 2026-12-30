(* Typed Magma V2.30 group algebra facade (`H93`: `AlgGrp`), wrapping
   `GROUP_ALG` over arbitrary `RingCtx.ring_ctx` and `RingCtx.group_ctx`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H93` (`Group Algebras`), `GroupAlgebra`,
   `Augmentation`, `AugmentationIdeal`, `Involution`, `Trace`, `Support`,
   `Centre`, `CentralIdempotents`, `IsSemisimple`. *)
signature MAGMA_ALG_GRP =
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

  (* Group algebra handle (`GROUP_ALG.t`, refined via `where type`). *)
  type ('r, 'g) alg

  (* Group algebra element (`GROUP_ALG.elt`, refined via `where type`). *)
  type ('r, 'g) elt

  (* ---- Construction and operations ---- *)

  (* `GroupAlgebraVector bdg (rCtx, gCtx, elems)` builds dense vector-representation `R[G]`. *)
  val GroupAlgebraVector : budget -> 'r RingCtx.ring_ctx * 'g RingCtx.group_ctx * 'g vector -> ('r, 'g) alg

  (* `GroupAlgebraTerms (rCtx, gCtx)` builds sparse term-representation `R[G]` for arbitrary groups. *)
  val GroupAlgebraTerms : 'r RingCtx.ring_ctx * 'g RingCtx.group_ctx -> ('r, 'g) alg

  (* `GroupAlgebraPerm bdg (rCtx, gens)` builds dense `R[G]` for finite permutation group `<gens>`. *)
  val GroupAlgebraPerm : budget -> 'r RingCtx.ring_ctx * Perm.t list -> ('r, Perm.t) alg

  (* `FromTerms (a, terms)` constructs `sum c_i * g_i` in `a`. *)
  val FromTerms : ('r, 'g) alg * ('g * 'r) list -> ('r, 'g) elt

  (* `Terms (a, x)` returns nonzero `(g, c_g)` terms of `x`. *)
  val Terms : ('r, 'g) alg * ('r, 'g) elt -> ('g * 'r) list

  (* `Support (a, x)` returns the support group elements of `x`. *)
  val Support : ('r, 'g) alg * ('r, 'g) elt -> 'g list

  (* `Mul (a, x, y)` multiplies `x` and `y` in `R[G]`. *)
  val Mul : ('r, 'g) alg * ('r, 'g) elt * ('r, 'g) elt -> ('r, 'g) elt

  (* `Augmentation (a, x)` computes the augmentation `sum c_g` of `x`. *)
  val Augmentation : ('r, 'g) alg * ('r, 'g) elt -> 'r

  (* `AugmentationIdeal a` returns a basis `{g - 1}` of the augmentation ideal of finite `a`. *)
  val AugmentationIdeal : ('r, 'g) alg -> ('r, 'g) elt list

  (* `Involution (a, x)` applies the anti-involution `sum c_g * g |-> sum c_g * g^-1`. *)
  val Involution : ('r, 'g) alg * ('r, 'g) elt -> ('r, 'g) elt

  (* `Trace (a, x)` returns the identity coefficient `c_1` of `x`. *)
  val Trace : ('r, 'g) alg * ('r, 'g) elt -> 'r

  (* `CentreBasis a` returns the conjugacy class sums spanning `Z(R[G])`. *)
  val CentreBasis : ('r, 'g) alg -> ('r, 'g) elt vector

  (* `IsSemisimple fCtx a` checks Maschke's criterion over `fCtx`. *)
  val IsSemisimple : 'k RingCtx.field_ctx -> ('k, 'g) alg -> bool

  (* `CentralIdempotents bdg fCtx factorPoly a` computes central primitive idempotents of semisimple `K[G]`. *)
  val CentralIdempotents :
      budget -> 'k RingCtx.field_ctx -> ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list)
      -> ('k, 'g) alg -> ('k, 'g) elt list
end
