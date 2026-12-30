(* Magma V2.30 typed compatibility facades for Class Field Theory (`H41`),
   Etale Algebras over `Q` (`H42`), and Dirichlet and Hecke Characters (`H43`).

   Wraps `Bnr`, `Rnf`, `NfExt`, `EtaleAlg`, `ZnStar`, and `GChar` with exact
   Magma V2.30 intrinsic names.

   Area: Mathematics

   Equivalents: Magma V2.30 `H41` (`Class Field Theory`), `H42` (`Etale Algebras`),
   `H43` (`Dirichlet and Hecke Characters`). *)

(* Magma V2.30 Class Field Theory compatibility facade (`H41`).

   Area: Mathematics

   Equivalents: Magma V2.30 H41 `RayClassGroup`, `AbelianExtension`,
   `Conductor`, `Discriminant`, `Degree`, `GaloisGroup`, `ArtinMap`,
   `NormGroup`, `DefiningEquations`, `IsAbelian`, `IsGalois`, `KummerExtension`,
   `StarkUnits`, `Compositum`, `RayClassNumber`. *)
signature MAGMA_FLD_AB =
sig
  (* Ray class group handle (`Bnr.t`). *)
  type rcg

  (* Abelian class-field extension descriptor (`NfExt.abelian_ext`). *)
  type fld_ab = NfExt.abelian_ext

  (* `RayClassGroup (bnf, modl)` computes the ray class group `Cl_modl(K)`. *)
  val RayClassGroup : Bnf.t * Ideal.modulus -> rcg

  (* `RayClassGroupAbelian r` returns the abstract finite abelian group of `r`. *)
  val RayClassGroupAbelian : rcg -> AbelianGroup.t

  (* `RayClassNumber (bnf, modl, subOpt)` returns `|Cl_modl(K) / sub|`. *)
  val RayClassNumber : Bnf.t * Ideal.modulus * AbelianGroup.subgroup option -> IntInf.int

  (* `AbelianExtension (r, subOpt)` builds the abelian class field corresponding to subgroup `subOpt`. *)
  val AbelianExtension : rcg * AbelianGroup.subgroup option -> fld_ab

  (* `Conductor ext` returns the exact Artin conductor modulus of `ext`. *)
  val Conductor : fld_ab -> Ideal.modulus

  (* `Discriminant ext` returns `{degree, r1, absDisc}` of `ext`. *)
  val Discriminant : fld_ab -> {degree : IntInf.int, r1 : int, absDisc : IntInf.int}

  (* `Degree ext` returns `[L : K]`. *)
  val Degree : fld_ab -> IntInf.int

  (* `GaloisGroup ext` returns `Gal(L / K)` as an `AbelianGroup.t`. *)
  val GaloisGroup : fld_ab -> AbelianGroup.t

  (* `ArtinMap (ext, idl)` evaluates the Artin reciprocity symbol `(idl, L / K)`. *)
  val ArtinMap : fld_ab * Ideal.t -> AbelianGroup.elt

  (* `DefiningEquations ext` computes explicit defining polynomials for `ext`. *)
  val DefiningEquations : fld_ab -> Nf.elt PolyCtx.poly list

  (* `NormGroup (bnf, modl, relPoly)` computes the norm subgroup of `L / K` inside `Cl_modl(K)`. *)
  val NormGroup : Bnf.t * Ideal.modulus * Nf.elt PolyCtx.poly -> AbelianGroup.subgroup

  (* `IsAbelian (k, relPoly)` tests whether `K[y]/(relPoly)` is abelian over `K`. *)
  val IsAbelian : Nf.t * Nf.elt PolyCtx.poly -> bool

  (* `IsGalois (r, sub)` tests whether the class field for `sub` is Galois over `Q`. *)
  val IsGalois : rcg * AbelianGroup.subgroup -> bool

  (* `KummerExtension (bnf, modl, sub)` builds a prime-degree cyclic Kummer defining polynomial. *)
  val KummerExtension : Bnf.t * Ideal.modulus * AbelianGroup.subgroup -> Nf.elt PolyCtx.poly

  (* `StarkUnits prec (r, subOpt)` computes numerical Rank-1 Stark units over totally real `K`. *)
  val StarkUnits : int -> rcg * AbelianGroup.subgroup option -> RealBall.t list

  (* `Compositum (r1, s1, r2, s2)` computes the ray class group and norm subgroup of the compositum. *)
  val Compositum : rcg * AbelianGroup.subgroup * rcg * AbelianGroup.subgroup -> rcg * AbelianGroup.subgroup

  (* `GrunwaldWang spec` builds a cyclic extension matching prescribed local degrees. *)
  val GrunwaldWang : {baseNf : Nf.t, localExps : (Nf.prime_ideal * int) list, degree : int} -> Nf.elt PolyCtx.poly
end

(* Magma V2.30 Etale Algebras over `Q` compatibility facade (`H42`, V2.29).

   Area: Mathematics

   Equivalents: Magma V2.30 H42 `EtaleAlgebra`, `Components`,
   `OrthogonalIdempotents`, `MaximalOrder`, `EquationOrder`, `Order`,
   `Conductor`, `TraceDualIdeal`, `IsGorenstein`, `IsBass`, `OverOrders`,
   `Ideal`, `ColonIdeal`, `MultiplicatorRing`, `IsInvertible`,
   `IsWeakEquivalent`, `WKICM`, `PicardGroup`, `ICM`, `IsIsomorphic`. *)
signature MAGMA_ALG_ET_Q =
sig
  (* Etale Q-algebra handle (`EtaleAlg.t`). *)
  type alg

  (* Element of an etale Q-algebra (`EtaleAlg.elt`). *)
  eqtype elt

  (* Z-order in an etale Q-algebra (`EtaleAlg.order`). *)
  type ord

  (* Fractional order ideal (`EtaleAlg.ideal`). *)
  eqtype idl

  (* Picard group data (`EtaleAlg.picard_data`). *)
  type picard_data = EtaleAlg.picard_data

  (* Ideal class monoid data (`EtaleAlg.icm_data`). *)
  type icm_data = EtaleAlg.icm_data

  (* `EtaleAlgebra poly` constructs `Q[x]/(poly)` for squarefree `poly in Z[x]`. *)
  val EtaleAlgebra : IntPoly.t -> alg

  (* `EtaleAlgebraRat poly` constructs `Q[x]/(poly)` for squarefree `poly in Q[x]`. *)
  val EtaleAlgebraRat : RatPoly.t -> alg

  (* `EtaleAlgebraFromFields fields` constructs the product `prod K_i` of number fields. *)
  val EtaleAlgebraFromFields : Nf.t list -> alg

  (* `Components a` returns the component number fields `[K_1, ..., K_r]`. *)
  val Components : alg -> Nf.t list

  (* `Dimension a` returns `dim_Q(a)`. *)
  val Dimension : alg -> int

  (* `OrthogonalIdempotents a` returns the primitive orthogonal idempotents `[e_1, ..., e_r]`. *)
  val OrthogonalIdempotents : alg -> elt list

  (* `Discriminant a` returns `disc(O_a)`. *)
  val Discriminant : alg -> IntInf.int

  (* `MaximalOrder a` returns `O_a = prod O_{K_i}`. *)
  val MaximalOrder : alg -> ord

  (* `EquationOrder a` returns `Z[x]/(f) <= O_a`. *)
  val EquationOrder : alg -> ord

  (* `Order (a, gens)` builds the smallest Z-order containing `1_a` and `gens`. *)
  val Order : alg * elt list -> ord

  (* `Basis ord` returns the Z-basis of `ord`. *)
  val Basis : ord -> elt vector

  (* `Index ord` returns `[O_a : ord]`. *)
  val Index : ord -> IntInf.int

  (* `Conductor ord` returns `(ord : O_a)`. *)
  val Conductor : ord -> idl

  (* `TraceDualIdeal ord` returns `ord^vee = {x in a : Tr(x * ord) <= Z}`. *)
  val TraceDualIdeal : ord -> idl

  (* `IsGorenstein ord` tests whether `ord` is Gorenstein. *)
  val IsGorenstein : ord -> bool

  (* `IsBass ord` tests whether every overorder of `ord` is Gorenstein. *)
  val IsBass : ord -> bool

  (* `OverOrders ord` computes all overorders `ord <= S <= O_a`. *)
  val OverOrders : ord -> ord list

  (* `Ideal (ord, gens)` builds the fractional `ord`-ideal generated by `gens`. *)
  val Ideal : ord * elt list -> idl

  (* `ColonIdeal (a, i1, i2)` computes `(i1 : i2)`. *)
  val ColonIdeal : alg * idl * idl -> idl

  (* `MultiplicatorRing (a, i)` computes `(i : i)`. *)
  val MultiplicatorRing : alg * idl -> ord

  (* `IsInvertible (ord, i)` tests invertibility of `i` over `ord`. *)
  val IsInvertible : ord * idl -> bool

  (* `IsWeakEquivalent (a, i1, i2)` tests whether `i1` and `i2` are weakly equivalent. *)
  val IsWeakEquivalent : alg * idl * idl -> bool

  (* `WKICM ord` returns all weak equivalence classes of fractional `ord`-ideals. *)
  val WKICM : ord -> idl list

  (* `PicardGroup ord` computes `Pic(ord)`. *)
  val PicardGroup : ord -> picard_data

  (* `ICM ord` computes the complete ideal class monoid `ICM(ord)`. *)
  val ICM : ord -> icm_data

  (* `IsIsomorphic (ord, i1, i2)` returns `(true, SOME alpha)` with `alpha * i1 = i2`, else `(false, NONE)`. *)
  val IsIsomorphic : ord * idl * idl -> bool * elt option

  (* `Norm (a, x)` returns `N_{a/Q}(x)`. *)
  val Norm : alg * elt -> Rational.t

  (* `Trace (a, x)` returns `Tr_{a/Q}(x)`. *)
  val Trace : alg * elt -> Rational.t

  (* `MinimalPolynomial (a, x)` returns the minimal polynomial of `x` over `Q`. *)
  val MinimalPolynomial : alg * elt -> RatPoly.t
end

(* Magma V2.30 Dirichlet and Hecke Characters compatibility facade (`H43`).

   Area: Mathematics

   Equivalents: Magma V2.30 H43 `DirichletGroup`, `Elements`, `Modulus`,
   `Conductor`, `Order`, `IsPrimitive`, `IsOdd`, `Evaluate`, `GaussSum`,
   `AssociatedPrimitiveCharacter`, `KroneckerCharacter`, `HeckeCharacterGroup`,
   `Grossencharacter`. *)
signature MAGMA_GRP_DRCH =
sig
  (* Dirichlet character group modulo `N` (`ZnStar.group`). *)
  type drch_grp

  (* Dirichlet character (`ZnStar.dchar`). *)
  type drch_elt

  (* Finite-order Hecke character group (`NfExt.hecke_group`). *)
  type hecke_grp = NfExt.hecke_group

  (* Finite-order Hecke character (`NfExt.hecke_char`). *)
  type hecke_elt = NfExt.hecke_char

  (* Grossencharacter group (`GChar.t`). *)
  type gchar_grp

  (* Grossencharacter (`GChar.chi`). *)
  type gchar_elt

  (* `DirichletGroup n` constructs the Dirichlet character group modulo `n >= 1`. *)
  val DirichletGroup : IntInf.int -> drch_grp

  (* `Modulus g` returns `N`. *)
  val Modulus : drch_grp -> IntInf.int

  (* `Elements g` lists all `phi(N)` Dirichlet characters in `g`. *)
  val Elements : drch_grp -> drch_elt list

  (* `ConreyCharacter (g, m)` returns the Conrey character `chi_m` modulo `N`. *)
  val ConreyCharacter : drch_grp * IntInf.int -> drch_elt

  (* `Conductor (g, chi)` returns the exact conductor `f | N` of `chi`. *)
  val Conductor : drch_grp * drch_elt -> IntInf.int

  (* `Order (g, chi)` returns the multiplicative order of `chi`. *)
  val Order : drch_grp * drch_elt -> IntInf.int

  (* `IsPrimitive (g, chi)` tests whether `Conductor (g, chi) = Modulus g`. *)
  val IsPrimitive : drch_grp * drch_elt -> bool

  (* `IsOdd (g, chi)` returns `true` iff `chi(~1) = ~1`. *)
  val IsOdd : drch_grp * drch_elt -> bool

  (* `Evaluate prec (g, chi, a)` evaluates `chi(a)` at `prec` bits. *)
  val Evaluate : int -> drch_grp * drch_elt * IntInf.int -> ComplexBall.t

  (* `EvaluateRational (g, chi, a)` returns `SOME r` (`chi(a) = exp(2*pi*i*r)`) if coprime, else `NONE`. *)
  val EvaluateRational : drch_grp * drch_elt * IntInf.int -> Rational.t option

  (* `GaussSum prec (g, chi)` computes the Gauss sum `tau_1(chi)` at `prec` bits. *)
  val GaussSum : int -> drch_grp * drch_elt -> ComplexBall.t

  (* `Multiply (g, c1, c2)` multiplies two Dirichlet characters modulo `N`. *)
  val Multiply : drch_grp * drch_elt * drch_elt -> drch_elt

  (* `Conjugate (g, c)` returns `c^-1`. *)
  val Conjugate : drch_grp * drch_elt -> drch_elt

  (* `AssociatedPrimitiveCharacter (g, chi)` returns `(g0, chi0)` modulo `Conductor (g, chi)`. *)
  val AssociatedPrimitiveCharacter : drch_grp * drch_elt -> drch_grp * drch_elt

  (* `KroneckerCharacter (g, chi)` returns `SOME D` if `chi` is quadratic, else `NONE`. *)
  val KroneckerCharacter : drch_grp * drch_elt -> IntInf.int option

  (* `HeckeCharacterGroup (bnf, modl)` initializes the finite-order Hecke character group of `modl`. *)
  val HeckeCharacterGroup : Bnf.t * Ideal.modulus -> hecke_grp

  (* `HeckeElements hg` returns all finite-order Hecke characters in `hg`. *)
  val HeckeElements : hecke_grp -> hecke_elt list

  (* `HeckeConductor (hg, chi)` returns the exact conductor modulus of `chi`. *)
  val HeckeConductor : hecke_grp * hecke_elt -> Ideal.modulus

  (* `HeckeOrder (hg, chi)` returns the multiplicative order of `chi`. *)
  val HeckeOrder : hecke_grp * hecke_elt -> IntInf.int

  (* `HeckeEvaluate prec (hg, chi, idl)` evaluates `chi(idl)` at `prec` bits. *)
  val HeckeEvaluate : int -> hecke_grp * hecke_elt * Ideal.t -> ComplexBall.t

  (* `HeckeRootNumber prec (hg, chi)` computes the Artin root number `W(chi)` at `prec` bits. *)
  val HeckeRootNumber : int -> hecke_grp * hecke_elt -> ComplexBall.t

  (* `GrossencharacterGroup prec (bnf, modl)` initializes the Grossencharacter space of `modl`. *)
  val GrossencharacterGroup : int -> Bnf.t * Ideal.modulus -> gchar_grp

  (* `GrossencharacterAlgebraic (gc, infType, finitePart)` builds an algebraic Grossencharacter. *)
  val GrossencharacterAlgebraic : gchar_grp * int vector * IntInf.int list -> gchar_elt

  (* `GrossencharacterEvaluate prec (gc, c, idl)` evaluates Grossencharacter `c` at `idl`. *)
  val GrossencharacterEvaluate : int -> gchar_grp * gchar_elt * Ideal.t -> ComplexBall.t

  (* `GrossencharacterConductor (gc, c)` returns the minimal finite ideal conductor of `c`. *)
  val GrossencharacterConductor : gchar_grp * gchar_elt -> Ideal.t
end
