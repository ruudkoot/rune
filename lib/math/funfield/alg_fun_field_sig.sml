(* Algebraic function fields `F = K(x)[y]/(f(x, y))` and relative towers
   `F / E / K(x)` over finite fields, rationals, and general exact fields,
   supporting exact element arithmetic, norm, trace, minimal polynomials,
   representation matrices, discriminants, separability, exact constant fields,
   genus, and `RingCtx.field_ctx` adapters.

   Area: Mathematics

   Equivalents: Magma V2.30 H46 `FunctionField`, `ext`, `Degree`, `Genus`,
   `ExactConstantField`, `Discriminant`, `IsSeparable`, `Norm`, `Trace`,
   `MinimalPolynomial`, `RepresentationMatrix`, `Differentiation`. *)
signature ALG_FUN_FIELD =
sig
  (* ---- Types ---- *)

  (* Handle for an algebraic function field `F = K(x)[y]/(f(x, y))`. *)
  type 'a field

  (* Element of an algebraic function field represented in the power basis `1, y, ..., y^(n-1)` over `K(x)`. *)
  type 'a elt

  (* Exact constant field `K_tilde = O_{F,fin} cap O_{F,oo}` inside `F`. *)
  type 'a constant_field_info = {
    degree : int,                   (* Constant field extension degree `[K_tilde : K]`. *)
    basis : 'a elt vector,          (* `K`-basis of `K_tilde` inside `F`. *)
    generator : 'a elt,             (* Primitive generator of `K_tilde` over `K`. *)
    minPoly : 'a PolyCtx.poly       (* Monic irreducible minimal polynomial of `generator` over `K`. *)
  }

  (* Relative extension tower `F / E / K(x)` presented over a primitive absolute generator together with the embedding `E -> F`. *)
  type 'a tower_ext = {
    baseField : 'a field,                       (* Intermediate algebraic function field `E`. *)
    extField : 'a field,                        (* Absolute representation of the top function field `F`. *)
    embed : ('a elt, 'a elt) MathMap.hom,       (* Field embedding `E -> F`. *)
    relGen : 'a elt,                            (* Image of the relative generator `z` in `F`. *)
    relDegree : int                             (* Relative degree `[F : E]`. *)
  }

  (* ---- Field construction ---- *)

  (* `createFiniteField (bdg, ffCtx, defPoly, names)` builds `F = F_q(x)[y]/(defPoly)` over finite field `ffCtx`.

     Raises: `MathError.Error` with `Domain`, `NotIrreducible`, or `Budget` on invalid defining polynomial.

     Equivalents: Magma V2.30 H46 `FunctionField(f)`. *)
  val createFiniteField :
      FunFieldBudget.t
      * 'a RingCtx.finite_field_ctx
      * 'a RatFunc.rfrac PolyCtx.poly
      * {xName : string, yName : string}
      -> 'a field

  (* `createFiniteFieldPoly (bdg, ffCtx, defPoly, names)` builds `F_q(x)[y]/(defPoly)` from a polynomial in `F_q[x][y]`.

     Raises: `MathError.Error` with `Domain`, `NotIrreducible`, or `Budget` on invalid defining polynomial. *)
  val createFiniteFieldPoly :
      FunFieldBudget.t
      * 'a RingCtx.finite_field_ctx
      * 'a PolyCtx.poly PolyCtx.poly
      * {xName : string, yName : string}
      -> 'a field

  (* `createRat (bdg, defPoly, names)` builds `F = Q(x)[y]/(defPoly)` over the rational numbers.

     Raises: `MathError.Error` with `Domain`, `NotIrreducible`, or `Budget` on invalid defining polynomial.

     Equivalents: Magma V2.30 H46 `FunctionField(f)`. *)
  val createRat :
      FunFieldBudget.t
      * Rational.t RatFunc.rfrac PolyCtx.poly
      * {xName : string, yName : string}
      -> Rational.t field

  (* `createRatPoly (bdg, defPoly, names)` builds `Q(x)[y]/(defPoly)` from a polynomial in `Q[x][y]`.

     Raises: `MathError.Error` with `Domain`, `NotIrreducible`, or `Budget` on invalid defining polynomial. *)
  val createRatPoly :
      FunFieldBudget.t
      * Rational.t PolyCtx.poly PolyCtx.poly
      * {xName : string, yName : string}
      -> Rational.t field

  (* `create (bdg, baseCtx, defPoly, names)` builds `F = K(x)[y]/(defPoly)` over an arbitrary exact field `baseCtx`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `defPoly` has degree `< 1` or exceeds `bdg`. *)
  val create :
      FunFieldBudget.t
      * 'a RingCtx.field_ctx
      * 'a RatFunc.rfrac PolyCtx.poly
      * {xName : string, yName : string}
      -> 'a field

  (* `createWithFactor (bdg, baseCtx, factorUni, defPoly, names)` builds `K(x)[y]/(defPoly)` with univariate base factorizer `factorUni`.

     Raises: `MathError.Error` with `Domain` or `Budget` on invalid inputs. *)
  val createWithFactor :
      FunFieldBudget.t
      * 'a RingCtx.field_ctx
      * ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
      * 'a RatFunc.rfrac PolyCtx.poly
      * {xName : string, yName : string}
      -> 'a field

  (* `fromBivariateFiniteField (bdg, ffCtx, poly, vars)` builds `F_q(x)[y]/(poly(x, y))` from bivariate polynomial `poly`.

     Raises: `MathError.Error` with `Domain`, `NotIrreducible`, or `Budget` on invalid bivariate polynomial. *)
  val fromBivariateFiniteField :
      FunFieldBudget.t
      * 'a RingCtx.finite_field_ctx
      * 'a MPoly.mpoly
      * {xVar : int, yVar : int}
      -> 'a field

  (* `fromBivariateRat (bdg, poly, vars)` builds `Q(x)[y]/(poly(x, y))` from bivariate rational polynomial `poly`.

     Raises: `MathError.Error` with `Domain`, `NotIrreducible`, or `Budget` on invalid bivariate polynomial. *)
  val fromBivariateRat :
      FunFieldBudget.t
      * Rational.t MPoly.mpoly
      * {xVar : int, yVar : int}
      -> Rational.t field

  (* `extend (base, relPoly, genName)` constructs tower `F = base[z]/(relPoly(z))` and returns its primitive absolute model and embedding.

     Raises: `MathError.Error` with `Domain`, `NotIrreducible`, or `Budget` on invalid relative polynomial.

     Equivalents: Magma V2.30 H46 `ext<E | relPoly>`. *)
  val extend : 'a field * 'a elt PolyCtx.poly * string -> 'a tower_ext

  (* ---- Field inspection and structural invariants ---- *)

  (* `budget f` returns the resource budget attached to `f`. *)
  val budget : 'a field -> FunFieldBudget.t

  (* `baseCtx f` returns the base constant field `RingCtx.field_ctx` of `f`. *)
  val baseCtx : 'a field -> 'a RingCtx.field_ctx

  (* `baseRatFuncCtx f` returns the `RingCtx.field_ctx` of the underlying rational function field `K(x)`. *)
  val baseRatFuncCtx : 'a field -> 'a RatFunc.rfrac RingCtx.field_ctx

  (* `finiteFieldOpt f` returns `SOME ffCtx` when `f` is a global function field over `F_q`, else `NONE`. *)
  val finiteFieldOpt : 'a field -> 'a RingCtx.finite_field_ctx option

  (* `varNames f` returns the base and algebraic generator names `{xName, yName}`. *)
  val varNames : 'a field -> {xName : string, yName : string}

  (* `degree f` returns the extension degree `[F : K(x)]`.

     Equivalents: Magma V2.30 H46 `Degree`. *)
  val degree : 'a field -> int

  (* `definingPoly f` returns the monic defining polynomial `f(y) in K(x)[y]`.

     Equivalents: Magma V2.30 H46 `DefiningPolynomial`. *)
  val definingPoly : 'a field -> 'a RatFunc.rfrac PolyCtx.poly

  (* `integralDefiningPoly f` returns the monic integral defining polynomial `f_int(x, y_int) in K[x][y]`. *)
  val integralDefiningPoly : 'a field -> 'a PolyCtx.poly PolyCtx.poly

  (* `integralScale f` returns the monic polynomial `D(x) in K[x]` such that `y_int = D(x) * y`. *)
  val integralScale : 'a field -> 'a PolyCtx.poly

  (* `infiniteDefiningPoly f` returns the monic infinite defining polynomial `f_oo(u, y_oo) in K[u][y]` with `u = 1/x`. *)
  val infiniteDefiningPoly : 'a field -> 'a PolyCtx.poly PolyCtx.poly

  (* `infiniteScaleExp f` returns `k >= 0` such that `y_oo = x^(-k) * y_int`. *)
  val infiniteScaleExp : 'a field -> int

  (* `discriminant f` returns the polynomial discriminant `Disc_y(definingPoly f)` in `K(x)`.

     Equivalents: Magma V2.30 H46 `Discriminant`. *)
  val discriminant : 'a field -> 'a RatFunc.rfrac

  (* `isSeparable f` returns `true` iff `f / K(x)` is a separable extension (`df/dy <> 0`).

     Equivalents: Magma V2.30 H46 `IsSeparable`. *)
  val isSeparable : 'a field -> bool

  (* `isGlobal f` returns `true` iff the base constant field is a finite field `F_q`.

     Equivalents: Magma V2.30 H46 `IsGlobal`. *)
  val isGlobal : 'a field -> bool

  (* `exactConstantField f` computes the exact constant field `K_tilde = O_{F,fin} cap O_{F,oo}` inside `f`.

     Raises: `MathError.Error` with `Unsupported` if `f` is inseparable or lacks a required base factorizer.

     Equivalents: Magma V2.30 H46 `ExactConstantField`. *)
  val exactConstantField : 'a field -> 'a constant_field_info

  (* `exactConstantDegree f` returns the degree `[K_tilde : K]` of the exact constant field of `f`.

     Equivalents: Magma V2.30 H46 `DegreeOfExactConstantField`. *)
  val exactConstantDegree : 'a field -> int

  (* `genus f` computes the exact geometric genus `g(F)` via Hurwitz's formula over finite and infinite maximal orders.

     Raises: `MathError.Error` with `Unsupported` if `f` is inseparable or lacks a required base factorizer.

     Equivalents: Magma V2.30 H46 `Genus`. *)
  val genus : 'a field -> int

  (* `factorBasePoly (f, p)` factors univariate polynomial `p in K[t]` into `(leadCoeff, [(irredMonic, mult)])`.

     Raises: `MathError.Error` with `Domain` if `p` is zero or `Unsupported` if no factorizer is attached. *)
  val factorBasePoly : 'a field * 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list

  (* `factorExtPoly (f, modPoly, p)` factors `p` over the finite residue extension `K[t]/(modPoly)`.

     Raises: `MathError.Error` with `Domain`, `NotIrreducible`, or `Unsupported` on invalid inputs or missing factorizer. *)
  val factorExtPoly :
      'a field * 'a PolyCtx.poly * 'a PolyCtx.poly PolyCtx.poly
      -> 'a PolyCtx.poly * ('a PolyCtx.poly PolyCtx.poly * int) list

  (* ---- Element construction and exact arithmetic ---- *)

  (* `zero f` returns `0` in `f`. *)
  val zero : 'a field -> 'a elt

  (* `one f` returns `1` in `f`. *)
  val one : 'a field -> 'a elt

  (* `baseGen f` returns the separating base element `x` in `f`. *)
  val baseGen : 'a field -> 'a elt

  (* `gen f` returns the algebraic generator `y` of `f`. *)
  val gen : 'a field -> 'a elt

  (* `fromBase (f, c)` embeds base field scalar `c in K` into `f`. *)
  val fromBase : 'a field * 'a -> 'a elt

  (* `fromBasePoly (f, p)` embeds polynomial `p(x) in K[x]` into `f`. *)
  val fromBasePoly : 'a field * 'a PolyCtx.poly -> 'a elt

  (* `fromRatFunc (f, r)` embeds rational function `r(x) in K(x)` into `f`. *)
  val fromRatFunc : 'a field * 'a RatFunc.rfrac -> 'a elt

  (* `fromCoeffs (f, cs)` constructs `sum cs[i] * y^i` from coefficients in `K(x)` (reducing modulo `definingPoly f`). *)
  val fromCoeffs : 'a field * 'a RatFunc.rfrac vector -> 'a elt

  (* `toCoeffs (f, a)` returns the length-`degree f` coefficient vector of `a` in `1, y, ..., y^(n-1)` over `K(x)`.

     Equivalents: Magma V2.30 H46 `Eltseq`. *)
  val toCoeffs : 'a field * 'a elt -> 'a RatFunc.rfrac vector

  (* `isZero (f, a)` returns `true` iff `a = 0` in `f`. *)
  val isZero : 'a field * 'a elt -> bool

  (* `equal (f, a, b)` tests exact equality `a = b` in `f`. *)
  val equal : 'a field * 'a elt * 'a elt -> bool

  (* `compare (f, a, b)` returns a canonical total order on elements of `f`. *)
  val compare : 'a field * 'a elt * 'a elt -> order

  (* `add (f, a, b)` returns `a + b` in `f`. *)
  val add : 'a field * 'a elt * 'a elt -> 'a elt

  (* `sub (f, a, b)` returns `a - b` in `f`. *)
  val sub : 'a field * 'a elt * 'a elt -> 'a elt

  (* `neg (f, a)` returns `-a` in `f`. *)
  val neg : 'a field * 'a elt -> 'a elt

  (* `mul (f, a, b)` returns `a * b` in `f`. *)
  val mul : 'a field * 'a elt * 'a elt -> 'a elt

  (* `inv (f, a)` returns `a^-1` in `f`.

     Raises: `MathError.Error` with `DivByZero` if `a = 0` or `NotIrreducible` if `definingPoly f` is reducible. *)
  val inv : 'a field * 'a elt -> 'a elt

  (* `divF (f, a, b)` returns `a / b` in `f`.

     Raises: `MathError.Error` with `DivByZero` if `b = 0`. *)
  val divF : 'a field * 'a elt * 'a elt -> 'a elt

  (* `pow (f, a, e)` computes `a^e` for signed integer exponent `e`.

     Raises: `MathError.Error` with `DivByZero` if `a = 0` and `e < 0`. *)
  val pow : 'a field * 'a elt * IntInf.int -> 'a elt

  (* `toString (f, a)` formats `a` in canonical ASCII notation. *)
  val toString : 'a field * 'a elt -> string

  (* ---- Representation matrices, norm, trace, minimal polynomials, and derivation ---- *)

  (* `representationMatrix (f, a)` returns the `n`-by-`n` matrix over `K(x)` whose `i`-th row represents `y^i * a` (Magma row-vector convention).

     Equivalents: Magma V2.30 H46 `RepresentationMatrix`. *)
  val representationMatrix : 'a field * 'a elt -> 'a RatFunc.rfrac MatCtx.mat

  (* `trace (f, a)` computes the field trace `Tr_{F/K(x)}(a)` in `K(x)`.

     Equivalents: Magma V2.30 H46 `Trace`. *)
  val trace : 'a field * 'a elt -> 'a RatFunc.rfrac

  (* `norm (f, a)` computes the field norm `N_{F/K(x)}(a)` in `K(x)`.

     Equivalents: Magma V2.30 H46 `Norm`. *)
  val norm : 'a field * 'a elt -> 'a RatFunc.rfrac

  (* `charPoly (f, a)` computes the monic characteristic polynomial of `a` over `K(x)`.

     Equivalents: Magma V2.30 H46 `CharacteristicPolynomial`. *)
  val charPoly : 'a field * 'a elt -> 'a RatFunc.rfrac PolyCtx.poly

  (* `minPoly (f, a)` computes the monic minimal polynomial of `a` over `K(x)`.

     Equivalents: Magma V2.30 H46 `MinimalPolynomial`. *)
  val minPoly : 'a field * 'a elt -> 'a RatFunc.rfrac PolyCtx.poly

  (* `derivBase (f, a)` computes the exact derivation `da / dx` in separable `f / K(x)`.

     Raises: `MathError.Error` with `Unsupported` if `f` is inseparable over `K(x)`.

     Equivalents: Magma V2.30 H46 `Differentiation`. *)
  val derivBase : 'a field * 'a elt -> 'a elt

  (* `relTrace (tower, a)` computes the relative trace `Tr_{F/E}(a)` in `E`. *)
  val relTrace : 'a tower_ext * 'a elt -> 'a elt

  (* `relNorm (tower, a)` computes the relative norm `N_{F/E}(a)` in `E`. *)
  val relNorm : 'a tower_ext * 'a elt -> 'a elt

  (* `relMinPoly (tower, a)` computes the monic relative minimal polynomial of `a` over `E`. *)
  val relMinPoly : 'a tower_ext * 'a elt -> 'a elt PolyCtx.poly

  (* `fieldCtx f` exposes `f` as a first-class `RingCtx.field_ctx`. *)
  val fieldCtx : 'a field -> 'a elt RingCtx.field_ctx
end
