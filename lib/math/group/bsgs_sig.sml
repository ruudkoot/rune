(* Base and Strong Generating Set (BSGS) engine (`H65`) for finite right-action
   permutation groups on `{1, ..., n}`.

   Provides deterministic Schreier-Sims, randomized Schreier-Sims with shallow
   Schreier trees, exact Sims verification (`simsVerify`), base change,
   sifting, exact transversal lookup, and uniform random element sampling.

   Area: Mathematics

   Equivalents: Magma V2.30 `BSGS`, `RandomSchreier`, `Verify`, `Base`,
   `StrongGenerators`, `BasicOrbitLengths`, `ChangeBase`, `Random`; GAP 4.12.1
   `StabChain`, `StabChainOp`, `BaseOfGroup`, `SiftedPermutation`. *)
signature BSGS =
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

  (* Immutable Base and Strong Generating Set with shallow Schreier trees. *)
  type t

  (* Options for randomized Schreier-Sims construction. *)
  type random_opts = {
    degree : int,
    gens : Perm.t list,
    knownOrderOpt : IntInf.int option,
    baseHint : int list
  }

  (* Result of sifting a permutation through a BSGS stabilizer chain. *)
  type sift_result = {
    remainder : Perm.t,   (* Residual permutation (`isIdentity` iff element lies in the group). *)
    word : Perm.t list    (* Transversal factor list multiplying to `x * remainder^-1`. *)
  }

  (* ---- Construction and verification ---- *)

  (* `trivial n` returns the trivial BSGS on `{1, ..., n}` (`n >= 0`).

     Raises: `MathError.Error` with `Domain` if `n < 0`. *)
  val trivial : int -> t

  (* `schreierSims bdg (n, gens)` builds an unconditionally proved BSGS via deterministic Schreier-Sims.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` on invalid degree or generators.

     Equivalents: Magma V2.30 `BSGS`, `SchreierSims`. *)
  val schreierSims : budget -> int * Perm.t list -> t

  (* `randomSchreierSims bdg mode opts rng` builds a BSGS via randomized Schreier-Sims.

     Under `MathError.LasVegas` (default), runs exact `simsVerify` (or matches `knownOrderOpt`) and
     returns `MathError.Proven`. Under `MathError.MonteCarlo`, returns `MathError.Probable`.

     Equivalents: Magma V2.30 `RandomSchreier`, `Verify`. *)
  val randomSchreierSims :
      budget -> MathError.rand_mode -> random_opts -> Random.gen
      -> t MathError.verified * Random.gen

  (* `simsVerify bdg bsgs` performs exact Sims verification confirming that `bsgs` generates the full group.

     Equivalents: Magma V2.30 `Verify`. *)
  val simsVerify : budget -> t -> bool

  (* ---- Inspection, sifting, and transversals ---- *)

  (* `degree bsgs` returns the permutation degree `n`. *)
  val degree : t -> int

  (* `base bsgs` returns the ordered list of base points `[b_1, ..., b_k]` in `1..n`.

     Equivalents: Magma V2.30 `Base`. *)
  val base : t -> int list

  (* `strongGens bsgs` returns the strong generating set of `bsgs`.

     Equivalents: Magma V2.30 `StrongGenerators`. *)
  val strongGens : t -> Perm.t list

  (* `basicOrbitSizes bsgs` returns the orbit sizes `[|Delta_1|, ..., |Delta_k|]` along the chain.

     Equivalents: Magma V2.30 `BasicOrbitLengths`. *)
  val basicOrbitSizes : t -> int list

  (* `basicOrbit (bsgs, level)` returns the basic orbit at 0-based stabilizer chain index `level`.

     Raises: `MathError.Error` with `Domain` if `level` is out of range.

     Equivalents: Magma V2.30 `BasicOrbit`. *)
  val basicOrbit : t * int -> int list

  (* `order bsgs` returns the exact product of basic orbit sizes. *)
  val order : t -> IntInf.int

  (* `sift (bsgs, p)` sifts `p` through the stabilizer chain of `bsgs`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Perm.degree p <> degree bsgs`. *)
  val sift : t * Perm.t -> sift_result

  (* `member (bsgs, p)` returns `true` iff `p` sifts to the identity in `bsgs`. *)
  val member : t * Perm.t -> bool

  (* `transversal (bsgs, level)` returns all `(point, cosetRep)` pairs at 0-based chain `level`.

     Raises: `MathError.Error` with `Domain` if `level` is out of range. *)
  val transversal : t * int -> (int * Perm.t) list

  (* `cosetRep (bsgs, level, pt)` returns `SOME u` sending base point `level` to `pt`, or `NONE`.

     Raises: `MathError.Error` with `Domain` if `level` is out of range. *)
  val cosetRep : t * int * int -> Perm.t option

  (* ---- Base change, stabilizers, and enumeration ---- *)

  (* `changeBase bdg (bsgs, newBase)` returns an equivalent BSGS starting with prefix `newBase`.

     Raises: `MathError.Error` with `Domain` if `newBase` contains out-of-range or duplicate points.

     Equivalents: Magma V2.30 `ChangeBase`. *)
  val changeBase : budget -> t * int list -> t

  (* `conjugateBase (bsgs, g)` conjugates `bsgs` by `g` (yielding `g^-1 * G * g` on base `base^g`).

     Raises: `MathError.Error` with `DimensionMismatch` if `Perm.degree g <> degree bsgs`. *)
  val conjugateBase : t * Perm.t -> t

  (* `stabilizer bdg (bsgs, pt)` returns a BSGS for the point stabilizer `G_pt`.

     Raises: `MathError.Error` with `Domain` if `pt` is outside `1..degree bsgs`. *)
  val stabilizer : budget -> t * int -> t

  (* `reduceStrongGens bsgs` removes redundant strong generators while preserving the stabilizer chain. *)
  val reduceStrongGens : t -> t

  (* `randomElement (bsgs, rng)` draws an exact uniformly distributed element of `bsgs`.

     Equivalents: Magma V2.30 `Random`. *)
  val randomElement : t * Random.gen -> Perm.t * Random.gen

  (* `elements bdg bsgs` materializes all elements of `bsgs` up to `#maxCosets bdg`.

     Raises: `MathError.Error` with `Budget` if `order bsgs` exceeds `#maxCosets bdg`. *)
  val elements : budget -> t -> Perm.t list
end
