(* Arithmetic Fuchsian groups and Shimura curves `X_0^D(N)` from indefinite
   rational quaternion orders via John Voight's algorithm: Eichler hyperbolic
   area, elliptic cycle counts, genus, certified `RealBall` embeddings into
   `SL_2(R)` and `SU(1, 1)`, Dirichlet fundamental domains, side-pairing
   generators, and finite presentations in `FpGroup.t` (Magma V2.30 H143).

   Area: Mathematics

   Equivalents: Magma V2.30 H143 `FuchsianGroup`, `ShimuraCurve`,
   `ArithmeticVolume`, `Genus`, `Signature`, `FundamentalDomain`,
   `SidePairing`, `Group`, `ReduceToFundamentalDomain`, `QuaternionOrder`. *)
signature SHIMURA_CURVE =
sig
  (* ---- Types ---- *)

  (* Handle for Shimura curve `X_0^D(N) = Gamma_0^D(N) \ H` attached to indefinite Eichler order `O_{D,N}`. *)
  type t

  (* Certified `2`-by-`2` matrix `[[a, b], [c, d]]` in `SL_2(R)` over `RealBall.t`. *)
  type sl2_ball = {
    a : RealBall.t,
    b : RealBall.t,
    c : RealBall.t,
    d : RealBall.t
  }

  (* Certified matrix `[[alpha, beta], [conj beta, conj alpha]]` in `SU(1, 1)` over `ComplexBall.t`. *)
  type su11_ball = {
    alpha : ComplexBall.t,
    beta : ComplexBall.t
  }

  (* One geodesic boundary side of a normalized Dirichlet fundamental domain with side-pairing element. *)
  type side_pairing = {
    index : int,                (* 0-based counterclockwise side index. *)
    quat : QuatAlg.elt_q,       (* Exact norm-1 quaternion `gamma in O^1` pairing this side. *)
    matrix : sl2_ball,          (* Certified `SL_2(R)` image of `quat`. *)
    su11 : su11_ball,           (* Certified `SU(1, 1)` image acting on the unit disc `D`. *)
    startDisc : ComplexBall.t,  (* Starting vertex of the side in the Poincare unit disc `D`. *)
    endDisc : ComplexBall.t,    (* Ending vertex of the side in `D`. *)
    startH : ComplexBall.t,     (* Starting vertex mapped to the upper half-plane `H`. *)
    endH : ComplexBall.t,       (* Ending vertex mapped to `H`. *)
    pairedIndex : int,          (* Side index paired by `quat^-1` (equals `index` for order-2 involutions). *)
    isOrderTwo : bool           (* `true` when `quat^2 = -1` (an elliptic order-2 side involution). *)
  }

  (* One Poincare polygon vertex cycle yielding a defining relator `W^m = 1`. *)
  type vertex_cycle = {
    vertices : int list,        (* 0-based vertex indices visited around the cycle. *)
    angleSum : RealBall.t,      (* Certified sum of interior hyperbolic angles along the cycle. *)
    ellipticOrder : int,        (* Order `m in {1, 2, 3}` satisfying `angleSum = 2*pi / m`. *)
    relator : int vector        (* Signed generator word `W^m` for `FpGroup.fromRelators`. *)
  }

  (* Topological and hyperbolic signature `(g; e_1, ..., e_r)` of `Gamma_0^D(N)`. *)
  type signature_data = {
    genus : int,                (* Exact genus `g(X_0^D(N))`. *)
    e2 : int,                   (* Number of elliptic cycles of order 2. *)
    e3 : int,                   (* Number of elliptic cycles of order 3. *)
    ellipticOrders : int list,  (* Sorted list of `e2` twos followed by `e3` threes. *)
    areaOverPi : Rational.t,    (* Exact Eichler area divided by `pi`. *)
    areaBall : RealBall.t       (* Certified `RealBall.t` enclosure of `Area(Gamma \ H)`. *)
  }

  (* Normalized Dirichlet fundamental domain in `D` and `H` with Poincare finite presentation. *)
  type fundamental_domain = {
    curve : t,                          (* Underlying Shimura curve handle. *)
    prec : int,                         (* Working `RealBall` precision in bits. *)
    basepoint : ComplexBall.t,          (* Basepoint `p_0 in H` mapped to `0 in D`. *)
    verticesDisc : ComplexBall.t vector, (* Counterclockwise vertices in the Poincare unit disc `D`. *)
    verticesH : ComplexBall.t vector,   (* Counterclockwise vertices in the upper half-plane `H`. *)
    sides : side_pairing vector,        (* Geodesic sides with exact quaternion side-pairings. *)
    angles : RealBall.t vector,         (* Interior hyperbolic angles at each vertex. *)
    vertexCycles : vertex_cycle list,   (* Complete partition of vertices into Poincare cycles. *)
    gaussBonnetArea : RealBall.t,       (* Certified Gauss-Bonnet area `(k - 2)*pi - sum angles`. *)
    expectedArea : RealBall.t,          (* Certified Eichler hyperbolic area `Area(Gamma \ H)`. *)
    areaCertified : bool,               (* `true` when `gaussBonnetArea` certifies exact equality with `expectedArea`. *)
    presentation : FpGroup.t            (* Finite presentation `<g_1, ..., g_m | R>` of `Gamma / {+/- 1}`. *)
  }

  (* ---- Construction and exact arithmetic invariants ---- *)

  (* `init (alg, ord)` constructs the Shimura curve handle for indefinite rational quaternion algebra `alg` and Eichler order `ord`.

     Raises: `MathError.Error` with `Domain` or `RingMismatch` if `alg` is definite, split (`D = 1`), or `ord` is not an Eichler order in `alg`.

     Equivalents: Magma V2.30 H143 `FuchsianGroup(O)`. *)
  val init : QuatAlg.quat_q * QuatAlg.order_q -> t

  (* `fromDiscLevel (disc, level)` builds `X_0^D(N)` for indefinite squarefree discriminant `disc > 1` (even prime count) and coprime `level >= 1`.

     Raises: `MathError.Error` with `Domain` if `disc <= 1`, not squarefree with an even number of primes, `level < 1`, or `gcd (disc, level) <> 1`.

     Equivalents: Magma V2.30 H143 `FuchsianGroup(QuaternionOrder(D, N))`. *)
  val fromDiscLevel : IntInf.int * IntInf.int -> t

  (* `algebra sc` returns the ambient indefinite quaternion algebra `B_D`. *)
  val algebra : t -> QuatAlg.quat_q

  (* `order sc` returns the Eichler order `O_{D,N}`.

     Equivalents: Magma V2.30 H143 `QuaternionOrder`. *)
  val order : t -> QuatAlg.order_q

  (* `discriminant sc` returns the quaternion algebra reduced discriminant `D`. *)
  val discriminant : t -> IntInf.int

  (* `level sc` returns the Eichler order level `N`. *)
  val level : t -> IntInf.int

  (* `eichlerAreaOverPi sc` returns the exact rational multiple `Area(Gamma \ H) / pi = (1/3) * Phi(D) * Psi(N)`.

     Equivalents: Magma V2.30 H143 `ArithmeticVolume`. *)
  val eichlerAreaOverPi : t -> Rational.t

  (* `eichlerArea (prec, sc)` returns a certified `RealBall.t` enclosure of `Area(Gamma \ H)` at `prec` bits.

     Equivalents: Magma V2.30 H143 `ArithmeticVolume`. *)
  val eichlerArea : int * t -> RealBall.t

  (* `ellipticCounts sc` computes the exact numbers `(e2, e3)` of elliptic cycles of orders 2 and 3 via optimal embeddings. *)
  val ellipticCounts : t -> {e2 : int, e3 : int}

  (* `genus sc` computes the exact genus `g(X_0^D(N)) = 1 + Area/(4*pi) - e2/4 - e3/3`.

     Equivalents: Magma V2.30 H143 `Genus`. *)
  val genus : t -> int

  (* `curveSignature (prec, sc)` returns the complete Fuchsian signature `(g; e_1, ..., e_r)` and hyperbolic area at `prec` bits.

     Equivalents: Magma V2.30 H143 `Signature`. *)
  val curveSignature : int * t -> signature_data

  (* ---- Certified hyperbolic embeddings, Voight fundamental domains, and presentations ---- *)

  (* `embedSL2 (prec, sc, q)` embeds quaternion `q in B_D` into `M_2(R)` (in `SL_2(R)` when `nrd(q) = 1`) at `prec` bits.

     Raises: `MathError.Error` with `Precision` if `prec < 16`. *)
  val embedSL2 : int * t * QuatAlg.elt_q -> sl2_ball

  (* `actH (prec, m, z)` evaluates the Mobius action `(a*z + b) / (c*z + d)` in the upper half-plane `H`. *)
  val actH : int * sl2_ball * ComplexBall.t -> ComplexBall.t

  (* `toUnitDisc (prec, p0, z)` applies the Cayley transform `(z - p0) / (z - conj p0)` sending `p0 in H` to `0 in D`. *)
  val toUnitDisc : int * ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `fromUnitDisc (prec, p0, w)` applies the inverse Cayley transform sending `w in D` back to `H`. *)
  val fromUnitDisc : int * ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `fundamentalDomain (prec, sc)` computes Voight's normalized Dirichlet fundamental domain, side-pairings, and `FpGroup.t` presentation at `prec` bits.

     Raises: `MathError.Error` with `Precision` if `prec < 32` or `Budget` if domain closure fails within bounds.

     Equivalents: Magma V2.30 H143 `FundamentalDomain`, `SidePairing`, `Group`. *)
  val fundamentalDomain : int * t -> fundamental_domain

  (* `reducePoint (fd, z)` reduces `z in H` into fundamental domain `fd` via Ford reduction, returning the reduced point, quaternion, and side-pairing word.

     Equivalents: Magma V2.30 H143 `ReduceToFundamentalDomain`. *)
  val reducePoint : fundamental_domain * ComplexBall.t -> {
    reduced : ComplexBall.t,
    element : QuatAlg.elt_q,
    word : int vector
  }

  (* `presentation fd` extracts the certified finite presentation `FpGroup.t` of `Gamma_0^D(N) / {+/- 1}` from `fd`.

     Equivalents: Magma V2.30 H143 `Group`. *)
  val presentation : fundamental_domain -> FpGroup.t
end
