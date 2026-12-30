(* Magma V2.30 typed compatibility facades for Orders and Algebraic Fields
   (`H39`) and Galois Groups and Automorphisms (`H40`).

   Wraps `Montes`, `Ideal`, `Bnf`, `NfExt`, `Thue`, `GaloisFk`, and `Galois`
   with exact Magma V2.30 intrinsic names.

   Area: Mathematics

   Equivalents: Magma V2.30 `H39` (`Orders and Algebraic Fields`), `H40`
   (`Galois Groups and Automorphisms`). *)

(* Magma V2.30 Orders and Algebraic Fields compatibility facade (`H39`).

   Area: Mathematics

   Equivalents: Magma V2.30 H39 `MaximalOrder`, `EquationOrder`, `pMaximalOrder`,
   `Order`, `Basis`, `Index`, `Discriminant`, `Conductor`, `Decomposition`,
   `Ideal`, `ColonIdeal`, `MultiplicatorRing`, `IsInvertible`, `Factorization`,
   `Valuation`, `Norm`, `ClassGroup`, `ClassNumber`, `UnitGroup`,
   `FundamentalUnits`, `Regulator`, `SUnitGroup`, `IsPrincipal`, `PicardGroup`,
   `NormEquation`, `Thue`, `Solutions`. *)
signature MAGMA_RNG_ORD =
sig
  (* Order handle (`Montes.order`, refined via `where type`). *)
  type ord

  (* Non-maximal order fractional ideal (`Montes.ord_ideal`). *)
  eqtype ord_ideal

  (* Maximal order fractional ideal (`Ideal.t`). *)
  eqtype max_ideal

  (* Class/unit group handle (`Bnf.t`). *)
  type bnf

  (* Thue equation handle (`Thue.t`). *)
  type thue

  (* Maximal order result (`Montes.max_order_result`). *)
  type max_order_result = Montes.max_order_result

  (* Prime decomposition entry (`Montes.prime_dec_entry`). *)
  type prime_dec_entry = Montes.prime_dec_entry

  (* Picard group data (`Montes.picard_data`). *)
  type picard_data = Montes.picard_data

  (* S-unit group data (`NfExt.sunit_group`). *)
  type sunit_group = NfExt.sunit_group

  (* `MaximalOrder poly` computes the certified global maximal order of `Q[x]/(poly)` via Montes. *)
  val MaximalOrder : IntPoly.t -> max_order_result

  (* `pMaximalOrder (poly, p)` computes the `p`-maximal overorder of `Z[x]/(poly)` via Montes. *)
  val pMaximalOrder : IntPoly.t * IntInf.int -> max_order_result

  (* `MaximalOrderOfField k` wraps the maximal order `O_k` of `k` as an `ord`. *)
  val MaximalOrderOfField : Nf.t -> ord

  (* `EquationOrder k` returns the equation order `Z[theta] <= O_k`. *)
  val EquationOrder : Nf.t -> ord

  (* `Order (k, gens)` constructs the suborder `Z[gens] <= O_k`. *)
  val Order : Nf.t * Nf.elt list -> ord

  (* `OrderFromConductor (k, c)` constructs the order `Z + c * O_k`. *)
  val OrderFromConductor : Nf.t * IntInf.int -> ord

  (* `Basis ord` returns the `Z`-basis elements of `ord`. *)
  val Basis : ord -> Nf.elt vector

  (* `Index ord` returns `[O_k : ord]`. *)
  val Index : ord -> IntInf.int

  (* `Discriminant ord` returns `disc(ord)`. *)
  val Discriminant : ord -> IntInf.int

  (* `Conductor ord` returns `{ordIdeal, maxIdeal}` for `(ord : O_k)`. *)
  val Conductor : ord -> {ordIdeal : ord_ideal, maxIdeal : max_ideal}

  (* `IsMaximal ord` tests whether `ord = O_k`. *)
  val IsMaximal : ord -> bool

  (* `Decomposition (poly, p)` computes prime ideals above `p` in `Q[x]/(poly)` via Montes. *)
  val Decomposition : IntPoly.t * IntInf.int -> prime_dec_entry list

  (* `PrimeDecomposition (k, p)` computes Montes prime decomposition in `Nf.t` `k`. *)
  val PrimeDecomposition : Nf.t * IntInf.int -> prime_dec_entry list

  (* `Ideal (k, gens)` constructs a fractional ideal of `O_k`. *)
  val Ideal : Nf.t * Nf.elt list -> max_ideal

  (* `OrderIdeal (ord, gens)` constructs a fractional ideal of general order `ord`. *)
  val OrderIdeal : ord * Nf.elt list -> ord_ideal

  (* `ColonIdeal (ord, i1, i2)` computes `(i1 : i2)` for fractional ideals of `ord`. *)
  val ColonIdeal : ord * ord_ideal * ord_ideal -> ord_ideal

  (* `MultiplicatorRing (ord, idl)` computes `(idl : idl)` as an overorder of `ord`. *)
  val MultiplicatorRing : ord * ord_ideal -> ord

  (* `IsInvertible (ord, idl)` tests invertibility of `idl` over `ord`. *)
  val IsInvertible : ord * ord_ideal -> bool

  (* `Factorization (k, idl)` factors fractional `O_k`-ideal `idl` into prime ideals. *)
  val Factorization : Nf.t * max_ideal -> (Nf.prime_ideal * int) list

  (* `Valuation (k, idl, pr)` returns `v_pr(idl)`. *)
  val Valuation : Nf.t * max_ideal * Nf.prime_ideal -> int

  (* `Norm (k, idl)` returns `N(idl)`. *)
  val Norm : Nf.t * max_ideal -> Rational.t

  (* `ClassGroupInit poly` computes and certifies `Bnf.t` for `Q[x]/(poly)`. *)
  val ClassGroupInit : IntPoly.t -> bnf

  (* `ClassGroup b` returns `{group, gens}` for `Cl(K)`. *)
  val ClassGroup : bnf -> {group : AbelianGroup.t, gens : max_ideal list}

  (* `ClassNumber b` returns `h_K = |Cl(K)|`. *)
  val ClassNumber : bnf -> IntInf.int

  (* `FundamentalUnits b` returns the fundamental units of `O_K^*`. *)
  val FundamentalUnits : bnf -> Nf.elt list

  (* `Regulator b` returns the certified regulator `R_K`. *)
  val Regulator : bnf -> RealBall.t

  (* `SUnitGroup (b, primes)` computes the S-unit group `U_{K,S}` with abelian group map. *)
  val SUnitGroup : bnf * Nf.prime_ideal list -> sunit_group

  (* `IsPrincipal (b, idl)` returns `(true, SOME alpha)` if `idl = alpha * O_K`, else `(false, NONE)`. *)
  val IsPrincipal : bnf * max_ideal -> bool * Nf.elt option

  (* `PicardGroup (b, ord)` computes `Pic(ord)` via the conductor exact sequence. *)
  val PicardGroup : bnf * ord -> picard_data

  (* `NormEquation (b, n)` returns all integral solutions (up to units) of `N_{K/Q}(alpha) = n`. *)
  val NormEquation : bnf * IntInf.int -> Nf.elt list

  (* `Thue poly` initializes a certified Thue equation solver for homogeneous `F(x, y)` from `poly`. *)
  val Thue : IntPoly.t -> thue

  (* `Solutions (th, rhs)` solves the Thue equation `F(x, y) = rhs` in integers. *)
  val Solutions : thue * IntInf.int -> (IntInf.int * IntInf.int) list
end

(* Magma V2.30 Galois Groups and Automorphisms compatibility facade (`H40`).

   Area: Mathematics

   Equivalents: Magma V2.30 H40 `GaloisGroup`, `GaloisSubgroup`,
   `GaloisSubfields`, `TransitiveGroupIdentification`, `Automorphisms`,
   `CharacterTable`, `FixedField`, `Subfields`, `Resolvent`. *)
signature MAGMA_RNG_ORD_GAL =
sig
  (* Resource budget matching `GaloisFk.budget`. *)
  type budget = GaloisFk.budget

  (* Galois group handle over `Q` (`GaloisFk.t`). *)
  type gal_data

  (* Fixed subfield entry (`GaloisFk.subfield_entry`). *)
  type subfield_entry = GaloisFk.subfield_entry

  (* Number-field relative Galois result (`GaloisFk.nf_galois_result`). *)
  type nf_galois_result = GaloisFk.nf_galois_result

  (* Function-field Galois result (`GaloisFk.funfield_galois_result`). *)
  type funfield_galois_result = GaloisFk.funfield_galois_result

  (* Default resource budget for Fieker-Kluners Galois computations. *)
  val DefaultBudget : budget

  (* `GaloisGroup bdg poly` computes `(group, roots, data)` for irreducible `poly in Z[x]` over `Q`. *)
  val GaloisGroup : budget -> IntPoly.t -> PermGroup.t * PadicExt.elt vector * gal_data

  (* `GaloisGroupRat bdg poly` computes `(group, roots, data)` for irreducible `poly in Q[x]`. *)
  val GaloisGroupRat : budget -> RatPoly.t -> PermGroup.t * PadicExt.elt vector * gal_data

  (* `GaloisGroupNf bdg (k, relPoly)` computes the Galois group of irreducible `relPoly` over number field `k`. *)
  val GaloisGroupNf : budget -> Nf.t * Nf.elt PolyCtx.poly -> nf_galois_result

  (* `GaloisGroupFunField bdg poly` computes the Galois group of irreducible `poly` over `Q(t)`. *)
  val GaloisGroupFunField : budget -> Rational.t RatFunc.rfrac PolyCtx.poly -> funfield_galois_result

  (* `GaloisGroupFunFieldFF bdg (ffCtx, poly)` computes the Galois group of separable irreducible `poly` over `F_q(t)`. *)
  val GaloisGroupFunFieldFF :
      budget -> 'a RingCtx.finite_field_ctx * 'a RatFunc.rfrac PolyCtx.poly
      -> {group : PermGroup.t, degree : int, order : IntInf.int, transitiveId : (int * int) option, name : string}

  (* `GaloisSubfields bdg data` returns all intermediate subfields of `Q[x]/(f)` via `p`-adic interpolation. *)
  val GaloisSubfields : budget -> gal_data -> subfield_entry list

  (* `GaloisSubgroup bdg (data, sub)` computes the fixed subfield `K^sub` for `Stab_G(1) <= sub <= G`. *)
  val GaloisSubgroup : budget -> gal_data * PermGroup.t -> subfield_entry

  (* `TransitiveIdentification data` returns `SOME (deg, id)` when `deg <= 12`. *)
  val TransitiveIdentification : gal_data -> (int * int) option

  (* `GaloisOrder data` returns `|Gal(f / Q)|`. *)
  val GaloisOrder : gal_data -> IntInf.int

  (* `GaloisName data` returns a human-readable group name for `data`. *)
  val GaloisName : gal_data -> string

  (* `FrobeniusPermutation data` returns the certified Frobenius permutation acting on `roots`. *)
  val FrobeniusPermutation : gal_data -> Perm.t

  (* `IsAbelian data` tests whether `Gal(f / Q)` is abelian. *)
  val IsAbelian : gal_data -> bool

  (* `IsSoluble bdg data` tests whether `Gal(f / Q)` is solvable. *)
  val IsSoluble : budget -> gal_data -> bool

  (* `IsPrimitive data` tests whether `Gal(f / Q)` is primitive. *)
  val IsPrimitive : gal_data -> bool

  (* `Automorphisms k` returns all Q-automorphisms of number field `k`. *)
  val Automorphisms : Nf.t -> (Nf.elt, Nf.elt) MathMap.iso list

  (* `Resolvent (poly, invSpec)` computes a classical Galois resolvent polynomial via `Galois.nfResolvent`. *)
  val Resolvent : IntPoly.t * int -> IntPoly.t

  (* `Subcyclo (znGroup, sub)` computes the fixed subfield polynomial of `Q(zeta_n)` for subgroup `sub`. *)
  val Subcyclo : ZnStar.group * AbelianGroup.subgroup -> IntPoly.t
end
