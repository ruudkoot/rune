(* Free groups (`H78`) with reduced words, cyclically reduced conjugacy,
   Nielsen reduction, and Stallings graph foldings.

   Represents words as packed signed `int vector`s (`+i` = `x_i`, `~i` =
   `x_i^-1`, `1 <= i <= rank`) and decides subgroup membership, index,
   intersection, and free-group automorphisms via Stallings graphs.

   Area: Mathematics

   Equivalents: Magma V2.30 `H78` (`Free Groups`), `FreeGroup`, `IsConjugate`,
   `ExponentSum`, `NielsenReduction`; GAP 4.12.1 `FreeGroup`, `CyclicallyReducedWord`. *)
signature FREE_GROUP =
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

  (* Free group `F_n` of rank `n >= 0` with optional generator display names. *)
  type t

  (* Freely reduced word stored as a canonical signed `int vector` (`+i` = `x_i`, `~i` = `x_i^-1`). *)
  eqtype word

  (* Finitely generated subgroup of `F_n` represented by its canonical Stallings folded graph. *)
  type subgroup

  (* ---- Free group and word construction ---- *)

  (* `make n` constructs the free group `F_n` on `n >= 0` generators `"x1", ..., "xn"`.

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: Magma V2.30 `FreeGroup(n)`. *)
  val make : int -> t

  (* `makeNamed names` constructs a free group with explicit generator names `names`.

     Raises: `MathError.Error` with `Domain` if any name is empty or duplicated. *)
  val makeNamed : string list -> t

  (* `rank g` returns the number of free generators `n`. *)
  val rank : t -> int

  (* `generatorNames g` returns the vector of generator names. *)
  val generatorNames : t -> string vector

  (* `identity g` returns the empty reduced word. *)
  val identity : t -> word

  (* `generator (g, i)` returns the 1-based generator `x_i` (`1 <= i <= rank g`).

     Raises: `MathError.Error` with `Domain` if `i < 1` or `i > rank g`. *)
  val generator : t * int -> word

  (* `generators g` returns `[x_1, ..., x_n]`. *)
  val generators : t -> word list

  (* `fromRaw (g, letters)` validates letters in `[-rank g, rank g] \ {0}` and freely reduces them.

     Raises: `MathError.Error` with `Domain` if any letter is `0` or out of range. *)
  val fromRaw : t * int vector -> word

  (* `toRaw w` extracts the reduced signed `int vector` of `w`. *)
  val toRaw : word -> int vector

  (* `length w` returns the reduced word length of `w`. *)
  val length : word -> int

  (* `isIdentity w` returns `true` iff `w` is the empty word. *)
  val isIdentity : word -> bool

  (* ---- Free group arithmetic, conjugacy, and evaluation ---- *)

  (* `mul (u, v)` returns the freely reduced product `u * v`. *)
  val mul : word * word -> word

  (* `inv w` returns the freely reduced inverse `w^-1`. *)
  val inv : word -> word

  (* `pow (w, k)` returns `w^k` for signed integer `k`. *)
  val pow : word * IntInf.int -> word

  (* `conjugate (u, v)` returns the freely reduced conjugate `v^-1 * u * v`. *)
  val conjugate : word * word -> word

  (* `commutator (u, v)` returns the freely reduced commutator `u^-1 * v^-1 * u * v`. *)
  val commutator : word * word -> word

  (* `cyclicallyReduce w` decomposes `w = conjugator * reduced * conjugator^-1` with `reduced` cyclically reduced. *)
  val cyclicallyReduce : word -> {reduced : word, conjugator : word}

  (* `isConjugate (u, v)` returns `SOME c` with `c^-1 * u * c = v` in `F_n`, or `NONE`.

     Equivalents: Magma V2.30 `IsConjugate` on `GrpFree`. *)
  val isConjugate : word * word -> word option

  (* `exponentSum (w, i)` returns the net exponent sum of 1-based generator `i` in `w`.

     Equivalents: Magma V2.30 `ExponentSum`. *)
  val exponentSum : word * int -> IntInf.int

  (* `toString (g, w)` formats `w` in standard ASCII multiplicative notation (e.g. `"x1 * x2^-1"`). *)
  val toString : t * word -> string

  (* `groupCtx g` exposes `F_n` as a first-class `RingCtx.group_ctx`. *)
  val groupCtx : t -> word RingCtx.group_ctx

  (* `evalIn ctx (w, images)` evaluates `w` at `images` in arbitrary `RingCtx.group_ctx`.

     Raises: `MathError.Error` with `DimensionMismatch` if `images` is too short for `w`. *)
  val evalIn : 'g RingCtx.group_ctx -> word * 'g vector -> 'g

  (* `homFromImages (g, dst, images)` builds the universal free-group homomorphism `F_n -> dst`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length images <> rank g`. *)
  val homFromImages : t * 'g RingCtx.group_ctx * 'g vector -> (word, 'g) MathMap.hom

  (* ---- Nielsen reduction and Stallings graph foldings ---- *)

  (* `nielsenBasis bdg (g, gens)` computes a Nielsen-reduced free basis of `<gens> <= F_n`.

     Raises: `MathError.Error` with `Budget` if reduction exceeds `bdg`. *)
  val nielsenBasis : budget -> t * word list -> word list

  (* `subgroupFromGens bdg (g, gens)` folds the rose of `gens` into a canonical Stallings graph.

     Raises: `MathError.Error` with `Budget` if vertex count exceeds `#maxFsaStates bdg`. *)
  val subgroupFromGens : budget -> t * word list -> subgroup

  (* `subgroupRank h` returns the exact free rank of finitely generated subgroup `h`. *)
  val subgroupRank : subgroup -> int

  (* `subgroupBasis h` extracts a free generating basis of `h` from a spanning tree of its Stallings graph. *)
  val subgroupBasis : subgroup -> word list

  (* `subgroupMember (h, w)` decides exact membership `w in h` by tracing `w` on the Stallings graph. *)
  val subgroupMember : subgroup * word -> bool

  (* `subgroupIndex h` returns `SOME [F_n : h]` when `h` has finite index (all vertices complete), else `NONE`. *)
  val subgroupIndex : subgroup -> IntInf.int option

  (* `subgroupIntersect bdg (h1, h2)` computes `h1 cap h2` via the pullback Stallings graph.

     Raises: `MathError.Error` with `Budget` if product graph exceeds `#maxFsaStates bdg`. *)
  val subgroupIntersect : budget -> subgroup * subgroup -> subgroup

  (* `isFreeAutomorphism bdg (g, images)` decides whether `x_i |-> images[i - 1]` defines an automorphism of `F_n`. *)
  val isFreeAutomorphism : budget -> t * word vector -> bool
end
