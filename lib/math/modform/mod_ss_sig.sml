(* Mestre-Oesterle supersingular modules over `F_{p^2}`: Hasse invariant
   polynomial, all supersingular `j`-invariants, Eichler-Deuring mass,
   monodromy pairing, Hecke operators via modular polynomials, and component
   groups.

   Area: Mathematics

   Equivalents: Magma V2.30 H147 `SupersingularModule`, `Prime`, `Level`,
   `Dimension`, `Basis`, `MonodromyWeights`, `MonodromyPairing`,
   `HeckeOperator`, `CuspidalSubspace`, `EisensteinSubspace`,
   `Decomposition`, `ComponentGroup`. *)
signature MOD_SS =
sig
  (* ---- Types ---- *)

  (* Mestre-Oesterle supersingular divisor module `M_ss(p, N)` at prime `p` and auxiliary level `N` coprime to `p`. *)
  type t

  (* Hecke-invariant subspace of a supersingular module represented by a row-basis matrix over `Q`. *)
  type subspace

  (* Supersingular curve (or enhanced `(E, C)` pair) basis element with its automorphism order and monodromy weight. *)
  type ss_point = {
    jInv : FiniteField.elt option,  (* Supersingular `j`-invariant in `F_{p^2}` (always `SOME j` when `auxLevel = 1`). *)
    autOrder : int,                 (* Exact cardinality `|Aut(E)|` (or `|Aut(E, C)|`). *)
    weight : int                    (* Monodromy weight `w = autOrder div 2`. *)
  }

  (* Exact geometric and `F_p`-rational Neron component group data from the monodromy pairing. *)
  type component_group_data = {
    geomGroup : AbelianGroup.t,     (* Geometric component group `Phi_p(F_p_bar)`. *)
    ratGroup : AbelianGroup.t,      (* `F_p`-rational component group `Phi_p(F_p) = Phi_p(F_p_bar)^{Frob_p = 1}`. *)
    tamagawa : IntInf.int           (* Local Tamagawa number `c_p = |Phi_p(F_p)|`. *)
  }

  (* ---- Constructors and Hasse invariant ---- *)

  (* `hassePoly p` returns the Hasse invariant polynomial `H_p(x) = sum binom((p-1)/2, k)^2 x^k` in `F_p[x]`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime or `Domain` if `p = 2`. *)
  val hassePoly : IntInf.int -> IntPoly.t

  (* `init p` builds the level-1 Mestre-Oesterle supersingular module at prime `p` directly over `F_{p^2}`.

     Computes all supersingular `j`-invariants from `hassePoly p` (and `j = 0` for `p = 2, 3`) and verifies the Eichler-Deuring mass `(p-1)/24`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime.

     Equivalents: Magma V2.30 H147 `SupersingularModule`. *)
  val init : IntInf.int -> t

  (* `initWithLevel {prime, auxLevel}` builds the supersingular module `M_ss(prime, auxLevel)` with `gcd(prime, auxLevel) = 1`.

     Uses pure `F_{p^2}` Hasse/modular-polynomial arithmetic when `auxLevel = 1` and Deuring Eichler orders when `auxLevel > 1`.

     Raises: `MathError.Error` with `NotPrime` if `prime` is not prime or `Domain` if `auxLevel < 1` or `prime | auxLevel`.

     Equivalents: Magma V2.30 H147 `SupersingularModule`. *)
  val initWithLevel : {prime : IntInf.int, auxLevel : int} -> t

  (* ---- Supersingular invariants and monodromy pairing ---- *)

  (* `prime ms` returns the characteristic prime `p`.

     Equivalents: Magma V2.30 H147 `Prime`. *)
  val prime : t -> IntInf.int

  (* `auxLevel ms` returns the auxiliary level `N` coprime to `p`.

     Equivalents: Magma V2.30 H147 `Level`. *)
  val auxLevel : t -> int

  (* `field ms` returns the finite field `F_{p^2}` containing all supersingular `j`-invariants. *)
  val field : t -> FiniteField.field

  (* `rank ms` returns the rank (number of supersingular basis points) of `ms`.

     Equivalents: Magma V2.30 H147 `Dimension`. *)
  val rank : t -> int

  (* `points ms` returns the ordered vector of supersingular basis points with automorphism orders and weights.

     Equivalents: Magma V2.30 H147 `Basis`. *)
  val points : t -> ss_point vector

  (* `jInvariants ms` returns all supersingular `j`-invariants in `F_{p^2}` (requires `auxLevel ms = 1`).

     Raises: `MathError.Error` with `Domain` if `auxLevel ms <> 1`. *)
  val jInvariants : t -> FiniteField.elt list

  (* `monodromyWeights ms` returns `[w_1, ..., w_h]` with `w_i = |Aut(E_i)| / 2`.

     Equivalents: Magma V2.30 H147 `MonodromyWeights`. *)
  val monodromyWeights : t -> int vector

  (* `eichlerDeuringMass ms` returns `sum_i 1 / |Aut(E_i)| = ((p - 1) / 24) * Psi(N)`. *)
  val eichlerDeuringMass : t -> Rational.t

  (* `monodromyPairing ms` returns the diagonal monodromy pairing matrix `diag(w_1, ..., w_h)`.

     Equivalents: Magma V2.30 H147 `MonodromyPairing`. *)
  val monodromyPairing : t -> IntMat.t

  (* ---- Hecke operators, Frobenius, subspaces, and component groups ---- *)

  (* `heckeOperator (ms, m)` computes the exact integer Hecke operator matrix `T_m` (`m >= 1`) on `ms`.

     For prime `ell <> p` at `auxLevel = 1`, computes exact root multiplicities of `Phi_ell(j_i, Y) = 0` in `F_{p^2}`.
     For `ell = p`, returns the Frobenius operator `j |-> j^p`.

     Raises: `MathError.Error` with `Domain` if `m < 1`.

     Equivalents: Magma V2.30 H147 `HeckeOperator`. *)
  val heckeOperator : t * int -> IntMat.t

  (* `frobeniusOperator ms` returns the Frobenius operator `F_p = T_p` (`j |-> j^p` at `auxLevel = 1`). *)
  val frobeniusOperator : t -> IntMat.t

  (* `eisensteinSubspace ms` returns the 1-dimensional Eisenstein line spanned by `(1/w_1, ..., 1/w_h)`.

     Equivalents: Magma V2.30 H147 `EisensteinSubspace`. *)
  val eisensteinSubspace : t -> subspace

  (* `cuspidalSubspace ms` returns the degree-0 cuspidal subspace `Div^0` of rank `rank ms - 1`.

     Equivalents: Magma V2.30 H147 `CuspidalSubspace`. *)
  val cuspidalSubspace : t -> subspace

  (* `subspaceDim sub` returns the `Q`-dimension of `sub`. *)
  val subspaceDim : subspace -> int

  (* `subspaceBasis sub` returns the row-basis matrix of `sub` inside `ms`. *)
  val subspaceBasis : subspace -> RatMat.t

  (* `restrictHecke (ms, sub, m)` restricts Hecke operator `T_m` to Hecke-invariant subspace `sub`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `m < 1` or `sub` is not invariant. *)
  val restrictHecke : t * subspace * int -> RatMat.t

  (* `decompose (ms, subOpt)` splits `ms` (or `subOpt`) into Hecke-irreducible eigenspaces.

     Equivalents: Magma V2.30 H147 `Decomposition`. *)
  val decompose : t * subspace option -> subspace list

  (* `componentGroup (ms, subOpt)` computes the Conrad-Stein Neron component group at `p` of `J_0(pN)` or optimal quotient `subOpt`.

     Raises: `MathError.Error` with `Domain` if `subOpt` is not contained in `cuspidalSubspace ms`.

     Equivalents: Magma V2.30 H147 `ComponentGroup`. *)
  val componentGroup : t * subspace option -> component_group_data
end
