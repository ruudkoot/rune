(* Quaternion algebras `(a, b)_K` (char <> 2) and Artin-Schreier `[a, b)_K`
   (char = 2) over `Q`, number fields `K`, and rational function fields `K(t)`:
   Hilbert symbols, ramified places, explicit matrix-ring splitting, maximal
   and Eichler orders (`ModDed` pseudomatrices over `O_K` and `K[t]` HNF),
   Kirschmer-Voight `p`-neighbor left ideal classes, Eichler mass formula,
   definite unit groups, theta series, and norm conics (Magma V2.30 H95).

   Area: Mathematics

   Equivalents: Magma V2.30 H95 `QuaternionAlgebra`, `QuaternionOrder`,
   `MaximalOrder`, `Order`, `Discriminant`, `Level`, `RamifiedPlaces`,
   `HilbertSymbol`, `IsMatrixRing`, `IsDefinite`, `IsMaximal`, `IsEichler`,
   `pMaximalOrder`, `LeftIdealClasses`, `ClassNumber`, `Mass`, `Units`,
   `LeftOrder`, `RightOrder`, `Norm`, `Conjugate`, `ConnectingIdeal`,
   `IsIsomorphic`, `NormSpace`, `Conic`, `ThetaSeries`. *)
signature QUAT_ALG =
sig
  (* ---- Types ---- *)

  (* Quaternion algebra `(a, b)_Q` over `Q` with `i^2 = a`, `j^2 = b`, `ij = -ji = k`. *)
  type quat_q

  (* Element `x0 + x1*i + x2*j + x3*k` of a quaternion algebra over `Q`. *)
  eqtype elt_q

  (* Full `Z`-order inside a quaternion algebra over `Q`. *)
  type order_q

  (* Full fractional `Z`-lattice or ideal inside a quaternion algebra over `Q`. *)
  type ideal_q

  (* Place of `Q`: finite rational prime `p` or the real archimedean place `oo`. *)
  datatype q_place =
      FiniteQ of IntInf.int   (* Finite rational prime `p`. *)
    | InfQ                    (* Real archimedean place `oo` of `Q`. *)

  (* Explicit isomorphism between a split quaternion algebra over `Q` and `M_2(Q)`. *)
  type matrix_iso_q = {
    toMatrix : elt_q -> RatMat.t,    (* Maps quaternion element to `2`-by-`2` matrix in `M_2(Q)`. *)
    fromMatrix : RatMat.t -> elt_q   (* Maps `2`-by-`2` matrix in `M_2(Q)` back to quaternion element. *)
  }

  (* Quaternion algebra `(a, b)_K` over a number field `K`. *)
  type quat_nf

  (* Element `x0 + x1*i + x2*j + x3*k` of a quaternion algebra over `K`. *)
  eqtype elt_nf

  (* Full `O_K`-order inside a quaternion algebra over `K`, backed by `ModDed.pseudo_mat`. *)
  type order_nf

  (* Full fractional `O_K`-ideal inside a quaternion algebra over `K`, backed by `ModDed.pseudo_mat`. *)
  type ideal_nf

  (* Place of a number field `K`: finite prime ideal or 0-based real embedding index. *)
  datatype nf_place =
      FiniteNf of Nf.prime_ideal   (* Finite prime ideal `pr` of `O_K`. *)
    | RealNf of int                (* 0-based real embedding index in `[0, r1)`. *)

  (* Explicit isomorphism between a split quaternion algebra over `K` and `M_2(K)`. *)
  type matrix_iso_nf = {
    toMatrix : elt_nf -> Nf.elt MatCtx.mat,    (* Maps quaternion element to `2`-by-`2` matrix in `M_2(K)`. *)
    fromMatrix : Nf.elt MatCtx.mat -> elt_nf   (* Maps `2`-by-`2` matrix in `M_2(K)` back to quaternion element. *)
  }

  (* Quaternion algebra `(a, b)_F` (char <> 2) or `[a, b)_F` (char = 2) over `F = K(t)`. *)
  type 'a quat_fun

  (* Element `x0 + x1*i + x2*j + x3*k` of a quaternion algebra over `K(t)`. *)
  type 'a elt_fun

  (* Full `K[t]`-order inside a quaternion algebra over `K(t)`. *)
  type 'a order_fun

  (* Full fractional `K[t]`-ideal inside a quaternion algebra over `K(t)`. *)
  type 'a ideal_fun

  (* Place of `K(t)`: finite monic irreducible polynomial `p(t)` or the infinite place `oo`. *)
  datatype 'a fun_place =
      FiniteFunPlace of 'a PolyCtx.poly   (* Finite place defined by monic irreducible `p(t) in K[t]`. *)
    | InfFunPlace                         (* Infinite place `oo` with uniformizer `1/t`. *)

  (* Explicit isomorphism between a split quaternion algebra over `K(t)` and `M_2(K(t))`. *)
  type 'a matrix_iso_fun = {
    toMatrix : 'a elt_fun -> 'a RatFunField.uni_elt MatCtx.mat,    (* Maps quaternion element to `2`-by-`2` matrix over `K(t)`. *)
    fromMatrix : 'a RatFunField.uni_elt MatCtx.mat -> 'a elt_fun   (* Maps `2`-by-`2` matrix over `K(t)` back to quaternion element. *)
  }

  (* ---- Quaternion algebras over `Q` ---- *)

  (* `fromHilbertQ (a, b)` constructs the quaternion algebra `(a, b)_Q` over `Q`.

     Raises: `MathError.Error` with `Domain` if `a = 0` or `b = 0`.

     Equivalents: Magma V2.30 H95 `QuaternionAlgebra<Rationals() | a, b>`. *)
  val fromHilbertQ : Rational.t * Rational.t -> quat_q

  (* `fromDiscQ (ramPrimes, ramInf)` constructs a quaternion algebra over `Q` ramified at `ramPrimes` and `oo` (iff `ramInf`).

     Raises: `MathError.Error` with `Domain` or `NotPrime` if total ramified count is odd or any entry is not a distinct prime.

     Equivalents: Magma V2.30 H95 `QuaternionAlgebra(D)`. *)
  val fromDiscQ : IntInf.int list * bool -> quat_q

  (* `paramsQ alg` returns the Hilbert symbol parameters `(a, b)` of `alg`. *)
  val paramsQ : quat_q -> Rational.t * Rational.t

  (* `zeroQ alg` returns `0` in `alg`. *)
  val zeroQ : quat_q -> elt_q

  (* `oneQ alg` returns `1` in `alg`. *)
  val oneQ : quat_q -> elt_q

  (* `iGenQ alg` returns the standard generator `i` of `alg`. *)
  val iGenQ : quat_q -> elt_q

  (* `jGenQ alg` returns the standard generator `j` of `alg`. *)
  val jGenQ : quat_q -> elt_q

  (* `kGenQ alg` returns the standard generator `k = i*j` of `alg`. *)
  val kGenQ : quat_q -> elt_q

  (* `fromBaseQ (alg, c)` embeds scalar `c in Q` into `alg`. *)
  val fromBaseQ : quat_q * Rational.t -> elt_q

  (* `fromCoordsQ (x0, x1, x2, x3)` builds `x0 + x1*i + x2*j + x3*k`. *)
  val fromCoordsQ : Rational.t * Rational.t * Rational.t * Rational.t -> elt_q

  (* `toCoordsQ x` returns `(x0, x1, x2, x3)` for `x = x0 + x1*i + x2*j + x3*k`. *)
  val toCoordsQ : elt_q -> Rational.t * Rational.t * Rational.t * Rational.t

  (* `addQ (alg, x, y)` computes `x + y` in `alg`. *)
  val addQ : quat_q * elt_q * elt_q -> elt_q

  (* `subQ (alg, x, y)` computes `x - y` in `alg`. *)
  val subQ : quat_q * elt_q * elt_q -> elt_q

  (* `negQ (alg, x)` computes `-x` in `alg`. *)
  val negQ : quat_q * elt_q -> elt_q

  (* `scaleQ (alg, c, x)` computes `c * x` for `c in Q`. *)
  val scaleQ : quat_q * Rational.t * elt_q -> elt_q

  (* `mulQ (alg, x, y)` computes `x * y` in `alg`. *)
  val mulQ : quat_q * elt_q * elt_q -> elt_q

  (* `sqrQ (alg, x)` computes `x^2` in `alg`. *)
  val sqrQ : quat_q * elt_q -> elt_q

  (* `powQ (alg, x, n)` computes `x^n` for signed integer `n`.

     Raises: `MathError.Error` with `DivByZero` if `n < 0` and `x` is not invertible. *)
  val powQ : quat_q * elt_q * IntInf.int -> elt_q

  (* `invOptQ (alg, x)` returns `SOME (x^-1)` if `normQ (alg, x) <> 0`, else `NONE`. *)
  val invOptQ : quat_q * elt_q -> elt_q option

  (* `traceQ (alg, x)` returns the reduced trace `trd(x) = 2*x0` in `Q`.

     Equivalents: Magma V2.30 H95 `Trace`. *)
  val traceQ : quat_q * elt_q -> Rational.t

  (* `normQ (alg, x)` returns the reduced norm `nrd(x) = x0^2 - a*x1^2 - b*x2^2 + a*b*x3^2` in `Q`.

     Equivalents: Magma V2.30 H95 `Norm`. *)
  val normQ : quat_q * elt_q -> Rational.t

  (* `conjugateQ (alg, x)` applies the main involution `x |-> trd(x) - x`.

     Equivalents: Magma V2.30 H95 `Conjugate`. *)
  val conjugateQ : quat_q * elt_q -> elt_q

  (* `charPolyQ (alg, x)` returns the reduced characteristic polynomial `T^2 - trd(x)*T + nrd(x)` in `Q[T]`. *)
  val charPolyQ : quat_q * elt_q -> RatPoly.t

  (* `hilbertSymbolQ (a, b, pl)` computes the local Hilbert norm residue symbol `(a, b)_pl` in `{~1, 1}`.

     Raises: `MathError.Error` with `Domain` if `a = 0`, `b = 0`, or `pl` is not a prime.

     Equivalents: Magma V2.30 H95 `HilbertSymbol`. *)
  val hilbertSymbolQ : Rational.t * Rational.t * q_place -> int

  (* `ramifiedPlacesQ alg` returns all finite primes and `InfQ` where `alg` ramifies (even total count).

     Equivalents: Magma V2.30 H95 `RamifiedPlaces`. *)
  val ramifiedPlacesQ : quat_q -> q_place list

  (* `discriminantQ alg` returns the reduced discriminant `D = prod_{p ramified} p >= 1`.

     Equivalents: Magma V2.30 H95 `Discriminant`. *)
  val discriminantQ : quat_q -> IntInf.int

  (* `isDefiniteQ alg` returns `true` iff `alg` is ramified at `oo` (`a < 0` and `b < 0`).

     Equivalents: Magma V2.30 H95 `IsDefinite`. *)
  val isDefiniteQ : quat_q -> bool

  (* `isSplitQ alg` returns `true` iff `alg ~= M_2(Q)` (`ramifiedPlacesQ alg = []`).

     Equivalents: Magma V2.30 H95 `IsMatrixRing`. *)
  val isSplitQ : quat_q -> bool

  (* `isMatrixRingQ alg` returns an explicit isomorphism `alg -> M_2(Q)` and its inverse when `alg` splits, else `NONE`.

     Equivalents: Magma V2.30 H95 `IsMatrixRing`. *)
  val isMatrixRingQ : quat_q -> matrix_iso_q option

  (* `normSpaceQ alg` returns the `4`-by-`4` reduced-norm quadratic space matrix `diag(1, -a, -b, a*b)`.

     Equivalents: Magma V2.30 H95 `NormSpace`. *)
  val normSpaceQ : quat_q -> RatMat.t

  (* `normConicQ alg` returns the `3`-by-`3` pure-quaternion conic matrix `diag(a, b, -a*b)`.

     Equivalents: Magma V2.30 H95 `Conic`. *)
  val normConicQ : quat_q -> RatMat.t

  (* `toCsAlgQ alg` converts `alg` into a `CsAlg.t` quaternion algebra over `Q`. *)
  val toCsAlgQ : quat_q -> CsAlg.t

  (* ---- Maximal and Eichler orders, ideals, classes, units, and theta series over `Q` ---- *)

  (* `orderFromBasisQ (alg, basis)` validates and constructs a `Z`-order in `alg` from four `Z`-basis elements.

     Raises: `MathError.Error` with `DimensionMismatch` or `Domain` if `basis` is not a full-rank unital subring.

     Equivalents: Magma V2.30 H95 `Order`. *)
  val orderFromBasisQ : quat_q * elt_q vector -> order_q

  (* `maximalOrderQ alg` computes a maximal `Z`-order in `alg` of reduced discriminant `discriminantQ alg`.

     Equivalents: Magma V2.30 H95 `MaximalOrder`. *)
  val maximalOrderQ : quat_q -> order_q

  (* `eichlerOrderQ (omax, level)` computes an Eichler suborder of `omax` of level `level >= 1` coprime to `D`.

     Raises: `MathError.Error` with `Domain` if `omax` is not maximal, `level < 1`, or `gcd (level, D) <> 1`.

     Equivalents: Magma V2.30 H95 `Order(O, N)`. *)
  val eichlerOrderQ : order_q * IntInf.int -> order_q

  (* `pMaximalOrderQ (ord, p)` enlarges `ord` to a `p`-maximal order at rational prime `p`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime.

     Equivalents: Magma V2.30 H95 `pMaximalOrder`. *)
  val pMaximalOrderQ : order_q * IntInf.int -> order_q

  (* `orderIntersectionQ (o1, o2)` returns the exact intersection order `o1 cap o2`.

     Raises: `MathError.Error` with `RingMismatch` if `o1` and `o2` belong to different algebras. *)
  val orderIntersectionQ : order_q * order_q -> order_q

  (* `orderEqualQ (o1, o2)` tests exact equality of two orders in the same algebra over `Q`. *)
  val orderEqualQ : order_q * order_q -> bool

  (* `orderAlgQ ord` returns the ambient quaternion algebra of `ord`. *)
  val orderAlgQ : order_q -> quat_q

  (* `orderBasisQ ord` returns the canonical `Z`-basis `[e0, e1, e2, e3]` of `ord`.

     Equivalents: Magma V2.30 H95 `Basis`. *)
  val orderBasisQ : order_q -> elt_q vector

  (* `orderContainsQ (ord, x)` tests whether `x` belongs to `ord`. *)
  val orderContainsQ : order_q * elt_q -> bool

  (* `orderDiscriminantQ ord` returns the reduced discriminant `discrd(ord) = D * N` of `ord`.

     Equivalents: Magma V2.30 H95 `Discriminant`. *)
  val orderDiscriminantQ : order_q -> IntInf.int

  (* `orderLevelQ ord` returns the Eichler level `discrd(ord) / D` of `ord`.

     Equivalents: Magma V2.30 H95 `Level`. *)
  val orderLevelQ : order_q -> IntInf.int

  (* `isMaximalOrderQ ord` returns `true` iff `orderDiscriminantQ ord = discriminantQ (orderAlgQ ord)`.

     Equivalents: Magma V2.30 H95 `IsMaximal`. *)
  val isMaximalOrderQ : order_q -> bool

  (* `isEichlerOrderQ ord` tests whether `ord` is locally an intersection of two maximal orders at every prime.

     Equivalents: Magma V2.30 H95 `IsEichler`. *)
  val isEichlerOrderQ : order_q -> bool

  (* `idealFromOrderQ ord` views `ord` as the principal unit ideal `1 * ord`. *)
  val idealFromOrderQ : order_q -> ideal_q

  (* `idealFromBasisQ (alg, basis)` builds a full-rank fractional `Z`-lattice in `alg` from four basis elements.

     Raises: `MathError.Error` with `DimensionMismatch` or `Domain` if `basis` does not have rank 4. *)
  val idealFromBasisQ : quat_q * elt_q vector -> ideal_q

  (* `idealFromGensQ (ord, gens)` constructs the left `ord`-ideal `sum ord * g_i` generated by `gens`.

     Raises: `MathError.Error` with `Domain` if `gens` spans less than rank 4. *)
  val idealFromGensQ : order_q * elt_q list -> ideal_q

  (* `idealEqualQ (i1, i2)` tests exact equality of two ideals in the same algebra over `Q`. *)
  val idealEqualQ : ideal_q * ideal_q -> bool

  (* `idealAlgQ idl` returns the ambient quaternion algebra of `idl`. *)
  val idealAlgQ : ideal_q -> quat_q

  (* `idealBasisQ idl` returns the canonical `Z`-basis of `idl`. *)
  val idealBasisQ : ideal_q -> elt_q vector

  (* `idealContainsQ (idl, x)` tests whether `x` belongs to `idl`. *)
  val idealContainsQ : ideal_q * elt_q -> bool

  (* `idealSubsetQ (i1, i2)` tests whether `i1 <= i2`. *)
  val idealSubsetQ : ideal_q * ideal_q -> bool

  (* `idealNormQ idl` returns the exact reduced norm `nrd(idl) in Q_{>0}`.

     Equivalents: Magma V2.30 H95 `Norm`. *)
  val idealNormQ : ideal_q -> Rational.t

  (* `leftOrderQ idl` returns the left order `O_L(idl) = {x : x * idl <= idl}`.

     Equivalents: Magma V2.30 H95 `LeftOrder`. *)
  val leftOrderQ : ideal_q -> order_q

  (* `rightOrderQ idl` returns the right order `O_R(idl) = {x : idl * x <= idl}`.

     Equivalents: Magma V2.30 H95 `RightOrder`. *)
  val rightOrderQ : ideal_q -> order_q

  (* `conjugateIdealQ idl` returns the conjugate ideal `{bar(x) : x in idl}`.

     Equivalents: Magma V2.30 H95 `Conjugate`. *)
  val conjugateIdealQ : ideal_q -> ideal_q

  (* `idealAddQ (i1, i2)` returns the sum lattice `i1 + i2`. *)
  val idealAddQ : ideal_q * ideal_q -> ideal_q

  (* `idealIntersectQ (i1, i2)` returns the intersection lattice `i1 cap i2`. *)
  val idealIntersectQ : ideal_q * ideal_q -> ideal_q

  (* `idealMulQ (i1, i2)` returns the product ideal `i1 * i2`. *)
  val idealMulQ : ideal_q * ideal_q -> ideal_q

  (* `idealColonLeftQ (i1, i2)` returns the left colon `{x : x * i2 <= i1}`.

     Equivalents: Magma V2.30 H95 `ColonIdeal`. *)
  val idealColonLeftQ : ideal_q * ideal_q -> ideal_q

  (* `idealColonRightQ (i1, i2)` returns the right colon `{x : i2 * x <= i1}`.

     Equivalents: Magma V2.30 H95 `ColonIdeal`. *)
  val idealColonRightQ : ideal_q * ideal_q -> ideal_q

  (* `connectingIdealQ (o1, o2)` returns an integral ideal `I` with `leftOrderQ I = o1` and `rightOrderQ I = o2`.

     Raises: `MathError.Error` with `Domain` or `RingMismatch` if orders do not lie in the same Eichler genus.

     Equivalents: Magma V2.30 H95 `ConnectingIdeal`. *)
  val connectingIdealQ : order_q * order_q -> ideal_q

  (* `unitGroupQ ord` returns all finite units `ord^*` of a definite order `ord`.

     Raises: `MathError.Error` with `Domain` if `ord` is not in a definite algebra.

     Equivalents: Magma V2.30 H95 `Units`. *)
  val unitGroupQ : order_q -> elt_q list

  (* `unitGroupOrderQ ord` returns the exact cardinality `|ord^*|` of a definite order `ord`.

     Raises: `MathError.Error` with `Domain` if `ord` is not in a definite algebra. *)
  val unitGroupOrderQ : order_q -> int

  (* `eichlerMassQ ord` returns the Eichler mass `sum_{[I]} 2 / |O_R(I)^*| = (1/12) * Phi(D) * Psi(N)` for Eichler `ord`.

     Note that dividing by `2` yields `sum_{[I]} 1 / |O_R(I)^*| = (1/24) * Phi(D) * Psi(N)`.

     Raises: `MathError.Error` with `Domain` if `ord` is not a definite Eichler order.

     Equivalents: Magma V2.30 H95 `Mass`. *)
  val eichlerMassQ : order_q -> Rational.t

  (* `pNeighborsQ (idl, p)` computes all `p + 1` left `p`-neighbor ideals of `idl` at prime `p` coprime to `discrd`.

     Raises: `MathError.Error` with `NotPrime` or `Domain` if `p` is not prime or divides `discrd(rightOrderQ idl)`. *)
  val pNeighborsQ : ideal_q * IntInf.int -> ideal_q list

  (* `leftIdealClassesQ ord` enumerates complete left `ord`-ideal class representatives via `p`-neighbors and Eichler mass.

     Raises: `MathError.Error` with `Domain` if `ord` is not a definite Eichler order.

     Equivalents: Magma V2.30 H95 `LeftIdealClasses`. *)
  val leftIdealClassesQ : order_q -> ideal_q list

  (* `classNumberQ ord` returns the exact left ideal class number `h(ord)` of definite Eichler order `ord`.

     Raises: `MathError.Error` with `Domain` if `ord` is not a definite Eichler order.

     Equivalents: Magma V2.30 H95 `ClassNumber`. *)
  val classNumberQ : order_q -> int

  (* `isIsomorphicIdealQ (i1, i2)` returns `SOME alpha` with `i1 * alpha = i2` for definite left ideals, else `NONE`.

     Raises: `MathError.Error` with `Domain` or `RingMismatch` if ideals are not in the same definite algebra.

     Equivalents: Magma V2.30 H95 `IsIsomorphic`. *)
  val isIsomorphicIdealQ : ideal_q * ideal_q -> elt_q option

  (* `gramMatrixQ idl` returns the rescaled even integer Gram matrix `G_{r,s} = trd(e_r * bar(e_s)) / nrd(idl)`.

     Satisfies `v * G * v^T = 2 * nrd(x) / nrd(idl)` for basis coordinates `v`. *)
  val gramMatrixQ : ideal_q -> IntMat.t

  (* `representationNumbersQ (idl, bound)` returns `[r_0, ..., r_bound]` counting `x in idl` with `nrd(x) / nrd(idl) = k`.

     Raises: `MathError.Error` with `Domain` if `idl` is not definite or `bound < 0`. *)
  val representationNumbersQ : ideal_q * int -> IntInf.int vector

  (* `thetaSeriesQ (idl, prec)` returns the reduced-norm theta series coefficients `[a_0, ..., a_prec]` of definite `idl`.

     Raises: `MathError.Error` with `Domain` if `idl` is not definite or `prec < 0`.

     Equivalents: Magma V2.30 H95 `ThetaSeries`. *)
  val thetaSeriesQ : ideal_q * int -> IntInf.int vector

  (* ---- Quaternion algebras and orders over number fields `K` ---- *)

  (* `fromHilbertNf (k, a, b)` constructs the quaternion algebra `(a, b)_K` over number field `k`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `a = 0`, `b = 0`, or degrees mismatch.

     Equivalents: Magma V2.30 H95 `QuaternionAlgebra<K | a, b>`. *)
  val fromHilbertNf : Nf.t * Nf.elt * Nf.elt -> quat_nf

  (* `fromDiscNf (k, ramPrimes, ramReals)` builds a quaternion algebra over `k` ramified at `ramPrimes` and `ramReals`.

     Raises: `MathError.Error` with `Domain` if total ramified count is odd or places are invalid.

     Equivalents: Magma V2.30 H95 `QuaternionAlgebra(I, S)`. *)
  val fromDiscNf : Nf.t * Nf.prime_ideal list * int list -> quat_nf

  (* `centerNf alg` returns the center number field `K` of `alg`. *)
  val centerNf : quat_nf -> Nf.t

  (* `paramsNf alg` returns the Hilbert symbol parameters `(a, b)` of `alg`. *)
  val paramsNf : quat_nf -> Nf.elt * Nf.elt

  (* `zeroNf alg` returns `0` in `alg`. *)
  val zeroNf : quat_nf -> elt_nf

  (* `oneNf alg` returns `1` in `alg`. *)
  val oneNf : quat_nf -> elt_nf

  (* `iGenNf alg` returns the generator `i` of `alg`. *)
  val iGenNf : quat_nf -> elt_nf

  (* `jGenNf alg` returns the generator `j` of `alg`. *)
  val jGenNf : quat_nf -> elt_nf

  (* `kGenNf alg` returns the generator `k = i*j` of `alg`. *)
  val kGenNf : quat_nf -> elt_nf

  (* `fromBaseNf (alg, c)` embeds scalar `c in K` into `alg`. *)
  val fromBaseNf : quat_nf * Nf.elt -> elt_nf

  (* `fromCoordsNf (x0, x1, x2, x3)` builds `x0 + x1*i + x2*j + x3*k`. *)
  val fromCoordsNf : Nf.elt * Nf.elt * Nf.elt * Nf.elt -> elt_nf

  (* `toCoordsNf x` returns `(x0, x1, x2, x3)` for `x = x0 + x1*i + x2*j + x3*k`. *)
  val toCoordsNf : elt_nf -> Nf.elt * Nf.elt * Nf.elt * Nf.elt

  (* `addNf (alg, x, y)` computes `x + y` in `alg`. *)
  val addNf : quat_nf * elt_nf * elt_nf -> elt_nf

  (* `subNf (alg, x, y)` computes `x - y` in `alg`. *)
  val subNf : quat_nf * elt_nf * elt_nf -> elt_nf

  (* `negNf (alg, x)` computes `-x` in `alg`. *)
  val negNf : quat_nf * elt_nf -> elt_nf

  (* `scaleNf (alg, c, x)` computes `c * x` for `c in K`. *)
  val scaleNf : quat_nf * Nf.elt * elt_nf -> elt_nf

  (* `mulNf (alg, x, y)` computes `x * y` in `alg`. *)
  val mulNf : quat_nf * elt_nf * elt_nf -> elt_nf

  (* `sqrNf (alg, x)` computes `x^2` in `alg`. *)
  val sqrNf : quat_nf * elt_nf -> elt_nf

  (* `powNf (alg, x, n)` computes `x^n` for signed integer `n`.

     Raises: `MathError.Error` with `DivByZero` if `n < 0` and `x` is not invertible. *)
  val powNf : quat_nf * elt_nf * IntInf.int -> elt_nf

  (* `invOptNf (alg, x)` returns `SOME (x^-1)` if `normNf (alg, x) <> 0`, else `NONE`. *)
  val invOptNf : quat_nf * elt_nf -> elt_nf option

  (* `traceNf (alg, x)` returns the reduced trace `trd(x) = 2*x0` in `K`.

     Equivalents: Magma V2.30 H95 `Trace`. *)
  val traceNf : quat_nf * elt_nf -> Nf.elt

  (* `normNf (alg, x)` returns the reduced norm `nrd(x)` in `K`.

     Equivalents: Magma V2.30 H95 `Norm`. *)
  val normNf : quat_nf * elt_nf -> Nf.elt

  (* `conjugateNf (alg, x)` applies the main involution `x |-> trd(x) - x`.

     Equivalents: Magma V2.30 H95 `Conjugate`. *)
  val conjugateNf : quat_nf * elt_nf -> elt_nf

  (* `charPolyNf (alg, x)` returns the reduced characteristic polynomial `T^2 - trd(x)*T + nrd(x)` in `K[T]`. *)
  val charPolyNf : quat_nf * elt_nf -> Nf.elt PolyCtx.poly

  (* `hilbertSymbolNf (k, a, b, pl)` computes the local Hilbert symbol `(a, b)_pl` in `{~1, 1}` over `k`.

     Raises: `MathError.Error` with `Domain` if `a = 0`, `b = 0`, or real place index is out of range.

     Equivalents: Magma V2.30 H95 `HilbertSymbol`. *)
  val hilbertSymbolNf : Nf.t * Nf.elt * Nf.elt * nf_place -> int

  (* `ramifiedPlacesNf alg` returns all finite prime ideals and real places where `alg` ramifies (even total count).

     Equivalents: Magma V2.30 H95 `RamifiedPlaces`. *)
  val ramifiedPlacesNf : quat_nf -> nf_place list

  (* `discriminantNf alg` returns the finite discriminant ideal `D = prod_{pr ramified} pr` of `alg`.

     Equivalents: Magma V2.30 H95 `Discriminant`. *)
  val discriminantNf : quat_nf -> Ideal.t

  (* `isDefiniteNf alg` returns `true` iff `centerNf alg` is totally real and `alg` ramifies at all real places.

     Equivalents: Magma V2.30 H95 `IsDefinite`. *)
  val isDefiniteNf : quat_nf -> bool

  (* `isSplitNf alg` returns `true` iff `alg ~= M_2(K)` (`ramifiedPlacesNf alg = []`).

     Equivalents: Magma V2.30 H95 `IsMatrixRing`. *)
  val isSplitNf : quat_nf -> bool

  (* `isMatrixRingNf alg` returns an explicit isomorphism `alg -> M_2(K)` and its inverse when `alg` splits, else `NONE`.

     Equivalents: Magma V2.30 H95 `IsMatrixRing`. *)
  val isMatrixRingNf : quat_nf -> matrix_iso_nf option

  (* `normSpaceNf alg` returns the `4`-by-`4` reduced-norm quadratic space matrix `diag(1, -a, -b, a*b)` over `K`.

     Equivalents: Magma V2.30 H95 `NormSpace`. *)
  val normSpaceNf : quat_nf -> Nf.elt MatCtx.mat

  (* `normConicNf alg` returns the `3`-by-`3` pure-quaternion conic matrix `diag(a, b, -a*b)` over `K`.

     Equivalents: Magma V2.30 H95 `Conic`. *)
  val normConicNf : quat_nf -> Nf.elt MatCtx.mat

  (* `toCsAlgNf alg` converts `alg` into a `CsAlg.t` quaternion algebra over `centerNf alg`. *)
  val toCsAlgNf : quat_nf -> CsAlg.t

  (* `orderFromPseudoMatNf (alg, pm)` validates and constructs an `O_K`-order from a rank-4 `ModDed.pseudo_mat`.

     Raises: `MathError.Error` with `DimensionMismatch` or `Domain` if `pm` is not a full-rank unital subring.

     Equivalents: Magma V2.30 H95 `Order`. *)
  val orderFromPseudoMatNf : quat_nf * (Nf.elt, Ideal.t) ModDed.pseudo_mat -> order_nf

  (* `orderPseudoMatNf ord` returns the canonical row-HNF `ModDed.pseudo_mat` of `ord`.

     Equivalents: Magma V2.30 H95 `PseudoBasis`. *)
  val orderPseudoMatNf : order_nf -> (Nf.elt, Ideal.t) ModDed.pseudo_mat

  (* `maximalOrderNf alg` computes a maximal `O_K`-order in `alg` of reduced discriminant `discriminantNf alg`.

     Equivalents: Magma V2.30 H95 `MaximalOrder`. *)
  val maximalOrderNf : quat_nf -> order_nf

  (* `eichlerOrderNf (omax, levelIdeal)` computes an Eichler suborder of `omax` of integral level `levelIdeal`.

     Raises: `MathError.Error` with `Domain` if `omax` is not maximal or `levelIdeal` is not integral and coprime to `D`.

     Equivalents: Magma V2.30 H95 `Order(O, N)`. *)
  val eichlerOrderNf : order_nf * Ideal.t -> order_nf

  (* `pMaximalOrderNf (ord, pr)` enlarges `ord` to a `pr`-maximal `O_K`-order at prime ideal `pr`.

     Equivalents: Magma V2.30 H95 `pMaximalOrder`. *)
  val pMaximalOrderNf : order_nf * Nf.prime_ideal -> order_nf

  (* `orderIntersectionNf (o1, o2)` returns the exact intersection order `o1 cap o2`.

     Raises: `MathError.Error` with `RingMismatch` if `o1` and `o2` belong to different algebras. *)
  val orderIntersectionNf : order_nf * order_nf -> order_nf

  (* `orderEqualNf (o1, o2)` tests exact equality of two `O_K`-orders in the same algebra. *)
  val orderEqualNf : order_nf * order_nf -> bool

  (* `orderAlgNf ord` returns the ambient quaternion algebra of `ord`. *)
  val orderAlgNf : order_nf -> quat_nf

  (* `orderContainsNf (ord, x)` tests whether `x` belongs to `ord`. *)
  val orderContainsNf : order_nf * elt_nf -> bool

  (* `orderDiscriminantNf ord` returns the reduced discriminant ideal `discrd(ord)` of `ord`.

     Equivalents: Magma V2.30 H95 `Discriminant`. *)
  val orderDiscriminantNf : order_nf -> Ideal.t

  (* `orderLevelNf ord` returns the Eichler level ideal `discrd(ord) * D^-1` of `ord`.

     Equivalents: Magma V2.30 H95 `Level`. *)
  val orderLevelNf : order_nf -> Ideal.t

  (* `isMaximalOrderNf ord` returns `true` iff `orderDiscriminantNf ord = discriminantNf (orderAlgNf ord)`.

     Equivalents: Magma V2.30 H95 `IsMaximal`. *)
  val isMaximalOrderNf : order_nf -> bool

  (* `isEichlerOrderNf ord` tests whether `ord` is locally an intersection of two maximal orders at every prime ideal.

     Equivalents: Magma V2.30 H95 `IsEichler`. *)
  val isEichlerOrderNf : order_nf -> bool

  (* `idealFromOrderNf ord` views `ord` as the principal unit ideal `1 * ord`. *)
  val idealFromOrderNf : order_nf -> ideal_nf

  (* `idealFromPseudoMatNf (alg, pm)` builds a full-rank fractional `O_K`-ideal from `ModDed.pseudo_mat`.

     Raises: `MathError.Error` with `DimensionMismatch` or `Domain` if `pm` does not have rank 4. *)
  val idealFromPseudoMatNf : quat_nf * (Nf.elt, Ideal.t) ModDed.pseudo_mat -> ideal_nf

  (* `idealPseudoMatNf idl` returns the canonical row-HNF `ModDed.pseudo_mat` of `idl`. *)
  val idealPseudoMatNf : ideal_nf -> (Nf.elt, Ideal.t) ModDed.pseudo_mat

  (* `idealFromGensNf (ord, gens)` builds the left `ord`-ideal `sum ord * g_i` generated by `gens`.

     Raises: `MathError.Error` with `Domain` if `gens` spans less than rank 4. *)
  val idealFromGensNf : order_nf * elt_nf list -> ideal_nf

  (* `idealEqualNf (i1, i2)` tests exact equality of two `O_K`-ideals in the same algebra. *)
  val idealEqualNf : ideal_nf * ideal_nf -> bool

  (* `idealAlgNf idl` returns the ambient quaternion algebra of `idl`. *)
  val idealAlgNf : ideal_nf -> quat_nf

  (* `idealContainsNf (idl, x)` tests whether `x` belongs to `idl`. *)
  val idealContainsNf : ideal_nf * elt_nf -> bool

  (* `idealSubsetNf (i1, i2)` tests whether `i1 <= i2`. *)
  val idealSubsetNf : ideal_nf * ideal_nf -> bool

  (* `idealNormNf idl` returns the reduced norm fractional ideal `nrd(idl)` of `O_K`.

     Equivalents: Magma V2.30 H95 `Norm`. *)
  val idealNormNf : ideal_nf -> Ideal.t

  (* `leftOrderNf idl` returns the left order `O_L(idl) = {x : x * idl <= idl}`.

     Equivalents: Magma V2.30 H95 `LeftOrder`. *)
  val leftOrderNf : ideal_nf -> order_nf

  (* `rightOrderNf idl` returns the right order `O_R(idl) = {x : idl * x <= idl}`.

     Equivalents: Magma V2.30 H95 `RightOrder`. *)
  val rightOrderNf : ideal_nf -> order_nf

  (* `conjugateIdealNf idl` returns the conjugate ideal `{bar(x) : x in idl}`.

     Equivalents: Magma V2.30 H95 `Conjugate`. *)
  val conjugateIdealNf : ideal_nf -> ideal_nf

  (* `idealAddNf (i1, i2)` returns the sum lattice `i1 + i2`. *)
  val idealAddNf : ideal_nf * ideal_nf -> ideal_nf

  (* `idealIntersectNf (i1, i2)` returns the intersection lattice `i1 cap i2`. *)
  val idealIntersectNf : ideal_nf * ideal_nf -> ideal_nf

  (* `idealMulNf (i1, i2)` returns the product ideal `i1 * i2`. *)
  val idealMulNf : ideal_nf * ideal_nf -> ideal_nf

  (* `idealColonLeftNf (i1, i2)` returns the left colon `{x : x * i2 <= i1}`.

     Equivalents: Magma V2.30 H95 `ColonIdeal`. *)
  val idealColonLeftNf : ideal_nf * ideal_nf -> ideal_nf

  (* `idealColonRightNf (i1, i2)` returns the right colon `{x : i2 * x <= i1}`.

     Equivalents: Magma V2.30 H95 `ColonIdeal`. *)
  val idealColonRightNf : ideal_nf * ideal_nf -> ideal_nf

  (* `connectingIdealNf (o1, o2)` returns an integral ideal `I` with `leftOrderNf I = o1` and `rightOrderNf I = o2`.

     Raises: `MathError.Error` with `Domain` or `RingMismatch` if orders do not lie in the same Eichler genus.

     Equivalents: Magma V2.30 H95 `ConnectingIdeal`. *)
  val connectingIdealNf : order_nf * order_nf -> ideal_nf

  (* `unitGroupNormOneNf ord` returns all norm-1 units `ord^1 = {u in ord : nrd(u) = 1}` of definite `ord`.

     Raises: `MathError.Error` with `Domain` if `ord` is not in a totally definite algebra.

     Equivalents: Magma V2.30 H95 `Units`. *)
  val unitGroupNormOneNf : order_nf -> elt_nf list

  (* `unitIndexNf (bnf, ord)` returns the exact finite unit index `[ord^* : O_K^*]` of definite `ord`.

     Raises: `MathError.Error` with `Domain` if `ord` is not in a totally definite algebra. *)
  val unitIndexNf : Bnf.t * order_nf -> int

  (* `eichlerMassNf (bnf, ord)` returns the exact Eichler mass `sum_{[I]} 1 / [O_R(I)^* : O_K^*]` for definite `ord`.

     Computes `2^(1-n) * |zeta_K(-1)| * h_K * Phi(D) * Psi(N)` over totally real `K`.

     Raises: `MathError.Error` with `Domain` or `Unsupported` if `ord` is not definite Eichler or `zeta_K(-1)` is unsupported.

     Equivalents: Magma V2.30 H95 `Mass`. *)
  val eichlerMassNf : Bnf.t * order_nf -> Rational.t

  (* `pNeighborsNf (idl, pr)` computes all `N(pr) + 1` left `pr`-neighbor ideals of `idl` at unramified `pr`.

     Raises: `MathError.Error` with `Domain` if `pr` divides `discrd(rightOrderNf idl)`. *)
  val pNeighborsNf : ideal_nf * Nf.prime_ideal -> ideal_nf list

  (* `leftIdealClassesNf (bnf, ord)` enumerates complete left `ord`-ideal classes certified by the Eichler mass formula.

     Raises: `MathError.Error` with `Domain` if `ord` is not a definite Eichler order.

     Equivalents: Magma V2.30 H95 `LeftIdealClasses`. *)
  val leftIdealClassesNf : Bnf.t * order_nf -> ideal_nf list

  (* `classNumberNf (bnf, ord)` returns the exact left ideal class number `h(ord)` of definite Eichler `ord`.

     Raises: `MathError.Error` with `Domain` if `ord` is not a definite Eichler order.

     Equivalents: Magma V2.30 H95 `ClassNumber`. *)
  val classNumberNf : Bnf.t * order_nf -> int

  (* `isIsomorphicIdealNf (bnf, i1, i2)` returns `SOME alpha` with `i1 * alpha = i2` for definite left ideals, else `NONE`.

     Raises: `MathError.Error` with `Domain` or `RingMismatch` if ideals are not in the same definite algebra.

     Equivalents: Magma V2.30 H95 `IsIsomorphic`. *)
  val isIsomorphicIdealNf : Bnf.t * ideal_nf * ideal_nf -> elt_nf option

  (* ---- Quaternion algebras and orders over rational function fields `K(t)` ---- *)

  (* `fromHilbertFun (f, a, b)` builds `(a, b)_F` over `F = K(t)` when `char K <> 2`.

     Raises: `MathError.Error` with `Domain` if `char K = 2`, `a = 0`, or `b = 0`.

     Equivalents: Magma V2.30 H95 `QuaternionAlgebra<F | a, b>`. *)
  val fromHilbertFun : 'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a quat_fun

  (* `fromHilbertFunFF (f, ffCtx, a, b)` builds `(a, b)_F` over global `F = F_q(t)` (`q` odd) with local arithmetic.

     Raises: `MathError.Error` with `Domain` if `char F_q = 2`, `a = 0`, or `b = 0`.

     Equivalents: Magma V2.30 H95 `QuaternionAlgebra<FunctionField(GF(q)) | a, b>`. *)
  val fromHilbertFunFF :
      'a RatFunField.uni_field * 'a RingCtx.finite_field_ctx * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
      -> 'a quat_fun

  (* `fromArtinSchreierFun (f, a, b)` builds char-2 quaternion algebra `[a, b)_F` (`i^2 + i = a`, `j^2 = b`, `ji = (i+1)j`).

     Raises: `MathError.Error` with `Domain` if `char K <> 2` or `b = 0`.

     Equivalents: Magma V2.30 H95 `QuaternionAlgebra<F | a, b>` (char 2). *)
  val fromArtinSchreierFun : 'a RatFunField.uni_field * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt -> 'a quat_fun

  (* `fromArtinSchreierFunFF (f, ffCtx, a, b)` builds char-2 `[a, b)_F` over global `F_{2^r}(t)` with local arithmetic.

     Raises: `MathError.Error` with `Domain` if `char F_q <> 2` or `b = 0`.

     Equivalents: Magma V2.30 H95 `QuaternionAlgebra<FunctionField(GF(2^r)) | a, b>`. *)
  val fromArtinSchreierFunFF :
      'a RatFunField.uni_field * 'a RingCtx.finite_field_ctx * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
      -> 'a quat_fun

  (* `baseFieldFun alg` returns the underlying rational function field `K(t)` of `alg`. *)
  val baseFieldFun : 'a quat_fun -> 'a RatFunField.uni_field

  (* `paramsFun alg` returns the defining parameters `(a, b)` of `alg`. *)
  val paramsFun : 'a quat_fun -> 'a RatFunField.uni_elt * 'a RatFunField.uni_elt

  (* `isArtinSchreierFun alg` returns `true` iff `alg` is a characteristic-2 Artin-Schreier algebra `[a, b)_F`. *)
  val isArtinSchreierFun : 'a quat_fun -> bool

  (* `zeroFun alg` returns `0` in `alg`. *)
  val zeroFun : 'a quat_fun -> 'a elt_fun

  (* `oneFun alg` returns `1` in `alg`. *)
  val oneFun : 'a quat_fun -> 'a elt_fun

  (* `iGenFun alg` returns the generator `i` of `alg`. *)
  val iGenFun : 'a quat_fun -> 'a elt_fun

  (* `jGenFun alg` returns the generator `j` of `alg`. *)
  val jGenFun : 'a quat_fun -> 'a elt_fun

  (* `kGenFun alg` returns the generator `k = i*j` of `alg`. *)
  val kGenFun : 'a quat_fun -> 'a elt_fun

  (* `fromBaseFun (alg, c)` embeds scalar `c in K(t)` into `alg`. *)
  val fromBaseFun : 'a quat_fun * 'a RatFunField.uni_elt -> 'a elt_fun

  (* `fromCoordsFun (x0, x1, x2, x3)` builds `x0 + x1*i + x2*j + x3*k`. *)
  val fromCoordsFun :
      'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt
      -> 'a elt_fun

  (* `toCoordsFun x` returns `(x0, x1, x2, x3)` for `x = x0 + x1*i + x2*j + x3*k`. *)
  val toCoordsFun :
      'a elt_fun -> 'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt

  (* `equalEltFun (alg, x, y)` tests exact equality `x = y` in `alg`. *)
  val equalEltFun : 'a quat_fun * 'a elt_fun * 'a elt_fun -> bool

  (* `addFun (alg, x, y)` computes `x + y` in `alg`. *)
  val addFun : 'a quat_fun * 'a elt_fun * 'a elt_fun -> 'a elt_fun

  (* `subFun (alg, x, y)` computes `x - y` in `alg`. *)
  val subFun : 'a quat_fun * 'a elt_fun * 'a elt_fun -> 'a elt_fun

  (* `negFun (alg, x)` computes `-x` in `alg`. *)
  val negFun : 'a quat_fun * 'a elt_fun -> 'a elt_fun

  (* `scaleFun (alg, c, x)` computes `c * x` for `c in K(t)`. *)
  val scaleFun : 'a quat_fun * 'a RatFunField.uni_elt * 'a elt_fun -> 'a elt_fun

  (* `mulFun (alg, x, y)` computes `x * y` in `alg`. *)
  val mulFun : 'a quat_fun * 'a elt_fun * 'a elt_fun -> 'a elt_fun

  (* `sqrFun (alg, x)` computes `x^2` in `alg`. *)
  val sqrFun : 'a quat_fun * 'a elt_fun -> 'a elt_fun

  (* `powFun (alg, x, n)` computes `x^n` for signed integer `n`.

     Raises: `MathError.Error` with `DivByZero` if `n < 0` and `x` is not invertible. *)
  val powFun : 'a quat_fun * 'a elt_fun * IntInf.int -> 'a elt_fun

  (* `invOptFun (alg, x)` returns `SOME (x^-1)` if `normFun (alg, x) <> 0`, else `NONE`. *)
  val invOptFun : 'a quat_fun * 'a elt_fun -> 'a elt_fun option

  (* `traceFun (alg, x)` returns the reduced trace `trd(x)` in `K(t)` (`2*x0` in char <> 2, `x1` in char 2).

     Equivalents: Magma V2.30 H95 `Trace`. *)
  val traceFun : 'a quat_fun * 'a elt_fun -> 'a RatFunField.uni_elt

  (* `normFun (alg, x)` returns the reduced norm `nrd(x)` in `K(t)`.

     Equivalents: Magma V2.30 H95 `Norm`. *)
  val normFun : 'a quat_fun * 'a elt_fun -> 'a RatFunField.uni_elt

  (* `conjugateFun (alg, x)` applies the main involution `x |-> trd(x) - x`.

     Equivalents: Magma V2.30 H95 `Conjugate`. *)
  val conjugateFun : 'a quat_fun * 'a elt_fun -> 'a elt_fun

  (* `charPolyFun (alg, x)` returns the reduced characteristic polynomial `T^2 - trd(x)*T + nrd(x)` over `K(t)`. *)
  val charPolyFun : 'a quat_fun * 'a elt_fun -> 'a RatFunField.uni_elt PolyCtx.poly

  (* `hilbertSymbolFun (alg, pl)` computes the local norm residue symbol in `{~1, 1}` over `F_q(t)` (odd or char 2).

     Raises: `MathError.Error` with `Unsupported` if `alg` is not over a finite field, or `Domain` on invalid `pl`.

     Equivalents: Magma V2.30 H95 `HilbertSymbol`. *)
  val hilbertSymbolFun : 'a quat_fun * 'a fun_place -> int

  (* `ramifiedPlacesFun alg` returns all finite and infinite places of `F_q(t)` where `alg` ramifies (even count).

     Raises: `MathError.Error` with `Unsupported` if `alg` is not over a finite field.

     Equivalents: Magma V2.30 H95 `RamifiedPlaces`. *)
  val ramifiedPlacesFun : 'a quat_fun -> 'a fun_place list

  (* `discriminantFun alg` returns the monic finite discriminant polynomial `prod_{p finite ramified} p(t)` in `F_q[t]`.

     Raises: `MathError.Error` with `Unsupported` if `alg` is not over a finite field.

     Equivalents: Magma V2.30 H95 `Discriminant`. *)
  val discriminantFun : 'a quat_fun -> 'a PolyCtx.poly

  (* `isSplitFun alg` returns `true` iff `alg ~= M_2(F_q(t))` (`ramifiedPlacesFun alg = []`).

     Raises: `MathError.Error` with `Unsupported` if `alg` is not over a finite field.

     Equivalents: Magma V2.30 H95 `IsMatrixRing`. *)
  val isSplitFun : 'a quat_fun -> bool

  (* `isMatrixRingFun alg` returns an explicit isomorphism `alg -> M_2(F_q(t))` and inverse when split, else `NONE`.

     Raises: `MathError.Error` with `Unsupported` if `alg` is not over a finite field and parameters are not squares.

     Equivalents: Magma V2.30 H95 `IsMatrixRing`. *)
  val isMatrixRingFun : 'a quat_fun -> 'a matrix_iso_fun option

  (* `normSpaceFun alg` returns the `4`-by-`4` upper-triangular reduced-norm matrix `Q` (`x^T * Q * x = nrd(x)`).

     Equivalents: Magma V2.30 H95 `NormSpace`. *)
  val normSpaceFun : 'a quat_fun -> 'a RatFunField.uni_elt MatCtx.mat

  (* `normConicFun alg` returns the `3`-by-`3` trace-zero reduced-norm conic matrix over `K(t)`.

     Equivalents: Magma V2.30 H95 `Conic`. *)
  val normConicFun : 'a quat_fun -> 'a RatFunField.uni_elt MatCtx.mat

  (* `maximalOrderFun alg` computes a maximal `F_q[t]`-order in `alg` (odd char or char 2).

     Raises: `MathError.Error` with `Unsupported` if `alg` is not over a finite field.

     Equivalents: Magma V2.30 H95 `MaximalOrder`. *)
  val maximalOrderFun : 'a quat_fun -> 'a order_fun

  (* `eichlerOrderFun (omax, levelPoly)` computes an Eichler suborder of `omax` of monic level `levelPoly` coprime to `D`.

     Raises: `MathError.Error` with `Domain` or `Unsupported` on non-maximal `omax` or invalid `levelPoly`.

     Equivalents: Magma V2.30 H95 `Order(O, N)`. *)
  val eichlerOrderFun : 'a order_fun * 'a PolyCtx.poly -> 'a order_fun

  (* `pMaximalOrderFun (ord, p)` enlarges `ord` to a `p`-maximal `F_q[t]`-order at monic irreducible `p(t)`.

     Raises: `MathError.Error` with `Domain` or `NotIrreducible` if `p` is constant or reducible.

     Equivalents: Magma V2.30 H95 `pMaximalOrder`. *)
  val pMaximalOrderFun : 'a order_fun * 'a PolyCtx.poly -> 'a order_fun

  (* `orderIntersectionFun (o1, o2)` returns the intersection order `o1 cap o2` over `K[t]`. *)
  val orderIntersectionFun : 'a order_fun * 'a order_fun -> 'a order_fun

  (* `orderEqualFun (o1, o2)` tests exact equality of two `K[t]`-orders in the same algebra. *)
  val orderEqualFun : 'a order_fun * 'a order_fun -> bool

  (* `orderAlgFun ord` returns the ambient function-field quaternion algebra of `ord`. *)
  val orderAlgFun : 'a order_fun -> 'a quat_fun

  (* `orderBasisFun ord` returns the canonical `K[t]`-basis of `ord`.

     Equivalents: Magma V2.30 H95 `Basis`. *)
  val orderBasisFun : 'a order_fun -> 'a elt_fun vector

  (* `orderContainsFun (ord, x)` tests whether `x` belongs to `ord`. *)
  val orderContainsFun : 'a order_fun * 'a elt_fun -> bool

  (* `orderDiscriminantFun ord` returns the monic reduced discriminant polynomial `discrd(ord)` in `K[t]`.

     Equivalents: Magma V2.30 H95 `Discriminant`. *)
  val orderDiscriminantFun : 'a order_fun -> 'a PolyCtx.poly

  (* `orderLevelFun ord` returns the Eichler level polynomial `discrd(ord) / D` in `F_q[t]`.

     Equivalents: Magma V2.30 H95 `Level`. *)
  val orderLevelFun : 'a order_fun -> 'a PolyCtx.poly

  (* `isMaximalOrderFun ord` returns `true` iff `orderDiscriminantFun ord` equals `discriminantFun (orderAlgFun ord)`.

     Equivalents: Magma V2.30 H95 `IsMaximal`. *)
  val isMaximalOrderFun : 'a order_fun -> bool

  (* `isEichlerOrderFun ord` tests whether `ord` is locally Eichler at every finite prime dividing `discrd(ord)`.

     Equivalents: Magma V2.30 H95 `IsEichler`. *)
  val isEichlerOrderFun : 'a order_fun -> bool

  (* `idealFromOrderFun ord` views `ord` as the principal unit ideal `1 * ord`. *)
  val idealFromOrderFun : 'a order_fun -> 'a ideal_fun

  (* `idealFromGensFun (ord, gens)` builds the left `ord`-ideal `sum ord * g_i` generated by `gens`.

     Raises: `MathError.Error` with `Domain` if `gens` spans less than rank 4. *)
  val idealFromGensFun : 'a order_fun * 'a elt_fun list -> 'a ideal_fun

  (* `idealEqualFun (i1, i2)` tests exact equality of two `K[t]`-ideals in the same algebra. *)
  val idealEqualFun : 'a ideal_fun * 'a ideal_fun -> bool

  (* `idealAlgFun idl` returns the ambient function-field quaternion algebra of `idl`. *)
  val idealAlgFun : 'a ideal_fun -> 'a quat_fun

  (* `idealBasisFun idl` returns the canonical `K[t]`-basis of `idl`. *)
  val idealBasisFun : 'a ideal_fun -> 'a elt_fun vector

  (* `idealContainsFun (idl, x)` tests whether `x` belongs to `idl`. *)
  val idealContainsFun : 'a ideal_fun * 'a elt_fun -> bool

  (* `idealNormFun idl` returns the canonical monic reduced norm `nrd(idl)` in `K(t)`.

     Equivalents: Magma V2.30 H95 `Norm`. *)
  val idealNormFun : 'a ideal_fun -> 'a RatFunField.uni_elt

  (* `leftOrderFun idl` returns the left order `O_L(idl) = {x : x * idl <= idl}`.

     Equivalents: Magma V2.30 H95 `LeftOrder`. *)
  val leftOrderFun : 'a ideal_fun -> 'a order_fun

  (* `rightOrderFun idl` returns the right order `O_R(idl) = {x : idl * x <= idl}`.

     Equivalents: Magma V2.30 H95 `RightOrder`. *)
  val rightOrderFun : 'a ideal_fun -> 'a order_fun

  (* `conjugateIdealFun idl` returns the conjugate ideal `{bar(x) : x in idl}`.

     Equivalents: Magma V2.30 H95 `Conjugate`. *)
  val conjugateIdealFun : 'a ideal_fun -> 'a ideal_fun

  (* `idealMulFun (i1, i2)` returns the product ideal `i1 * i2`. *)
  val idealMulFun : 'a ideal_fun * 'a ideal_fun -> 'a ideal_fun

  (* `idealColonLeftFun (i1, i2)` returns the left colon `{x : x * i2 <= i1}`.

     Equivalents: Magma V2.30 H95 `ColonIdeal`. *)
  val idealColonLeftFun : 'a ideal_fun * 'a ideal_fun -> 'a ideal_fun

  (* `idealColonRightFun (i1, i2)` returns the right colon `{x : i2 * x <= i1}`.

     Equivalents: Magma V2.30 H95 `ColonIdeal`. *)
  val idealColonRightFun : 'a ideal_fun * 'a ideal_fun -> 'a ideal_fun
end
