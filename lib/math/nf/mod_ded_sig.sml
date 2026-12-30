(* Generic finitely generated modules over Dedekind domains via row-convention
   pseudomatrices `(M, [I_1, ..., I_r])`: Cohen's pseudomatrix row HNF and
   ascending SNF, Steinitz classes, elementary divisors, submodules, sums,
   intersections, quotients, `Hom` spaces, and `MathMap.hom` module maps.

   Parameterized by `('a, 'i) RingCtx.dedekind_ctx` wrapped with fraction-field
   and fractional-ideal operations in `('a, 'i) domain`, with ready-made
   adapters for `Nf.t` and `Bnf.t` maximal orders and direct reuse by
   `lib/math/funfield`. Follows Rune's global Magma/GAP row-vector and
   ascending-SNF conventions.

   Area: Mathematics

   Equivalents: Magma V2.30 H61 `Module`, `PseudoMatrix`, `HermiteForm`,
   `SmithForm`, `SteinitzClass`, `SteinitzForm`, `ElementaryDivisors`, `Rank`,
   `IsFree`, `sub`, `quo`, `meet`, `Hom`; PARI/GP `nfhnf`, `nfsnf`. *)
signature MOD_DED =
sig
  (* ---- Types ---- *)

  (* Complete Dedekind domain arithmetic context extending `RingCtx.dedekind_ctx` with fractional ideal operations. *)
  type ('a, 'i) domain = {
    dedekind : ('a, 'i) RingCtx.dedekind_ctx,      (* Core `RingCtx.dedekind_ctx` dictionary. *)
    field : 'a RingCtx.field_ctx,                  (* Fraction field `K = Frac(R)`. *)
    idealZero : 'i,                                (* Zero ideal `(0)`. *)
    idealOne : 'i,                                 (* Unit ideal `R`. *)
    idealIsZero : 'i -> bool,                      (* Tests whether an ideal is `(0)`. *)
    idealEqual : 'i * 'i -> bool,                  (* Exact equality of fractional ideals. *)
    idealInv : 'i -> 'i,                           (* Inverse `I^-1` of nonzero fractional ideal `I`. *)
    idealDiv : 'i * 'i -> 'i,                      (* Quotient `I * J^-1` of fractional ideals. *)
    idealIntersect : 'i * 'i -> 'i,                (* Intersection `I cap J` of fractional ideals. *)
    idealAddToOne : 'i * 'i -> 'a * 'a,            (* Finds `(u, v)` in `A x B` with `u + v = 1` for coprime integral `A, B`. *)
    idealCoprime : 'i * 'i -> 'a,                  (* Finds `beta in K^*` with `beta * I` integral and coprime to integral `J`. *)
    idealContains : 'i * 'a -> bool,               (* Tests `a in I`. *)
    reduceModIdeal : 'a * 'i -> 'a * 'a,           (* Splits `a = q + r` with `q in I` and canonical reduced `r`. *)
    idealCompareSize : 'i * 'i -> order,           (* Deterministic size ordering on nonzero ideals for pivot selection. *)
    idealToString : 'i -> string                   (* Human-readable ASCII formatter for ideals. *)
  }

  (* Row-convention pseudomatrix `(rows, ideals)` representing `sum_i ideals[i] * rows[i] <= K^n`. *)
  type ('a, 'i) pseudo_mat = {
    rows : 'a vector vector,                       (* `r`-by-`n` matrix over fraction field `K`. *)
    ideals : 'i vector                             (* Length-`r` vector of coefficient fractional ideals `[I_0, ..., I_{r-1}]`. *)
  }

  (* Result of Cohen's ascending pseudomatrix Smith Normal Form for `N <= M`. *)
  type ('a, 'i) snf_result = {
    invariantFactors : 'i list,                    (* Ascending non-unit integral invariant ideals `d_1 | d_2 | ... | d_k`. *)
    allDivisors : 'i list,                         (* Full diagonal divisor ideals (including unit ideals) in ascending order. *)
    freeIdeals : 'i list,                          (* Coefficient ideals `[c_1, ..., c_r]` of the torsion-free direct summands. *)
    basisRows : 'a vector vector,                  (* Smith pseudo-basis rows of the ambient module `M`. *)
    basisIdeals : 'i vector,                       (* Coefficient ideals of `basisRows` (`M = (+) basisIdeals[j] * basisRows[j]`). *)
    torsionMultipliers : 'i option vector          (* `SOME d_j` for torsion summand `basisIdeals[j] / (d_j * basisIdeals[j])`, `NONE` for free summand. *)
  }

  (* Finitely generated Dedekind module `S / Q` (`Q <= S <= K^n`) in canonical row-HNF pseudomatrices. *)
  type ('a, 'i) t

  (* `R`-module homomorphism `M_1 -> M_2` between Dedekind modules. *)
  type ('a, 'i) mod_hom

  (* Homomorphism module `Hom_R(M_1, M_2)` with explicit constructors back to `mod_hom`. *)
  type ('a, 'i) hom_module = {
    domain : ('a, 'i) t,                           (* Domain module `M_1`. *)
    codomain : ('a, 'i) t,                         (* Codomain module `M_2`. *)
    module : ('a, 'i) t,                           (* Dedekind module structure of `Hom_R(M_1, M_2)`. *)
    toHom : 'a vector -> ('a, 'i) mod_hom,         (* Converts an element of `module` into an explicit `mod_hom`. *)
    basisHoms : ('a, 'i) mod_hom list              (* Generating homomorphisms of `Hom_R(M_1, M_2)`. *)
  }

  (* ---- Built-in domain adapters ---- *)

  (* `nfDedekindCtx k` builds a `RingCtx.dedekind_ctx` for `O_K` (using basic principality detection). *)
  val nfDedekindCtx : Nf.t -> (Nf.elt, Ideal.t) RingCtx.dedekind_ctx

  (* `bnfDedekindCtx b` builds a `RingCtx.dedekind_ctx` for `O_K` with exact `Bnf.isPrincipal` testing. *)
  val bnfDedekindCtx : Bnf.t -> (Nf.elt, Ideal.t) RingCtx.dedekind_ctx

  (* `nfDomain k` builds a `ModDed.domain` for maximal order `O_K` of `k`. *)
  val nfDomain : Nf.t -> (Nf.elt, Ideal.t) domain

  (* `bnfDomain b` builds a `ModDed.domain` for `O_K` equipped with exact class-group principality via `b`. *)
  val bnfDomain : Bnf.t -> (Nf.elt, Ideal.t) domain

  (* ---- Pseudomatrix normal forms (row convention) ---- *)

  (* `pseudoHnf (dom, pm)` computes Cohen's canonical upper-echelon row HNF of pseudomatrix `pm`.

     Raises: `MathError.Error` with `DimensionMismatch` on ragged rows or mismatched ideal count.

     Equivalents: Magma V2.30 H61 `HermiteForm`; PARI/GP `nfhnf` (transposed to rows). *)
  val pseudoHnf : ('a, 'i) domain * ('a, 'i) pseudo_mat -> ('a, 'i) pseudo_mat

  (* `steinitzForm (dom, pm)` reduces full-rank pseudomatrix `pm` to Steinitz form `R*w_0 (+) ... (+) R*w_{k-2} (+) s*w_{k-1}`.

     Equivalents: Magma V2.30 H61 `SteinitzForm`. *)
  val steinitzForm : ('a, 'i) domain * ('a, 'i) pseudo_mat -> ('a, 'i) pseudo_mat * 'i

  (* `pseudoSnf (dom, ambient, sub)` computes ascending pseudomatrix Smith Normal Form of `sub <= ambient`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `sub` is not contained in `ambient`.

     Equivalents: Magma V2.30 H61 `SmithForm`, `ElementaryDivisors`; PARI/GP `nfsnf` (ascending order). *)
  val pseudoSnf : ('a, 'i) domain * ('a, 'i) pseudo_mat * ('a, 'i) pseudo_mat -> ('a, 'i) snf_result

  (* ---- Module construction and inspection ---- *)

  (* `free (dom, n)` constructs the free Dedekind module `R^n` (`n >= 0`).

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: Magma V2.30 H61 `Module`. *)
  val free : ('a, 'i) domain * int -> ('a, 'i) t

  (* `fromPseudoMat (dom, pm)` constructs the torsion-free projective `R`-module represented by `pm`.

     Equivalents: Magma V2.30 H61 `Module`. *)
  val fromPseudoMat : ('a, 'i) domain * ('a, 'i) pseudo_mat -> ('a, 'i) t

  (* `fromQuotient (dom, ambient, rels)` constructs the finitely generated quotient module `ambient / rels`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `rels` is not contained in `ambient`.

     Equivalents: Magma V2.30 H61 `quo`. *)
  val fromQuotient : ('a, 'i) domain * ('a, 'i) pseudo_mat * ('a, 'i) pseudo_mat -> ('a, 'i) t

  (* `domainOf m` returns the underlying Dedekind domain descriptor of `m`. *)
  val domainOf : ('a, 'i) t -> ('a, 'i) domain

  (* `degree m` returns the ambient vector dimension `n` of `m = S / Q <= K^n / Q`. *)
  val degree : ('a, 'i) t -> int

  (* `generatorPseudoMat m` returns the canonical row-HNF pseudomatrix of `S`. *)
  val generatorPseudoMat : ('a, 'i) t -> ('a, 'i) pseudo_mat

  (* `relationPseudoMat m` returns the canonical row-HNF pseudomatrix of `Q`. *)
  val relationPseudoMat : ('a, 'i) t -> ('a, 'i) pseudo_mat

  (* `snf m` computes the ascending Smith Normal Form decomposition of `m = S / Q`.

     Equivalents: Magma V2.30 H61 `SmithForm`. *)
  val snf : ('a, 'i) t -> ('a, 'i) snf_result

  (* `invariantFactors m` returns the ascending non-unit invariant factor ideals `d_1 | ... | d_k` of `m`.

     Equivalents: Magma V2.30 H61 `Invariants`, `ElementaryDivisors`. *)
  val invariantFactors : ('a, 'i) t -> 'i list

  (* `elementaryDivisors m` returns primary prime-ideal power factors `(P, e)` of all invariant factors of `m`.

     Equivalents: Magma V2.30 H61 `ElementaryDivisors`. *)
  val elementaryDivisors : ('a, 'i) t -> ('i * int) list

  (* `steinitzClass m` returns the Steinitz ideal class representative of the torsion-free quotient `m / T(m)`.

     Equivalents: Magma V2.30 H61 `SteinitzClass`. *)
  val steinitzClass : ('a, 'i) t -> 'i

  (* `rank m` returns the torsion-free rank `dim_K(m (x)_R K)` of `m`.

     Equivalents: Magma V2.30 H61 `Rank`. *)
  val rank : ('a, 'i) t -> int

  (* `isFree m` returns `true` iff `m` is torsion-free and its Steinitz class is principal (or `rank m = 0`).

     Equivalents: Magma V2.30 H61 `IsFree`. *)
  val isFree : ('a, 'i) t -> bool

  (* `isZero m` returns `true` iff `rank m = 0` and `invariantFactors m = []`. *)
  val isZero : ('a, 'i) t -> bool

  (* `equal (m1, m2)` tests whether `m1` and `m2` represent the same ambient submodule and relation lattice. *)
  val equal : ('a, 'i) t * ('a, 'i) t -> bool

  (* `member (m, v)` returns `true` iff row vector `v in K^n` belongs to the ambient module `S` of `m = S / Q`.

     Equivalents: Magma V2.30 H61 `in`. *)
  val member : ('a, 'i) t * 'a vector -> bool

  (* `equalElem (m, u, v)` tests whether `u` and `v` lie in `S` and represent the same coset modulo `Q`. *)
  val equalElem : ('a, 'i) t * 'a vector * 'a vector -> bool

  (* ---- Submodules, sums, intersections, and quotients ---- *)

  (* `submodule (m, pm)` constructs the submodule of `m` spanned by pseudomatrix `pm`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if any generator lies outside `m`.

     Equivalents: Magma V2.30 H61 `sub`. *)
  val submodule : ('a, 'i) t * ('a, 'i) pseudo_mat -> ('a, 'i) t

  (* `isSubmodule (sub, m)` returns `true` iff `sub` is a submodule of `m` with the same relation lattice. *)
  val isSubmodule : ('a, 'i) t * ('a, 'i) t -> bool

  (* `sum (m1, m2)` computes the submodule sum `m1 + m2` inside a common ambient quotient.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if ambient quotients differ.

     Equivalents: Magma V2.30 H61 `+`. *)
  val sum : ('a, 'i) t * ('a, 'i) t -> ('a, 'i) t

  (* `intersect (m1, m2)` computes the exact submodule intersection `m1 cap m2` via block pseudomatrix row HNF.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if ambient quotients differ.

     Equivalents: Magma V2.30 H61 `meet`. *)
  val intersect : ('a, 'i) t * ('a, 'i) t -> ('a, 'i) t

  (* `quotient (m, sub)` constructs `m / sub` together with the canonical projection homomorphism.

     Raises: `MathError.Error` with `Domain` if `sub` is not a submodule of `m`.

     Equivalents: Magma V2.30 H61 `quo`. *)
  val quotient : ('a, 'i) t * ('a, 'i) t -> {quot : ('a, 'i) t, projection : ('a, 'i) mod_hom}

  (* ---- Module homomorphisms and Hom_R(M_1, M_2) ---- *)

  (* `homFromMatrix (src, dst, mat)` builds an `R`-module homomorphism acting by right multiplication `v |-> v * mat`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `mat` does not map `src` into `dst` preserving relations.

     Equivalents: Magma V2.30 H61 `hom`. *)
  val homFromMatrix : ('a, 'i) t * ('a, 'i) t * 'a vector vector -> ('a, 'i) mod_hom

  (* `applyHom (h, v)` applies module homomorphism `h` to element `v` of its domain.

     Raises: `MathError.Error` with `Domain` if `v` does not belong to the domain of `h`. *)
  val applyHom : ('a, 'i) mod_hom * 'a vector -> 'a vector

  (* `composeHom (h1, h2)` returns the diagrammatic composite `v |-> h2 (h1 v)`.

     Raises: `MathError.Error` with `Domain` if codomain of `h1` differs from domain of `h2`. *)
  val composeHom : ('a, 'i) mod_hom * ('a, 'i) mod_hom -> ('a, 'i) mod_hom

  (* `toMathHom h` lifts `mod_hom` `h` into a first-class `ModuleHom` `MathMap.hom`. *)
  val toMathHom : ('a, 'i) mod_hom -> ('a vector, 'a vector) MathMap.hom

  (* `kernel h` computes the exact kernel submodule `ker(h) <= domain(h)`.

     Equivalents: Magma V2.30 H61 `Kernel`. *)
  val kernel : ('a, 'i) mod_hom -> ('a, 'i) t

  (* `image h` computes the exact image submodule `im(h) <= codomain(h)`.

     Equivalents: Magma V2.30 H61 `Image`. *)
  val image : ('a, 'i) mod_hom -> ('a, 'i) t

  (* `homSpace (m1, m2)` computes `Hom_R(m1, m2)` via ascending Smith decompositions of `m1` and `m2`.

     Equivalents: Magma V2.30 H61 `Hom`. *)
  val homSpace : ('a, 'i) t * ('a, 'i) t -> ('a, 'i) hom_module
end
