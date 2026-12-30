(* Infinite and finite polycyclic groups (`H81`) given by consistent polycyclic
   presentations with arbitrary finite or infinite cyclic relative orders.

   Implements from-the-left / Deep Thought collection over `IntInf.int`
   exponents, subgroup membership, index, normalizer, centralizer, Hirsch
   number, Fitting and torsion subgroups, and nilpotent quotients.

   Area: Mathematics

   Equivalents: Magma V2.30 `H81` (`Polycyclic Groups`), `PolycyclicGroup`,
   `HirschNumber`, `IsConsistent`, `FittingSubgroup`, `TorsionSubgroup`,
   `NilpotentQuotient`; GAP 4.12.1 `polycyclic` (`PcpGroup`). *)
signature GPC_GROUP =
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

  (* Finite soluble PC group handle (`PC_GROUP.t`, refined via `where type`). *)
  type pc_group

  (* Generator power `(genIndex, exponent)` with arbitrary signed `IntInf.int` exponent. *)
  type gen_power = int * IntInf.int

  (* Uncollected polycyclic syllable word. *)
  type word = gen_power list

  (* Polycyclic presentation with optional finite relative orders (`NONE` denotes infinite cyclic). *)
  type presentation = {
    relOrders : IntInf.int option vector,
    powers : (int * word) list,
    conjugates : (int * int * word) list,
    invConjugates : (int * int * word) list
  }

  (* Immutable polycyclic group handle with validated collector and polycyclic generating sequence. *)
  type t

  (* Canonical collected element stored as an `IntInf.int vector` of generator exponents. *)
  eqtype elt

  (* ---- Construction, consistency, and conversions ---- *)

  (* `fromPresentation bdg pres` builds and validates a polycyclic group from `pres`.

     Raises: `MathError.Error` with `Domain` if `pres` is invalid or inconsistent.

     Equivalents: Magma V2.30 `PolycyclicGroup` (`GrpGPC`). *)
  val fromPresentation : budget -> presentation -> t

  (* `isConsistent bdg g` runs full polycyclic consistency checks on `g`.

     Equivalents: Magma V2.30 `IsConsistent`. *)
  val isConsistent : budget -> t -> bool

  (* `fromPcGroup p` embeds a finite `PC_GROUP.t` into a polycyclic group. *)
  val fromPcGroup : pc_group -> t

  (* `toPcGroupOpt g` converts finite `g` to `SOME pcGroup`, or returns `NONE` if `g` is infinite. *)
  val toPcGroupOpt : t -> pc_group option

  (* `fromAbelianGroup a` builds a polycyclic presentation of finitely generated `AbelianGroup.t`. *)
  val fromAbelianGroup : AbelianGroup.t -> t

  (* ---- Inspection and element arithmetic ---- *)

  (* `numGenerators g` returns the number of polycyclic generators. *)
  val numGenerators : t -> int

  (* `relOrders g` returns `[m_0, ..., m_{n-1}]` (`SOME m` for finite cyclic, `NONE` for infinite). *)
  val relOrders : t -> IntInf.int option vector

  (* `hirschNumber g` returns the number of infinite cyclic factors in a polycyclic series of `g`.

     Equivalents: Magma V2.30 `HirschNumber`. *)
  val hirschNumber : t -> int

  (* `isFinite g` returns `true` iff `hirschNumber g = 0`. *)
  val isFinite : t -> bool

  (* `orderOpt g` returns `SOME |g|` if finite, or `NONE` if infinite. *)
  val orderOpt : t -> IntInf.int option

  (* `identity g` returns the identity element of `g`. *)
  val identity : t -> elt

  (* `generators g` returns the polycyclic generators of `g`. *)
  val generators : t -> elt list

  (* `exponents x` returns the canonical `IntInf.int vector` of exponents of `x`. *)
  val exponents : elt -> IntInf.int vector

  (* `fromExponents (g, v)` constructs the canonical element from exponent vector `v`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` on invalid exponents. *)
  val fromExponents : t * IntInf.int vector -> elt

  (* `mul bdg (g, a, b)` collects `a * b` in `g`. *)
  val mul : budget -> t * elt * elt -> elt

  (* `inv bdg (g, a)` computes `a^-1` in `g`. *)
  val inv : budget -> t * elt -> elt

  (* `pow bdg (g, a, k)` computes `a^k` in `g`. *)
  val pow : budget -> t * elt * IntInf.int -> elt

  (* `conjugate bdg (g, x, y)` computes `y^-1 * x * y` in `g`. *)
  val conjugate : budget -> t * elt * elt -> elt

  (* `commutator bdg (g, x, y)` computes `x^-1 * y^-1 * x * y` in `g`. *)
  val commutator : budget -> t * elt * elt -> elt

  (* `elemOrderOpt bdg (g, x)` returns `SOME ord` if `x` has finite order, or `NONE` if infinite. *)
  val elemOrderOpt : budget -> t * elt -> IntInf.int option

  (* `groupCtx bdg g` exposes `g` as a `RingCtx.group_ctx` bounded by `bdg`. *)
  val groupCtx : budget -> t -> elt RingCtx.group_ctx

  (* ---- Subgroups, quotients, series, Fitting, torsion, and homomorphisms ---- *)

  (* `subgroup bdg (g, gens)` computes an induced polycyclic generating sequence for `<gens> <= g`. *)
  val subgroup : budget -> t * elt list -> t

  (* `member bdg (g, x)` tests membership of `x` in `g` by polycyclic sifting. *)
  val member : budget -> t * elt -> bool

  (* `indexOpt bdg (g, h)` returns `SOME [g : h]` if finite index, or `NONE` if infinite index. *)
  val indexOpt : budget -> t * t -> IntInf.int option

  (* `isNormal bdg (n, g)` tests whether subgroup `n` is normal in `g`. *)
  val isNormal : budget -> t * t -> bool

  (* `quotient bdg (g, n)` builds the polycyclic quotient `g / n` and canonical projection.

     Raises: `MathError.Error` with `Domain` if `n` is not normal in `g`. *)
  val quotient : budget -> t * t -> {quot : t, hom : (elt, elt) MathMap.hom}

  (* `derivedSubgroup bdg g` computes `[g, g]`. *)
  val derivedSubgroup : budget -> t -> t

  (* `derivedSeries bdg g` computes the descending derived series of `g`. *)
  val derivedSeries : budget -> t -> t list

  (* `lowerCentralSeries bdg g` computes the lower central series of `g` (bounded by `bdg` if non-nilpotent). *)
  val lowerCentralSeries : budget -> t -> t list

  (* `isAbelian g` returns `true` iff `g` is abelian. *)
  val isAbelian : t -> bool

  (* `isNilpotent bdg g` returns `true` iff `g` is nilpotent. *)
  val isNilpotent : budget -> t -> bool

  (* `isTorsionFree bdg g` returns `true` iff `g` contains no nontrivial elements of finite order. *)
  val isTorsionFree : budget -> t -> bool

  (* `torsionSubgroup bdg g` returns `SOME T` when the torsion elements form a finite subgroup (e.g. nilpotent `g`), else `NONE`.

     Equivalents: Magma V2.30 `TorsionSubgroup`. *)
  val torsionSubgroup : budget -> t -> t option

  (* `fittingSubgroup bdg g` computes the Fitting subgroup `F(g)` of polycyclic `g`.

     Equivalents: Magma V2.30 `FittingSubgroup`. *)
  val fittingSubgroup : budget -> t -> t

  (* `center bdg g` computes the center `Z(g)`. *)
  val center : budget -> t -> t

  (* `centralizerElem bdg (g, x)` computes `C_g(x)`. *)
  val centralizerElem : budget -> t * elt -> t

  (* `normalizer bdg (g, h)` computes `N_g(h)` for subgroup `h <= g`. *)
  val normalizer : budget -> t * t -> t

  (* `intersection bdg (g, h)` computes `g cap h`. *)
  val intersection : budget -> t * t -> t

  (* `abelianQuotient bdg g` computes `g / g'` as an `AbelianGroup.t` with quotient homomorphism. *)
  val abelianQuotient : budget -> t -> {quot : AbelianGroup.t, hom : (elt, AbelianGroup.elt) MathMap.hom}

  (* `nilpotentQuotient bdg (g, c)` computes the largest class-`c` nilpotent quotient of `g`.

     Raises: `MathError.Error` with `Domain` if `c < 0`. *)
  val nilpotentQuotient : budget -> t * int -> {quot : t, hom : (elt, elt) MathMap.hom}

  (* `homFromImages bdg (g, dst, images)` validates polycyclic relations and builds a homomorphism `g -> dst`.

     Raises: `MathError.Error` with `Domain` if generator images violate relations or length. *)
  val homFromImages : budget -> t * 'g RingCtx.group_ctx * 'g list -> (elt, 'g) MathMap.hom
end
