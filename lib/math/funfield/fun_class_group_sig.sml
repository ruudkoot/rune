(* Global function field divisor class groups `Pic^0(F / F_q)`, `L`-polynomials
   and zeta functions via place counts and functional equation, principal
   divisor testing, and `S`-unit groups with exact regulators.

   Area: Mathematics

   Equivalents: Magma V2.30 H46 `ClassGroup`, `ClassNumber`, `LPolynomial`,
   `ZetaFunction`, `NumberOfPlacesOfDegreeOne`, `NumberOfPlacesOfDegreeExact`,
   `SUnitGroup`, `Regulator`, `IsPrincipal`. *)
signature FUN_CLASS_GROUP =
sig
  (* ---- Types ---- *)

  (* Computed degree-0 divisor class group `Pic^0(F / F_q)` with explicit maps to and from `Div^0(F)`. *)
  type 'a class_group = {
    field : 'a AlgFunField.field,                           (* Parent global function field `F / F_q`. *)
    group : AbelianGroup.t,                                 (* Finite abelian group structure `Pic^0(F)`. *)
    classNumber : IntInf.int,                               (* Exact class number `h_F = |Pic^0(F)|`. *)
    generators : 'a Divisor.divisor vector,                 (* Degree-0 divisor representatives of canonical generators. *)
    toDivisor : (AbelianGroup.elt, 'a Divisor.divisor) MathMap.hom, (* Representative lift `Pic^0(F) -> Div^0(F)`. *)
    fromDivisor : ('a Divisor.divisor, AbelianGroup.elt) MathMap.hom (* Discrete logarithm `Div^0(F) -> Pic^0(F)`. *)
  }

  (* Zeta function `Z_F(T) = L_F(T) / ((1 - T)(1 - q*T))` of a global function field `F / F_q`. *)
  type zeta_data = {
    constFieldOrder : IntInf.int,  (* Exact constant field size `q_tilde`. *)
    genus : int,                   (* Geometric genus `g(F)`. *)
    lPoly : IntPoly.t,             (* Numerator `L`-polynomial `L_F(T)` of degree `2*g`. *)
    denPoly : IntPoly.t,           (* Denominator `(1 - T)(1 - q_tilde * T)`. *)
    classNumber : IntInf.int       (* `L_F(1) = h_F`. *)
  }

  (* `S`-unit group `O_{F,S}^*` for a finite nonempty set of places `S`. *)
  type 'a s_unit_group = {
    field : 'a AlgFunField.field,                             (* Parent global function field. *)
    places : 'a Places.place vector,                          (* Defining finite nonempty place set `S`. *)
    group : AbelianGroup.t,                                   (* `Z^(|S|-1) (+) F_{q_tilde}^*`. *)
    fundamentalUnits : 'a AlgFunField.elt vector,             (* Independent fundamental `S`-units generating the free part. *)
    torsionGen : 'a AlgFunField.elt,                          (* Generator of the cyclic constant-field unit group. *)
    regulator : IntInf.int,                                   (* Exact `S`-regulator `R_S`. *)
    toElement : (AbelianGroup.elt, 'a AlgFunField.elt) MathMap.hom (* Explicit homomorphism `G -> O_{F,S}^*`. *)
  }

  (* ---- Place counts, `L`-polynomials, and zeta functions ---- *)

  (* `numberOfPlacesOfDegree (f, d)` counts places of exact degree `d >= 1` over the exact constant field of global `f / F_q`.

     Raises: `MathError.Error` with `Domain`, `Unsupported`, or `Budget` on invalid `d`, non-global `f`, or budget overflow.

     Equivalents: Magma V2.30 H46 `NumberOfPlacesOfDegreeExact`. *)
  val numberOfPlacesOfDegree : 'a AlgFunField.field * int -> IntInf.int

  (* `lPolynomial f` computes the exact numerator `L`-polynomial `L_F(T) in Z[T]` via place counts up to degree `g` and functional equation.

     Raises: `MathError.Error` with `Unsupported` or `Budget` on non-global `f` or budget overflow.

     Equivalents: Magma V2.30 H46 `LPolynomial`. *)
  val lPolynomial : 'a AlgFunField.field -> IntPoly.t

  (* `zetaFunction f` returns the complete rational zeta function `Z_F(T)` and class number `L_F(1)` of global `f / F_q`.

     Raises: `MathError.Error` with `Unsupported` or `Budget` on non-global `f` or budget overflow.

     Equivalents: Magma V2.30 H46 `ZetaFunction`. *)
  val zetaFunction : 'a AlgFunField.field -> zeta_data

  (* `classNumber f` returns the exact divisor class number `h_F = L_F(1) = |Pic^0(F)|`.

     Equivalents: Magma V2.30 H46 `ClassNumber`. *)
  val classNumber : 'a AlgFunField.field -> IntInf.int

  (* ---- Divisor class group `Pic^0(F / F_q)` ---- *)

  (* `classGroup f` computes `Pic^0(F / F_q)` via Hess's relation-lattice algorithm certified against `L_F(1)`.

     Raises: `MathError.Error` with `Unsupported` or `Budget` on non-global `f` or budget overflow.

     Equivalents: Magma V2.30 H46 `ClassGroup`. *)
  val classGroup : 'a AlgFunField.field -> 'a class_group

  (* `divisorClass (cg, d)` maps degree-`0` divisor `d` to its class in `cg`.

     Raises: `MathError.Error` with `Domain` if `Divisor.degree d <> 0`. *)
  val divisorClass : 'a class_group * 'a Divisor.divisor -> AbelianGroup.elt

  (* `isPrincipal (cg, d)` tests whether degree-`0` divisor `d` is principal, returning `SOME alpha` with `div(alpha) = d` or `NONE`.

     Equivalents: Magma V2.30 H46 `IsPrincipal`. *)
  val isPrincipal : 'a class_group * 'a Divisor.divisor -> 'a AlgFunField.elt option

  (* `divisorOrder (cg, d)` returns the exact finite order of degree-`0` divisor `d` in `Pic^0(F)`.

     Raises: `MathError.Error` with `Domain` if `Divisor.degree d <> 0`. *)
  val divisorOrder : 'a class_group * 'a Divisor.divisor -> IntInf.int

  (* ---- `S`-unit groups and regulators ---- *)

  (* `sUnitGroup (f, places)` computes the `S`-unit group `O_{F,S}^*` and exact regulator for nonempty `places`.

     Raises: `MathError.Error` with `Domain`, `Unsupported`, or `Budget` if `places` is empty, `f` is non-global, or budget is exceeded.

     Equivalents: Magma V2.30 H46 `SUnitGroup`, `Regulator`. *)
  val sUnitGroup : 'a AlgFunField.field * 'a Places.place list -> 'a s_unit_group

  (* `regulator (f, places)` returns the exact `S`-regulator of global `f / F_q` at nonempty `places`.

     Equivalents: Magma V2.30 H46 `Regulator`. *)
  val regulator : 'a AlgFunField.field * 'a Places.place list -> IntInf.int
end
