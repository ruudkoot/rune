(* Automorphism groups (`H74`) for finite permutation, soluble PC, and abelian
   groups via Cannon-Holt radical lifting.

   Computes `Aut(G)`, inner and outer automorphism groups, faithful permutation
   representations of `Aut(G)` and `Out(G)`, and the holomorph `G :| Aut(G)`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H74` (`Automorphism Groups`), `AutomorphismGroup`,
   `InnerGenerators`, `IsInner`, `OuterOrder`, `PermutationRepresentation`,
   `Holomorph`; GAP 4.12.1 `AutomorphismGroup`, `AutPGrp`. *)
signature AUTO_GROUP =
sig
  (* ---- Types ---- *)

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
  type perm_group

  (* Finite soluble PC group handle (`PC_GROUP.t`, refined via `where type`). *)
  type pc_group

  (* Element type of a finite soluble PC group (`PC_GROUP.elt`, refined via `where type`). *)
  eqtype pc_elt

  (* Single group automorphism on carrier type `'g` (right-action composition `(f * h)(x) = h(f(x))`). *)
  type 'g auto

  (* Immutable automorphism group `Aut(G)` carrying generators, inner generators, and exact order. *)
  type 'g t

  (* ---- Construction ---- *)

  (* `autPermGroup bdg g` computes `Aut(g)` for permutation group `g` via Cannon-Holt radical lifting.

     Equivalents: Magma V2.30 `AutomorphismGroup` on `GrpPerm`. *)
  val autPermGroup : budget -> perm_group -> Perm.t t

  (* `autPcGroup bdg g` computes `Aut(g)` for finite soluble PC group `g` (Eick-Leedham-Green-O'Brien).

     Equivalents: Magma V2.30 `AutomorphismGroup` on `GrpPC`. *)
  val autPcGroup : budget -> pc_group -> pc_elt t

  (* `autAbelianGroup bdg a` computes `Aut(a)` for finite abelian group `a`.

     Raises: `MathError.Error` with `Domain` if `a` is infinite.

     Equivalents: Magma V2.30 `AutomorphismGroup` on `GrpAb`. *)
  val autAbelianGroup : budget -> AbelianGroup.t -> AbelianGroup.elt t

  (* ---- Inspection and automorphism arithmetic ---- *)

  (* `order aut` returns the exact order `|Aut(G)|`. *)
  val order : 'g t -> IntInf.int

  (* `outerOrder aut` returns the exact index `[Aut(G) : Inn(G)] = |Out(G)|`.

     Equivalents: Magma V2.30 `OuterOrder`. *)
  val outerOrder : 'g t -> IntInf.int

  (* `generators aut` returns the generating automorphisms of `aut`. *)
  val generators : 'g t -> 'g auto list

  (* `innerGenerators aut` returns generators of the inner automorphism subgroup `Inn(G)`.

     Equivalents: Magma V2.30 `InnerGenerators`. *)
  val innerGenerators : 'g t -> 'g auto list

  (* `identity aut` returns the identity automorphism in `aut`. *)
  val identity : 'g t -> 'g auto

  (* `apply (f, x)` evaluates automorphism `f` at element `x`. *)
  val apply : 'g auto * 'g -> 'g

  (* `applyInv (f, y)` evaluates `f^-1` at element `y`. *)
  val applyInv : 'g auto * 'g -> 'g

  (* `compose (f, h)` returns the diagrammatic right-action composite `x |-> h (f x)`. *)
  val compose : 'g auto * 'g auto -> 'g auto

  (* `inv f` returns the inverse automorphism `f^-1`. *)
  val inv : 'g auto -> 'g auto

  (* `pow (f, k)` returns `f^k` for signed integer `k`. *)
  val pow : 'g auto * IntInf.int -> 'g auto

  (* `equalAuto (f, h)` tests exact equality of automorphisms `f` and `h` on group generators. *)
  val equalAuto : 'g auto * 'g auto -> bool

  (* `isInner (aut, f)` tests whether `f` is an inner automorphism, returning `SOME g` with `f(x) = g^-1 * x * g` or `NONE`.

     Equivalents: Magma V2.30 `IsInner`. *)
  val isInner : 'g t * 'g auto -> 'g option

  (* `innerAutomorphism (aut, g)` constructs the conjugation automorphism `x |-> g^-1 * x * g`. *)
  val innerAutomorphism : 'g t * 'g -> 'g auto

  (* `toMathIso f` exposes `f` as a first-class `MathMap.iso`. *)
  val toMathIso : 'g auto -> ('g, 'g) MathMap.iso

  (* `groupCtx aut` exposes `aut` as a first-class `RingCtx.group_ctx`. *)
  val groupCtx : 'g t -> 'g auto RingCtx.group_ctx

  (* ---- Permutation representations, outer group, and holomorph ---- *)

  (* `permRep bdg aut` constructs a faithful permutation representation of `Aut(G)`.

     Equivalents: Magma V2.30 `PermutationRepresentation`. *)
  val permRep : budget -> 'g t -> {permGroup : perm_group, iso : ('g auto, Perm.t) MathMap.iso}

  (* `outerGroup bdg aut` constructs a permutation representation of `Out(G) = Aut(G) / Inn(G)`.

     Equivalents: Magma V2.30 `OuterFPGroup`, `PermutationRepresentation`. *)
  val outerGroup : budget -> 'g t -> {permGroup : perm_group, hom : ('g auto, Perm.t) MathMap.hom}

  (* `holomorphPerm bdg g` constructs the holomorph `g :| Aut(g)` as a permutation group with embedding of `g`.

     Equivalents: Magma V2.30 `Holomorph`. *)
  val holomorphPerm : budget -> perm_group -> {holomorph : perm_group, embedding : (Perm.t, Perm.t) MathMap.hom}
end
