(* Quotient engines for finitely presented groups (`H80`): abelian, `p`,
   nilpotent, soluble, finite-target, and simple quotients.

   Implements exact abelianization, Havas-Newman `p`-quotient (`pQuotient`),
   Nickel nilpotent quotient (`nilpotentQuotient`), soluble quotients, and
   epimorphism searches (`gQuotients`, `simpleQuotients`).

   Area: Mathematics

   Equivalents: Magma V2.30 `AbelianQuotient`, `pQuotient`,
   `NilpotentQuotient`, `SolubleQuotient`, `SimpleQuotients`, `Homomorphisms`;
   GAP 4.12.1 `AbelianInvariants`, `ANUPQ` (`Pq`), `nq` (`NilpotentQuotient`),
   `GQuotients`. *)
signature FP_QUOTIENTS =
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

  (* Finitely presented group handle (`FP_GROUP.t`, refined via `where type`). *)
  type fp_group

  (* Freely reduced word (`FREE_GROUP.word`, refined via `where type`). *)
  eqtype word

  (* Finite soluble PC group handle (`PC_GROUP.t`, refined via `where type`). *)
  type pc_group

  (* Element type of a finite soluble PC group (`PC_GROUP.elt`, refined via `where type`). *)
  eqtype pc_elt

  (* Polycyclic group handle (`GPC_GROUP.t`, refined via `where type`). *)
  type gpc_group

  (* Element type of a polycyclic group (`GPC_GROUP.elt`, refined via `where type`). *)
  eqtype gpc_elt

  (* Permutation group handle (`PERM_GROUP.t`, refined via `where type`). *)
  type perm_group

  (* Options for Havas-Newman `p`-quotient construction. *)
  type pq_opts = {
    prime : IntInf.int,
    pClass : int,
    exponentBound : IntInf.int option
  }

  (* Result of `pQuotient` giving the largest finite `p`-quotient of bounded exponent-`p` class. *)
  type pq_result = {
    quot : pc_group,
    hom : (word, pc_elt) MathMap.hom,
    pClass : int,
    classRanks : int list
  }

  (* Result of Nickel's `nilpotentQuotient` giving the largest class-`c` nilpotent quotient as a `GPC_GROUP.t`. *)
  type nq_result = {
    quot : gpc_group,
    hom : (word, gpc_elt) MathMap.hom,
    nilpClass : int
  }

  (* Options for bounded soluble quotient search. *)
  type sq_opts = {
    orderBound : IntInf.int option,
    primes : IntInf.int list option
  }

  (* Result of searching for epimorphisms from an FP group onto a finite target permutation group. *)
  type gq_result = {
    target : perm_group,
    hom : (word, Perm.t) MathMap.hom,
    genImages : Perm.t vector
  }

  (* Simple quotient record naming the simple target and epimorphism. *)
  type simple_quot_result = {
    name : string,
    quot : perm_group,
    hom : (word, Perm.t) MathMap.hom
  }

  (* ---- Quotient algorithms ---- *)

  (* `abelianQuotient g` computes `g / [g, g]` via `AbelianGroup.fromRelations` with canonical projection.

     Equivalents: Magma V2.30 `AbelianQuotient`. *)
  val abelianQuotient : fp_group -> {quot : AbelianGroup.t, hom : (word, AbelianGroup.elt) MathMap.hom}

  (* `pQuotient bdg opts g` computes the maximal `p`-quotient of `g` of exponent-`p` class `<= #pClass opts`.

     Raises: `MathError.Error` with `NotPrime` if `#prime opts` is not prime or `Domain` if `#pClass opts < 1`.

     Equivalents: Magma V2.30 `pQuotient`; GAP `ANUPQ`. *)
  val pQuotient : budget -> pq_opts -> fp_group -> pq_result

  (* `nilpotentQuotient bdg {nilpClass} g` computes the largest nilpotent quotient of `g` of class `<= nilpClass`.

     Raises: `MathError.Error` with `Domain` if `nilpClass < 0`.

     Equivalents: Magma V2.30 `NilpotentQuotient`; GAP `nq`. *)
  val nilpotentQuotient : budget -> {nilpClass : int} -> fp_group -> nq_result

  (* `solubleQuotient bdg opts g` computes a finite soluble quotient of `g` within `opts` and `bdg`.

     Equivalents: Magma V2.30 `SolubleQuotient`, `SolvableQuotient`. *)
  val solubleQuotient : budget -> sq_opts -> fp_group -> ({quot : pc_group, hom : (word, pc_elt) MathMap.hom}, string) MathError.decision

  (* `gQuotients bdg (g, target)` finds all epimorphisms `g ->> target` up to `Aut(target)` equivalence.

     Raises: `MathError.Error` with `Budget` if search tree exceeds `#maxBacktrackNodes bdg`.

     Equivalents: Magma V2.30 `Homomorphisms`; GAP `GQuotients`. *)
  val gQuotients : budget -> fp_group * perm_group -> gq_result list

  (* `simpleQuotients bdg {minOrder, maxOrder} g` finds all epimorphisms of `g` onto finite simple groups in order range.

     Raises: `MathError.Error` with `Domain` if `minOrder < 2` or `maxOrder < minOrder`.

     Equivalents: Magma V2.30 `SimpleQuotients`. *)
  val simpleQuotients : budget -> {minOrder : IntInf.int, maxOrder : IntInf.int} -> fp_group -> simple_quot_result list
end
