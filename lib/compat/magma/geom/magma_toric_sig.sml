(* Typed Magma V2.30 toric geometry facade (`H129`: `TorVar`), wrapping
   `TORIC_VAR` fans, Cox rings, divisors, Mori/Nef cones, and resolutions.

   Area: Mathematics

   Equivalents: Magma V2.30 Handbook Chapter H129 (`TorVar`). *)
signature MAGMA_TORIC =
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

  (* Toric variety handle (`TORIC_VAR.toric_var`, refined via `where type`). *)
  type tor_var

  (* Toric divisor handle (`TORIC_VAR.toric_divisor`, refined via `where type`). *)
  type tor_div

  (* Toric morphism handle (`TORIC_VAR.toric_map`, refined via `where type`). *)
  type tor_map

  (* Cox ring presentation matching `TORIC_VAR.cox_ring_data`. *)
  type cox_ring = {
    ringSpec : MPoly.ring_spec,
    gradingMatrix : IntMat.t,
    irrelevantIdealGens : int list list,
    divisorClassGroup : AbelianGroup.t
  }

  (* ---- Construction and inspection ---- *)

  (* `ToricVariety (f, vars)` constructs the toric variety of fan `f` with Cox names `vars`.

     Equivalents: Magma V2.30 H129 `ToricVariety`. *)
  val ToricVariety : Cone.fan * string vector -> tor_var

  (* `ToricVarietyFromPolytope (p, vars)` constructs the projective toric variety of normal fan of `p`.

     Equivalents: Magma V2.30 H129 `ToricVariety(P)`. *)
  val ToricVarietyFromPolytope : Polytope.t * string vector -> tor_var

  (* `ToricVarietyFromFanoPolytope (p, vars)` constructs the Fano toric variety of spanning fan of `p`.

     Equivalents: Magma V2.30 H129 `ToricVariety(Dual(P))`. *)
  val ToricVarietyFromFanoPolytope : Polytope.t * string vector -> tor_var

  (* `ToricVarietyFromDatabase (cfg, dim, id)` loads a reflexive/Fano toric variety via `MathTables.polytopeHook`. *)
  val ToricVarietyFromDatabase : MathData.config * int * int -> tor_var option

  (* `ProjectiveSpace n` constructs `P^n` as a toric variety.

     Equivalents: Magma V2.30 H129 `ProjectiveSpace`. *)
  val ProjectiveSpace : int -> tor_var

  (* `WeightedProjectiveSpace weights` constructs `P(w_0, ..., w_n)` as a toric variety.

     Equivalents: Magma V2.30 H129 `WeightedProjectiveSpace`. *)
  val WeightedProjectiveSpace : int vector -> tor_var

  (* `HirzebruchSurface r` constructs Hirzebruch surface `F_r`.

     Equivalents: Magma V2.30 H129 `HirzebruchSurface`. *)
  val HirzebruchSurface : int -> tor_var

  (* `Dimension x` returns the algebraic dimension of `x`.

     Equivalents: Magma V2.30 H129 `Dimension`. *)
  val Dimension : tor_var -> int

  (* `Fan x` returns the defining `Cone.fan` of `x`.

     Equivalents: Magma V2.30 H129 `Fan`. *)
  val Fan : tor_var -> Cone.fan

  (* `Rays x` returns the ordered primitive ray generators of `x`.

     Equivalents: Magma V2.30 H129 `Rays`. *)
  val Rays : tor_var -> IntInf.int vector list

  (* `CoxRing x` returns the Cox homogeneous coordinate ring presentation of `x`.

     Equivalents: Magma V2.30 H129 `CoxRing`. *)
  val CoxRing : tor_var -> cox_ring

  (* `IsNonsingular x` tests smoothness of toric variety `x`.

     Equivalents: Magma V2.30 H129 `IsNonsingular`. *)
  val IsNonsingular : tor_var -> bool

  (* `IsSimplicial x` tests whether `x` is simplicial (Q-factorial).

     Equivalents: Magma V2.30 H129 `IsSimplicial`. *)
  val IsSimplicial : tor_var -> bool

  (* `IsComplete x` tests completeness of toric variety `x`.

     Equivalents: Magma V2.30 H129 `IsComplete`. *)
  val IsComplete : tor_var -> bool

  (* `IsProjective (bdg, x)` tests projectivity of toric variety `x`.

     Equivalents: Magma V2.30 H129 `IsProjective`. *)
  val IsProjective : budget * tor_var -> bool

  (* `IsFano (bdg, x)` tests whether `-K_x` is ample on `x`.

     Equivalents: Magma V2.30 H129 `IsFano`. *)
  val IsFano : budget * tor_var -> bool

  (* ---- Divisors, class and Picard groups, cones, resolutions, and maps ---- *)

  (* `Divisor (x, cs)` constructs torus-invariant Weil divisor `sum cs[i] * D_i`.

     Equivalents: Magma V2.30 H129 `Divisor`. *)
  val Divisor : tor_var * IntInf.int vector -> tor_div

  (* `CanonicalDivisor x` returns `K_x = -sum D_rho`.

     Equivalents: Magma V2.30 H129 `CanonicalDivisor`. *)
  val CanonicalDivisor : tor_var -> tor_div

  (* `IsCartier d` tests whether divisor `d` is Cartier.

     Equivalents: Magma V2.30 H129 `IsCartier`. *)
  val IsCartier : tor_div -> bool

  (* `IsQCartier d` tests whether divisor `d` is Q-Cartier.

     Equivalents: Magma V2.30 H129 `IsQCartier`. *)
  val IsQCartier : tor_div -> bool

  (* `IsNef (bdg, d)` tests whether Q-Cartier divisor `d` is nef.

     Equivalents: Magma V2.30 H129 `IsNef`. *)
  val IsNef : budget * tor_div -> bool

  (* `IsAmple (bdg, d)` tests whether Q-Cartier divisor `d` is ample.

     Equivalents: Magma V2.30 H129 `IsAmple`. *)
  val IsAmple : budget * tor_div -> bool

  (* `Polyhedron (bdg, d)` returns the section polytope `P_d` of `d`.

     Equivalents: Magma V2.30 H129 `Polyhedron`. *)
  val Polyhedron : budget * tor_div -> Polytope.t

  (* `RiemannRochBasis (bdg, d)` returns lattice points `P_d cap M` of `d`.

     Equivalents: Magma V2.30 H129 `RiemannRochBasis`. *)
  val RiemannRochBasis : budget * tor_div -> IntInf.int vector list

  (* `DivisorClassGroup x` computes `Cl(x)` as an `AbelianGroup.t`.

     Equivalents: Magma V2.30 H129 `DivisorClassGroup`. *)
  val DivisorClassGroup : tor_var -> AbelianGroup.t

  (* `PicardGroup x` computes `Pic(x)` as an `AbelianGroup.t`.

     Equivalents: Magma V2.30 H129 `PicardGroup`. *)
  val PicardGroup : tor_var -> AbelianGroup.t

  (* `NefCone (bdg, x)` computes `Nef(x)`.

     Equivalents: Magma V2.30 H129 `NefCone`. *)
  val NefCone : budget * tor_var -> Cone.t

  (* `MoriCone (bdg, x)` computes the Mori cone `NE(x)`.

     Equivalents: Magma V2.30 H129 `MoriCone`. *)
  val MoriCone : budget * tor_var -> Cone.t

  (* `Resolution (bdg, x)` computes a smooth toric resolution `(x', pi)` via star subdivisions.

     Equivalents: Magma V2.30 H129 `Resolution`. *)
  val Resolution : budget * tor_var -> tor_var * tor_map

  (* `ToricMap (src, dst, mat)` builds a validated toric morphism from lattice map `mat`.

     Equivalents: Magma V2.30 H129 `ToricMap`. *)
  val ToricMap : tor_var * tor_var * IntMat.t -> tor_map
end
