(* Magma V2.30 typed compatibility facades for Quaternion Algebras (`H95`) and
   Rational Curves and Conics (`H130`).

   Wraps `QuatAlg`, `CsAlg`, and `Conic` with exact Magma V2.30 intrinsic names.

   Area: Mathematics

   Equivalents: Magma V2.30 `H95` (`Quaternion Algebras`), `H130` (`Rational
   Curves and Conics`). *)

(* Magma V2.30 Quaternion Algebras compatibility facade (`H95`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H95` (`QuaternionAlgebra`, `QuaternionOrder`,
   `MaximalOrder`, `Discriminant`, `Level`, `RamifiedPlaces`, `HilbertSymbol`,
   `IsMatrixRing`, `IsDefinite`, `IsMaximal`, `IsEichler`, `pMaximalOrder`,
   `LeftIdealClasses`, `ClassNumber`, `Mass`, `Units`, `LeftOrder`,
   `RightOrder`, `Norm`, `Trace`, `Conjugate`, `ConnectingIdeal`,
   `IsIsomorphic`, `NormSpace`, `Conic`, `ThetaSeries`). *)
signature MAGMA_ALG_QUAT =
sig
  (* ---- Types ---- *)

  (* Quaternion algebra `(a, b)_Q` over `Q` (`QuatAlg.quat_q`, refined via `where type`). *)
  type quat_q

  (* Element of a quaternion algebra over `Q` (`QuatAlg.elt_q`, refined via `where type`). *)
  eqtype elt_q

  (* Full `Z`-order inside a quaternion algebra over `Q` (`QuatAlg.order_q`, refined via `where type`). *)
  type order_q

  (* Full fractional `Z`-ideal inside a quaternion algebra over `Q` (`QuatAlg.ideal_q`, refined via `where type`). *)
  type ideal_q

  (* Place of `Q`: finite prime or real infinity (`QuatAlg.q_place`). *)
  type q_place = QuatAlg.q_place

  (* Explicit matrix-ring isomorphism over `Q` (`QuatAlg.matrix_iso_q`). *)
  type matrix_iso_q = QuatAlg.matrix_iso_q

  (* Quaternion algebra `(a, b)_K` over a number field `K` (`QuatAlg.quat_nf`, refined via `where type`). *)
  type quat_nf

  (* Element of a quaternion algebra over `K` (`QuatAlg.elt_nf`, refined via `where type`). *)
  eqtype elt_nf

  (* Full `O_K`-order inside a quaternion algebra over `K` (`QuatAlg.order_nf`, refined via `where type`). *)
  type order_nf

  (* Full fractional `O_K`-ideal inside a quaternion algebra over `K` (`QuatAlg.ideal_nf`, refined via `where type`). *)
  type ideal_nf

  (* Place of number field `K` (`QuatAlg.nf_place`). *)
  type nf_place = QuatAlg.nf_place

  (* Explicit matrix-ring isomorphism over `K` (`QuatAlg.matrix_iso_nf`). *)
  type matrix_iso_nf = QuatAlg.matrix_iso_nf

  (* Quaternion algebra over rational function field `K(t)` (`'a QuatAlg.quat_fun`, refined via `where type`). *)
  type 'a quat_fun

  (* Element of a quaternion algebra over `K(t)` (`'a QuatAlg.elt_fun`, refined via `where type`). *)
  type 'a elt_fun

  (* Full `K[t]`-order inside a quaternion algebra over `K(t)` (`'a QuatAlg.order_fun`, refined via `where type`). *)
  type 'a order_fun

  (* Full fractional `K[t]`-ideal inside a quaternion algebra over `K(t)` (`'a QuatAlg.ideal_fun`, refined via `where type`). *)
  type 'a ideal_fun

  (* Place of rational function field `K(t)` (`'a QuatAlg.fun_place`). *)
  type 'a fun_place = 'a QuatAlg.fun_place

  (* Explicit matrix-ring isomorphism over `K(t)` (`'a QuatAlg.matrix_iso_fun`). *)
  type 'a matrix_iso_fun = 'a QuatAlg.matrix_iso_fun

  (* Central simple algebra handle (`CsAlg.t`, refined via `where type`). *)
  type csa

  (* Central simple algebra element (`CsAlg.elt`, refined via `where type`). *)
  eqtype csa_elt

  (* Central simple algebra full lattice (`CsAlg.lattice`, refined via `where type`). *)
  eqtype csa_lat

  (* Central simple algebra place (`CsAlg.place`). *)
  type csa_place = CsAlg.place

  (* ---- Quaternion algebras over `Q` ---- *)

  (* `QuaternionAlgebra (a, b)` constructs the quaternion algebra `(a, b)_Q` over `Q`. *)
  val QuaternionAlgebra : Rational.t * Rational.t -> quat_q

  (* `QuaternionAlgebraFromDisc (ramPrimes, ramInf)` constructs a quaternion algebra over `Q` from its ramified places. *)
  val QuaternionAlgebraFromDisc : IntInf.int list * bool -> quat_q

  (* `Parameters alg` returns the Hilbert symbol parameters `(a, b)` of `alg`. *)
  val Parameters : quat_q -> Rational.t * Rational.t

  (* `Zero alg` returns `0` in `alg`. *)
  val Zero : quat_q -> elt_q

  (* `One alg` returns `1` in `alg`. *)
  val One : quat_q -> elt_q

  (* `IGen alg` returns the generator `i` of `alg`. *)
  val IGen : quat_q -> elt_q

  (* `JGen alg` returns the generator `j` of `alg`. *)
  val JGen : quat_q -> elt_q

  (* `KGen alg` returns the generator `k = i*j` of `alg`. *)
  val KGen : quat_q -> elt_q

  (* `FromBase (alg, c)` embeds scalar `c in Q` into `alg`. *)
  val FromBase : quat_q * Rational.t -> elt_q

  (* `FromCoords (x0, x1, x2, x3)` builds `x0 + x1*i + x2*j + x3*k`. *)
  val FromCoords : Rational.t * Rational.t * Rational.t * Rational.t -> elt_q

  (* `Coordinates x` returns `(x0, x1, x2, x3)` for `x`. *)
  val Coordinates : elt_q -> Rational.t * Rational.t * Rational.t * Rational.t

  (* `Add (alg, x, y)` computes `x + y` in `alg`. *)
  val Add : quat_q * elt_q * elt_q -> elt_q

  (* `Sub (alg, x, y)` computes `x - y` in `alg`. *)
  val Sub : quat_q * elt_q * elt_q -> elt_q

  (* `Neg (alg, x)` computes `-x` in `alg`. *)
  val Neg : quat_q * elt_q -> elt_q

  (* `Scale (alg, c, x)` computes `c * x` in `alg`. *)
  val Scale : quat_q * Rational.t * elt_q -> elt_q

  (* `Mul (alg, x, y)` computes `x * y` in `alg`. *)
  val Mul : quat_q * elt_q * elt_q -> elt_q

  (* `Square (alg, x)` computes `x^2` in `alg`. *)
  val Square : quat_q * elt_q -> elt_q

  (* `Pow (alg, x, n)` computes `x^n` in `alg`. *)
  val Pow : quat_q * elt_q * IntInf.int -> elt_q

  (* `Inverse (alg, x)` returns `SOME (x^-1)` if `x` is invertible in `alg`, else `NONE`. *)
  val Inverse : quat_q * elt_q -> elt_q option

  (* `Trace (alg, x)` returns the reduced trace `trd(x)` in `Q`. *)
  val Trace : quat_q * elt_q -> Rational.t

  (* `Norm (alg, x)` returns the reduced norm `nrd(x)` in `Q`. *)
  val Norm : quat_q * elt_q -> Rational.t

  (* `Conjugate (alg, x)` returns the quaternion conjugate `trd(x) - x`. *)
  val Conjugate : quat_q * elt_q -> elt_q

  (* `CharacteristicPolynomial (alg, x)` returns the reduced characteristic polynomial of `x`. *)
  val CharacteristicPolynomial : quat_q * elt_q -> RatPoly.t

  (* `HilbertSymbol (a, b, pl)` computes the local Hilbert symbol `(a, b)_pl` in `{~1, 1}`. *)
  val HilbertSymbol : Rational.t * Rational.t * q_place -> int

  (* `RamifiedPlaces alg` returns all finite primes and `InfQ` where `alg` ramifies. *)
  val RamifiedPlaces : quat_q -> q_place list

  (* `Discriminant alg` returns the reduced discriminant `D` of `alg`. *)
  val Discriminant : quat_q -> IntInf.int

  (* `IsDefinite alg` returns `true` iff `alg` is ramified at `oo`. *)
  val IsDefinite : quat_q -> bool

  (* `IsSplit alg` returns `true` iff `alg` splits as `M_2(Q)`. *)
  val IsSplit : quat_q -> bool

  (* `IsMatrixRing alg` returns `(true, SOME iso)` if `alg ~= M_2(Q)`, else `(false, NONE)`. *)
  val IsMatrixRing : quat_q -> bool * matrix_iso_q option

  (* `NormSpace alg` returns the `4x4` reduced-norm quadratic space matrix of `alg`. *)
  val NormSpace : quat_q -> RatMat.t

  (* `Conic alg` returns the `3x3` pure-quaternion norm conic matrix of `alg`. *)
  val Conic : quat_q -> RatMat.t

  (* `ToCsAlg alg` converts `alg` into a `CsAlg.t` over `Q`. *)
  val ToCsAlg : quat_q -> csa

  (* ---- Quaternion orders, ideals, classes, units, and theta series over `Q` ---- *)

  (* `QuaternionOrder (alg, basis)` validates and constructs a `Z`-order in `alg`. *)
  val QuaternionOrder : quat_q * elt_q vector -> order_q

  (* `MaximalOrder alg` computes a maximal `Z`-order in `alg`. *)
  val MaximalOrder : quat_q -> order_q

  (* `EichlerOrder (omax, level)` computes an Eichler suborder of `omax` of level `level`. *)
  val EichlerOrder : order_q * IntInf.int -> order_q

  (* `PMaximalOrder (ord, p)` enlarges `ord` to a `p`-maximal order at prime `p`. *)
  val PMaximalOrder : order_q * IntInf.int -> order_q

  (* `OrderIntersection (o1, o2)` returns `o1 cap o2`. *)
  val OrderIntersection : order_q * order_q -> order_q

  (* `OrderEqual (o1, o2)` tests exact equality of two orders over `Q`. *)
  val OrderEqual : order_q * order_q -> bool

  (* `OrderAlgebra ord` returns the ambient quaternion algebra of `ord`. *)
  val OrderAlgebra : order_q -> quat_q

  (* `Basis ord` returns the canonical `Z`-basis of `ord`. *)
  val Basis : order_q -> elt_q vector

  (* `OrderContains (ord, x)` tests whether `x` belongs to `ord`. *)
  val OrderContains : order_q * elt_q -> bool

  (* `OrderDiscriminant ord` returns the reduced discriminant `discrd(ord)`. *)
  val OrderDiscriminant : order_q -> IntInf.int

  (* `Level ord` returns the Eichler level `discrd(ord) / D` of `ord`. *)
  val Level : order_q -> IntInf.int

  (* `IsMaximal ord` tests whether `ord` is a maximal order. *)
  val IsMaximal : order_q -> bool

  (* `IsEichler ord` tests whether `ord` is an Eichler order. *)
  val IsEichler : order_q -> bool

  (* `IdealFromOrder ord` views `ord` as the principal unit ideal `1 * ord`. *)
  val IdealFromOrder : order_q -> ideal_q

  (* `IdealFromBasis (alg, basis)` builds a full-rank fractional `Z`-lattice in `alg`. *)
  val IdealFromBasis : quat_q * elt_q vector -> ideal_q

  (* `LeftIdeal (ord, gens)` constructs the left `ord`-ideal generated by `gens`. *)
  val LeftIdeal : order_q * elt_q list -> ideal_q

  (* `IdealEqual (i1, i2)` tests exact equality of two ideals over `Q`. *)
  val IdealEqual : ideal_q * ideal_q -> bool

  (* `IdealAlgebra idl` returns the ambient quaternion algebra of `idl`. *)
  val IdealAlgebra : ideal_q -> quat_q

  (* `IdealBasis idl` returns the canonical `Z`-basis of `idl`. *)
  val IdealBasis : ideal_q -> elt_q vector

  (* `IdealContains (idl, x)` tests whether `x` belongs to `idl`. *)
  val IdealContains : ideal_q * elt_q -> bool

  (* `IdealSubset (i1, i2)` tests whether `i1 <= i2`. *)
  val IdealSubset : ideal_q * ideal_q -> bool

  (* `IdealNorm idl` returns the exact reduced norm `nrd(idl)`. *)
  val IdealNorm : ideal_q -> Rational.t

  (* `LeftOrder idl` returns the left order `O_L(idl)`. *)
  val LeftOrder : ideal_q -> order_q

  (* `RightOrder idl` returns the right order `O_R(idl)`. *)
  val RightOrder : ideal_q -> order_q

  (* `ConjugateIdeal idl` returns the conjugate ideal of `idl`. *)
  val ConjugateIdeal : ideal_q -> ideal_q

  (* `IdealAdd (i1, i2)` returns the sum lattice `i1 + i2`. *)
  val IdealAdd : ideal_q * ideal_q -> ideal_q

  (* `IdealIntersect (i1, i2)` returns `i1 cap i2`. *)
  val IdealIntersect : ideal_q * ideal_q -> ideal_q

  (* `IdealMul (i1, i2)` returns the product ideal `i1 * i2`. *)
  val IdealMul : ideal_q * ideal_q -> ideal_q

  (* `ColonIdealLeft (i1, i2)` returns `{x : x * i2 <= i1}`. *)
  val ColonIdealLeft : ideal_q * ideal_q -> ideal_q

  (* `ColonIdealRight (i1, i2)` returns `{x : i2 * x <= i1}`. *)
  val ColonIdealRight : ideal_q * ideal_q -> ideal_q

  (* `ConnectingIdeal (o1, o2)` returns an integral connecting ideal between `o1` and `o2`. *)
  val ConnectingIdeal : order_q * order_q -> ideal_q

  (* `Units ord` returns all finite units of definite order `ord`. *)
  val Units : order_q -> elt_q list

  (* `UnitGroupOrder ord` returns `|ord^*|` for definite order `ord`. *)
  val UnitGroupOrder : order_q -> int

  (* `Mass ord` returns the Eichler mass of definite Eichler order `ord`. *)
  val Mass : order_q -> Rational.t

  (* `PNeighbors (idl, p)` computes all left `p`-neighbor ideals of `idl`. *)
  val PNeighbors : ideal_q * IntInf.int -> ideal_q list

  (* `LeftIdealClasses ord` enumerates complete left `ord`-ideal class representatives. *)
  val LeftIdealClasses : order_q -> ideal_q list

  (* `ClassNumber ord` returns the exact left ideal class number `h(ord)`. *)
  val ClassNumber : order_q -> int

  (* `IsIsomorphic (i1, i2)` returns `(true, SOME alpha)` if `i1 * alpha = i2`, else `(false, NONE)`. *)
  val IsIsomorphic : ideal_q * ideal_q -> bool * elt_q option

  (* `GramMatrix idl` returns the rescaled even integer Gram matrix of `idl`. *)
  val GramMatrix : ideal_q -> IntMat.t

  (* `RepresentationNumbers (idl, bound)` counts norm representation numbers up to `bound`. *)
  val RepresentationNumbers : ideal_q * int -> IntInf.int vector

  (* `ThetaSeries (idl, prec)` returns reduced-norm theta series coefficients up to `prec`. *)
  val ThetaSeries : ideal_q * int -> IntInf.int vector

  (* ---- Quaternion algebras and orders over number fields `K` ---- *)

  (* `QuaternionAlgebraNf (k, a, b)` constructs `(a, b)_K` over number field `k`. *)
  val QuaternionAlgebraNf : Nf.t * Nf.elt * Nf.elt -> quat_nf

  (* `QuaternionAlgebraFromDiscNf (k, ramPrimes, ramReals)` builds a quaternion algebra over `k` from ramified places. *)
  val QuaternionAlgebraFromDiscNf : Nf.t * Nf.prime_ideal list * int list -> quat_nf

  (* `CenterNf alg` returns the center number field `K` of `alg`. *)
  val CenterNf : quat_nf -> Nf.t

  (* `ParametersNf alg` returns the Hilbert symbol parameters `(a, b)` of `alg`. *)
  val ParametersNf : quat_nf -> Nf.elt * Nf.elt

  (* `FromCoordsNf (x0, x1, x2, x3)` builds `x0 + x1*i + x2*j + x3*k` over `K`. *)
  val FromCoordsNf : Nf.elt * Nf.elt * Nf.elt * Nf.elt -> elt_nf

  (* `CoordinatesNf x` returns `(x0, x1, x2, x3)` for `x`. *)
  val CoordinatesNf : elt_nf -> Nf.elt * Nf.elt * Nf.elt * Nf.elt

  (* `AddNf (alg, x, y)` computes `x + y` in `alg`. *)
  val AddNf : quat_nf * elt_nf * elt_nf -> elt_nf

  (* `MulNf (alg, x, y)` computes `x * y` in `alg`. *)
  val MulNf : quat_nf * elt_nf * elt_nf -> elt_nf

  (* `TraceNf (alg, x)` returns the reduced trace `trd(x)` in `K`. *)
  val TraceNf : quat_nf * elt_nf -> Nf.elt

  (* `NormNf (alg, x)` returns the reduced norm `nrd(x)` in `K`. *)
  val NormNf : quat_nf * elt_nf -> Nf.elt

  (* `ConjugateNf (alg, x)` applies the main involution in `alg`. *)
  val ConjugateNf : quat_nf * elt_nf -> elt_nf

  (* `HilbertSymbolNf (k, a, b, pl)` computes the local Hilbert symbol `(a, b)_pl` over `k`. *)
  val HilbertSymbolNf : Nf.t * Nf.elt * Nf.elt * nf_place -> int

  (* `RamifiedPlacesNf alg` returns all finite and real ramified places of `alg`. *)
  val RamifiedPlacesNf : quat_nf -> nf_place list

  (* `DiscriminantNf alg` returns the finite discriminant ideal of `alg`. *)
  val DiscriminantNf : quat_nf -> Ideal.t

  (* `IsDefiniteNf alg` tests whether `alg` is totally definite. *)
  val IsDefiniteNf : quat_nf -> bool

  (* `IsSplitNf alg` tests whether `alg ~= M_2(K)`. *)
  val IsSplitNf : quat_nf -> bool

  (* `IsMatrixRingNf alg` returns `(true, SOME iso)` if `alg ~= M_2(K)`, else `(false, NONE)`. *)
  val IsMatrixRingNf : quat_nf -> bool * matrix_iso_nf option

  (* `NormSpaceNf alg` returns the `4x4` reduced-norm quadratic space matrix over `K`. *)
  val NormSpaceNf : quat_nf -> Nf.elt MatCtx.mat

  (* `ConicNf alg` returns the `3x3` pure-quaternion norm conic matrix over `K`. *)
  val ConicNf : quat_nf -> Nf.elt MatCtx.mat

  (* `ToCsAlgNf alg` converts `alg` into a `CsAlg.t` over `K`. *)
  val ToCsAlgNf : quat_nf -> csa

  (* `QuaternionOrderNf (alg, pm)` constructs an `O_K`-order from a `ModDed.pseudo_mat`. *)
  val QuaternionOrderNf : quat_nf * (Nf.elt, Ideal.t) ModDed.pseudo_mat -> order_nf

  (* `PseudoBasisNf ord` returns the canonical `ModDed.pseudo_mat` of `ord`. *)
  val PseudoBasisNf : order_nf -> (Nf.elt, Ideal.t) ModDed.pseudo_mat

  (* `MaximalOrderNf alg` computes a maximal `O_K`-order in `alg`. *)
  val MaximalOrderNf : quat_nf -> order_nf

  (* `EichlerOrderNf (omax, levelIdeal)` computes an Eichler suborder of `omax`. *)
  val EichlerOrderNf : order_nf * Ideal.t -> order_nf

  (* `PMaximalOrderNf (ord, pr)` enlarges `ord` to a `pr`-maximal `O_K`-order. *)
  val PMaximalOrderNf : order_nf * Nf.prime_ideal -> order_nf

  (* `OrderDiscriminantNf ord` returns the reduced discriminant ideal of `ord`. *)
  val OrderDiscriminantNf : order_nf -> Ideal.t

  (* `LevelNf ord` returns the Eichler level ideal of `ord`. *)
  val LevelNf : order_nf -> Ideal.t

  (* `IsMaximalNf ord` tests whether `ord` is maximal over `O_K`. *)
  val IsMaximalNf : order_nf -> bool

  (* `IsEichlerNf ord` tests whether `ord` is Eichler over `O_K`. *)
  val IsEichlerNf : order_nf -> bool

  (* `LeftIdealNf (ord, gens)` builds the left `ord`-ideal generated by `gens`. *)
  val LeftIdealNf : order_nf * elt_nf list -> ideal_nf

  (* `IdealNormNf idl` returns the reduced norm fractional ideal of `idl`. *)
  val IdealNormNf : ideal_nf -> Ideal.t

  (* `LeftOrderNf idl` returns the left order of `idl`. *)
  val LeftOrderNf : ideal_nf -> order_nf

  (* `RightOrderNf idl` returns the right order of `idl`. *)
  val RightOrderNf : ideal_nf -> order_nf

  (* `ConnectingIdealNf (o1, o2)` computes a connecting ideal between `o1` and `o2`. *)
  val ConnectingIdealNf : order_nf * order_nf -> ideal_nf

  (* `UnitsNormOneNf ord` returns all norm-1 units of definite `ord`. *)
  val UnitsNormOneNf : order_nf -> elt_nf list

  (* `UnitIndexNf (bnf, ord)` returns `[ord^* : O_K^*]` for definite `ord`. *)
  val UnitIndexNf : Bnf.t * order_nf -> int

  (* `MassNf (bnf, ord)` returns the Eichler mass of definite Eichler `ord`. *)
  val MassNf : Bnf.t * order_nf -> Rational.t

  (* `PNeighborsNf (idl, pr)` computes all left `pr`-neighbors of `idl`. *)
  val PNeighborsNf : ideal_nf * Nf.prime_ideal -> ideal_nf list

  (* `LeftIdealClassesNf (bnf, ord)` enumerates left `ord`-ideal class representatives. *)
  val LeftIdealClassesNf : Bnf.t * order_nf -> ideal_nf list

  (* `ClassNumberNf (bnf, ord)` returns the exact left ideal class number of `ord`. *)
  val ClassNumberNf : Bnf.t * order_nf -> int

  (* `IsIsomorphicNf (bnf, i1, i2)` returns `(true, SOME alpha)` if `i1 * alpha = i2`, else `(false, NONE)`. *)
  val IsIsomorphicNf : Bnf.t * ideal_nf * ideal_nf -> bool * elt_nf option

  (* ---- Quaternion algebras and orders over rational function fields `K(t)` ---- *)

  (* `QuaternionAlgebraFun (f, a, b)` builds `(a, b)_F` over `F = K(t)` (`char <> 2`). *)
  val QuaternionAlgebraFun : 'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a quat_fun

  (* `QuaternionAlgebraFunFF (f, ffCtx, a, b)` builds `(a, b)_F` over `F_q(t)` (`q` odd). *)
  val QuaternionAlgebraFunFF :
      'a RatFunField.uni_field * 'a RingCtx.finite_field_ctx * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
      -> 'a quat_fun

  (* `ArtinSchreierQuaternionFun (f, a, b)` builds char-2 `[a, b)_F` over `K(t)`. *)
  val ArtinSchreierQuaternionFun :
      'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a quat_fun

  (* `ArtinSchreierQuaternionFunFF (f, ffCtx, a, b)` builds char-2 `[a, b)_F` over `F_{2^r}(t)`. *)
  val ArtinSchreierQuaternionFunFF :
      'a RatFunField.uni_field * 'a RingCtx.finite_field_ctx * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
      -> 'a quat_fun

  (* `BaseFieldFun alg` returns the underlying rational function field `K(t)`. *)
  val BaseFieldFun : 'a quat_fun -> 'a RatFunField.uni_field

  (* `ParametersFun alg` returns the defining parameters `(a, b)` of `alg`. *)
  val ParametersFun : 'a quat_fun -> 'a RatFunField.uni_elt * 'a RatFunField.uni_elt

  (* `IsArtinSchreierFun alg` tests whether `alg` is a char-2 Artin-Schreier algebra. *)
  val IsArtinSchreierFun : 'a quat_fun -> bool

  (* `FromCoordsFun (x0, x1, x2, x3)` builds `x0 + x1*i + x2*j + x3*k` over `K(t)`. *)
  val FromCoordsFun :
      'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
      -> 'a elt_fun

  (* `AddFun (alg, x, y)` computes `x + y` in `alg`. *)
  val AddFun : 'a quat_fun * 'a elt_fun * 'a elt_fun -> 'a elt_fun

  (* `MulFun (alg, x, y)` computes `x * y` in `alg`. *)
  val MulFun : 'a quat_fun * 'a elt_fun * 'a elt_fun -> 'a elt_fun

  (* `TraceFun (alg, x)` returns the reduced trace in `K(t)`. *)
  val TraceFun : 'a quat_fun * 'a elt_fun -> 'a RatFunField.uni_elt

  (* `NormFun (alg, x)` returns the reduced norm in `K(t)`. *)
  val NormFun : 'a quat_fun * 'a elt_fun -> 'a RatFunField.uni_elt

  (* `ConjugateFun (alg, x)` applies the main involution in `alg`. *)
  val ConjugateFun : 'a quat_fun * 'a elt_fun -> 'a elt_fun

  (* `HilbertSymbolFun (alg, pl)` computes the local norm residue symbol over `F_q(t)`. *)
  val HilbertSymbolFun : 'a quat_fun * 'a fun_place -> int

  (* `RamifiedPlacesFun alg` returns all ramified places of `alg` over `F_q(t)`. *)
  val RamifiedPlacesFun : 'a quat_fun -> 'a fun_place list

  (* `DiscriminantFun alg` returns the finite discriminant polynomial in `F_q[t]`. *)
  val DiscriminantFun : 'a quat_fun -> 'a PolyCtx.poly

  (* `IsSplitFun alg` tests whether `alg ~= M_2(F_q(t))`. *)
  val IsSplitFun : 'a quat_fun -> bool

  (* `IsMatrixRingFun alg` returns `(true, SOME iso)` if split, else `(false, NONE)`. *)
  val IsMatrixRingFun : 'a quat_fun -> bool * 'a matrix_iso_fun option

  (* `NormSpaceFun alg` returns the `4x4` reduced-norm matrix over `K(t)`. *)
  val NormSpaceFun : 'a quat_fun -> 'a RatFunField.uni_elt MatCtx.mat

  (* `ConicFun alg` returns the `3x3` pure-quaternion conic matrix over `K(t)`. *)
  val ConicFun : 'a quat_fun -> 'a RatFunField.uni_elt MatCtx.mat

  (* `MaximalOrderFun alg` computes a maximal `F_q[t]`-order in `alg`. *)
  val MaximalOrderFun : 'a quat_fun -> 'a order_fun

  (* `EichlerOrderFun (omax, levelPoly)` computes an Eichler suborder over `F_q[t]`. *)
  val EichlerOrderFun : 'a order_fun * 'a PolyCtx.poly -> 'a order_fun

  (* `PMaximalOrderFun (ord, p)` enlarges `ord` to a `p`-maximal order over `F_q[t]`. *)
  val PMaximalOrderFun : 'a order_fun * 'a PolyCtx.poly -> 'a order_fun

  (* `OrderBasisFun ord` returns the canonical `K[t]`-basis of `ord`. *)
  val OrderBasisFun : 'a order_fun -> 'a elt_fun vector

  (* `OrderDiscriminantFun ord` returns the monic reduced discriminant polynomial of `ord`. *)
  val OrderDiscriminantFun : 'a order_fun -> 'a PolyCtx.poly

  (* `LevelFun ord` returns the Eichler level polynomial of `ord`. *)
  val LevelFun : 'a order_fun -> 'a PolyCtx.poly

  (* `IsMaximalFun ord` tests whether `ord` is maximal over `F_q[t]`. *)
  val IsMaximalFun : 'a order_fun -> bool

  (* `IsEichlerFun ord` tests whether `ord` is Eichler over `F_q[t]`. *)
  val IsEichlerFun : 'a order_fun -> bool

  (* `LeftIdealFun (ord, gens)` builds the left `ord`-ideal generated by `gens`. *)
  val LeftIdealFun : 'a order_fun * 'a elt_fun list -> 'a ideal_fun

  (* `IdealNormFun idl` returns the canonical monic reduced norm of `idl`. *)
  val IdealNormFun : 'a ideal_fun -> 'a RatFunField.uni_elt

  (* `LeftOrderFun idl` returns the left order of `idl`. *)
  val LeftOrderFun : 'a ideal_fun -> 'a order_fun

  (* `RightOrderFun idl` returns the right order of `idl`. *)
  val RightOrderFun : 'a ideal_fun -> 'a order_fun

  (* ---- Central simple algebra bridge (`CsAlg`) ---- *)

  (* `CsAlgQuaternion spec` constructs a quaternion `CsAlg.t` from `{center, a, b, maxOrder}`. *)
  val CsAlgQuaternion : {center : Nf.t, a : Nf.elt, b : Nf.elt, maxOrder : bool} -> csa

  (* `CsAlgFromHasse spec` constructs a central simple algebra from prescribed Hasse invariants. *)
  val CsAlgFromHasse : {
    center : Nf.t,
    degree : int,
    finiteHasse : (Nf.prime_ideal * int) list,
    realHasse : int vector,
    maxOrder : bool
  } -> csa

  (* `CsAlgDegree a` returns the degree `d` of `a`. *)
  val CsAlgDegree : csa -> int

  (* `CsAlgDiscriminant a` returns the maximal-order discriminant of `a`. *)
  val CsAlgDiscriminant : csa -> IntInf.int

  (* `CsAlgHasseInvariant (a, pl)` computes the local Hasse invariant at place `pl`. *)
  val CsAlgHasseInvariant : csa * csa_place -> Rational.t

  (* `CsAlgSchurIndex (a, plOpt)` computes the global or local Schur index of `a`. *)
  val CsAlgSchurIndex : csa * csa_place option -> int

  (* `CsAlgIsSplit a` tests whether `a` is globally split. *)
  val CsAlgIsSplit : csa -> bool

  (* `CsAlgRamifiedPlaces a` lists all places where `a` ramifies. *)
  val CsAlgRamifiedPlaces : csa -> csa_place list

  (* `CsAlgEichlerBasis (a, levelIdeal)` computes an Eichler order lattice inside `a`. *)
  val CsAlgEichlerBasis : csa * Ideal.t -> csa_lat
end

(* Magma V2.30 Rational Curves and Conics compatibility facade (`H130`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H130` (`Conic`, `LegendrePolynomial`,
   `Discriminant`, `IsNonsingular`, `HasRationalPoint`, `RationalPoint`,
   `Parametrization`, `BadPrimes`, `QuaternionAlgebra`). *)
signature MAGMA_CRV_CON =
sig
  (* Homogeneous plane conic `a*X^2 + b*Y^2 + c*Z^2 + d*X*Y + e*X*Z + f*Y*Z = 0` (`'a Conic.conic`). *)
  type 'a conic = 'a Conic.conic

  (* Projective point `(X : Y : Z)` in `P^2` (`'a Conic.point`). *)
  type 'a point = 'a Conic.point

  (* Diagonal Legendre model with coordinate matrices (`'a Conic.legendre_model`). *)
  type 'a legendre_model = 'a Conic.legendre_model

  (* Stereographic isomorphism `P^1 -> C` (`'a Conic.parametrization`). *)
  type 'a parametrization = 'a Conic.parametrization

  (* Hilbert quaternion algebra parameters `(a, b)_K` (`'a Conic.quat_algebra`). *)
  type 'a quat_algebra = 'a Conic.quat_algebra

  (* Ramified places of a conic over `Q` (`Conic.bad_primes_q`). *)
  type bad_primes_q = Conic.bad_primes_q

  (* Ramified places of a conic over a number field `K` (`Conic.bad_primes_nf`). *)
  type bad_primes_nf = Conic.bad_primes_nf

  (* `Conic (a, b, c, d, e, f)` builds the plane conic `a*X^2 + b*Y^2 + c*Z^2 + d*X*Y + e*X*Z + f*Y*Z = 0`. *)
  val Conic : 'a * 'a * 'a * 'a * 'a * 'a -> 'a conic

  (* `DiagonalConic (zero, a, b, c)` builds the diagonal conic `a*X^2 + b*Y^2 + c*Z^2 = 0`. *)
  val DiagonalConic : 'a * 'a * 'a * 'a -> 'a conic

  (* `Eval ctx (c, pt)` evaluates the conic quadratic form at `pt`. *)
  val Eval : 'a RingCtx.field_ctx -> 'a conic * 'a point -> 'a

  (* `IsOnConic ctx (c, pt)` tests whether projective point `pt` lies on `c`. *)
  val IsOnConic : 'a RingCtx.field_ctx -> 'a conic * 'a point -> bool

  (* `PointsEqual ctx (p, q)` tests projective equality in `P^2`. *)
  val PointsEqual : 'a RingCtx.field_ctx -> 'a point * 'a point -> bool

  (* `Discriminant ctx c` computes the exact conic discriminant in any characteristic. *)
  val Discriminant : 'a RingCtx.field_ctx -> 'a conic -> 'a

  (* `IsNonsingular ctx c` tests smoothness of conic `c`. *)
  val IsNonsingular : 'a RingCtx.field_ctx -> 'a conic -> bool

  (* `Transform ctx (c, m)` pulls back conic `c` by `3x3` matrix `m`. *)
  val Transform : 'a RingCtx.field_ctx -> 'a conic * 'a MatCtx.mat -> 'a conic

  (* `LegendrePolynomial ctx c` diagonalizes smooth conic `c` in char `<> 2`. *)
  val LegendrePolynomial : 'a RingCtx.field_ctx -> 'a conic -> 'a legendre_model

  (* `QuaternionAlgebra ctx c` returns the associated quaternion algebra `(a, b)_K`. *)
  val QuaternionAlgebra : 'a RingCtx.field_ctx -> 'a conic -> 'a quat_algebra

  (* `Parametrization ctx (c, pt)` builds the stereographic isomorphism `P^1 -> C` from `pt`. *)
  val Parametrization : 'a RingCtx.field_ctx -> 'a conic * 'a point -> 'a parametrization

  (* `ApplyParametrization ctx (par, st)` evaluates `par` at `(s : t)` in `P^1`. *)
  val ApplyParametrization : 'a RingCtx.field_ctx -> 'a parametrization * ('a * 'a) -> 'a point

  (* `InvertParametrization ctx (par, pt)` computes the preimage `(s : t)` in `P^1` of `pt`. *)
  val InvertParametrization : 'a RingCtx.field_ctx -> 'a parametrization * 'a point -> 'a * 'a

  (* `BadPrimes c` returns all finite primes and real place where `c / Q` is anisotropic. *)
  val BadPrimes : Rational.t conic -> bad_primes_q

  (* `HasRationalPoint c` decides solubility of `c / Q` via Hasse-Minkowski. *)
  val HasRationalPoint : Rational.t conic -> bool

  (* `RationalPoint c` finds a rational point on `c / Q`, or `NONE` if anisotropic. *)
  val RationalPoint : Rational.t conic -> Rational.t point option

  (* `HasRationalPointFF (ff, c)` decides solubility of smooth `c / F_q`. *)
  val HasRationalPointFF : FiniteField.field * FiniteField.elt conic -> bool

  (* `RationalPointFF (ff, c)` finds an `F_q`-rational point on smooth `c`. *)
  val RationalPointFF : FiniteField.field * FiniteField.elt conic -> FiniteField.elt point

  (* `BadPrimesNf (k, c)` returns all finite and real anisotropic places of `c / K`. *)
  val BadPrimesNf : Nf.t * Nf.elt conic -> bad_primes_nf

  (* `HasRationalPointNf (k, c)` decides solubility of smooth `c / K`. *)
  val HasRationalPointNf : Nf.t * Nf.elt conic -> bool

  (* `RationalPointNf (k, c)` finds a `K`-rational point on smooth `c / K`, or `NONE`. *)
  val RationalPointNf : Nf.t * Nf.elt conic -> Nf.elt point option

  (* `HasRationalPointFunFF (ff, kt, c)` decides solubility of `c` over `F_q(t)`. *)
  val HasRationalPointFunFF :
      FiniteField.field * FiniteField.elt RatFunField.uni_field * FiniteField.elt RatFunField.uni_elt conic -> bool

  (* `RationalPointFunFF (ff, kt, c)` finds an `F_q(t)`-point on `c`, or `NONE`. *)
  val RationalPointFunFF :
      FiniteField.field * FiniteField.elt RatFunField.uni_field * FiniteField.elt RatFunField.uni_elt conic
      -> FiniteField.elt RatFunField.uni_elt point option

  (* `RationalPointFunQ (qt, c)` finds a `Q(t)`-point on `c`, or `NONE`. *)
  val RationalPointFunQ :
      Rational.t RatFunField.uni_field * Rational.t RatFunField.uni_elt conic
      -> Rational.t RatFunField.uni_elt point option
end
