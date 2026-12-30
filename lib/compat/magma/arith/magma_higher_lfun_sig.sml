(* Magma V2.30 typed compatibility facades for Hilbert Modular Forms (`H149`),
   Modular Forms over Imaginary Quadratic Fields (`H150`), Algebraic Modular
   Forms (`H151`, V2.29), Admissible Representations of `GL_2(Q_p)` (`H152`),
   Hypergeometric Motives (`H138`), and L-Functions (`H139`).

   Wraps `HilbertMF`, `BianchiMF`, `AlgMF`, `AdmissibleGL2`, `Hgm`, `HgmExt`,
   `LFun`, and `LFunExt` with exact Magma V2.30 intrinsic names.

   Area: Mathematics

   Equivalents: Magma V2.30 `H149` (`Hilbert Modular Forms`), `H150` (`Modular
   Forms over Imaginary Quadratic Fields`), `H151` (`Algebraic Modular Forms`),
   `H152` (`Admissible Representations of GL_2(Q_p)`), `H138` (`Hypergeometric
   Motives`), `H139` (`L-Functions`). *)

(* Magma V2.30 Hilbert Modular Forms compatibility facade (`H149`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H149` (`HilbertCuspForms`, `QuaternionAlgebra`,
   `Dimension`, `HeckeOperator`, `AtkinLehnerOperator`, `NewformDecomposition`,
   `Mass`). *)
signature MAGMA_MOD_FRM_HIL =
sig
  (* Hilbert modular form space (`HilbertMF.t`, refined via `where type`). *)
  type space

  (* Hecke-irreducible cuspidal newform eigenspace (`HilbertMF.newform`). *)
  type newform = HilbertMF.newform

  (* `HilbertCuspForms spec` constructs `M_weight(level)` over totally real `field`. *)
  val HilbertCuspForms : {
    field : Nf.t,
    level : Ideal.t,
    weight : int list,
    budget : MathBudget.t
  } -> space

  (* `BaseField sp` returns the totally real base number field `F` of `sp`. *)
  val BaseField : space -> Nf.t

  (* `Level sp` returns the level ideal `N` of `sp`. *)
  val Level : space -> Ideal.t

  (* `Weight sp` returns the weight vector `[k_1, ..., k_d]` of `sp`. *)
  val Weight : space -> int list

  (* `Dimension sp` returns the total `Q`-dimension of `sp`. *)
  val Dimension : space -> int

  (* `CuspidalDimension sp` returns the `Q`-dimension of the cuspidal subspace of `sp`. *)
  val CuspidalDimension : space -> int

  (* `QuaternionAlgebra sp` returns the totally definite quaternion algebra backing `sp`. *)
  val QuaternionAlgebra : space -> QuatAlg.quat_nf

  (* `QuaternionOrder sp` returns the definite Eichler `O_F`-order backing `sp`. *)
  val QuaternionOrder : space -> QuatAlg.order_nf

  (* `LeftIdealClassCount sp` returns the number `h(O)` of left `O`-ideal classes. *)
  val LeftIdealClassCount : space -> int

  (* `UnitIndices sp` returns `[w_1, ..., w_h]` with `w_i = [O_R(I_i)^* : O_F^*]`. *)
  val UnitIndices : space -> int vector

  (* `Mass sp` returns the certified Eichler mass of `sp`. *)
  val Mass : space -> Rational.t

  (* `HeckeOperator (sp, primeIdeal)` computes the exact Hecke matrix `T_p` on `sp`. *)
  val HeckeOperator : space * Ideal.t -> RatMat.t

  (* `AtkinLehnerOperator (sp, primeIdeal)` computes the Atkin-Lehner involution `W_p` on `sp`. *)
  val AtkinLehnerOperator : space * Ideal.t -> RatMat.t

  (* `EisensteinSubspace sp` returns a row-basis matrix spanning the Eisenstein subspace. *)
  val EisensteinSubspace : space -> RatMat.t

  (* `CuspidalSubspace sp` returns a row-basis matrix spanning the cuspidal subspace. *)
  val CuspidalSubspace : space -> RatMat.t

  (* `RestrictOperator (sp, basisMat, opMat)` restricts `opMat` to the invariant subspace `basisMat`. *)
  val RestrictOperator : space * RatMat.t * RatMat.t -> RatMat.t

  (* `NewformDecomposition (sp, primes)` splits `CuspidalSubspace sp` into Hecke-irreducible newforms. *)
  val NewformDecomposition : space * Ideal.t list -> newform list
end

(* Magma V2.30 Modular Forms over Imaginary Quadratic Fields (Bianchi) compatibility facade (`H150`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H150` (`BianchiCuspForms`, `Dimension`, `Cusps`,
   `HeckeOperator`, `AtkinLehnerOperator`, `NewformDecomposition`). *)
signature MAGMA_MOD_FRM_BIANCHI =
sig
  (* Bianchi modular symbols and cuspidal homology space (`BianchiMF.t`, refined via `where type`). *)
  type space

  (* Hecke-irreducible cuspidal Bianchi newform (`BianchiMF.newform`). *)
  type newform = BianchiMF.newform

  (* `BianchiCuspForms spec` constructs weight-`weight` Bianchi modular symbols over `Q(sqrt(disc))`. *)
  val BianchiCuspForms : {
    disc : IntInf.int,
    level : Ideal.t,
    weight : int,
    budget : MathBudget.t
  } -> space

  (* `BianchiCuspFormsFromField spec` constructs Bianchi modular symbols from an imaginary quadratic `Nf.t`. *)
  val BianchiCuspFormsFromField : {
    field : Nf.t,
    level : Ideal.t,
    weight : int,
    budget : MathBudget.t
  } -> space

  (* `BaseField sp` returns the imaginary quadratic base field `K` of `sp`. *)
  val BaseField : space -> Nf.t

  (* `Discriminant sp` returns the fundamental discriminant `D < 0` of `BaseField sp`. *)
  val Discriminant : space -> IntInf.int

  (* `Level sp` returns the level ideal `N` of `sp`. *)
  val Level : space -> Ideal.t

  (* `Weight sp` returns the modular weight of `sp`. *)
  val Weight : space -> int

  (* `Cusps sp` returns inequivalent cusp representatives of `Gamma_0(N) \ P^1(K)`. *)
  val Cusps : space -> Nf.elt option list

  (* `NumberOfCusps sp` returns the number of inequivalent cusps of `Gamma_0(N)`. *)
  val NumberOfCusps : space -> int

  (* `HomologyDimension sp` returns the relative Bianchi modular symbol dimension. *)
  val HomologyDimension : space -> int

  (* `Dimension sp` returns the cuspidal dimension `dim_Q S_2(Gamma_0(N))`. *)
  val Dimension : space -> int

  (* `HeckeOperator (sp, primeIdeal)` computes the exact Hecke matrix `T_p` on cuspidal homology. *)
  val HeckeOperator : space * Ideal.t -> RatMat.t

  (* `AtkinLehnerOperator (sp, primeIdeal)` computes the Atkin-Lehner involution `W_{p^e}`. *)
  val AtkinLehnerOperator : space * Ideal.t -> RatMat.t

  (* `NewformDecomposition (sp, primes)` splits `S_2(Gamma_0(N))` into Hecke-irreducible eigenspaces. *)
  val NewformDecomposition : space * Ideal.t list -> newform list
end

(* Magma V2.30 Algebraic Modular Forms compatibility facade (`H151`, V2.29).

   Area: Mathematics

   Equivalents: Magma V2.30 `H151` (`OrthogonalModularForms`,
   `UnitaryModularForms`, `Dimension`, `GenusRepresentatives`, `Mass`,
   `HeckeOperator`, `CuspidalSubspace`, `Decomposition`). *)
signature MAGMA_MOD_FRM_ALG =
sig
  (* Algebraic modular form space (`AlgMF.t`, refined via `where type`). *)
  type space

  (* Hecke-irreducible eigenform subspace (`AlgMF.eigenform`). *)
  type eigenform = AlgMF.eigenform

  (* `OrthogonalModularForms spec` builds algebraic modular forms on the orthogonal genus of `gram`. *)
  val OrthogonalModularForms : {
    gram : IntMat.t,
    weight : int,
    character : (IntMat.t -> Rational.t) option,
    budget : MathBudget.t
  } -> (space, space) MathError.decision

  (* `UnitaryModularForms spec` builds algebraic modular forms on a definite Hermitian lattice genus. *)
  val UnitaryModularForms : {
    hermitianGram : (Rational.t * Rational.t) vector vector,
    disc : IntInf.int,
    budget : MathBudget.t
  } -> (space, space) MathError.decision

  (* `Dimension sp` returns the `Q`-dimension of `sp`. *)
  val Dimension : space -> int

  (* `GenusSize sp` returns the number of isometry classes in the lattice genus. *)
  val GenusSize : space -> int

  (* `GenusRepresentatives sp` returns reduced integer Gram matrices of all genus classes. *)
  val GenusRepresentatives : space -> IntMat.t list

  (* `AutomorphismOrders sp` returns `[|Aut(L_1)|, ..., |Aut(L_h)|]`. *)
  val AutomorphismOrders : space -> IntInf.int vector

  (* `Mass sp` returns the certified genus mass `sum_i 1 / |Aut(L_i)|`. *)
  val Mass : space -> Rational.t

  (* `PeterssonWeights sp` returns the positive diagonal weights of the Petersson inner product. *)
  val PeterssonWeights : space -> Rational.t vector

  (* `HeckeOperator (sp, p)` computes the Kneser `p`-neighbor Hecke matrix `T_p` on `sp`. *)
  val HeckeOperator : space * IntInf.int -> RatMat.t

  (* `HeckeOperatorK (sp, p, k)` computes the higher Kneser `p`-neighbor Hecke matrix `T_{p,k}`. *)
  val HeckeOperatorK : space * IntInf.int * int -> RatMat.t

  (* `EisensteinSubspace sp` returns a row-basis matrix spanning the Eisenstein subspace. *)
  val EisensteinSubspace : space -> RatMat.t

  (* `CuspidalSubspace sp` returns a row-basis matrix spanning the cuspidal subspace. *)
  val CuspidalSubspace : space -> RatMat.t

  (* `IsSelfAdjoint (sp, opMat)` checks `W * opMat = opMat^T * W` under Petersson weights. *)
  val IsSelfAdjoint : space * RatMat.t -> bool

  (* `Decomposition (sp, primes)` splits `CuspidalSubspace sp` into Hecke-irreducible eigenforms. *)
  val Decomposition : space * IntInf.int list -> eigenform list
end

(* Magma V2.30 Admissible Representations of `GL_2(Q_p)` compatibility facade (`H152`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H152` (`LocalComponent`, `PrincipalSeries`,
   `SpecialRepresentation`, `SupercuspidalRepresentation`, `Conductor`,
   `IsMinimal`, `EulerFactor`, `RootNumber`, `WeilDeligneRepresentation`). *)
signature MAGMA_REP_LOC =
sig
  (* Smooth irreducible admissible representation of `GL_2(Q_p)` (`AdmissibleGL2.t`, refined via `where type`). *)
  type rep

  (* Langlands classification type (`AdmissibleGL2.rep_kind`). *)
  type rep_kind = AdmissibleGL2.rep_kind

  (* Fine subtype of a supercuspidal representation (`AdmissibleGL2.supercuspidal_kind`). *)
  type supercuspidal_kind = AdmissibleGL2.supercuspidal_kind

  (* Classical newform invariants for local classification (`AdmissibleGL2.newform_data`). *)
  type newform_data = AdmissibleGL2.newform_data

  (* `PrincipalSeries spec` constructs `PS(chi1, chi2)` from two 1D characters at `prime`. *)
  val PrincipalSeries : {
    prime : IntInf.int,
    chi1 : LocalGalRep.rep,
    chi2 : LocalGalRep.rep
  } -> rep

  (* `UnramifiedPrincipalSeries spec` constructs an unramified principal series from `(prime, weight, ap, chiAtP)`. *)
  val UnramifiedPrincipalSeries : {
    prime : IntInf.int,
    weight : int,
    ap : Rational.t,
    chiAtP : Rational.t
  } -> rep

  (* `SteinbergRepresentation spec` constructs an unramified-twisted Steinberg representation. *)
  val SteinbergRepresentation : {
    prime : IntInf.int,
    sign : int,
    weight : int
  } -> rep

  (* `SpecialRepresentation spec` constructs `Sp(2) (x) twist` from 1D character `twist`. *)
  val SpecialRepresentation : {
    prime : IntInf.int,
    twist : LocalGalRep.rep
  } -> rep

  (* `SupercuspidalRepresentation spec` constructs a dihedral supercuspidal `Ind_{E/Q_p}(chi)`. *)
  val SupercuspidalRepresentation : {
    prime : IntInf.int,
    quadField : LocalField.field,
    condExp : int,
    centralCharCond : int,
    frobVal : ComplexBall.t,
    unitPhase : PadicExt.elt -> Rational.t
  } -> rep

  (* `LocalComponent data` classifies `pi_p(f)` from classical newform invariants `data`. *)
  val LocalComponent : newform_data -> rep

  (* `LocalComponentFromModForm (space, form, prime)` computes `pi_p(form)` for a `ModForm.form` newform. *)
  val LocalComponentFromModForm : ModForm.space * ModForm.form * IntInf.int -> rep

  (* `Prime pi` returns the residue prime `p` of `pi`. *)
  val Prime : rep -> IntInf.int

  (* `RepresentationKind pi` returns `PrincipalSeries`, `Special`, or `Supercuspidal`. *)
  val RepresentationKind : rep -> rep_kind

  (* `SupercuspidalKind pi` returns `SOME sk` if `pi` is supercuspidal, else `NONE`. *)
  val SupercuspidalKind : rep -> supercuspidal_kind option

  (* `Conductor pi` returns the exact Artin conductor exponent `c(pi) >= 0`. *)
  val Conductor : rep -> int

  (* `CentralCharacterConductor pi` returns the central character conductor exponent. *)
  val CentralCharacterConductor : rep -> int

  (* `IsUnramified pi` returns `true` iff `Conductor pi = 0`. *)
  val IsUnramified : rep -> bool

  (* `IsPrincipalSeries pi` returns `true` iff `pi` is a principal series representation. *)
  val IsPrincipalSeries : rep -> bool

  (* `IsSpecial pi` returns `true` iff `pi` is a special/Steinberg representation. *)
  val IsSpecial : rep -> bool

  (* `IsSteinberg pi` returns `true` iff `pi` is an unramified-twisted Steinberg representation. *)
  val IsSteinberg : rep -> bool

  (* `IsSupercuspidal pi` returns `true` iff `pi` is supercuspidal. *)
  val IsSupercuspidal : rep -> bool

  (* `IsTempered pi` returns `true` iff `pi` is tempered. *)
  val IsTempered : rep -> bool

  (* `IsMinimal pi` returns `true` iff `Conductor pi = MinimalTwistConductor pi`. *)
  val IsMinimal : rep -> bool

  (* `MinimalTwistConductor pi` returns the minimal conductor exponent over all 1D character twists. *)
  val MinimalTwistConductor : rep -> int

  (* `HasNonzeroMonodromy pi` returns `true` iff the Weil-Deligne monodromy operator `N` is nonzero. *)
  val HasNonzeroMonodromy : rep -> bool

  (* `EulerFactor pi` returns the exact local Euler polynomial `L_p(pi, T)^(-1)` in `Q[T]`. *)
  val EulerFactor : rep -> RatPoly.t

  (* `RootNumber prec pi` returns `SOME w_p` at `prec` bits when determined, else `NONE`. *)
  val RootNumber : int -> rep -> ComplexBall.t option

  (* `WeilDeligneRepresentation pi` returns `SOME wd` giving the attached `LocalGalRep.rep`, else `NONE`. *)
  val WeilDeligneRepresentation : rep -> LocalGalRep.rep option

  (* `ToString pi` returns a concise human-readable ASCII summary of `pi`. *)
  val ToString : rep -> string
end

(* Magma V2.30 Hypergeometric Motives compatibility facade (`H138`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H138` (`HypergeometricData`, `AlphaBetaData`,
   `GammaList`, `CyclotomicData`, `PossibleHypergeometricData`, `WildPrimes`,
   `TamePrimes`, `BadPrimes`, `EulerFactor`, `EllipticCurve`,
   `ArtinRepresentation`, `LSeries`). *)
signature MAGMA_HGM =
sig
  (* Hypergeometric motive family handle (`Hgm.t`, refined via `where type`). *)
  type hgm

  (* Local Euler factor and conductor exponent data (`HgmExt.local_data`). *)
  type local_data = HgmExt.local_data

  (* `HypergeometricData (cycloA, cycloB)` initializes a hypergeometric motive from cyclotomic lists. *)
  val HypergeometricData : int list * int list -> hgm

  (* `AlphaBetaData h` returns sorted rational parameter vectors `(alpha, beta)`. *)
  val AlphaBetaData : hgm -> Rational.t vector * Rational.t vector

  (* `GammaList h` returns signed integer Gamma-factor exponents `(v, gamma_v)`. *)
  val GammaList : hgm -> (int * int) list

  (* `CyclotomicData h` returns the cyclotomic index lists `(A, B)`. *)
  val CyclotomicData : hgm -> int list * int list

  (* `Parameters h` returns `{degree, weight, hodge, mConst}` of `h`. *)
  val Parameters : hgm -> {degree : int, weight : int, hodge : int vector, mConst : Rational.t}

  (* `IsSymmetrical h` tests whether `h` is self-twist symmetrical. *)
  val IsSymmetrical : hgm -> bool

  (* `Twist (h, d)` twists hypergeometric motive `h` by quadratic discriminant `d`. *)
  val Twist : hgm * IntInf.int -> hgm

  (* `PossibleHypergeometricData (deg, weightOpt)` enumerates irreducible families of degree `deg`. *)
  val PossibleHypergeometricData : int * int option -> hgm list

  (* `TraceOfFrobenius (h, tVal, p)` computes the Frobenius trace `a_p(H(tVal))`. *)
  val TraceOfFrobenius : hgm * Rational.t * IntInf.int -> IntInf.int

  (* `FrobeniusTraces (h, tVal, maxN)` computes `[a_1, ..., a_maxN]` of `H(tVal)`. *)
  val FrobeniusTraces : hgm * Rational.t * int -> IntInf.int vector

  (* `EulerFactor (h, tVal, p)` computes the local Euler factor `L_p(H(tVal), T) in Z[T]`. *)
  val EulerFactor : hgm * Rational.t * IntInf.int -> IntPoly.t

  (* `LSeriesRaw (h, tVal)` constructs the global `LFun.t` directly via `Hgm.toLFun`. *)
  val LSeriesRaw : hgm * Rational.t -> LFun.t

  (* `WildPrimes h` returns all wild primes dividing cyclotomic parameter denominators of `h`. *)
  val WildPrimes : hgm -> IntInf.int list

  (* `TamePrimes (h, tVal)` returns all tame bad primes of `H(tVal)`. *)
  val TamePrimes : hgm * Rational.t -> IntInf.int list

  (* `BadPrimes (h, tVal)` returns the sorted union of wild and tame bad primes of `H(tVal)`. *)
  val BadPrimes : hgm * Rational.t -> IntInf.int list

  (* `WildLocalData (h, tVal, p)` determines local conductor exponent and Euler factor at `p`. *)
  val WildLocalData : hgm * Rational.t * IntInf.int -> local_data

  (* `EllipticCurve (h, tVal)` identifies a degree-2 weight-1 motive with its rational elliptic curve. *)
  val EllipticCurve : hgm * Rational.t -> Ell.curve_q option

  (* `ArtinRepresentation (h, tVal)` identifies a weight-0 motive with its explicit `ArtinRep.t`. *)
  val ArtinRepresentation : hgm * Rational.t -> ArtinRep.t option

  (* `LSeries (h, tVal)` constructs the complete global `LFun.t` with repaired wild-prime Euler factors. *)
  val LSeries : hgm * Rational.t -> LFun.t

  (* `EulerFactorTable (h, tVal, primeBound)` computes `[(p, P_p(T))]` for all primes `p <= primeBound`. *)
  val EulerFactorTable : hgm * Rational.t * IntInf.int -> (IntInf.int * RatPoly.t) list
end

(* Magma V2.30 L-Functions compatibility facade (`H139`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H139` (`LSeries`, `RiemannZeta`, `TensorProduct`,
   `SymmetricPower`, `Translate`, `Twist`, `CheckFunctionalEquation`,
   `LTaylor`, `AnalyticRank`, `LeadingCoefficient`, `Zeros`,
   `LGetCoefficients`). *)
signature MAGMA_LSERIES =
sig
  (* High-level motivic L-function handle (`LFun.t`, refined via `where type`). *)
  type lfun

  (* Exact rational L-function data for an elliptic curve over `F_q(t)` (`LFunExt.ell_fun_lfun`). *)
  type ell_fun_lfun = LFunExt.ell_fun_lfun

  (* Functional-equation check result (`LFunExt.feq_check`). *)
  type feq_check = LFunExt.feq_check

  (* ---- Motivic L-series constructors ---- *)

  (* `LSeriesCreate spec` wraps a user-supplied `LSeries.spec` as an `lfun`. *)
  val LSeriesCreate : LSeries.spec -> lfun

  (* `RiemannZeta ()` constructs the Riemann zeta function `zeta(s)`. *)
  val RiemannZeta : unit -> lfun

  (* `LSeriesDirichlet (g, chi)` constructs the Dirichlet L-function `L(s, chi)`. *)
  val LSeriesDirichlet : ZnStar.group * ZnStar.dchar -> lfun

  (* `LSeriesNumberField k` constructs the Dedekind zeta function `zeta_K(s)`. *)
  val LSeriesNumberField : Nf.t -> lfun

  (* `LSeriesHecke (bnr, chi)` constructs the Hecke ray-class L-function `L(s, chi)`. *)
  val LSeriesHecke : Bnr.t * Bnr.ray_char -> lfun

  (* `LSeriesGrossencharacter (gc, chi)` constructs the Hecke Grossencharacter L-function. *)
  val LSeriesGrossencharacter : GChar.t * GChar.chi -> lfun

  (* `LSeriesEllipticCurve e` constructs the Hasse-Weil L-function `L(E, s)`. *)
  val LSeriesEllipticCurve : Ell.curve_q -> lfun

  (* `LSeriesGenus2 c` constructs the Hasse-Weil L-function `L(C, s)` of genus-2 curve `c`. *)
  val LSeriesGenus2 : Rational.t Hyperell.curve -> lfun

  (* `LSeriesModularForm (s, f)` constructs `L(f, s)` for modular eigenform `f`. *)
  val LSeriesModularForm : ModForm.space * ModForm.form -> lfun

  (* `LSeriesEtaQuotient pairs` constructs the L-function of an eigenform eta quotient. *)
  val LSeriesEtaQuotient : (int * int) list -> lfun

  (* `LSeriesQuadraticForm gram` constructs the Epstein zeta function of even lattice `gram`. *)
  val LSeriesQuadraticForm : IntMat.t -> lfun

  (* `LSeriesArtin (k, gal, repMatrices, ord)` constructs an Artin L-function via `LFun.fromArtin`. *)
  val LSeriesArtin : Nf.t * Galois.t * BallLinAlg.complex_mat list * int -> lfun

  (* `LSeriesArtinRep r` bridges Dokchitser `ArtinRep.t` into `lfun`. *)
  val LSeriesArtinRep : ArtinRep.t -> lfun

  (* `LSeriesEllFun e` computes the exact rational L-function data of `e / F_q(t)`. *)
  val LSeriesEllFun : FiniteField.elt EllFun.curve -> ell_fun_lfun

  (* `LSeriesHilbertNewform (sp, nf)` constructs the L-function of a rational Hilbert newform. *)
  val LSeriesHilbertNewform : HilbertMF.t * HilbertMF.newform -> lfun

  (* `LSeriesBianchiNewform (sp, nf)` constructs the L-function of a rational Bianchi newform. *)
  val LSeriesBianchiNewform : BianchiMF.t * BianchiMF.newform -> lfun

  (* `LSeriesAlgNewform (sp, eig, conductor)` bridges a rational orthogonal `AlgMF` eigenform into `lfun`. *)
  val LSeriesAlgNewform : AlgMF.t * AlgMF.eigenform * IntInf.int -> lfun

  (* `LSeriesModAbVar a` bridges modular abelian variety `a` into `lfun`. *)
  val LSeriesModAbVar : ModAbVar.t -> lfun

  (* ---- Motivic operations ---- *)

  (* `Product (l1, l2)` forms the product L-function `L_1(s) * L_2(s)`. *)
  val Product : lfun * lfun -> lfun

  (* `Quotient (l1, l2)` forms the quotient L-function `L_1(s) / L_2(s)`. *)
  val Quotient : lfun * lfun -> lfun

  (* `Dual l` returns the dual L-function `L*(s)`. *)
  val Dual : lfun -> lfun

  (* `Translate (l, d)` returns the shifted L-function `L(s - d)`. *)
  val Translate : lfun * Rational.t -> lfun

  (* `TensorProduct (l1, l2)` forms the motivic tensor product `L(M_1 (x) M_2, s)`. *)
  val TensorProduct : lfun * lfun -> lfun

  (* `SymmetricPower (l, m)` forms the `m`-th symmetric power `L(Sym^m M, s)`. *)
  val SymmetricPower : lfun * int -> lfun

  (* `ExteriorPower (l, m)` forms the `m`-th exterior power `L(Lambda^m M, s)`. *)
  val ExteriorPower : lfun * int -> lfun

  (* `TwistByQuadratic (l, disc)` twists `l` by the quadratic Kronecker character of discriminant `disc`. *)
  val TwistByQuadratic : lfun * IntInf.int -> lfun

  (* `Twist (l, g, chi)` twists `l` by the primitive Dirichlet character `(g, chi)`. *)
  val Twist : lfun * ZnStar.group * ZnStar.dchar -> lfun

  (* ---- Inspection, evaluation, Taylor expansions, functional equation, and zeros ---- *)

  (* `ToSpec l` extracts the underlying `LSeries.spec`. *)
  val ToSpec : lfun -> LSeries.spec

  (* `LGetCoefficients prec (l, n)` computes Dirichlet coefficients `[a_1, ..., a_n]` at `prec` bits. *)
  val LGetCoefficients : int -> lfun * int -> ComplexBall.t vector

  (* `Parameters l` returns `{conductor, weight, gammaShifts, rootNumber}` of `l`. *)
  val Parameters : lfun -> {
    conductor : RealBall.t,
    weight : int,
    gammaShifts : ComplexBall.t list,
    rootNumber : ComplexBall.t option
  }

  (* `Conductor prec (l, setOpt)` numerically identifies an unknown integer conductor of `l`. *)
  val Conductor : int -> lfun * (IntInf.int * IntInf.int) option -> IntInf.int option

  (* `EvaluateLarge prec (l, s)` evaluates `L(s)` at large imaginary height. *)
  val EvaluateLarge : int -> lfun * ComplexBall.t -> ComplexBall.t BallAnalysis.approx

  (* `ModularFormPeriodSpec prec (l, s)` computes even and odd critical-value period polynomials. *)
  val ModularFormPeriodSpec : int -> lfun * ModForm.space -> ComplexBall.t vector * ComplexBall.t vector

  (* `ModularFormFromLSeries (l, space)` reconstructs a modular form in `space` matching `l`. *)
  val ModularFormFromLSeries : lfun * ModForm.space -> ModForm.form option

  (* `LTaylor (l, s0, derivOrder, prec)` computes certified Taylor coefficients at `s0` to `prec` bits. *)
  val LTaylor : lfun * ComplexBall.t * int * int -> ComplexBall.t list

  (* `AnalyticRank (l, prec)` computes the analytic order of vanishing at the central point `k/2`. *)
  val AnalyticRank : lfun * int -> int

  (* `LeadingCoefficient (l, prec)` computes `L^(r)(k/2) / r!` at `prec` bits. *)
  val LeadingCoefficient : lfun * int -> ComplexBall.t

  (* `CheckFunctionalEquation (l, prec)` verifies the functional equation of `l` at `prec` bits. *)
  val CheckFunctionalEquation : lfun * int -> feq_check

  (* `Zeros (l, tMax, prec)` locates critical-line zeros `L(k/2 + i*t) = 0` for `t in [0, tMax]`. *)
  val Zeros : lfun * Rational.t * int -> RealBall.t list
end
