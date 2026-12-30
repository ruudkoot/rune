(* Fieker-Kluners arbitrary-degree Stauduhar Galois group computation (`H40`)
   over `Q`, algebraic number fields `K`, and rational function fields `Q(t)`
   and `F_q(t)`, returning exact 1-based right-action `PermGroup.t` handles.

   Combines Frobenius cycle-type lower-bound filtering, Jordan primitivity
   certification, certified `p`-adic LLL subfield and block-system imprimitivity
   reduction into wreath products, Stauduhar descent through maximal subgroups
   using relative `H`-invariants with Tschirnhaus separation, and `p`-adic
   invariant interpolation for fixed subfields. Zero mutable `ref` caches.

   Area: Mathematics

   Equivalents: Magma V2.30 H40 `GaloisGroup`, `GaloisSubgroup`,
   `GaloisSubfields`, `GaloisProof`, `TransitiveGroupIdentification`,
   `Automorphisms`; PARI/GP `polgalois`, `galoissubfields`; GAP
   `TransitiveIdentification`. *)
signature GALOIS_FK =
sig
  (* ---- Types ---- *)

  (* Explicit group-theory resource budget matching `GroupBudget.t`. *)
  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  (* Immutable Galois group handle over `Q` with certified `p`-adic root mapping. *)
  type t

  (* Fixed subfield `K^H` of `Q[x]/(f)` determined by a block system or subgroup containing `Stab(1)`. *)
  type subfield_entry = {
    degree : int,                      (* Subfield degree `[M : Q]`. *)
    poly : IntPoly.t,                  (* Monic irreducible defining polynomial of `M` over `Q`. *)
    embedding : RatPoly.t,             (* Embedding polynomial expressing the generator of `M` in `Q[x]/(f)`. *)
    blockSystem : int list list,       (* Partition of `{1, ..., n}` into `degree` blocks fixed by `fixingSubgroup`. *)
    fixingSubgroup : PermGroup.t       (* Subgroup `H <= Gal(f)` fixing `M` (`Stab_G(1) <= H`). *)
  }

  (* Galois group result for an irreducible polynomial over a number field `K`. *)
  type nf_galois_result = {
    group : PermGroup.t,               (* Exact transitive right-action Galois group `Gal(g / K) <= S_m`. *)
    degree : int,                      (* Relative polynomial degree `m`. *)
    order : IntInf.int,                (* Group order `|Gal(g / K)|`. *)
    transitiveId : (int * int) option, (* Transitive group ID `(m, id)` when `m <= 12`. *)
    name : string,                     (* Human-readable group name. *)
    frobenius : Perm.t                 (* Certified Frobenius permutation at the chosen split prime. *)
  }

  (* Galois group result for an irreducible polynomial over `Q(t)`. *)
  type funfield_galois_result = {
    group : PermGroup.t,               (* Exact transitive right-action Galois group `Gal(f / Q(t)) <= S_n`. *)
    degree : int,                      (* Polynomial degree `n` in `y`. *)
    order : IntInf.int,                (* Group order `|Gal(f / Q(t))|`. *)
    transitiveId : (int * int) option, (* Transitive group ID `(n, id)` when `n <= 12`. *)
    name : string,                     (* Human-readable group name. *)
    basePoint : IntInf.int             (* Unramified integer specialization point `t_0` used for series roots. *)
  }

  (* ---- Budgets ---- *)

  (* Default workstation budget for Fieker-Kluners Galois computations. *)
  val defaultBudget : budget

  (* Tight budget proven safe inside a 16 MiB fixed-heap VM. *)
  val strict16MiB : budget

  (* ---- Galois group computation ---- *)

  (* `galoisGroupQ bdg poly` computes the exact Galois group of irreducible `poly in Z[x]` over `Q` via Fieker-Kluners descent.

     Returns an immutable `t` carrying the exact `PermGroup.t` on `{1, ..., deg poly}`
     aligned with certified `p`-adic roots in an unramified `PadicExt.ext`.

     Raises: `MathError.Error` with `Domain` if `deg poly < 1`, `NotIrreducible` if `poly` is reducible over `Q`, or `Budget` on budget overflow.

     Equivalents: Magma V2.30 H40 `GaloisGroup`; PARI/GP `polgalois`. *)
  val galoisGroupQ : budget -> IntPoly.t -> t

  (* `galoisGroupRatPoly bdg poly` computes the exact Galois group of irreducible `poly in Q[x]` over `Q`.

     Raises: `MathError.Error` with `Domain`, `NotIrreducible`, or `Budget`.

     Equivalents: Magma V2.30 H40 `GaloisGroup`. *)
  val galoisGroupRatPoly : budget -> RatPoly.t -> t

  (* `galoisGroupNf bdg (k, relPoly)` computes the exact Galois group of irreducible `relPoly in K[y]` over number field `k`.

     Raises: `MathError.Error` with `Domain`, `NotIrreducible`, or `Budget`.

     Equivalents: Magma V2.30 H40 `GaloisGroup` over `FldNum`. *)
  val galoisGroupNf : budget -> Nf.t * Nf.elt PolyCtx.poly -> nf_galois_result

  (* `galoisGroupFunField bdg poly` computes the exact Galois group of irreducible `poly in Q(t)[y]` over `Q(t)`.

     Raises: `MathError.Error` with `Domain`, `NotIrreducible`, or `Budget`.

     Equivalents: Magma V2.30 H40 `GaloisGroup` over `FldFunRat`. *)
  val galoisGroupFunField : budget -> Rational.t RatFunc.rfrac PolyCtx.poly -> funfield_galois_result

  (* `galoisGroupFunFieldFF bdg (ffCtx, poly)` computes the Galois group of separable irreducible `poly in F_q(t)[y]` over `F_q(t)`.

     Raises: `MathError.Error` with `Domain`, `NotIrreducible`, or `Budget`.

     Equivalents: Magma V2.30 H40 `GaloisGroup` over `F_q(t)`. *)
  val galoisGroupFunFieldFF :
      budget -> 'a RingCtx.finite_field_ctx * 'a RatFunc.rfrac PolyCtx.poly
      -> {group : PermGroup.t, degree : int, order : IntInf.int, transitiveId : (int * int) option, name : string}

  (* ---- Inspection and root accessors ---- *)

  (* `group g` returns the exact 1-based right-action transitive permutation group `Gal(f / Q)`. *)
  val group : t -> PermGroup.t

  (* `poly g` returns the monic integer defining polynomial of `g`. *)
  val poly : t -> IntPoly.t

  (* `degree g` returns the degree `n` of `poly g`. *)
  val degree : t -> int

  (* `order g` returns the exact Galois group order `|Gal(f / Q)|`. *)
  val order : t -> IntInf.int

  (* `prime g` returns the unramified prime `p` of the `p`-adic splitting extension. *)
  val prime : t -> IntInf.int

  (* `unramDeg g` returns the inertia degree `L = [Q_{p^L} : Q_p]` of the local splitting field. *)
  val unramDeg : t -> int

  (* `localExt g` returns the unramified `PadicExt.ext` containing all `n` roots of `poly g`. *)
  val localExt : t -> PadicExt.ext

  (* `roots g` returns the `n` certified `p`-adic roots aligned with the point numbering `{1, ..., n}` of `group g`. *)
  val roots : t -> PadicExt.elt vector

  (* `rootsAtPrec (g, prec)` Hensel-lifts all `n` `p`-adic roots of `g` to `prec >= 1` uniformizer digits preserving root order.

     Raises: `MathError.Error` with `Precision` if `prec < 1`. *)
  val rootsAtPrec : t * int -> PadicExt.elt vector

  (* `frobenius g` returns the exact Frobenius permutation `sigma_p in group g` acting on `roots g`. *)
  val frobenius : t -> Perm.t

  (* `transitiveId g` returns `SOME (n, id)` identifying `group g` in the GAP/Magma transitive group database when `n <= 12`.

     Equivalents: Magma V2.30 H40 `TransitiveGroupIdentification`; GAP `TransitiveIdentification`. *)
  val transitiveId : t -> (int * int) option

  (* `name g` returns a human-readable name for `group g`. *)
  val name : t -> string

  (* `provenance g` returns `MathError.Proven` for unconditionally certified Galois groups. *)
  val provenance : t -> MathError.provenance

  (* `isEven g` returns `true` iff `group g <= A_n` (equivalently `disc(poly g)` is a square in `Z`). *)
  val isEven : t -> bool

  (* `isAbelian g` returns `true` iff `group g` is abelian. *)
  val isAbelian : t -> bool

  (* `isSolvable bdg g` returns `true` iff `group g` is solvable. *)
  val isSolvable : budget -> t -> bool

  (* `isPrimitive g` returns `true` iff `group g` acts primitively on `{1, ..., n}`. *)
  val isPrimitive : t -> bool

  (* `blockSystems bdg g` returns all nontrivial block systems of `group g`. *)
  val blockSystems : budget -> t -> PermGroup.block_system list

  (* ---- Subfields and Dokchitser conjugacy-class resolvents ---- *)

  (* `galoisSubfields bdg g` computes all intermediate subfields `Q <= M <= Q[x]/(f)` via `p`-adic block-sum interpolation.

     Equivalents: Magma V2.30 H40 `GaloisSubfields`. *)
  val galoisSubfields : budget -> t -> subfield_entry list

  (* `fixedSubfield bdg (g, sub)` computes the fixed subfield `K^sub` for subgroup `sub` satisfying `Stab_G(1) <= sub <= group g`.

     Raises: `MathError.Error` with `Domain` if `sub` is not a subgroup of `group g` containing `Stab_G(1)`.

     Equivalents: Magma V2.30 H40 `GaloisSubgroup`, `GaloisSubfields`. *)
  val fixedSubfield : budget -> t * PermGroup.t -> subfield_entry

  (* `conjugacyClassPolys bdg (g, hPoly)` computes Dokchitser's exact conjugacy-class polynomials `prod_{s in C} (T - sum_i h(r_i) r_{i^s})` for `group g`. *)
  val conjugacyClassPolys : budget -> t * IntPoly.t -> (PermSubgroups.conj_class * IntPoly.t) list
end
