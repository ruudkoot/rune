(* Bounded graded chain complexes `... -> C_{k+1} --d_{k+1}--> C_k --d_k--> C_{k-1} -> ...`
   over `Z` (`IntMat` / `SparseExactCore`) and over arbitrary exact fields
   `'a RingCtx.field_ctx` (`MatCtx`), following Magma V2.30 Chapter `H62`.

   Follows Rune's global row-vector action convention: each differential `d_k`
   is a `rank(C_k)`-by-`rank(C_{k-1})` matrix acting on the right (`v |-> v * d_k`),
   so the boundary condition `d_k o d_{k+1} = 0` is `d_{k+1} * d_k = 0`, and a
   chain map `f : A -> B` satisfies `d^A_k * f_{k-1} = f_k * d^B_k`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H62` (`Complex`, `BoundaryMap`, `Homology`,
   `BettiNumber`, `IsExact`, `ChainMap`, `InducedMapOnHomology`, `Shift`,
   `DirectSum`, `MappingCone`). *)
signature CHAIN_COMPLEX =
sig
  (* ---- Types ---- *)

  (* Bounded chain complex of finitely generated free `Z`-modules. *)
  type z_complex

  (* Bounded chain complex of finite-dimensional vector spaces over `'a RingCtx.field_ctx`. *)
  type 'a field_complex

  (* Chain map `f : A -> B` between bounded `Z`-chain complexes (`d^A_k * f_{k-1} = f_k * d^B_k`). *)
  type z_chain_map

  (* Chain map `f : A -> B` between bounded field chain complexes (`d^A_k * f_{k-1} = f_k * d^B_k`). *)
  type 'a field_chain_map

  (* ---- Construction and boundary verification over Z ---- *)

  (* `verifyBoundaryZ {low, ranks, diffs}` checks dimensions and `d_{k+1} * d_k = 0` for ascending `diffs = [d_{low+1}, ..., d_{high}]`. *)
  val verifyBoundaryZ : {low : int, ranks : int list, diffs : IntMat.t list} -> bool

  (* `fromIntMats {low, ranks, diffs}` builds a validated `Z`-complex with degrees `[low, low + length ranks - 1]` and ascending `diffs`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if dimensions fail or `d_{k+1} * d_k <> 0`.

     Equivalents: Magma V2.30 `Complex`. *)
  val fromIntMats : {low : int, ranks : int list, diffs : IntMat.t list} -> z_complex

  (* `fromSparseZ {low, ranks, diffs}` builds a validated `Z`-complex from sparse integer CSR differentials `diffs`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if dimensions fail or `d_{k+1} * d_k <> 0`. *)
  val fromSparseZ : {low : int, ranks : int list, diffs : IntInf.int SparseExactCore.csr list} -> z_complex

  (* `degreesZ c` returns `(low, high)` degree bounds of `c` (`(0, ~1)` for the empty complex). *)
  val degreesZ : z_complex -> int * int

  (* `rankZ (c, k)` returns `rank(C_k)` (`0` outside `degreesZ c`). *)
  val rankZ : z_complex * int -> int

  (* `differentialZ (c, k)` returns `d_k : C_k -> C_{k-1}` as an `IntMat.t`.

     Equivalents: Magma V2.30 `BoundaryMap`. *)
  val differentialZ : z_complex * int -> IntMat.t

  (* ---- Homology, Betti numbers, Euler characteristic, and exactness over Z ---- *)

  (* `homologyZ (c, k)` computes `H_k(c; Z) = ker(d_k) / im(d_{k+1})` as a canonical `AbelianGroup.t`.

     Equivalents: Magma V2.30 `Homology`. *)
  val homologyZ : z_complex * int -> AbelianGroup.t

  (* `bettiNumberZ (c, k)` returns the `k`-th Betti number (free rank of `H_k(c; Z)`). *)
  val bettiNumberZ : z_complex * int -> int

  (* `eulerCharacteristicZ c` returns `sum_k (-1)^k * rank(C_k)`. *)
  val eulerCharacteristicZ : z_complex -> int

  (* `isExactZ c` returns `true` iff `H_k(c; Z) = 0` (zero free rank and no torsion) for every degree `k`.

     Equivalents: Magma V2.30 `IsExact`. *)
  val isExactZ : z_complex -> bool

  (* ---- Chain maps, shift, direct sum, and mapping cone over Z ---- *)

  (* `verifyChainMapZ (src, dst, maps)` checks that degree-indexed `maps` satisfy `d^src_k * f_{k-1} = f_k * d^dst_k`. *)
  val verifyChainMapZ : z_complex * z_complex * (int * IntMat.t) list -> bool

  (* `chainMapZ (src, dst, maps)` constructs a validated `Z`-chain map from degree-indexed matrices `maps` (omitted degrees default to zero).

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `maps` fail commutativity.

     Equivalents: Magma V2.30 `ChainMap`. *)
  val chainMapZ : z_complex * z_complex * (int * IntMat.t) list -> z_chain_map

  (* `mapAtZ (f, k)` returns the degree-`k` component matrix `f_k : A_k -> B_k`. *)
  val mapAtZ : z_chain_map * int -> IntMat.t

  (* `inducedHomologyZ (f, k)` computes the induced homomorphism `H_k(f) : H_k(A; Z) -> H_k(B; Z)`.

     Equivalents: Magma V2.30 `InducedMapOnHomology`. *)
  val inducedHomologyZ : z_chain_map * int -> (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom

  (* `shiftZ (c, s)` shifts `c` by `s`: `(C[s])_k = C_{k - s}` with differential `(-1)^s * d_{k - s}`.

     Equivalents: Magma V2.30 `Shift`. *)
  val shiftZ : z_complex * int -> z_complex

  (* `directSumZ (c1, c2)` forms the degreewise direct sum `c1 (+) c2`.

     Equivalents: Magma V2.30 `DirectSum`. *)
  val directSumZ : z_complex * z_complex -> z_complex

  (* `mappingConeZ f` constructs `Cone(f)` with `Cone(f)_k = A_{k-1} (+) B_k` and `d_k = [[-d^A_{k-1}, f_{k-1}], [0, d^B_k]]`.

     Equivalents: Magma V2.30 `MappingCone`. *)
  val mappingConeZ : z_chain_map -> z_complex

  (* ---- Construction, homology, chain maps, and cones over arbitrary fields ---- *)

  (* `verifyBoundaryField ctx {low, ranks, diffs}` checks dimensions and `d_{k+1} * d_k = 0` over field `ctx`. *)
  val verifyBoundaryField : 'a RingCtx.field_ctx -> {low : int, ranks : int list, diffs : 'a MatCtx.mat list} -> bool

  (* `fromFieldMats ctx {low, ranks, diffs}` builds a validated chain complex over field `ctx` with ascending `diffs`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if dimensions fail or `d_{k+1} * d_k <> 0`.

     Equivalents: Magma V2.30 `Complex`. *)
  val fromFieldMats : 'a RingCtx.field_ctx -> {low : int, ranks : int list, diffs : 'a MatCtx.mat list} -> 'a field_complex

  (* `fieldOf c` returns the underlying `RingCtx.field_ctx` of `c`. *)
  val fieldOf : 'a field_complex -> 'a RingCtx.field_ctx

  (* `degreesField c` returns `(low, high)` degree bounds of `c`. *)
  val degreesField : 'a field_complex -> int * int

  (* `rankField (c, k)` returns `dim_K(C_k)` (`0` outside `degreesField c`). *)
  val rankField : 'a field_complex * int -> int

  (* `differentialField (c, k)` returns `d_k : C_k -> C_{k-1}` as an `'a MatCtx.mat`.

     Equivalents: Magma V2.30 `BoundaryMap`. *)
  val differentialField : 'a field_complex * int -> 'a MatCtx.mat

  (* `homologyField (c, k)` computes `H_k(c; K) = ker(d_k) / im(d_{k+1})` as a `VecSpace.t` with quotient projection.

     Equivalents: Magma V2.30 `Homology`. *)
  val homologyField : 'a field_complex * int -> {
    homology : 'a VecSpace.t,
    cycles : 'a VecSpace.t,
    boundaries : 'a VecSpace.t,
    projection : ('a vector, 'a vector) MathMap.hom,
    lift : 'a vector -> 'a vector
  }

  (* `bettiNumberField (c, k)` returns `dim_K H_k(c; K)`. *)
  val bettiNumberField : 'a field_complex * int -> int

  (* `eulerCharacteristicField c` returns `sum_k (-1)^k * dim_K(C_k)`. *)
  val eulerCharacteristicField : 'a field_complex -> int

  (* `isExactField c` returns `true` iff `dim_K H_k(c; K) = 0` for all `k`.

     Equivalents: Magma V2.30 `IsExact`. *)
  val isExactField : 'a field_complex -> bool

  (* `verifyChainMapField (src, dst, maps)` checks that degree-indexed `maps` satisfy `d^src_k * f_{k-1} = f_k * d^dst_k`. *)
  val verifyChainMapField : 'a field_complex * 'a field_complex * (int * 'a MatCtx.mat) list -> bool

  (* `chainMapField (src, dst, maps)` builds a validated field chain map from degree-indexed matrices `maps`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `RingMismatch` if invalid.

     Equivalents: Magma V2.30 `ChainMap`. *)
  val chainMapField : 'a field_complex * 'a field_complex * (int * 'a MatCtx.mat) list -> 'a field_chain_map

  (* `mapAtField (f, k)` returns the degree-`k` component matrix `f_k : A_k -> B_k`. *)
  val mapAtField : 'a field_chain_map * int -> 'a MatCtx.mat

  (* `inducedHomologyField (f, k)` computes the induced linear map `H_k(f) : H_k(A; K) -> H_k(B; K)` and its matrix.

     Equivalents: Magma V2.30 `InducedMapOnHomology`. *)
  val inducedHomologyField : 'a field_chain_map * int -> {
    matrix : 'a MatCtx.mat,
    hom : ('a vector, 'a vector) MathMap.hom
  }

  (* `shiftField (c, s)` shifts `c` by `s`: `(C[s])_k = C_{k - s}` with differential `(-1)^s * d_{k - s}`.

     Equivalents: Magma V2.30 `Shift`. *)
  val shiftField : 'a field_complex * int -> 'a field_complex

  (* `directSumField (c1, c2)` forms the degreewise direct sum `c1 (+) c2`.

     Raises: `MathError.Error` with `RingMismatch` if fields differ.

     Equivalents: Magma V2.30 `DirectSum`. *)
  val directSumField : 'a field_complex * 'a field_complex -> 'a field_complex

  (* `mappingConeField f` constructs `Cone(f)` with `Cone(f)_k = A_{k-1} (+) B_k` and `d_k = [[-d^A_{k-1}, f_{k-1}], [0, d^B_k]]`.

     Equivalents: Magma V2.30 `MappingCone`. *)
  val mappingConeField : 'a field_chain_map -> 'a field_complex
end
