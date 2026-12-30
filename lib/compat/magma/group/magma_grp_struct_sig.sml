(* Magma V2.30 typed compatibility facades for almost simple groups (`H72`),
   automorphism groups (`H74`), and group cohomology and extensions (`H75`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H72`, `H74`, `H75`. *)

(* Magma V2.30 almost simple group compatibility facade (`H72`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H72` (`Almost Simple Groups`),
   `SimpleGroupName`, `NameSimple`, `IsAlmostSimple`, `StandardGenerators`,
   `ClassicalMaximals`. *)
signature MAGMA_GRP_ASIM =
sig
  (* Explicit group-theory resource budget matching `GROUP_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  (* Permutation group handle (`PERM_GROUP.t`, refined via `where type`). *)
  type perm_grp

  (* Simple group classification tag (`ALMOST_SIMPLE.simple_name`, refined via `where type`). *)
  type simple_name

  (* `SimpleGroupName bdg g` identifies simple permutation group `g` and returns `(name, formatted)`. *)
  val SimpleGroupName : budget -> perm_grp -> simple_name * string

  (* `SimpleGroupsOfOrder n` lists all finite simple groups of exact order `n`. *)
  val SimpleGroupsOfOrder : IntInf.int -> simple_name list

  (* `IsAlmostSimple bdg g` returns `true` iff `g` is almost simple. *)
  val IsAlmostSimple : budget -> perm_grp -> bool

  (* `StandardGenerators bdg s` constructs Atlas standard generators for small simple `s`, or `NONE`. *)
  val StandardGenerators : budget -> simple_name -> (perm_grp * Perm.t list) option

  (* `ClassicalMaximals bdg ctx (family, deg)` returns generator lists for maximal subgroups of classical groups. *)
  val ClassicalMaximals : budget -> 'a RingCtx.finite_field_ctx -> string * int -> 'a MatCtx.mat list list
end

(* Magma V2.30 automorphism group compatibility facade (`H74`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H74` (`Automorphism Groups`), `AutomorphismGroup`,
   `InnerGenerators`, `IsInner`, `OuterOrder`, `PermutationRepresentation`,
   `Holomorph`. *)
signature MAGMA_GRP_AUTO =
sig
  (* Explicit group-theory resource budget matching `GROUP_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  (* Permutation group handle (`PERM_GROUP.t`, refined via `where type`). *)
  type perm_grp

  (* Finite soluble PC group handle (`PC_GROUP.t`, refined via `where type`). *)
  type pc_grp

  (* PC group element (`PC_GROUP.elt`, refined via `where type`). *)
  eqtype pc_elt

  (* Automorphism group (`AUTO_GROUP.t`, refined via `where type`). *)
  type 'g aut_grp

  (* Individual automorphism (`AUTO_GROUP.auto`, refined via `where type`). *)
  type 'g aut_elt

  (* `AutomorphismGroupPerm bdg g` computes `Aut(g)` for permutation group `g`. *)
  val AutomorphismGroupPerm : budget -> perm_grp -> Perm.t aut_grp

  (* `AutomorphismGroupPC bdg g` computes `Aut(g)` for finite soluble PC group `g`. *)
  val AutomorphismGroupPC : budget -> pc_grp -> pc_elt aut_grp

  (* `AutomorphismGroupAb bdg a` computes `Aut(a)` for finite abelian group `a`. *)
  val AutomorphismGroupAb : budget -> AbelianGroup.t -> AbelianGroup.elt aut_grp

  (* `Order aut` returns `|Aut(G)|`. *)
  val Order : 'g aut_grp -> IntInf.int

  (* `OuterOrder aut` returns `|Out(G)|`. *)
  val OuterOrder : 'g aut_grp -> IntInf.int

  (* `Generators aut` returns generating automorphisms of `aut`. *)
  val Generators : 'g aut_grp -> 'g aut_elt list

  (* `InnerGenerators aut` returns generators of `Inn(G)`. *)
  val InnerGenerators : 'g aut_grp -> 'g aut_elt list

  (* `IsInner (aut, f)` returns `(true, SOME g)` iff `f` is conjugation by `g`, else `(false, NONE)`. *)
  val IsInner : 'g aut_grp * 'g aut_elt -> bool * 'g option

  (* `PermutationRepresentation bdg aut` returns `(iso, permGroup)` for `Aut(G)`. *)
  val PermutationRepresentation : budget -> 'g aut_grp -> ('g aut_elt, Perm.t) MathMap.iso * perm_grp

  (* `Holomorph bdg g` returns `(holomorph, embedding)` for `g :| Aut(g)`. *)
  val Holomorph : budget -> perm_grp -> perm_grp * (Perm.t, Perm.t) MathMap.hom
end

(* Magma V2.30 group cohomology and extension compatibility facade (`H75`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H75` (`Cohomology and Extensions`),
   `CohomologyModule`, `CohomologyGroup`, `CohomologyDimension`, `Extension`,
   `SplitExtension`, `Extensions`, `DistinctExtensions`, `Inflation`,
   `Restriction`, `Corestriction`. *)
signature MAGMA_GRP_COH =
sig
  (* Explicit group-theory resource budget matching `GROUP_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  (* Permutation group handle (`PERM_GROUP.t`, refined via `where type`). *)
  type perm_grp

  (* Finite soluble PC group handle (`PC_GROUP.t`, refined via `where type`). *)
  type pc_grp

  (* Finitely presented group handle (`FP_GROUP.t`, refined via `where type`). *)
  type fp_grp

  (* Holt cohomology module (`GROUP_COHOM.cohom_mod`, refined via `where type`). *)
  type 'r cohom_mod

  (* `CohomologyModulePermFF ctx (g, dim, mats)` builds an `F_q` cohomology module for `g`. *)
  val CohomologyModulePermFF : 'a RingCtx.finite_field_ctx -> perm_grp * int * 'a MatCtx.mat list -> 'a cohom_mod

  (* `CohomologyModulePermInt (g, dim, mats)` builds a `Z` cohomology module for `g`. *)
  val CohomologyModulePermInt : perm_grp * int * IntMat.t list -> IntInf.int cohom_mod

  (* `CohomologyModulePermMod (g, dim, m, mats)` builds a `Z/mZ` cohomology module for `g`. *)
  val CohomologyModulePermMod : perm_grp * int * IntInf.int * IntMat.t list -> IntInf.int cohom_mod

  (* `CohomologyModulePcFF ctx (g, dim, mats)` builds an `F_q` cohomology module for PC group `g`. *)
  val CohomologyModulePcFF : 'a RingCtx.finite_field_ctx -> pc_grp * int * 'a MatCtx.mat list -> 'a cohom_mod

  (* `CohomologyDimension bdg ctx (cm, deg)` returns `dim_{F_q} H^deg(G, M)` (`deg in {0, 1, 2}`).

     Raises: `MathError.Error` with `Domain` if `deg` is not `0`, `1`, or `2`. *)
  val CohomologyDimension : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod * int -> int

  (* `CohomologyGroupFF bdg ctx (cm, deg)` returns `{dim, basis}` of `H^deg(G, M)` over `ctx`. *)
  val CohomologyGroupFF : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod * int -> {dim : int, basis : 'a vector list}

  (* `CohomologyGroupInt bdg (cm, deg)` returns `H^deg(G, M)` over `Z` or `Z/mZ` as `AbelianGroup.t`. *)
  val CohomologyGroupInt : budget -> IntInf.int cohom_mod * int -> AbelianGroup.t * IntInf.int vector list

  (* `SplitExtension bdg ctx cm` builds the split extension `M :| G`. *)
  val SplitExtension : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod -> fp_grp

  (* `Extension bdg ctx (cm, cocycle)` builds the extension defined by 2-cocycle `cocycle`. *)
  val Extension : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod * 'a vector -> fp_grp

  (* `Extensions bdg ctx cm` enumerates extensions for all classes of `H^2(G, M)`. *)
  val Extensions : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod -> fp_grp list

  (* `DistinctExtensions bdg ctx cm` enumerates isomorphism-distinct extensions under `Aut(G) x Aut(M)`. *)
  val DistinctExtensions : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod -> fp_grp list

  (* `Inflation bdg ctx (quotMod, fullMod, deg)` returns the inflation matrix in degree `deg`. *)
  val Inflation : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod * 'a cohom_mod * int -> 'a MatCtx.mat

  (* `Restriction bdg ctx (fullMod, subMod, deg)` returns the restriction matrix in degree `deg`. *)
  val Restriction : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod * 'a cohom_mod * int -> 'a MatCtx.mat

  (* `Corestriction bdg ctx (subMod, fullMod, deg)` returns the corestriction matrix in degree `deg`. *)
  val Corestriction : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod * 'a cohom_mod * int -> 'a MatCtx.mat
end
