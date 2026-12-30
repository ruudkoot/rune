(* Magma V2.30 typed compatibility facades for Rational Function Fields (`H45`),
   Algebraic Function Fields (`H46`), and Class Field Theory for Global
   Function Fields including Witt Vectors and Drinfeld Modules (`H47`).

   Wraps `RatFunField`, `AlgFunField`, `FunOrder`, `Places`, `Divisor`,
   `RiemannRoch`, `FunClassGroup`, `FunCft`, `WittRing`, and `DrinfeldMod`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H45` (`Rational Function Fields`), `H46`
   (`Algebraic Function Fields`), `H47` (`Class Field Theory for Global
   Function Fields`). *)

(* Magma V2.30 Rational Function Fields compatibility facade (`H45`).

   Area: Mathematics

   Equivalents: Magma V2.30 H45 `FunctionField`, `RationalFunctionField`,
   `Numerator`, `Denominator`, `Derivative`, `Evaluate`,
   `PartialFractionDecomposition`, `AutomorphismGroup`. *)
signature MAGMA_FLD_FUN_RAT =
sig
  (* Univariate rational function field `K(t)` (`RatFunField.uni_field`). *)
  type 'a uni_field

  (* Univariate rational function (`RatFunField.uni_elt`). *)
  type 'a uni_elt

  (* Partial fraction decomposition (`RatFunField.partial_fraction`). *)
  type 'a partial_fraction = 'a RatFunField.partial_fraction

  (* `PGL_2(K)` Mobius automorphism (`RatFunField.pgl2_auto`). *)
  type 'a pgl2_auto

  (* Multivariate rational function field `K(t_1, ..., t_n)` (`RatFunField.multi_field`). *)
  type 'a multi_field

  (* Multivariate rational function (`RatFunField.multi_elt`). *)
  type 'a multi_elt

  (* `FunctionField (baseCtx, varName)` constructs univariate `K(t)`. *)
  val FunctionField : 'a RingCtx.field_ctx * string -> 'a uni_field

  (* `FunctionFieldFiniteField (ffCtx, varName)` constructs `F_q(t)`. *)
  val FunctionFieldFiniteField : 'a RingCtx.finite_field_ctx * string -> 'a uni_field

  (* `FunctionFieldRat varName` constructs `Q(t)`. *)
  val FunctionFieldRat : string -> Rational.t uni_field

  (* `MultivariateFunctionField (baseCtx, vars)` constructs `K(t_1, ..., t_n)`. *)
  val MultivariateFunctionField : 'a RingCtx.field_ctx * string vector -> 'a multi_field

  (* `MultivariateFunctionFieldFiniteField (ffCtx, vars)` constructs `F_q(t_1, ..., t_n)`. *)
  val MultivariateFunctionFieldFiniteField : 'a RingCtx.finite_field_ctx * string vector -> 'a multi_field

  (* `MultivariateFunctionFieldRat vars` constructs `Q(t_1, ..., t_n)`. *)
  val MultivariateFunctionFieldRat : string vector -> Rational.t multi_field

  (* `Generator f` returns `t` in univariate `f`. *)
  val Generator : 'a uni_field -> 'a uni_elt

  (* `FromPoly (f, p)` embeds `p(t) in K[t]` into `f`. *)
  val FromPoly : 'a uni_field * 'a PolyCtx.poly -> 'a uni_elt

  (* `Make (f, num, den)` constructs canonical coprime `num / den` in `f`. *)
  val Make : 'a uni_field * 'a PolyCtx.poly * 'a PolyCtx.poly -> 'a uni_elt

  (* `Numerator x` returns the reduced numerator polynomial of `x`. *)
  val Numerator : 'a uni_elt -> 'a PolyCtx.poly

  (* `Denominator x` returns the canonical monic denominator polynomial of `x`. *)
  val Denominator : 'a uni_elt -> 'a PolyCtx.poly

  (* `Add (f, a, b)` returns `a + b` in `f`. *)
  val Add : 'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt

  (* `Sub (f, a, b)` returns `a - b` in `f`. *)
  val Sub : 'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt

  (* `Mul (f, a, b)` returns `a * b` in `f`. *)
  val Mul : 'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt

  (* `ExactQuotient (f, a, b)` returns `a / b` in `f`.

     Equivalents: Magma V2.30 `ExactQuotient`, `/` (`FldFunRat`). *)
  val ExactQuotient : 'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt

  (* `Derivative (f, a)` computes `da / dt` in `f`. *)
  val Derivative : 'a uni_field * 'a uni_elt -> 'a uni_elt

  (* `Evaluate (f, a, pt)` evaluates `a(pt)` in the base field. *)
  val Evaluate : 'a uni_field * 'a uni_elt * 'a -> 'a

  (* `Substitute (f, a, g)` evaluates `a(g(t))` in `f`. *)
  val Substitute : 'a uni_field * 'a uni_elt * 'a uni_elt -> 'a uni_elt

  (* `ValuationAtPoly (f, a, p)` computes `v_p(a)`. *)
  val ValuationAtPoly : 'a uni_field * 'a uni_elt * 'a PolyCtx.poly -> int

  (* `ValuationAtInfinity (f, a)` computes `deg(den a) - deg(num a)`. *)
  val ValuationAtInfinity : 'a uni_field * 'a uni_elt -> int

  (* `PartialFractionDecomposition (f, a)` decomposes `a` into irreducible partial fractions. *)
  val PartialFractionDecomposition : 'a uni_field * 'a uni_elt -> 'a partial_fraction

  (* `PartialFractionDecompositionSqf (f, a)` decomposes `a` into square-free partial fractions. *)
  val PartialFractionDecompositionSqf : 'a uni_field * 'a uni_elt -> 'a partial_fraction

  (* `Automorphism (f, coeffs)` constructs a Mobius automorphism `t |-> (a*t + b)/(c*t + d)` in `PGL_2(K)`. *)
  val Automorphism : 'a uni_field * {a : 'a, b : 'a, c : 'a, d : 'a} -> 'a pgl2_auto

  (* `ApplyAutomorphism (f, s, x)` applies Mobius automorphism `s` to `x`. *)
  val ApplyAutomorphism : 'a uni_field * 'a pgl2_auto * 'a uni_elt -> 'a uni_elt

  (* `ComposeAutomorphism (f, s1, s2)` composes `s1` and `s2` in `PGL_2(K)`. *)
  val ComposeAutomorphism : 'a uni_field * 'a pgl2_auto * 'a pgl2_auto -> 'a pgl2_auto

  (* `InvertAutomorphism (f, s)` returns `s^-1` in `PGL_2(K)`. *)
  val InvertAutomorphism : 'a uni_field * 'a pgl2_auto -> 'a pgl2_auto

  (* `MultiGenerator (f, idx)` returns the `idx`-th indeterminate of multivariate `f`. *)
  val MultiGenerator : 'a multi_field * int -> 'a multi_elt

  (* `MultiAdd (f, a, b)` returns `a + b` in multivariate `f`. *)
  val MultiAdd : 'a multi_field * 'a multi_elt * 'a multi_elt -> 'a multi_elt

  (* `MultiMul (f, a, b)` returns `a * b` in multivariate `f`. *)
  val MultiMul : 'a multi_field * 'a multi_elt * 'a multi_elt -> 'a multi_elt

  (* `MultiDiv (f, a, b)` returns `a / b` in multivariate `f`. *)
  val MultiDiv : 'a multi_field * 'a multi_elt * 'a multi_elt -> 'a multi_elt

  (* `FieldContext f` exposes univariate `f` as a `RingCtx.field_ctx`. *)
  val FieldContext : 'a uni_field -> 'a uni_elt RingCtx.field_ctx
end

(* Magma V2.30 Algebraic Function Fields compatibility facade (`H46`).

   Area: Mathematics

   Equivalents: Magma V2.30 H46 `FunctionField`, `ext`, `Degree`, `Genus`,
   `ExactConstantField`, `Discriminant`, `EquationOrderFinite`,
   `MaximalOrderFinite`, `MaximalOrderInfinite`, `Different`, `Places`,
   `InfinitePlaces`, `Valuation`, `UniformizingElement`, `ResidueClassField`,
   `Expand`, `Divisor`, `CanonicalDivisor`, `Differential`, `Residue`,
   `Cartier`, `RiemannRochSpace`, `Dimension`, `GapNumbers`,
   `WeierstrassPlaces`, `Automorphisms`, `ClassGroup`, `ClassNumber`,
   `LPolynomial`, `ZetaFunction`, `SUnitGroup`, `Regulator`. *)
signature MAGMA_FLD_FUN_G =
sig
  (* Resource budget matching `FunFieldBudget.t`. *)
  type budget = FunFieldBudget.t

  (* Algebraic function field handle (`AlgFunField.field`). *)
  type 'a fld

  (* Element of an algebraic function field (`AlgFunField.elt`). *)
  type 'a elt

  (* Finite or infinite order (`FunOrder.order`). *)
  type 'a ord

  (* Fractional order ideal (`FunOrder.ideal`). *)
  type 'a idl

  (* Finite or infinite place (`Places.place`). *)
  type 'a place

  (* Residue field element (`Places.res_elt`). *)
  type 'a res_elt

  (* Divisor (`Divisor.divisor`). *)
  type 'a div_elt

  (* Algebraic differential (`Divisor.differential`). *)
  type 'a diff_elt

  (* Default resource budget for algebraic function fields. *)
  val DefaultBudget : budget

  (* `FunctionFieldFiniteField (bdg, ffCtx, defPoly, names)` constructs `F_q(x)[y]/(defPoly)`. *)
  val FunctionFieldFiniteField :
      budget * 'a RingCtx.finite_field_ctx * 'a RatFunc.rfrac PolyCtx.poly * {xName : string, yName : string}
      -> 'a fld

  (* `FunctionFieldRat (bdg, defPoly, names)` constructs `Q(x)[y]/(defPoly)`. *)
  val FunctionFieldRat :
      budget * Rational.t RatFunc.rfrac PolyCtx.poly * {xName : string, yName : string}
      -> Rational.t fld

  (* `FunctionField (bdg, baseCtx, defPoly, names)` constructs `K(x)[y]/(defPoly)`. *)
  val FunctionField :
      budget * 'a RingCtx.field_ctx * 'a RatFunc.rfrac PolyCtx.poly * {xName : string, yName : string}
      -> 'a fld

  (* `Extend (base, relPoly, genName)` builds tower `base[z]/(relPoly)`. *)
  val Extend : 'a fld * 'a elt PolyCtx.poly * string -> 'a AlgFunField.tower_ext

  (* `Degree f` returns `[F : K(x)]`. *)
  val Degree : 'a fld -> int

  (* `Genus f` returns the geometric genus `g(F)`. *)
  val Genus : 'a fld -> int

  (* `ExactConstantField f` returns exact constant field information for `f`. *)
  val ExactConstantField : 'a fld -> 'a AlgFunField.constant_field_info

  (* `Discriminant f` returns the defining polynomial discriminant in `K(x)`. *)
  val Discriminant : 'a fld -> 'a RatFunc.rfrac

  (* `IsSeparable f` tests whether `f / K(x)` is separable. *)
  val IsSeparable : 'a fld -> bool

  (* `IsGlobal f` tests whether `f` is defined over a finite constant field. *)
  val IsGlobal : 'a fld -> bool

  (* `Generator f` returns `y` in `f`. *)
  val Generator : 'a fld -> 'a elt

  (* `BaseGenerator f` returns `x` in `f`. *)
  val BaseGenerator : 'a fld -> 'a elt

  (* `Norm (f, a)` computes `N_{F/K(x)}(a)`. *)
  val Norm : 'a fld * 'a elt -> 'a RatFunc.rfrac

  (* `Trace (f, a)` computes `Tr_{F/K(x)}(a)`. *)
  val Trace : 'a fld * 'a elt -> 'a RatFunc.rfrac

  (* `MinimalPolynomial (f, a)` computes the minimal polynomial of `a` over `K(x)`. *)
  val MinimalPolynomial : 'a fld * 'a elt -> 'a RatFunc.rfrac PolyCtx.poly

  (* `RepresentationMatrix (f, a)` returns the row-convention multiplication matrix of `a` over `K(x)`. *)
  val RepresentationMatrix : 'a fld * 'a elt -> 'a RatFunc.rfrac MatCtx.mat

  (* `EquationOrderFinite f` returns `K[x][y_int]`. *)
  val EquationOrderFinite : 'a fld -> 'a ord

  (* `EquationOrderInfinite f` returns `K[1/x][y_oo]`. *)
  val EquationOrderInfinite : 'a fld -> 'a ord

  (* `MaximalOrderFinite f` computes `O_{F,fin}` over `K[x]`. *)
  val MaximalOrderFinite : 'a fld -> 'a ord

  (* `MaximalOrderInfinite f` computes `O_{F,oo}` over `K[1/x]`. *)
  val MaximalOrderInfinite : 'a fld -> 'a ord

  (* `Different ord` returns the different ideal of maximal order `ord`. *)
  val Different : 'a ord -> 'a idl

  (* `InfinitePlaces f` returns all infinite places of `f`. *)
  val InfinitePlaces : 'a fld -> 'a place list

  (* `Decomposition (f, polyOpt)` decomposes `polyOpt` (`NONE` for infinity) into `[(P, e_P)]`. *)
  val Decomposition : 'a fld * 'a PolyCtx.poly option -> ('a place * int) list

  (* `Places (f, d)` returns all places of degree `d` of global `f / F_q`. *)
  val Places : 'a fld * int -> 'a place list

  (* `RationalPlaces f` returns all degree-1 places of global `f / F_q`. *)
  val RationalPlaces : 'a fld -> 'a place list

  (* `Zeros (f, a)` returns all zero places and orders of `a`. *)
  val Zeros : 'a fld * 'a elt -> ('a place * int) list

  (* `Poles (f, a)` returns all pole places and orders of `a`. *)
  val Poles : 'a fld * 'a elt -> ('a place * int) list

  (* `Valuation (p, a)` returns `v_p(a)`. *)
  val Valuation : 'a place * 'a elt -> int

  (* `UniformizingElement p` returns a local uniformizer at `p`. *)
  val UniformizingElement : 'a place -> 'a elt

  (* `ResidueClassField p` exposes `kappa(p)` as a `RingCtx.field_ctx`. *)
  val ResidueClassField : 'a place -> 'a res_elt RingCtx.field_ctx

  (* `Evaluate (p, a)` evaluates `a mod p` in `kappa(p)`. *)
  val Evaluate : 'a place * 'a elt -> 'a res_elt

  (* `Expand (p, a, prec)` computes the local Laurent series expansion of `a` at `p`. *)
  val Expand : 'a place * 'a elt * int -> 'a res_elt PowerSeries.ser

  (* `DivisorFromList (f, terms)` constructs divisor `sum n_P * P`. *)
  val DivisorFromList : 'a fld * ('a place * int) list -> 'a div_elt

  (* `PrincipalDivisor (f, a)` computes `div(a)`. *)
  val PrincipalDivisor : 'a fld * 'a elt -> 'a div_elt

  (* `CanonicalDivisor f` computes `K_F = div(dx)`. *)
  val CanonicalDivisor : 'a fld -> 'a div_elt

  (* `DifferentDivisor f` computes `Diff(F / K(x))`. *)
  val DifferentDivisor : 'a fld -> 'a div_elt

  (* `Differential (f, a)` constructs `a * dx`. *)
  val Differential : 'a fld * 'a elt -> 'a diff_elt

  (* `Residue (w, p)` computes the exact local residue `res_p(w)`. *)
  val Residue : 'a diff_elt * 'a place -> 'a res_elt

  (* `Cartier w` applies the Cartier operator in char `p > 0`. *)
  val Cartier : 'a diff_elt -> 'a diff_elt

  (* `RiemannRochSpace d` computes `L(d)` via Hess's algorithm. *)
  val RiemannRochSpace : 'a div_elt -> 'a RiemannRoch.rr_space

  (* `Dimension d` returns `l(d) = dim L(d)`. *)
  val Dimension : 'a div_elt -> int

  (* `IndexOfSpeciality d` returns `i(d) = l(K_F - d)`. *)
  val IndexOfSpeciality : 'a div_elt -> int

  (* `GapNumbers p` returns the Weierstrass gap sequence at `p`. *)
  val GapNumbers : 'a place -> int list

  (* `WeierstrassPlaces f` computes all Weierstrass places of `f`. *)
  val WeierstrassPlaces : 'a fld -> ('a place * int) list

  (* `IsPrincipalDivisor d` returns `(true, SOME alpha)` if `d = div(alpha)`, else `(false, NONE)`. *)
  val IsPrincipalDivisor : 'a div_elt -> bool * 'a elt option

  (* `Automorphisms f` enumerates `K`-automorphisms of `f`. *)
  val Automorphisms : 'a fld -> 'a RiemannRoch.field_auto list

  (* `ClassGroup f` computes `Pic^0(F / F_q)` for global function field `f`. *)
  val ClassGroup : 'a fld -> 'a FunClassGroup.class_group

  (* `ClassNumber f` returns `h_F = |Pic^0(F)|`. *)
  val ClassNumber : 'a fld -> IntInf.int

  (* `LPolynomial f` computes the numerator `L`-polynomial `L_F(T)`. *)
  val LPolynomial : 'a fld -> IntPoly.t

  (* `ZetaFunction f` returns the zeta function data of global `f / F_q`. *)
  val ZetaFunction : 'a fld -> FunClassGroup.zeta_data

  (* `SUnitGroup (f, places)` computes the `S`-unit group `O_{F,S}^*`. *)
  val SUnitGroup : 'a fld * 'a place list -> 'a FunClassGroup.s_unit_group

  (* `Regulator (f, places)` computes the exact `S`-regulator of `f`. *)
  val Regulator : 'a fld * 'a place list -> IntInf.int
end

(* Magma V2.30 Global Function Field Class Field Theory, Witt Vectors, and
   Drinfeld Modules compatibility facade (`H47`).

   Area: Mathematics

   Equivalents: Magma V2.30 H47 `RayResidueRing`, `RayClassGroup`,
   `AbelianExtension`, `Conductor`, `ArtinMap`, `NormGroup`, `KummerExtension`,
   `ArtinSchreierExtension`, `WittRing`, `WittVector`, `Frobenius`,
   `Verschiebung`, `TeichmullerLift`, `OrePolynomialRing`, `CarlitzModule`,
   `HayesModule`, `DrinfeldModule`, `TorsionPolynomial`, `jInvariant`. *)
signature MAGMA_FLD_FUN_AB =
sig
  (* Ray divisor class group (`FunCft.ray_class_group`). *)
  type 'a ray_class_group = 'a FunCft.ray_class_group

  (* Abelian function field extension (`FunCft.abelian_ext`). *)
  type 'a abelian_ext = 'a FunCft.abelian_ext

  (* Length-`n` `p`-typical Witt ring (`WittRing.ring`). *)
  type 'a witt_ring

  (* Witt vector (`WittRing.vec`). *)
  type 'a witt_vec

  (* Twisted Ore polynomial ring (`DrinfeldMod.ore_ring`). *)
  type 'a ore_ring

  (* Twisted Ore polynomial (`DrinfeldMod.ore_poly`). *)
  type 'a ore_poly

  (* Drinfeld module (`DrinfeldMod.module`). *)
  type ('k, 'a) drinfeld_mod

  (* `RayResidueRing (f, m)` computes `(O_m / m)^*`. *)
  val RayResidueRing : 'a AlgFunField.field * 'a Divisor.divisor -> AbelianGroup.t

  (* `RayClassGroup (f, m)` computes `Cl_m(F)` modulo effective divisor `m`. *)
  val RayClassGroup : 'a AlgFunField.field * 'a Divisor.divisor -> 'a ray_class_group

  (* `AbelianExtension (rcg, subGens)` constructs class field `E / F` for `rcg / <subGens>`. *)
  val AbelianExtension : 'a ray_class_group * AbelianGroup.elt list -> 'a abelian_ext

  (* `Conductor ext` returns the minimal conductor divisor `f(E / F)`. *)
  val Conductor : 'a abelian_ext -> 'a Divisor.divisor

  (* `ArtinMap (ext, d)` evaluates `(d, E / F)` in `Gal(E / F)`. *)
  val ArtinMap : 'a abelian_ext * 'a Divisor.divisor -> AbelianGroup.elt

  (* `NormGroup (tower, m)` computes the norm subgroup of finite abelian tower `E / F`. *)
  val NormGroup : 'a AlgFunField.tower_ext * 'a Divisor.divisor -> {rcg : 'a ray_class_group, normSubgroup : AbelianGroup.subgroup}

  (* `KummerExtension (f, n, a, genName)` constructs cyclic Kummer extension `F(a^(1/n))`. *)
  val KummerExtension : 'a AlgFunField.field * int * 'a AlgFunField.elt * string -> 'a AlgFunField.tower_ext

  (* `ArtinSchreierExtension (f, a, genName)` constructs cyclic degree-`p` Artin-Schreier extension. *)
  val ArtinSchreierExtension : 'a AlgFunField.field * 'a AlgFunField.elt * string -> 'a AlgFunField.tower_ext

  (* `ExplicitFunctionField (ext, genName)` realizes abelian class field `ext` explicitly. *)
  val ExplicitFunctionField : 'a abelian_ext * string -> 'a AlgFunField.tower_ext

  (* `WittRing (bdg, baseCtx, p, len)` constructs `W_len(R)` at prime `p`. *)
  val WittRing : FunFieldBudget.t * 'a RingCtx.ring_ctx * IntInf.int * int -> 'a witt_ring

  (* `WittVector (w, cs)` constructs a Witt vector from length-`len` component vector `cs`. *)
  val WittVector : 'a witt_ring * 'a vector -> 'a witt_vec

  (* `WittAdd (w, a, b)` computes Witt vector sum `a + b`. *)
  val WittAdd : 'a witt_ring * 'a witt_vec * 'a witt_vec -> 'a witt_vec

  (* `WittMul (w, a, b)` computes Witt vector product `a * b`. *)
  val WittMul : 'a witt_ring * 'a witt_vec * 'a witt_vec -> 'a witt_vec

  (* `WittFrobenius (w, a)` applies the Witt Frobenius `F`. *)
  val WittFrobenius : 'a witt_ring * 'a witt_vec -> 'a witt_vec

  (* `WittVerschiebung (w, a)` applies the Verschiebung shift `V`. *)
  val WittVerschiebung : 'a witt_ring * 'a witt_vec -> 'a witt_vec

  (* `WittTeichmullerLift (w, a)` returns `[a] = (a, 0, ..., 0)` in `W_n(R)`. *)
  val WittTeichmullerLift : 'a witt_ring * 'a -> 'a witt_vec

  (* `WittGhostComponents (w, v)` computes the ghost vector of `v`. *)
  val WittGhostComponents : 'a witt_ring * 'a witt_vec -> 'a vector

  (* `ArtinSchreierWittExtension (f, a, genName)` builds the cyclic `p^n`-extension defined by `F(y) - y = a`. *)
  val ArtinSchreierWittExtension : 'a AlgFunField.field * 'a AlgFunField.elt witt_vec * string -> 'a AlgFunField.tower_ext

  (* `OrePolynomialRing (fctx, qPower, tauName)` constructs twisted ring `K{tau}`. *)
  val OrePolynomialRing : 'a RingCtx.field_ctx * IntInf.int * string -> 'a ore_ring

  (* `CarlitzModule (ffCtx, varName)` constructs the rank-1 Carlitz module over `F_q(T)`. *)
  val CarlitzModule : 'k RingCtx.finite_field_ctx * string -> ('k, 'k RatFunc.rfrac) drinfeld_mod

  (* `HayesModule (f, signNorm)` constructs a sign-normalized rank-1 Hayes-Drinfeld module. *)
  val HayesModule : 'k AlgFunField.field * 'k -> ('k, 'k AlgFunField.elt) drinfeld_mod

  (* `DrinfeldRank m` returns the rank `r >= 1` of Drinfeld module `m`. *)
  val DrinfeldRank : ('k, 'a) drinfeld_mod -> int

  (* `TorsionPolynomial (bdg, m, a)` computes the additive `a`-torsion polynomial `Phi_a(X)`. *)
  val TorsionPolynomial : FunFieldBudget.t * ('k, 'a) drinfeld_mod * 'k PolyCtx.poly -> 'a PolyCtx.poly

  (* `PrimitiveTorsionPolynomial (bdg, m, a)` computes the primitive `a`-torsion polynomial. *)
  val PrimitiveTorsionPolynomial : FunFieldBudget.t * ('k, 'a) drinfeld_mod * 'k PolyCtx.poly -> 'a PolyCtx.poly

  (* `CarlitzRayClassField (bdg, ffCtx, modPoly, names)` constructs `F_q(T)(Lambda[modPoly])`. *)
  val CarlitzRayClassField :
      FunFieldBudget.t * 'a RingCtx.finite_field_ctx * 'a PolyCtx.poly * {xName : string, yName : string}
      -> 'a AlgFunField.field

  (* `jInvariant (fctx, m)` returns the `j`-invariant of rank-2 Drinfeld module `m`. *)
  val jInvariant : 'a RingCtx.field_ctx * ('k, 'a) drinfeld_mod -> 'a
end
