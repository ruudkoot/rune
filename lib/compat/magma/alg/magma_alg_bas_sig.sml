(* Typed Magma V2.30 basic algebra facade (`H94`: `AlgBas`), wrapping
   `BASIC_ALG` quivers with relations, projective resolutions, `Ext`, `Tor`,
   cohomology rings, and `A_infinity` maps.

   Area: Mathematics

   Equivalents: Magma V2.30 `H94` (`Basic Algebras`), `BasicAlgebra`,
   `NumberOfProjectives`, `SimpleModule`, `ProjectiveModule`,
   `InjectiveModule`, `ProjectiveCover`, `ProjectiveResolution`,
   `CompactProjectiveResolution`, `CartanMatrix`, `Ext`, `Tor`,
   `CohomologyRing`, `AInfinityRecord`. *)
signature MAGMA_ALG_BAS =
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

  (* Basic algebra handle (`BASIC_ALG.t`, refined via `where type`). *)
  type 'k alg

  (* Right basic-algebra module (`BASIC_ALG.mod_rep`, refined via `where type`). *)
  type 'k mod_rep

  (* Compact projective resolution (`BASIC_ALG.proj_resolution`, refined via `where type`). *)
  type 'k proj_res

  (* Cohomology ring summary (`BASIC_ALG.cohom_ring`, refined via `where type`). *)
  type 'k cohom_ring

  (* Higher `A_infinity` map (`BASIC_ALG.a_infinity_map`, refined via `where type`). *)
  type 'k a_inf_map

  (* Quiver specification matching `BASIC_ALG.quiver`. *)
  type quiver = {
    numVertices : int,
    arrows : {id : int, source : int, target : int, name : string} vector
  }

  (* Quiver path matching `BASIC_ALG.path`. *)
  type path = {
    startVertex : int,
    endVertex : int,
    arrows : int list
  }

  (* ---- Construction, modules, and homological algebra ---- *)

  (* `BasicAlgebra bdg (ctx, q, rels)` builds the Carlson basic algebra `KQ / <rels>`. *)
  val BasicAlgebra : budget -> 'k RingCtx.field_ctx * quiver * (path * 'k) list list -> 'k alg

  (* `BasicAlgebraPGroup bdg (ffCtx, gCtx, gens)` builds the basic algebra `F_q[P]` for finite `p`-group `<gens>`. *)
  val BasicAlgebraPGroup : budget -> 'k RingCtx.finite_field_ctx * 'g RingCtx.group_ctx * 'g list -> 'k alg

  (* `Dimension a` returns `dim_K(a)`. *)
  val Dimension : 'k alg -> int

  (* `NumberOfProjectives a` returns the number of vertices / indecomposable projectives of `a`. *)
  val NumberOfProjectives : 'k alg -> int

  (* `CartanMatrix a` returns the integer Cartan matrix of `a`. *)
  val CartanMatrix : 'k alg -> IntMat.t

  (* `SimpleModule (a, i)` returns simple module `S_i`. *)
  val SimpleModule : 'k alg * int -> 'k mod_rep

  (* `ProjectiveModule (a, i)` returns indecomposable projective module `P_i`. *)
  val ProjectiveModule : 'k alg * int -> 'k mod_rep

  (* `InjectiveModule (a, i)` returns indecomposable injective module `I_i`. *)
  val InjectiveModule : 'k alg * int -> 'k mod_rep

  (* `ProjectiveCover (a, m)` returns `(cover, epimorphism, multiplicities)` for `m`. *)
  val ProjectiveCover : 'k alg * 'k mod_rep -> 'k mod_rep * 'k MatCtx.mat * int vector

  (* `CompactProjectiveResolution bdg (a, m, maxDeg)` builds the minimal projective resolution of `m` up to `maxDeg`. *)
  val CompactProjectiveResolution : budget -> 'k alg * 'k mod_rep * int -> 'k proj_res

  (* `Ext bdg (a, m, n, deg)` returns `(dim, cocycleBasis)` for `Ext^deg_a(m, n)`. *)
  val Ext : budget -> 'k alg * 'k mod_rep * 'k mod_rep * int -> int * 'k MatCtx.mat list

  (* `Tor bdg (a, m, n, deg)` returns `(dim, basis)` for `Tor_deg^a(m, n)`. *)
  val Tor : budget -> 'k alg * 'k mod_rep * 'k mod_rep * int -> int * 'k vector list

  (* `CohomologyRing bdg (a, m, maxDeg)` computes the truncated graded cohomology ring `Ext^*_a(m, m)`. *)
  val CohomologyRing : budget -> 'k alg * 'k mod_rep * int -> 'k cohom_ring

  (* `AInfinityRecord bdg (a, m, maxArity, maxTotalDeg)` computes `A_infinity`-products `m_2..m_{maxArity}`. *)
  val AInfinityRecord : budget -> 'k alg * 'k mod_rep * int * int -> 'k a_inf_map list
end
