(* Dokchitser-Dokchitser local Weil-Deligne representations `(W_{Q_p}, rho, N)`
   of `Gal(Q_p-bar / Q_p)`: unramified, tame, and wild 1D characters, principal
   series, Steinberg/special representations, dihedral/supercuspidal quadratic
   inductions, finite local Galois representations, tensor/dual/twist/det and
   Frobenius semisimplification, Artin and Swan conductors, local Euler factors,
   and Deligne local root numbers and epsilon factors.

   Uses Tate-Deligne conventions: local Artin reciprocity sends `p` to geometric
   Frobenius `Frob_p^-1`, the additive character `psi_p(x) = exp(-2*pi*i*{x}_p)`
   has conductor `0` with self-dual measure `dx(Z_p) = 1`, and `Sp(n)` has
   geometric Frobenius eigenvalues `1, p^-1, ..., p^{-(n-1)}`.

   Area: Mathematics

   Equivalents: Magma V2.30 H58 `GaloisRepresentation`, `UnramifiedCharacter`,
   `PrincipalSeries`, `SP`, `DirectSum`, `TensorProduct`, `Dual`, `Determinant`,
   `Semisimplification`, `InertiaInvariants`, `Conductor`, `ConductorExponent`,
   `EulerFactor`, `EpsilonFactor`, `RootNumber`. *)
signature LOCAL_GAL_REP =
sig
  (* ---- Types ---- *)

  (* Local Weil-Deligne representation `(W_{Q_p}, rho, N)` over `Q_p`. *)
  type rep

  (* Inertia and monodromy invariants `(V^{I, N=0}, Frob_p^-1)` of a Weil-Deligne representation. *)
  type inertia_invariants = {
    inertiaDim : int,                         (* Dimension `dim V^I` of inertia invariants. *)
    monodromyKerDim : int,                    (* Dimension `dim V^{I, N=0}` of inertia and monodromy invariants. *)
    frobEigenvalues : ComplexBall.t list      (* Geometric Frobenius eigenvalues on `V^{I, N=0}`. *)
  }

  (* ---- Constructors ---- *)

  (* `trivial p` constructs the 1-dimensional trivial representation of `W_{Q_p}`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime. *)
  val trivial : IntInf.int -> rep

  (* `unramifiedChar (p, frobVal)` constructs the unramified 1D character sending geometric Frobenius `Frob_p^-1` to complex ball `frobVal`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime or `Domain` if `frobVal` contains zero.

     Equivalents: Magma V2.30 H58 `UnramifiedCharacter`. *)
  val unramifiedChar : IntInf.int * ComplexBall.t -> rep

  (* `unramifiedCharRat (p, frobVal)` constructs the unramified 1D character sending geometric Frobenius to exact rational `frobVal <> 0`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime or `Domain` if `frobVal = 0`. *)
  val unramifiedCharRat : IntInf.int * Rational.t -> rep

  (* `cyclotomicChar (p, k)` constructs the `k`-th power of the cyclotomic / norm character `|.|_p^k` (`Frob_p^-1 |-> p^(-k)`).

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime. *)
  val cyclotomicChar : IntInf.int * int -> rep

  (* `tameChar (p, frobVal, orderM, expK)` constructs a tamely ramified character with `chi(p) = frobVal` and `chi(g) = exp(2*pi*i*expK/orderM)` on `F_p^* = <g>`.

     Raises: `MathError.Error` with `NotPrime` or `Domain` if `orderM < 1` or `orderM` does not divide `p - 1`. *)
  val tameChar : IntInf.int * ComplexBall.t * int * int -> rep

  (* `localChar (p, frobVal, znGroup, unitChar)` constructs a smooth 1D character `chi : Q_p^* -> C^*` with `chi(p) = frobVal` and `chi|_{Z_p^*} = unitChar`.

     Requires `ZnStar.modulus znGroup` to be a power of `p` (`p^c`, `c >= 0`).

     Raises: `MathError.Error` with `NotPrime` or `Domain` on invalid modulus or zero `frobVal`. *)
  val localChar : IntInf.int * ComplexBall.t * ZnStar.group * ZnStar.dchar -> rep

  (* `fromDirichletCharAtPrime (p, znGroup, dirChar)` constructs the local component `chi_p` at prime `p` of global primitive Dirichlet character `dirChar`.

     Normalized so the adelic product `prod_v w_v(chi_v) = 1` with `archimedeanRootNumberSign`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime. *)
  val fromDirichletCharAtPrime : IntInf.int * ZnStar.group * ZnStar.dchar -> rep

  (* `principalSeries (chi1, chi2)` constructs the 2-dimensional principal series representation `chi1 (+) chi2`.

     Raises: `MathError.Error` with `RingMismatch` if primes differ or `Domain` if either argument is not 1-dimensional.

     Equivalents: Magma V2.30 H58 `PrincipalSeries`. *)
  val principalSeries : rep * rep -> rep

  (* `steinberg (p, n)` constructs the `n`-dimensional Steinberg / special representation `Sp(n)` with nonzero monodromy `N` for `n >= 2`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime or `Domain` if `n < 1`.

     Equivalents: Magma V2.30 H58 `SP`. *)
  val steinberg : IntInf.int * int -> rep

  (* `special (n, baseRep)` constructs the twisted special representation `Sp(n) (x) baseRep` (`n >= 1`).

     Raises: `MathError.Error` with `Domain` if `n < 1`.

     Equivalents: Magma V2.30 H58 `SP`. *)
  val special : int * rep -> rep

  (* `inducedQuad {quadField, frobVal, condExp, unitPhase}` constructs the 2-dimensional dihedral/supercuspidal induction `Ind_{E/Q_p}(chi)` from quadratic `quadField`.

     Here `frobVal = chi(pi_E)`, `condExp >= 0` is the conductor exponent `a_E(chi)`,
     and `unitPhase u` gives `r in Q/Z` with `chi(u) = exp(2*pi*i*r)` for `u in O_E^*`.

     Raises: `MathError.Error` with `Domain` if `LocalField.degree quadField <> 2` or `condExp < 0`. *)
  val inducedQuad : {
    quadField : LocalField.field,
    frobVal : ComplexBall.t,
    condExp : int,
    unitPhase : PadicExt.elt -> Rational.t
  } -> rep

  (* `inducedQuadUnram (quadField, frobVal)` constructs `Ind_{E/Q_p}(chi)` for unramified character `chi(pi_E) = frobVal` on quadratic `quadField`.

     Raises: `MathError.Error` with `Domain` if `LocalField.degree quadField <> 2`. *)
  val inducedQuadUnram : LocalField.field * ComplexBall.t -> rep

  (* `inducedQuadTame {quadField, frobVal, orderM, expK}` constructs `Ind_{E/Q_p}(chi)` for tame `chi` of order dividing `orderM | (q_E - 1)` on quadratic `quadField`.

     Raises: `MathError.Error` with `Domain` if `quadField` is not quadratic or `orderM` does not divide `q_E - 1`. *)
  val inducedQuadTame : {
    quadField : LocalField.field,
    frobVal : ComplexBall.t,
    orderM : int,
    expK : int
  } -> rep

  (* `fromLocalFieldRegular lf` constructs the regular Galois representation `C[Gal(lf / Q_p)]` of a Galois `LocalField.field`.

     Raises: `MathError.Error` with `Domain` if `lf` is not Galois over `Q_p`. *)
  val fromLocalFieldRegular : LocalField.field -> rep

  (* `fromLocalFieldChar {localField, dim, traceVals, frobValsOpt}` constructs a Galois representation factoring through Galois `localField` from exact character traces.

     `traceVals` must have length `|Aut(localField)|` aligned with `#elements (LocalField.automorphismGroup localField)`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` on invalid inputs. *)
  val fromLocalFieldChar : {
    localField : LocalField.field,
    dim : int,
    traceVals : Rational.t vector,
    frobValsOpt : ComplexBall.t list option
  } -> rep

  (* `fromUnramMatrices (p, frobMat, monoMat)` constructs an unramified Weil-Deligne representation from explicit geometric Frobenius and nilpotent monodromy matrices.

     Raises: `MathError.Error` with `NotPrime`, `DimensionMismatch`, or `Domain` if matrices are invalid or fail `Phi * N = p^-1 * N * Phi`. *)
  val fromUnramMatrices : IntInf.int * ComplexBall.t vector vector * ComplexBall.t vector vector -> rep

  (* ---- Representation algebra operations ---- *)

  (* `directSum (r1, r2)` returns the direct sum `r1 (+) r2`.

     Raises: `MathError.Error` with `RingMismatch` if `r1` and `r2` have different primes.

     Equivalents: Magma V2.30 H58 `DirectSum`. *)
  val directSum : rep * rep -> rep

  (* `tensor (r1, r2)` returns the tensor product `r1 (x) r2` (applying Clebsch-Gordan on `Sp(m) (x) Sp(n)` and Frobenius reciprocity on induced blocks).

     Raises: `MathError.Error` with `RingMismatch` if `r1` and `r2` have different primes.

     Equivalents: Magma V2.30 H58 `TensorProduct`. *)
  val tensor : rep * rep -> rep

  (* `dual r` returns the contragredient (dual) Weil-Deligne representation `r^v`.

     Equivalents: Magma V2.30 H58 `Dual`. *)
  val dual : rep -> rep

  (* `twist (r, chi)` returns the twist `r (x) chi` by 1-dimensional character `chi`.

     Raises: `MathError.Error` with `RingMismatch` if primes differ or `Domain` if `dimension chi <> 1`. *)
  val twist : rep * rep -> rep

  (* `twistUnram (r, alpha)` twists `r` by the unramified character sending `Frob_p^-1 |-> alpha`.

     Raises: `MathError.Error` with `Domain` if `alpha` contains zero. *)
  val twistUnram : rep * ComplexBall.t -> rep

  (* `cyclotomicTwist (r, k)` returns the Tate twist `r(k) = r (x) |.|_p^k`. *)
  val cyclotomicTwist : rep * int -> rep

  (* `determinant r` returns the 1-dimensional determinant character `det(r)`.

     Equivalents: Magma V2.30 H58 `Determinant`. *)
  val determinant : rep -> rep

  (* `frobeniusSemisimplify r` replaces geometric Frobenius by its semisimple part while preserving monodromy `N`.

     Equivalents: Magma V2.30 H58 `Semisimplification`. *)
  val frobeniusSemisimplify : rep -> rep

  (* ---- Exact invariants, Euler factors, and Deligne epsilon / root numbers ---- *)

  (* `prime r` returns the prime `p` of `r`. *)
  val prime : rep -> IntInf.int

  (* `dimension r` returns the vector-space dimension `dim(r)`.

     Equivalents: Magma V2.30 H58 `Degree`. *)
  val dimension : rep -> int

  (* `isUnramified r` returns `true` iff inertia acts trivially and `N = 0` (`artinConductor r = 0`).

     Equivalents: Magma V2.30 H58 `IsUnramified`. *)
  val isUnramified : rep -> bool

  (* `isTamelyRamified r` returns `true` iff wild inertia acts trivially (`swanConductor r = 0`).

     Equivalents: Magma V2.30 H58 `IsTamelyRamified`. *)
  val isTamelyRamified : rep -> bool

  (* `isSemisimple r` returns `true` iff geometric Frobenius acts semisimply on `r`.

     Equivalents: Magma V2.30 H58 `IsSemisimple`. *)
  val isSemisimple : rep -> bool

  (* `inertiaInvariants prec r` computes `V^I`, `V^{I, N=0}`, and the geometric Frobenius eigenvalues on `V^{I, N=0}` at `prec` bits.

     Equivalents: Magma V2.30 H58 `InertiaInvariants`. *)
  val inertiaInvariants : int -> rep -> inertia_invariants

  (* `inertiaDim r` returns `dim(V^I)`. *)
  val inertiaDim : rep -> int

  (* `inertiaMonodromyDim r` returns `dim(V^{I, N=0})`. *)
  val inertiaMonodromyDim : rep -> int

  (* `artinConductor r` returns the exact Artin conductor exponent `a(r) = sw(r) + dim(V) - dim(V^{I, N=0})`.

     Equivalents: Magma V2.30 H58 `ConductorExponent`. *)
  val artinConductor : rep -> int

  (* `swanConductor r` returns the exact Swan (wild) conductor exponent `sw(r)`. *)
  val swanConductor : rep -> int

  (* `eulerFactor prec r` computes the local Euler polynomial `P_p(T) = det(1 - T * Frob_p^-1 | V^{I, N=0})` at `prec` bits.

     Equivalents: Magma V2.30 H58 `EulerFactor`. *)
  val eulerFactor : int -> rep -> ComplexBall.t PolyCtx.poly

  (* `eulerFactorRatOpt r` returns `SOME P_p(T)` as an exact `RatPoly.t` when all Frobenius coefficients are rational, else `NONE`. *)
  val eulerFactorRatOpt : rep -> RatPoly.t option

  (* `epsilonFactor prec r` computes the Deligne local constant `epsilon(r, psi_p, dx)` at `prec` bits.

     Raises: `MathError.Error` with `Unsupported` on non-abelian high-degree Galois blocks lacking an explicit character decomposition.

     Equivalents: Magma V2.30 H58 `EpsilonFactor`. *)
  val epsilonFactor : int -> rep -> ComplexBall.t

  (* `rootNumber prec r` computes the normalized local root number `w(r) = epsilon(r) / |epsilon(r)|` on the unit circle at `prec` bits.

     Raises: `MathError.Error` with `Unsupported` if `epsilonFactor` is unsupported for a block.

     Equivalents: Magma V2.30 H58 `RootNumber`. *)
  val rootNumber : int -> rep -> ComplexBall.t

  (* `detAtNegOne prec r` evaluates `det(r)(-1)` at `prec` bits (the right-hand side of the local functional equation `eps(r)*eps(r^v(1)) = det(r)(-1)`). *)
  val detAtNegOne : int -> rep -> ComplexBall.t

  (* `archimedeanRootNumberSign isOdd` returns the archimedean local root number `w_oo` for `psi_oo(x) = exp(2*pi*i*x)` (`1` if even, `+i` if odd). *)
  val archimedeanRootNumberSign : bool -> ComplexBall.t

  (* `toString r` returns a concise human-readable ASCII summary of `r`. *)
  val toString : rep -> string
end
