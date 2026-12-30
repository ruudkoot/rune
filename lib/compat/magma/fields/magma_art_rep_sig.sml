(* Magma V2.30 typed compatibility facades for Artin Representations (`H48`)
   and Modules over Dedekind Domains (`H61`).

   Wraps `ArtinRep` and `ModDed` with exact Magma V2.30 intrinsic names.

   Area: Mathematics

   Equivalents: Magma V2.30 `H48` (`Artin Representations`), `H61` (`Modules
   over Dedekind Domains`). *)

(* Magma V2.30 Artin Representations compatibility facade (`H48`).

   Area: Mathematics

   Equivalents: Magma V2.30 H48 `ArtinRepresentations`, `ArtinRepresentation`,
   `Degree`, `Character`, `Conductor`, `EulerFactor`, `FrobeniusElement`,
   `DirectSum`, `TensorProduct`, `Dual`, `Determinant`, `Induction`,
   `Restriction`, `Decompose`, `GammaFactors`, `RootNumber`, `Indicator`,
   `LSeries`. *)
signature MAGMA_ART_REP =
sig
  (* Resource budget matching `ArtinRep.budget`. *)
  type budget = ArtinRep.budget

  (* Galois field context (`ArtinRep.field_ctx`). *)
  type field_ctx

  (* Artin representation handle (`ArtinRep.t`). *)
  type rep

  (* Local ramification record (`ArtinRep.ram_data`). *)
  type ram_data = ArtinRep.ram_data

  (* L-series bridge record (`ArtinRep.lseries_data`). *)
  type lseries_data = ArtinRep.lseries_data

  (* `ArtinRepresentations bdg prec poly` initializes `ctx` and returns `(ctx, irredReps)` for `Q[x]/(poly)`. *)
  val ArtinRepresentations : budget -> int -> IntPoly.t -> field_ctx * rep list

  (* `FromGaloisChar (ctx, vals)` constructs a representation from class-function values on `ctx`. *)
  val FromGaloisChar : field_ctx * ComplexBall.t vector -> rep

  (* `TrivialRepresentation ctx` returns the 1-dimensional trivial representation on `ctx`. *)
  val TrivialRepresentation : field_ctx -> rep

  (* `QuadraticRepresentation bdg prec disc` builds the quadratic Artin representation of fundamental discriminant `disc`. *)
  val QuadraticRepresentation : budget -> int -> IntInf.int -> rep

  (* `DirichletRepresentation bdg prec (g, chi)` builds the 1-dimensional Artin representation of Dirichlet character `chi`. *)
  val DirichletRepresentation : budget -> int -> ZnStar.group * ZnStar.dchar -> rep

  (* `RegularRepresentation ctx` returns the regular representation `C[G]`. *)
  val RegularRepresentation : field_ctx -> rep

  (* `PermutationRepresentation ctx` returns the degree-`n` permutation representation of `ctx`. *)
  val PermutationRepresentation : field_ctx -> rep

  (* `Degree r` returns `dim(r)`. *)
  val Degree : rep -> int

  (* `Character r` returns the character vector of `r` on conjugacy classes. *)
  val Character : rep -> ComplexBall.t vector

  (* `Conductor r` returns the exact global Artin conductor `N(r)`. *)
  val Conductor : rep -> IntInf.int

  (* `ConductorExponent (r, p)` returns the local Artin conductor exponent `f_p(r)`. *)
  val ConductorExponent : rep * IntInf.int -> int

  (* `SwanConductor (r, p)` returns the local Swan conductor exponent `sw_p(r)`. *)
  val SwanConductor : rep * IntInf.int -> int

  (* `DirectSum (r1, r2)` returns `r1 (+) r2`. *)
  val DirectSum : rep * rep -> rep

  (* `TensorProduct (r1, r2)` returns `r1 (x) r2`. *)
  val TensorProduct : rep * rep -> rep

  (* `Dual r` returns `r^*`. *)
  val Dual : rep -> rep

  (* `Twist (r, chi1d)` returns `r (x) chi1d`. *)
  val Twist : rep * rep -> rep

  (* `Determinant prec r` returns `det(r)`. *)
  val Determinant : int -> rep -> rep

  (* `Induction bdg (ctx, sub, subChar)` induces class function `subChar` on `sub <= G` to `G`. *)
  val Induction : budget -> field_ctx * PermGroup.t * (Perm.t -> ComplexBall.t) -> rep

  (* `Restriction bdg (r, sub)` restricts `r` to subgroup `sub <= G`. *)
  val Restriction : budget -> rep * PermGroup.t -> {subgroup : PermGroup.t, classes : PermSubgroups.conj_class list, values : ComplexBall.t vector}

  (* `Decompose r` decomposes `r` into irreducible constituents with multiplicities. *)
  val Decompose : rep -> (rep * int) list

  (* `FrobeniusElement (ctx, p)` returns the conjugacy class index of `Frob_p` for unramified `p`. *)
  val FrobeniusElement : field_ctx * IntInf.int -> int

  (* `RamificationData (ctx, p)` returns the local ramification filtration and Frobenius lift at `p`. *)
  val RamificationData : field_ctx * IntInf.int -> ram_data

  (* `EulerFactor prec (r, p)` computes `P_p(T)` at any prime `p` (unramified or ramified). *)
  val EulerFactor : int -> rep * IntInf.int -> ComplexBall.t PolyCtx.poly

  (* `EulerFactorRational (r, p)` returns `SOME P_p(T)` when rational, else `NONE`. *)
  val EulerFactorRational : rep * IntInf.int -> RatPoly.t option

  (* `GammaFactors r` returns `{dimPlus, dimMinus}` for complex conjugation. *)
  val GammaFactors : rep -> {dimPlus : int, dimMinus : int}

  (* `RootNumber prec r` returns the global Artin root number `W(r)`. *)
  val RootNumber : int -> rep -> ComplexBall.t

  (* `Indicator r` returns the Frobenius-Schur indicator of `r`. *)
  val Indicator : rep -> int

  (* `IsSelfDual r` tests whether `r` has real character values. *)
  val IsSelfDual : rep -> bool

  (* `LSeriesData r` exports the `ArtinRep.lseries_data` bridge record. *)
  val LSeriesData : rep -> lseries_data

  (* `LSeries prec r` builds a ready-to-evaluate `LSeries.spec` for `L(r, s)`. *)
  val LSeries : int -> rep -> LSeries.spec
end

(* Magma V2.30 Modules over Dedekind Domains compatibility facade (`H61`).

   Area: Mathematics

   Equivalents: Magma V2.30 H61 `Module`, `PseudoMatrix`, `HermiteForm`,
   `SmithForm`, `SteinitzForm`, `SteinitzClass`, `ElementaryDivisors`, `Rank`,
   `IsFree`, `sub`, `quo`, `meet`, `Hom`, `Kernel`, `Image`. *)
signature MAGMA_MOD_DED =
sig
  (* Dedekind domain arithmetic descriptor (`ModDed.domain`). *)
  type ('a, 'i) domain = ('a, 'i) ModDed.domain

  (* Row-convention pseudomatrix (`ModDed.pseudo_mat`). *)
  type ('a, 'i) pseudo_mat = ('a, 'i) ModDed.pseudo_mat

  (* Smith normal form result (`ModDed.snf_result`). *)
  type ('a, 'i) snf_result = ('a, 'i) ModDed.snf_result

  (* Dedekind module handle (`ModDed.t`). *)
  type ('a, 'i) module

  (* Module homomorphism (`ModDed.mod_hom`). *)
  type ('a, 'i) mod_hom

  (* Homomorphism module (`ModDed.hom_module`). *)
  type ('a, 'i) hom_module = ('a, 'i) ModDed.hom_module

  (* `NfDomain k` constructs a Dedekind domain context for `O_k`. *)
  val NfDomain : Nf.t -> (Nf.elt, Ideal.t) domain

  (* `BnfDomain b` constructs a Dedekind domain context for `O_k` with exact principality testing. *)
  val BnfDomain : Bnf.t -> (Nf.elt, Ideal.t) domain

  (* `FreeModule (dom, n)` constructs the free module `R^n`. *)
  val FreeModule : ('a, 'i) domain * int -> ('a, 'i) module

  (* `Module (dom, pm)` constructs the projective module represented by pseudomatrix `pm`. *)
  val Module : ('a, 'i) domain * ('a, 'i) pseudo_mat -> ('a, 'i) module

  (* `QuotientModule (dom, amb, rels)` constructs `amb / rels`. *)
  val QuotientModule : ('a, 'i) domain * ('a, 'i) pseudo_mat * ('a, 'i) pseudo_mat -> ('a, 'i) module

  (* `PseudoMatrix m` returns the canonical generator pseudomatrix of `m`. *)
  val PseudoMatrix : ('a, 'i) module -> ('a, 'i) pseudo_mat

  (* `HermiteForm (dom, pm)` computes Cohen's canonical row HNF of `pm`. *)
  val HermiteForm : ('a, 'i) domain * ('a, 'i) pseudo_mat -> ('a, 'i) pseudo_mat

  (* `SteinitzForm (dom, pm)` reduces `pm` to Steinitz normal form and returns `(sf, steinitzIdeal)`. *)
  val SteinitzForm : ('a, 'i) domain * ('a, 'i) pseudo_mat -> ('a, 'i) pseudo_mat * 'i

  (* `SmithForm m` computes the ascending Smith normal form of `m`. *)
  val SmithForm : ('a, 'i) module -> ('a, 'i) snf_result

  (* `SteinitzClass m` returns the Steinitz ideal class representative of `m`. *)
  val SteinitzClass : ('a, 'i) module -> 'i

  (* `InvariantFactors m` returns the ascending invariant factor ideals of `m`. *)
  val InvariantFactors : ('a, 'i) module -> 'i list

  (* `ElementaryDivisors m` returns primary prime-ideal power factors `(P, e)` of `m`. *)
  val ElementaryDivisors : ('a, 'i) module -> ('i * int) list

  (* `Rank m` returns the torsion-free rank of `m`. *)
  val Rank : ('a, 'i) module -> int

  (* `Degree m` returns the ambient vector dimension of `m`. *)
  val Degree : ('a, 'i) module -> int

  (* `IsFree m` tests whether `m` is free over `R`. *)
  val IsFree : ('a, 'i) module -> bool

  (* `IsZero m` tests whether `m = 0`. *)
  val IsZero : ('a, 'i) module -> bool

  (* `IsMember (m, v)` tests whether `v` belongs to the ambient module of `m`. *)
  val IsMember : ('a, 'i) module * 'a vector -> bool

  (* `Submodule (m, pm)` constructs the submodule spanned by `pm`. *)
  val Submodule : ('a, 'i) module * ('a, 'i) pseudo_mat -> ('a, 'i) module

  (* `Sum (m1, m2)` computes `m1 + m2`. *)
  val Sum : ('a, 'i) module * ('a, 'i) module -> ('a, 'i) module

  (* `Meet (m1, m2)` computes `m1 cap m2`. *)
  val Meet : ('a, 'i) module * ('a, 'i) module -> ('a, 'i) module

  (* `Quotient (m, sub)` returns `(m / sub, projection)`. *)
  val Quotient : ('a, 'i) module * ('a, 'i) module -> ('a, 'i) module * ('a, 'i) mod_hom

  (* `HomFromMatrix (src, dst, mat)` builds a module homomorphism acting by right multiplication. *)
  val HomFromMatrix : ('a, 'i) module * ('a, 'i) module * 'a vector vector -> ('a, 'i) mod_hom

  (* `Hom (m1, m2)` computes the homomorphism module `Hom_R(m1, m2)`. *)
  val Hom : ('a, 'i) module * ('a, 'i) module -> ('a, 'i) hom_module

  (* `Kernel h` computes `ker(h)`. *)
  val Kernel : ('a, 'i) mod_hom -> ('a, 'i) module

  (* `Image h` computes `im(h)`. *)
  val Image : ('a, 'i) mod_hom -> ('a, 'i) module
end
