(* Almost simple groups (`H72`): simple group naming, standard generators, and
   classical maximal subgroup constructors.

   Identifies finite simple groups by order, element orders, and composition
   factors, provides outer automorphism and Schur multiplier invariants, and
   constructs low-dimension classical maximal subgroups.

   Area: Mathematics

   Equivalents: Magma V2.30 `H72` (`Almost Simple Groups`),
   `SimpleGroupName`, `NameSimple`, `ClassicalMaximals`, `StandardGenerators`,
   `IsAlmostSimple`, `Socle`; GAP 4.12.1 `IsomorphismTypeInfoFiniteSimpleGroup`. *)
signature ALMOST_SIMPLE =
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

  (* Finite simple group of Lie type family tag. *)
  datatype lie_family =
      FamA       (* `A_n(q) = PSL(n+1, q)` *)
    | FamB       (* `B_n(q) = Omega(2n+1, q)` *)
    | FamC       (* `C_n(q) = PSp(2n, q)` *)
    | FamD       (* `D_n(q) = POmega^+(2n, q)` *)
    | Fam2A      (* `2A_n(q) = PSU(n+1, q)` *)
    | Fam2B      (* Suzuki `2B_2(2^(2k+1))` *)
    | Fam2D      (* `2D_n(q) = POmega^-(2n, q)` *)
    | Fam2E6     (* Twisted `2E_6(q)` *)
    | Fam2F4     (* Ree `2F_4(2^(2k+1))` and Tits group *)
    | Fam2G2     (* Ree `2G_2(3^(2k+1))` *)
    | Fam3D4     (* Triality `3D_4(q)` *)
    | FamE6      (* Exceptional `E_6(q)` *)
    | FamE7      (* Exceptional `E_7(q)` *)
    | FamE8      (* Exceptional `E_8(q)` *)
    | FamF4      (* Exceptional `F_4(q)` *)
    | FamG2      (* Exceptional `G_2(q)` *)

  (* Classification tag of a finite simple group. *)
  datatype simple_name =
      CyclicPrime of IntInf.int                                           (* Cyclic group `C_p` of prime order `p`. *)
    | Alternating of int                                                  (* Alternating group `A_n` (`n >= 5`). *)
    | LieSimple of {family : lie_family, rank : int, fieldOrder : IntInf.int} (* Simple group of Lie type. *)
    | Sporadic of string                                                  (* One of the 26 sporadic simple groups or Tits `2F_4(2)'`. *)
    | UnknownSimple of IntInf.int                                         (* Unclassified simple group of given exact order. *)

  (* ---- Naming, orders, and identification ---- *)

  (* `formatName s` formats `s` in canonical Atlas/Magma notation (e.g. `"A5"`, `"PSL(2, 7)"`, `"M11"`). *)
  val formatName : simple_name -> string

  (* `simpleGroupOrder s` returns the exact order of finite simple group `s`. *)
  val simpleGroupOrder : simple_name -> IntInf.int

  (* `identifySimpleByOrder n` returns all known finite simple groups of exact order `n`.

     Equivalents: Magma V2.30 `SimpleGroupName` (order lookup). *)
  val identifySimpleByOrder : IntInf.int -> simple_name list

  (* `identifySimplePerm bdg g` identifies the exact simple group isomorphism type of simple `g`.

     Raises: `MathError.Error` with `Domain` if `g` is not simple.

     Equivalents: Magma V2.30 `NameSimple`, `SimpleGroupName`. *)
  val identifySimplePerm : budget -> perm_group -> simple_name

  (* `isAlmostSimple bdg g` returns `true` iff `g` is almost simple (`S <= g <= Aut(S)` for non-abelian simple `S`).

     Equivalents: Magma V2.30 `IsAlmostSimple`. *)
  val isAlmostSimple : budget -> perm_group -> bool

  (* `socleSimpleName bdg g` identifies the non-abelian simple socle of almost-simple `g`, or returns `NONE`. *)
  val socleSimpleName : budget -> perm_group -> simple_name option

  (* ---- Standard generators, invariants, and classical maximals ---- *)

  (* `standardGenerators bdg s` constructs a permutation rep with Atlas standard generators for small simple `s`, or `NONE`.

     Equivalents: Magma V2.30 `StandardGenerators`. *)
  val standardGenerators : budget -> simple_name -> {permGroup : perm_group, stdGens : Perm.t list} option

  (* `outerAutOrder s` returns `|Out(s)|` for finite simple group `s`. *)
  val outerAutOrder : simple_name -> IntInf.int

  (* `schurMultiplierInvariants s` returns the ascending abelian invariants of the Schur multiplier `M(s)`. *)
  val schurMultiplierInvariants : simple_name -> IntInf.int list

  (* `classicalMaximals bdg ctx spec` returns generator lists for conjugacy class reps of maximal subgroups of classical groups.

     Supports low-dimension families `"L"` (`SL`), `"S"` (`Sp`), `"U"` (`SU`), `"O+"`, `"O-"`, `"O"`.

     Raises: `MathError.Error` with `Unsupported` or `Domain` for unsupported dimensions or invalid families.

     Equivalents: Magma V2.30 `ClassicalMaximals`. *)
  val classicalMaximals :
      budget -> 'a RingCtx.finite_field_ctx -> {family : string, degree : int}
      -> 'a MatCtx.mat list list
end
