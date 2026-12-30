(* Matrix groups over infinite fields (`H68`): congruence homomorphisms,
   finiteness decision, and Polenta solubility/nilpotency algorithms.

   Constructs Minkowski congruence homomorphisms modulo good primes, decides
   finiteness, solubility, nilpotency, and complete reducibility over `Q`, and
   computes polycyclic presentations of soluble rational matrix groups.

   Area: Mathematics

   Equivalents: Magma V2.30 `H68` (`Matrix Groups over Infinite Fields`),
   `CongruenceImage`, `IsFinite`, `IsSoluble`, `IsNilpotent`,
   `IsCompletelyReducible`, `IsUnipotent`, `PolycyclicGroup`; GAP 4.12.1
   `Polenta` (`IsSolvableMatrixGroup`, `PcpGroupByMatGroup`). *)
signature MAT_GROUP_INF =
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

  (* Infinite polycyclic group handle (`GPC_GROUP.t`, refined via `where type`). *)
  type gpc_group

  (* Permutation group handle (`PERM_GROUP.t`, refined via `where type`). *)
  type perm_group

  (* Finitely generated matrix group over an exact field `K` (`Q`, number field, `K(t)`). *)
  type 'a t

  (* Congruence reduction summary modulo an odd prime `p` not dividing generator denominators. *)
  type congruence_hom = {
    prime : IntInf.int,
    imageOrder : IntInf.int,
    isIsomorphism : bool
  }

  (* ---- Construction and inspection ---- *)

  (* `fromGens (ctx, deg, gens)` builds an infinite-field matrix group from invertible matrices `gens`.

     Raises: `MathError.Error` with `Domain` or `Singular` if any matrix is non-square or singular. *)
  val fromGens : 'a RingCtx.field_ctx * int * 'a MatCtx.mat list -> 'a t

  (* `fromRatGens (deg, gens)` builds a rational matrix group in `GL(deg, Q)`.

     Raises: `MathError.Error` with `Domain` or `Singular` if any matrix is invalid or singular. *)
  val fromRatGens : int * RatMat.t list -> Rational.t t

  (* `fieldCtx g` returns the defining `RingCtx.field_ctx`. *)
  val fieldCtx : 'a t -> 'a RingCtx.field_ctx

  (* `degree g` returns the matrix degree `d`. *)
  val degree : 'a t -> int

  (* `generators g` returns the generating matrices of `g`. *)
  val generators : 'a t -> 'a MatCtx.mat list

  (* `isAbelian g` returns `true` iff all generators of `g` commute pairwise. *)
  val isAbelian : 'a t -> bool

  (* `isUnipotent g` returns `true` iff `g` is conjugate to a unitriangular matrix group.

     Equivalents: Magma V2.30 `IsUnipotent`. *)
  val isUnipotent : 'a t -> bool

  (* ---- Congruence homomorphisms, finiteness, and Polenta algorithms ---- *)

  (* `congruenceHomRat bdg g` constructs a Minkowski congruence homomorphism modulo a good odd prime `p`.

     Returns the reduction metadata paired with the modular reduction map `RatMat.t -> IntMat.t`.

     Equivalents: Magma V2.30 `CongruenceImage`. *)
  val congruenceHomRat : budget -> Rational.t t -> congruence_hom * (RatMat.t -> IntMat.t)

  (* `isFiniteRat bdg g` decides whether rational matrix group `g <= GL(d, Q)` is finite within `bdg`.

     Equivalents: Magma V2.30 `IsFinite`. *)
  val isFiniteRat : budget -> Rational.t t -> (bool, int) MathError.decision

  (* `finiteOrderRat bdg g` returns `Decided (SOME |g|)` if finite, `Decided NONE` if infinite, or `Undetermined`. *)
  val finiteOrderRat : budget -> Rational.t t -> (IntInf.int option, int) MathError.decision

  (* `isFinite bdg (g, reduceMod)` decides finiteness over a general exact field using specialization `reduceMod`. *)
  val isFinite : budget -> 'a t * ('a * IntInf.int -> IntInf.int option) -> (bool, int) MathError.decision

  (* `isSolubleRat bdg g` decides solubility of `g <= GL(d, Q)` via the Polenta congruence-kernel algorithm.

     Equivalents: Magma V2.30 `IsSoluble`; GAP `Polenta`. *)
  val isSolubleRat : budget -> Rational.t t -> (bool, string) MathError.decision

  (* `isNilpotentRat bdg g` decides nilpotency of `g <= GL(d, Q)` via Polenta.

     Equivalents: Magma V2.30 `IsNilpotent`. *)
  val isNilpotentRat : budget -> Rational.t t -> (bool, string) MathError.decision

  (* `isCompletelyReducibleRat bdg g` tests complete reducibility of `g <= GL(d, Q)` over `Q`.

     Equivalents: Magma V2.30 `IsCompletelyReducible`. *)
  val isCompletelyReducibleRat : budget -> Rational.t t -> (bool, string) MathError.decision

  (* `toGpcGroupRat bdg g` computes a polycyclic presentation (`GPC_GROUP.t`) of soluble `g <= GL(d, Q)`.

     Returns `Decided NONE` if `g` is proved non-soluble.

     Equivalents: Magma V2.30 `PolycyclicGroup` on `GrpMat`; GAP `PcpGroupByMatGroup`. *)
  val toGpcGroupRat :
      budget -> Rational.t t
      -> ({group : gpc_group, hom : (RatMat.t, IntInf.int vector) MathMap.hom} option, string) MathError.decision

  (* `toPermGroupRat bdg g` constructs a faithful permutation representation for finite `g <= GL(d, Q)`.

     Returns `Decided NONE` if `g` is infinite. *)
  val toPermGroupRat :
      budget -> Rational.t t
      -> ({group : perm_group, iso : (RatMat.t, Perm.t) MathMap.iso} option, string) MathError.decision
end
