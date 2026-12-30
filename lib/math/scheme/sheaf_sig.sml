(* Coherent sheaves on projective schemes represented by graded polynomial
   modules, with saturation, twists, `sheafHom`, and Serre-Grothendieck cohomology.

   Computes `h^i(X, F(n))`, Euler characteristics, global sections, canonical
   sheaves, and divisor-to-sheaf correspondences via `P_MODULE` minimal free
   resolutions and local duality.

   Area: Mathematics

   Equivalents: Magma V2.30 H123 `Sheaf`, `StructureSheaf`, `CanonicalSheaf`,
   `Twist`, `SaturateSheaf`, `FullModule`, `GlobalSectionSubmodule`,
   `CohomologyDimension`, `EulerCharacteristic`, `SheafHoms`, `SheafHom`,
   `IsLocallyFree`, `IsArithmeticallyCohenMacaulay`, `DivisorToSheaf`. *)
signature SHEAF =
sig
  (* ---- Types ---- *)

  (* Algebraic geometry resource budget matching `SCHEME_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxAmbientDim : int,
    maxDegree : int,
    maxBasisSize : int,
    maxBlowupSteps : int,
    maxTwistRange : int,
    maxPoints : int,
    maxPrecisionBits : int,
    maxQuadratureNodes : int,
    maxFanCones : int
  }

  (* Algebraic scheme handle matching `SCHEME.scheme` (refined via `where type`). *)
  type 'a scheme

  (* Polynomial ideal handle matching `POLY_IDEAL.ideal` (refined via `where type`). *)
  type 'a ideal

  (* Graded polynomial module handle matching `P_MODULE.pmodule` (refined via `where type`). *)
  type 'a pmodule

  (* Immutable coherent sheaf `F = M~` on a projective scheme represented by a graded `P`-module. *)
  type 'a sheaf

  (* Finite-dimensional vector space of global sheaf homomorphisms `Hom_X(F, G)`. *)
  type 'a sheaf_hom_space = {
    dim : int,                (* Exact dimension `dim_K Hom_X(F, G)`. *)
    basis : 'a pmodule vector, (* Basis of degree-0 module maps between saturated defining modules. *)
    source : 'a sheaf,        (* Source coherent sheaf `F`. *)
    target : 'a sheaf         (* Target coherent sheaf `G`. *)
  }

  (* Cohomology table storing `entries[i][n - minTwist] = h^i(X, F(n))`. *)
  type cohomology_table = {
    minTwist : int,           (* Minimum Serre twist `n` included in the table. *)
    maxTwist : int,           (* Maximum Serre twist `n` included in the table. *)
    maxDegree : int,          (* Maximum cohomological index `i` (`0 .. maxDegree`). *)
    entries : int vector vector (* Dimensions `h^i(X, F(n))` indexed by `(i, n - minTwist)`. *)
  }

  (* ---- Construction and saturation ---- *)

  (* `create (x, m)` constructs the coherent sheaf `m~` on projective scheme `x` from graded module `m`.

     Raises: `MathError.Error` with `Domain` or `RingMismatch` if `x` is not projective or rings disagree.

     Equivalents: Magma V2.30 H123 `Sheaf(M, X)`. *)
  val create : 'a scheme * 'a pmodule -> 'a sheaf

  (* `structureSheaf x` constructs the structure sheaf `O_x` of projective scheme `x`.

     Raises: `MathError.Error` with `Domain` if `x` is affine.

     Equivalents: Magma V2.30 H123 `StructureSheaf`. *)
  val structureSheaf : 'a scheme -> 'a sheaf

  (* `twistingSheaf (x, n)` constructs the Serre twisting sheaf `O_x(n)` on projective scheme `x`.

     Raises: `MathError.Error` with `Domain` if `x` is affine.

     Equivalents: Magma V2.30 H123 `StructureSheaf(X, n)`. *)
  val twistingSheaf : 'a scheme * int -> 'a sheaf

  (* `idealSheaf (x, idl)` constructs the coherent ideal sheaf of ideal `idl` on projective scheme `x`.

     Raises: `MathError.Error` with `Domain` or `RingMismatch` on invalid inputs. *)
  val idealSheaf : 'a scheme * 'a ideal -> 'a sheaf

  (* `canonicalSheaf bdg x` computes the canonical/dualizing sheaf `omega_x = Ext^c_S(S/I_x, S(-n-1))~`.

     Equivalents: Magma V2.30 H123 `CanonicalSheaf`. *)
  val canonicalSheaf :
      budget -> 'a scheme -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision

  (* `tangentSheaf bdg x` computes the tangent sheaf `T_x` of smooth projective scheme `x`.

     Equivalents: Magma V2.30 H123 `TangentSheaf`. *)
  val tangentSheaf :
      budget -> 'a scheme -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision

  (* `cotangentSheaf bdg x` computes the sheaf of Kahler differentials `Omega^1_x` of projective scheme `x`. *)
  val cotangentSheaf :
      budget -> 'a scheme -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision

  (* `divisorToSheaf bdg (x, comps)` converts a Weil or Cartier divisor `sum m_i * D_i` on `x` to `O_x(D)`.

     Equivalents: Magma V2.30 H123 `Sheaf(D)`, `DivisorToSheaf`. *)
  val divisorToSheaf :
      budget -> 'a scheme * ('a scheme * int) list
      -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision

  (* `schemeOf f` returns the underlying projective scheme of sheaf `f`.

     Equivalents: Magma V2.30 H123 `Scheme`. *)
  val schemeOf : 'a sheaf -> 'a scheme

  (* `moduleOf f` returns the currently attached graded defining `P_MODULE.pmodule` of `f`.

     Equivalents: Magma V2.30 H123 `Module`. *)
  val moduleOf : 'a sheaf -> 'a pmodule

  (* `isSaturated f` returns `true` iff `f` already carries its saturated maximal defining module.

     Equivalents: Magma V2.30 H123 `IsSaturated`. *)
  val isSaturated : 'a sheaf -> bool

  (* `saturateSheaf bdg f` computes and attaches the maximal defining module `Gamma_*(f) = (+) H^0(X, f(n))`.

     Equivalents: Magma V2.30 H123 `SaturateSheaf`. *)
  val saturateSheaf :
      budget -> 'a sheaf -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision

  (* `fullModule bdg f` returns the saturated graded module `Gamma_*(f)` of coherent sheaf `f`.

     Equivalents: Magma V2.30 H123 `FullModule`. *)
  val fullModule :
      budget -> 'a sheaf -> ('a pmodule, 'a MPoly.mpoly vector list) MathError.decision

  (* ---- Sheaf operations ---- *)

  (* `serreTwist (f, n)` returns the Serre twist `f(n)` shifting grading degrees by `n`.

     Equivalents: Magma V2.30 H123 `Twist`. *)
  val serreTwist : 'a sheaf * int -> 'a sheaf

  (* `directSum (f, g)` constructs the direct sum sheaf `f (+) g` on a shared projective scheme.

     Raises: `MathError.Error` with `RingMismatch` if underlying schemes differ.

     Equivalents: Magma V2.30 H123 `DirectSum`. *)
  val directSum : 'a sheaf * 'a sheaf -> 'a sheaf

  (* `tensorProduct bdg (f, g)` computes the tensor product sheaf `f (x)_{O_X} g`.

     Equivalents: Magma V2.30 H123 `TensorProduct`. *)
  val tensorProduct :
      budget -> 'a sheaf * 'a sheaf -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision

  (* `sheafHom bdg (f, g)` computes the internal Hom sheaf `Hom_{O_X}(f, g)`.

     Equivalents: Magma V2.30 H123 `SheafHoms`, `SheafHom`. *)
  val sheafHom :
      budget -> 'a sheaf * 'a sheaf -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision

  (* `dual bdg f` computes the dual coherent sheaf `Hom_{O_X}(f, O_X)`.

     Equivalents: Magma V2.30 H123 `Dual`. *)
  val dual :
      budget -> 'a sheaf -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision

  (* `globalHomSpace bdg (f, g)` computes a basis of `Hom_X(f, g) = H^0(X, Hom_{O_X}(f, g))`.

     Equivalents: Magma V2.30 H123 `SheafHoms`. *)
  val globalHomSpace :
      budget -> 'a sheaf * 'a sheaf
      -> ('a sheaf_hom_space, 'a MPoly.mpoly vector list) MathError.decision

  (* `restriction bdg (f, y)` computes the pullback/restriction `f|_y` to closed subscheme `y` of `schemeOf f`.

     Equivalents: Magma V2.30 H123 `Restriction`. *)
  val restriction :
      budget -> 'a sheaf * 'a scheme -> ('a sheaf, 'a MPoly.mpoly vector list) MathError.decision

  (* ---- Global sections, Serre-Grothendieck cohomology, and predicates ---- *)

  (* `globalSections bdg (f, n)` returns a `K`-basis of `H^0(X, f(n))` as graded module elements.

     Equivalents: Magma V2.30 H123 `GlobalSectionSubmodule`. *)
  val globalSections :
      budget -> 'a sheaf * int
      -> ('a MPoly.mpoly vector list, 'a MPoly.mpoly vector list) MathError.decision

  (* `globalSectionSubmodule bdg f` computes the submodule of `Gamma_*(f)` generated in degree `>= 0`.

     Equivalents: Magma V2.30 H123 `GlobalSectionSubmodule`. *)
  val globalSectionSubmodule :
      budget -> 'a sheaf -> ('a pmodule, 'a MPoly.mpoly vector list) MathError.decision

  (* `cohomologyDim bdg (f, i, n)` computes `h^i(X, f(n))` via Serre-Grothendieck local duality and minimal free resolutions.

     Raises: `MathError.Error` with `Domain` if `i < 0`.

     Equivalents: Magma V2.30 H123 `CohomologyDimension`. *)
  val cohomologyDim :
      budget -> 'a sheaf * int * int -> (int, 'a MPoly.mpoly vector list) MathError.decision

  (* `cohomologyTable bdg (f, {minTwist, maxTwist})` computes `h^i(X, f(n))` for all `i >= 0` and `minTwist <= n <= maxTwist`.

     Raises: `MathError.Error` with `Domain` if `maxTwist < minTwist` or `Budget` if span exceeds `#maxTwistRange bdg`. *)
  val cohomologyTable :
      budget -> 'a sheaf * {minTwist : int, maxTwist : int}
      -> (cohomology_table, 'a MPoly.mpoly vector list) MathError.decision

  (* `eulerCharacteristic bdg (f, n)` computes `chi(X, f(n)) = sum (-1)^i h^i(X, f(n))`.

     Equivalents: Magma V2.30 H123 `EulerCharacteristic`. *)
  val eulerCharacteristic :
      budget -> 'a sheaf * int -> (int, 'a MPoly.mpoly vector list) MathError.decision

  (* `hilbertPolynomial bdg f` computes the Hilbert polynomial `P_f(t) = chi(X, f(t))`.

     Equivalents: Magma V2.30 H123 `HilbertPolynomial`. *)
  val hilbertPolynomial :
      budget -> 'a sheaf -> (RatPoly.t, 'a MPoly.mpoly vector list) MathError.decision

  (* `isLocallyFree bdg f` tests whether `f` is locally free on `schemeOf f`, returning its rank if so.

     Equivalents: Magma V2.30 H123 `IsLocallyFree`. *)
  val isLocallyFree :
      budget -> 'a sheaf -> (bool * int option, 'a MPoly.mpoly vector list) MathError.decision

  (* `isArithmeticallyCohenMacaulay bdg f` tests whether `f` is ACM (`H^i(X, f(n)) = 0` for `0 < i < dim X`).

     Equivalents: Magma V2.30 H123 `IsArithmeticallyCohenMacaulay`. *)
  val isArithmeticallyCohenMacaulay :
      budget -> 'a sheaf -> (bool, 'a MPoly.mpoly vector list) MathError.decision

  (* `isIsomorphic bdg (f, g)` tests whether coherent sheaves `f` and `g` on the same scheme are isomorphic.

     Equivalents: Magma V2.30 H123 `IsIsomorphic`. *)
  val isIsomorphic :
      budget -> 'a sheaf * 'a sheaf -> (bool, 'a MPoly.mpoly vector list) MathError.decision
end
