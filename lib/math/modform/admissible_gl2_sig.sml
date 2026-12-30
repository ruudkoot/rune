(* Loeffler-Weinstein smooth admissible representations of `GL_2(Q_p)` and
   local components of classical newforms: principal series, Steinberg and
   twisted special, dihedral and exceptional supercuspidal types, minimal twist
   conductors, Euler factors, local root numbers, and `LocalGalRep` bridge.

   Area: Mathematics

   Equivalents: Magma V2.30 H152 `LocalComponent`, `PrincipalSeries`,
   `SpecialRepresentation`, `SupercuspidalRepresentation`, `Conductor`,
   `IsMinimal`, `EulerFactor`, `RootNumber`, `WeilDeligneRepresentation`. *)
signature ADMISSIBLE_GL2 =
sig
  (* ---- Types ---- *)

  (* Smooth irreducible admissible representation `pi` of `GL_2(Q_p)`. *)
  type t

  (* Langlands classification type of an admissible representation of `GL_2(Q_p)`. *)
  datatype rep_kind =
      PrincipalSeries  (* Irreducible parabolic induction `PS(chi_1, chi_2)`. *)
    | Special          (* Steinberg or twisted special representation `Sp(2) (x) chi`. *)
    | Supercuspidal    (* Irreducible supercuspidal representation (dihedral or exceptional). *)

  (* Fine subtype of a supercuspidal representation of `GL_2(Q_p)`. *)
  datatype supercuspidal_kind =
      DihedralUnramified  (* Induced from a character of the unramified quadratic extension `Q_{p^2}`. *)
    | DihedralRamified    (* Induced from a character of a ramified quadratic extension of `Q_p`. *)
    | Exceptional         (* Non-dihedral (`p = 2`) tetrahedral or octahedral supercuspidal representation. *)

  (* Explicit classical newform invariants used by Loeffler-Weinstein local classification at `prime`. *)
  type newform_data = {
    prime : IntInf.int,                 (* Local prime `p`. *)
    level : IntInf.int,                 (* Global newform level `N >= 1`. *)
    weight : int,                       (* Modular weight `k >= 1`. *)
    nebentypusConductor : IntInf.int,   (* Conductor of the global Nebentypus character `chi` (`1` for `Gamma_0`). *)
    ap : Rational.t,                    (* `p`-th Fourier / Hecke eigenvalue `a_p` (or `0` when irrational/ramified). *)
    apCharPoly : RatPoly.t option,      (* Optional minimal polynomial of `a_p` over `Q` when non-rational. *)
    atkinLehnerSign : int option,       (* Optional Atkin-Lehner eigenvalue `w_p in {~1, 1}`. *)
    minimalTwistLevel : IntInf.int option (* Optional minimal level over all Dirichlet character twists of the newform. *)
  }

  (* ---- Direct constructors ---- *)

  (* `principalSeries {prime, chi1, chi2}` constructs `PS(chi1, chi2)` from two 1D `LocalGalRep.rep` characters at `prime`.

     Raises: `MathError.Error` with `NotPrime`, `RingMismatch`, or `Domain` on invalid prime or non-1D characters.

     Equivalents: Magma V2.30 H152 `PrincipalSeries`. *)
  val principalSeries : {
    prime : IntInf.int,
    chi1 : LocalGalRep.rep,
    chi2 : LocalGalRep.rep
  } -> t

  (* `unramifiedPrincipalSeries {prime, weight, ap, chiAtP}` constructs an unramified `PS` with Euler factor `1 - ap*T + chiAtP*p^(weight-1)*T^2`.

     Raises: `MathError.Error` with `NotPrime` or `Domain` if `prime` is not prime, `weight < 1`, or `chiAtP = 0`. *)
  val unramifiedPrincipalSeries : {
    prime : IntInf.int,
    weight : int,
    ap : Rational.t,
    chiAtP : Rational.t
  } -> t

  (* `steinberg {prime, sign, weight}` constructs the unramified-twisted Steinberg representation `St_p` with `a_p = sign * p^((weight-2)/2)`.

     Requires `sign in {~1, 1}` and even `weight >= 2`. Local root number is `~sign`, conductor exponent is `1`, and monodromy `N <> 0`.

     Raises: `MathError.Error` with `NotPrime` or `Domain` on invalid parameters.

     Equivalents: Magma V2.30 H152 `SpecialRepresentation`. *)
  val steinberg : {
    prime : IntInf.int,
    sign : int,
    weight : int
  } -> t

  (* `special {prime, twist}` constructs the twisted special representation `Sp(2) (x) twist` from 1D character `twist`.

     Raises: `MathError.Error` with `NotPrime`, `RingMismatch`, or `Domain` on invalid prime or non-1D `twist`.

     Equivalents: Magma V2.30 H152 `SpecialRepresentation`. *)
  val special : {
    prime : IntInf.int,
    twist : LocalGalRep.rep
  } -> t

  (* `dihedralSupercuspidal {prime, quadField, condExp, centralCharCond, frobVal, unitPhase}` builds `Ind_{E/Q_p}(chi)` on quadratic `quadField`.

     Raises: `MathError.Error` with `NotPrime`, `RingMismatch`, or `Domain` on invalid quadratic field or conductor.

     Equivalents: Magma V2.30 H152 `SupercuspidalRepresentation`. *)
  val dihedralSupercuspidal : {
    prime : IntInf.int,
    quadField : LocalField.field,
    condExp : int,
    centralCharCond : int,
    frobVal : ComplexBall.t,
    unitPhase : PadicExt.elt -> Rational.t
  } -> t

  (* ---- Local components of classical newforms ---- *)

  (* `localComponent data` classifies the local representation `pi_p(f)` at `#prime data` using Loeffler-Weinstein criteria.

     Raises: `MathError.Error` with `NotPrime` or `Domain` on inconsistent level, weight, conductor, or Atkin-Lehner sign.

     Equivalents: Magma V2.30 H152 `LocalComponent`. *)
  val localComponent : newform_data -> t

  (* `localComponentFromModForm (space, form, prime)` computes the local component `pi_p(form)` of a `ModForm.form` newform at `prime`.

     Uses `ModForm.params`, `ModForm.coef`, `ModForm.isCm`, and quadratic-twist conductor testing to determine the exact local type.

     Raises: `MathError.Error` with `NotPrime` or `Domain` if `prime` is not prime or `form` is invalid.

     Equivalents: Magma V2.30 H152 `LocalComponent`. *)
  val localComponentFromModForm : ModForm.space * ModForm.form * IntInf.int -> t

  (* ---- Predicates, invariants, Euler factors, root numbers, and Weil-Deligne bridge ---- *)

  (* `prime pi` returns the residue prime `p` of `pi`. *)
  val prime : t -> IntInf.int

  (* `kind pi` returns the Langlands classification type (`PrincipalSeries`, `Special`, or `Supercuspidal`). *)
  val kind : t -> rep_kind

  (* `supercuspidalKind pi` returns `SOME sk` if `pi` is supercuspidal, else `NONE`. *)
  val supercuspidalKind : t -> supercuspidal_kind option

  (* `conductorExponent pi` returns the exact Artin conductor exponent `c(pi) >= 0` (`p^c || N`).

     Equivalents: Magma V2.30 H152 `Conductor`. *)
  val conductorExponent : t -> int

  (* `centralCharacterConductor pi` returns the conductor exponent `c(omega_pi) >= 0` of the central character. *)
  val centralCharacterConductor : t -> int

  (* `isUnramified pi` returns `true` iff `conductorExponent pi = 0`. *)
  val isUnramified : t -> bool

  (* `isPrincipalSeries pi` returns `true` iff `kind pi = PrincipalSeries`. *)
  val isPrincipalSeries : t -> bool

  (* `isSpecial pi` returns `true` iff `kind pi = Special`. *)
  val isSpecial : t -> bool

  (* `isSteinberg pi` returns `true` iff `pi` is an unramified-twisted Steinberg representation (`Special` with `conductorExponent = 1`). *)
  val isSteinberg : t -> bool

  (* `isSupercuspidal pi` returns `true` iff `kind pi = Supercuspidal`. *)
  val isSupercuspidal : t -> bool

  (* `isTempered pi` returns `true` iff `pi` is tempered (always true for local components of classical newforms). *)
  val isTempered : t -> bool

  (* `isMinimal pi` returns `true` iff `conductorExponent pi = minimalTwistConductor pi`.

     Equivalents: Magma V2.30 H152 `IsMinimal`. *)
  val isMinimal : t -> bool

  (* `minimalTwistConductor pi` returns the minimal conductor exponent over all 1D character twists `pi (x) chi`. *)
  val minimalTwistConductor : t -> int

  (* `hasNonzeroMonodromy pi` returns `true` iff the attached Weil-Deligne monodromy operator `N` is nonzero (`isSpecial pi`). *)
  val hasNonzeroMonodromy : t -> bool

  (* `eulerFactor pi` returns the exact local Euler polynomial `L_p(pi, T)^(-1)` in `Q[T]`.

     Equals `1 - a_p*T + chi(p)*p^(k-1)*T^2` for unramified `PrincipalSeries`, `1 - alpha*T` for unramified-twist `Steinberg`
     and conductor-matching ramified `PrincipalSeries`, and `1` for supercuspidal and totally ramified representations.

     Equivalents: Magma V2.30 H152 `EulerFactor`. *)
  val eulerFactor : t -> RatPoly.t

  (* `localRootNumber prec pi` returns `SOME w_p` (local root number on the unit circle at `prec` bits) when determined, else `NONE`.

     Equivalents: Magma V2.30 H152 `RootNumber`. *)
  val localRootNumber : int -> t -> ComplexBall.t option

  (* `weilDeligne pi` returns `SOME wd` giving the attached 2-dimensional `LocalGalRep.rep` via local Langlands, or `NONE` if unspecified.

     Equivalents: Magma V2.30 H152 `WeilDeligneRepresentation`. *)
  val weilDeligne : t -> LocalGalRep.rep option

  (* `toString pi` returns a concise human-readable ASCII summary of `pi`. *)
  val toString : t -> string
end
