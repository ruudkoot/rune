(* Finite abstract simplicial complexes, combinatorial invariants, topological
   operations, standard manifolds, exact sparse boundary matrices, integral and
   field homology/cohomology, and simplicial maps (Magma V2.30 Chapter `H153`).

   Simplices are canonical strictly increasing lists of `int` vertex labels.
   Complexes are stored immutably by sorted, deduplicated, inclusion-maximal
   facets, distinguishing the void complex (`facets = []`, dimension `~2`) from
   the empty complex `{[]}` (`facets = [[]]`, dimension `~1`). Boundary
   matrices follow Rune's global row-vector action convention so `d_{k+1} * d_k = 0`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H153` (`SimplicialComplex`, `Facets`, `Faces`,
   `Dimension`, `EulerCharacteristic`, `Link`, `Star`, `Deletion`, `Cone`,
   `Suspension`, `Join`, `Product`, `BarycentricSubdivision`, `AlexanderDual`,
   `Homology`, `Cohomology`, `BoundaryMatrix`, `SimplicialMap`,
   `InducedHomology`); Polymake `topaz::SimplicialComplex`. *)
signature SIMPLICIAL_CPX =
sig
  (* ---- Types ---- *)

  (* Canonical simplex represented as a strictly increasing list of vertex labels. *)
  type simplex = int list

  (* Immutable abstract simplicial complex stored by sorted inclusion-maximal facets. *)
  eqtype t

  (* Validated simplicial map `f : src -> dst` preserving simplices on vertices. *)
  type simplicial_map

  (* ---- Construction and canonicalization ---- *)

  (* The void complex containing no simplices at all (`facets = []`, dimension `~2`). *)
  val void : t

  (* The empty complex containing only the `(~1)`-simplex `[]` (`facets = [[]]`, dimension `~1`). *)
  val empty : t

  (* `fromFacets fs` builds a canonical simplicial complex from facet vertex lists `fs`.

     Each input list is sorted and deduplicated, and redundant sub-faces are
     removed so only inclusion-maximal facets remain. Passing `[]` returns `void`;
     passing `[[]]` returns `empty`.

     Equivalents: Magma V2.30 `SimplicialComplex`. *)
  val fromFacets : simplex list -> t

  (* `normalize c` canonically relabels the vertices of `c` in ascending order to `0 .. n - 1`. *)
  val normalize : t -> t

  (* `shift (delta, c)` adds `delta` to every vertex label of `c`.

     Equivalents: Magma V2.30 `Shift`. *)
  val shift : int * t -> t

  (* `relabel (f, c)` applies an injective vertex relabeling `f` to `c`.

     Raises: `MathError.Error` with `Domain` if `f` maps two distinct vertices of `c` to the same label. *)
  val relabel : (int -> int) * t -> t

  (* `equal (c1, c2)` returns `true` iff `c1` and `c2` have identical canonical facet sets. *)
  val equal : t * t -> bool

  (* ---- Queries and combinatorial invariants ---- *)

  (* `isVoid c` returns `true` iff `c` has no simplices at all (`facets c = []`). *)
  val isVoid : t -> bool

  (* `isEmpty c` returns `true` iff `c` is the empty complex `{[]}` (`facets c = [[]]`). *)
  val isEmpty : t -> bool

  (* `facets c` returns the sorted canonical inclusion-maximal facets of `c`.

     Equivalents: Magma V2.30 `Facets`. *)
  val facets : t -> simplex list

  (* `vertices c` returns all distinct vertex labels of `c` in strictly ascending order.

     Equivalents: Magma V2.30 `Vertices`. *)
  val vertices : t -> int list

  (* `dimension c` returns the dimension of `c` (`~2` for `void`, `~1` for `empty`, else max facet size minus 1).

     Equivalents: Magma V2.30 `Dimension`. *)
  val dimension : t -> int

  (* `hasFace (c, sigma)` returns `true` iff the canonicalized simplex `sigma` is a face of `c`. *)
  val hasFace : t * simplex -> bool

  (* `faces c` returns all non-empty faces of `c` ordered by ascending dimension then lexicographically.

     Raises: `MathError.Error` with `Budget` if total face count exceeds internal limits.

     Equivalents: Magma V2.30 `Faces`. *)
  val faces : t -> simplex list

  (* `facesOfDim (c, k)` returns all `k`-dimensional faces of `c` in canonical lexicographic order.

     Returns `[[]]` for `k = ~1` on non-void `c`, and `[]` for `k < ~1` or `k > dimension c`.

     Raises: `MathError.Error` with `Budget` if the face count exceeds internal limits.

     Equivalents: Magma V2.30 `Faces`. *)
  val facesOfDim : t * int -> simplex list

  (* `skeleton (c, k)` returns the `k`-skeleton of `c` containing all faces of dimension `<= k`.

     Raises: `MathError.Error` with `Budget` if intermediate face counts exceed internal limits.

     Equivalents: Magma V2.30 `Skeleton`. *)
  val skeleton : t * int -> t

  (* `fVector c` returns `[f_0, f_1, ..., f_d]` counting non-empty faces by dimension (`[]` if `dimension c < 0`).

     Raises: `MathError.Error` with `Budget` if total face count exceeds internal limits.

     Equivalents: Polymake `F_VECTOR`. *)
  val fVector : t -> int list

  (* `hVector c` returns `[h_0, ..., h_{d+1}]` defined with `f_{-1} = 1` (`[1]` for `empty`, `[]` for `void`).

     Raises: `MathError.Error` with `Budget` if total face count exceeds internal limits.

     Equivalents: Polymake `H_VECTOR`. *)
  val hVector : t -> int list

  (* `eulerCharacteristic c` returns `sum_{k >= 0} (-1)^k * f_k` (`0` for `void` and `empty`).

     Raises: `MathError.Error` with `Budget` if total face count exceeds internal limits.

     Equivalents: Magma V2.30 `EulerCharacteristic`. *)
  val eulerCharacteristic : t -> int

  (* `reducedEulerCharacteristic c` returns `sum_{k >= ~1} (-1)^k * f_k` (`~1` for `empty`, `0` for `void`).

     Raises: `MathError.Error` with `Budget` if total face count exceeds internal limits. *)
  val reducedEulerCharacteristic : t -> int

  (* `isPure c` returns `true` iff all facets of `c` have equal dimension.

     Equivalents: Magma V2.30 `IsPure`. *)
  val isPure : t -> bool

  (* `isFlagComplex c` returns `true` iff `c` equals the clique complex of its 1-skeleton.

     Raises: `MathError.Error` with `Budget` if maximal clique enumeration exceeds internal limits.

     Equivalents: Polymake `FLAG`. *)
  val isFlagComplex : t -> bool

  (* `isCohenMacaulay c` tests whether `c` is Cohen-Macaulay over `Q` via Reisner's criterion on all face links.

     Raises: `MathError.Error` with `Budget` if face or sparse rank budgets are exceeded.

     Equivalents: Polymake `COHEN_MACAULAY`. *)
  val isCohenMacaulay : t -> bool

  (* `isCohenMacaulayField ctx c` tests whether `c` is Cohen-Macaulay over field `ctx` via Reisner's criterion.

     Raises: `MathError.Error` with `Budget` if face or sparse rank budgets are exceeded. *)
  val isCohenMacaulayField : 'a RingCtx.field_ctx -> t -> bool

  (* `isCohenMacaulayZ c` tests whether `c` is Cohen-Macaulay over `Z` via Reisner's criterion on integral homology.

     Raises: `MathError.Error` with `Budget` if face or sparse SNF budgets are exceeded. *)
  val isCohenMacaulayZ : t -> bool

  (* `connectedComponents c` partitions `c` into its connected component subcomplexes in ascending vertex order.

     Equivalents: Magma V2.30 `ConnectedComponents`. *)
  val connectedComponents : t -> t list

  (* `minimalNonFaces (c, groundSet)` returns the inclusion-minimal subsets of `groundSet` not in `c`.

     Raises: `MathError.Error` with `Domain` if `c` contains a vertex outside `groundSet`, or `Budget` if oversized. *)
  val minimalNonFaces : t * int list -> simplex list

  (* ---- Topological operations and constructions ---- *)

  (* `link (c, sigma)` returns the link `{tau in c : tau cap sigma = {} and tau cup sigma in c}`.

     Returns `void` when `sigma` is not a face of `c`, `c` when `sigma = []`, and `empty` when `sigma` is a facet.

     Equivalents: Magma V2.30 `Link`. *)
  val link : t * simplex -> t

  (* `star (c, sigma)` returns the closed star generated by all facets of `c` containing `sigma`.

     Returns `void` when `sigma` is not a face of `c`, and `c` when `sigma = []`.

     Equivalents: Magma V2.30 `Star`. *)
  val star : t * simplex -> t

  (* `deletion (c, sigma)` returns the deletion `{tau in c : not (sigma subset tau)}` of `sigma` from `c`.

     Equivalents: Magma V2.30 `Prune`, `Deletion`. *)
  val deletion : t * simplex -> t

  (* `cone c` forms the cone over `c` with a fresh apex vertex `maxVertex c + 1` (or `0` if vertexless).

     Equivalents: Magma V2.30 `Cone`. *)
  val cone : t -> t

  (* `coneAt (c, apex)` forms the cone over `c` with explicit apex vertex `apex`.

     Raises: `MathError.Error` with `Domain` if `apex` is already a vertex of `c`. *)
  val coneAt : t * int -> t

  (* `suspension c` forms the unreduced suspension `S^0 * c` with two fresh apex vertices.

     Equivalents: Magma V2.30 `Suspension`. *)
  val suspension : t -> t

  (* `join (c1, c2)` forms the simplicial join `c1 * c2`, shifting `c2` if vertex sets overlap.

     Preserves vertex labels of both operands when their vertex sets are already
     disjoint; otherwise shifts `c2` strictly above `maxVertex c1`.

     Raises: `MathError.Error` with `Budget` if the product facet count exceeds internal limits.

     Equivalents: Magma V2.30 `Join`. *)
  val join : t * t -> t

  (* `product (c1, c2)` forms the ordered Cartesian simplicial product `c1 x c2` with canonical vertex labels.

     Raises: `MathError.Error` with `Budget` if the triangulated facet count exceeds internal limits.

     Equivalents: Magma V2.30 `Product`. *)
  val product : t * t -> t

  (* `union (c1, c2)` returns the union of face lattices `c1 cup c2`.

     Equivalents: Magma V2.30 `+` on complexes. *)
  val union : t * t -> t

  (* `intersection (c1, c2)` returns the intersection of face lattices `c1 cap c2`.

     Equivalents: Magma V2.30 `meet` on complexes. *)
  val intersection : t * t -> t

  (* `barycentricSubdivision c` returns the first barycentric subdivision (order complex of non-empty faces of `c`).

     Raises: `MathError.Error` with `Budget` if the subdivided facet count exceeds internal limits.

     Equivalents: Magma V2.30 `BarycentricSubdivision`. *)
  val barycentricSubdivision : t -> t

  (* `alexanderDual (c, groundSet)` returns the combinatorial Alexander dual `{sigma subset V : (V \ sigma) not in c}`.

     Raises: `MathError.Error` with `Domain` if `c` contains a vertex outside `groundSet`, or `Budget` if oversized.

     Equivalents: Magma V2.30 `AlexanderDual`. *)
  val alexanderDual : t * int list -> t

  (* ---- Standard complexes, manifolds, posets, graphs, and metric filtrations ---- *)

  (* `simplex n` returns the standard `n`-simplex on vertices `0 .. n` (`empty` for `n = ~1`).

     Raises: `MathError.Error` with `Domain` if `n < ~1` or `Budget` if `n` exceeds internal limits.

     Equivalents: Magma V2.30 `Simplex`. *)
  val simplex : int -> t

  (* `sphere n` returns the boundary of the `(n + 1)`-simplex triangulating `S^n` (`empty` for `n = ~1`).

     Raises: `MathError.Error` with `Domain` if `n < ~1` or `Budget` if `n` exceeds internal limits.

     Equivalents: Magma V2.30 `Boundary` of `Simplex`. *)
  val sphere : int -> t

  (* `ball n` returns the standard `n`-ball (`simplex n`) for `n >= 0`.

     Raises: `MathError.Error` with `Domain` if `n < 0` or `Budget` if `n` exceeds internal limits. *)
  val ball : int -> t

  (* Minimal 7-vertex, 21-edge, 14-triangle triangulation of the 2-torus `T^2`.

     Equivalents: Magma V2.30 `Torus`; Polymake `torus`. *)
  val torus : t

  (* Minimal 6-vertex, 15-edge, 10-triangle triangulation of the real projective plane `RP^2`.

     Equivalents: Magma V2.30 `RealProjectivePlane`; Polymake `real_projective_plane`. *)
  val realProjectivePlane : t

  (* Minimal 8-vertex, 24-edge, 16-triangle manifold triangulation of the Klein bottle.

     Equivalents: Magma V2.30 `KleinBottle`; Polymake `klein_bottle`. *)
  val kleinBottle : t

  (* `lensSpace p` returns a closed orientable 3-manifold triangulation of the lens space `L(p, 1)` for `p >= 2`.

     Raises: `MathError.Error` with `Domain` if `p < 2` or `Budget` if `p` exceeds internal limits.

     Equivalents: Magma V2.30 `LensSpace`. *)
  val lensSpace : int -> t

  (* `lensSpacePQ (p, q)` returns a closed orientable 3-manifold triangulation of `L(p, q)` for `p >= 2`, `gcd(p, q) = 1`.

     Raises: `MathError.Error` with `Domain` if `p < 2` or `gcd(p, q) <> 1`, or `Budget` if `p` is oversized. *)
  val lensSpacePQ : int * int -> t

  (* `orderComplex {elements, relations}` builds the order complex of chains in a finite poset.

     Each pair `(a, b)` in `relations` asserts `a <= b`; reflexive pairs are ignored.

     Raises: `MathError.Error` with `Domain` if an edge names an unknown element or induces a cycle, or `Budget`.

     Equivalents: Magma V2.30 `OrderComplex`. *)
  val orderComplex : {elements : int list, relations : (int * int) list} -> t

  (* `cliqueComplex adj` returns the clique (flag) complex of the undirected simple graph given by adjacency list `adj`.

     Raises: `MathError.Error` with `Budget` if maximal clique count exceeds internal limits.

     Equivalents: Magma V2.30 `FlagComplex`; Polymake `clique_complex`. *)
  val cliqueComplex : (int * int list) list -> t

  (* `flagComplex adj` returns the flag (clique) complex of the undirected simple graph given by adjacency list `adj`.

     Raises: `MathError.Error` with `Budget` if maximal clique count exceeds internal limits.

     Equivalents: Magma V2.30 `FlagComplex`. *)
  val flagComplex : (int * int list) list -> t

  (* `vietorisRips {dist, threshold}` builds the Vietoris-Rips complex of symmetric rational distances `<= threshold`.

     Raises: `MathError.Error` with `DimensionMismatch`, `Domain`, or `Budget` on invalid inputs or oversized output. *)
  val vietorisRips : {dist : Rational.t vector vector, threshold : Rational.t} -> t

  (* ---- Boundary matrices and chain complexes ---- *)

  (* `boundarySparseZ (c, k)` returns the sparse `f_k`-by-`f_{k-1}` integer boundary matrix `d_k` in row-action form.

     Raises: `MathError.Error` with `Budget` if face counts exceed internal limits.

     Equivalents: Magma V2.30 `BoundaryMatrix`. *)
  val boundarySparseZ : t * int -> IntInf.int SparseExactCore.csr

  (* `augmentedBoundarySparseZ (c, k)` returns the sparse integer boundary matrix of the augmented chain complex.

     At `k = 0` on non-void `c`, returns the `f_0`-by-`1` augmentation column of ones mapping every vertex to `[]`.

     Raises: `MathError.Error` with `Budget` if face counts exceed internal limits. *)
  val augmentedBoundarySparseZ : t * int -> IntInf.int SparseExactCore.csr

  (* `boundaryDenseZ (c, k)` returns the dense `IntMat.t` boundary matrix `d_k : C_k -> C_{k-1}`.

     Raises: `MathError.Error` with `Budget` if matrix dimensions exceed `MathBudget.default`.

     Equivalents: Magma V2.30 `BoundaryMatrix`. *)
  val boundaryDenseZ : t * int -> IntMat.t

  (* `boundarySparseField ctx (c, k)` returns the sparse boundary matrix `d_k` over field `ctx`.

     Raises: `MathError.Error` with `Budget` if face counts exceed internal limits. *)
  val boundarySparseField : 'a RingCtx.field_ctx -> t * int -> 'a SparseExactCore.csr

  (* `boundaryDenseField ctx (c, k)` returns the dense `MatCtx.mat` boundary matrix `d_k` over field `ctx`.

     Raises: `MathError.Error` with `Budget` if matrix dimensions exceed `MathBudget.default`. *)
  val boundaryDenseField : 'a RingCtx.field_ctx -> t * int -> 'a MatCtx.mat

  (* `coboundarySparseZ (c, k)` returns the sparse `f_k`-by-`f_{k+1}` integer coboundary matrix `delta^k = (d_{k+1})^T`.

     Raises: `MathError.Error` with `Budget` if face counts exceed internal limits. *)
  val coboundarySparseZ : t * int -> IntInf.int SparseExactCore.csr

  (* `chainComplexZ c` constructs the unreduced integral `ChainComplex.z_complex` of `c` in degrees `0 .. dimension c`.

     Raises: `MathError.Error` with `Budget` if dense dimensions exceed `MathBudget.default`.

     Equivalents: Magma V2.30 `BoundaryMap`. *)
  val chainComplexZ : t -> ChainComplex.z_complex

  (* `augmentedChainComplexZ c` constructs the augmented integral `ChainComplex.z_complex` in degrees `~1 .. dimension c`.

     Raises: `MathError.Error` with `Budget` if dense dimensions exceed `MathBudget.default`. *)
  val augmentedChainComplexZ : t -> ChainComplex.z_complex

  (* `chainComplexField ctx c` constructs the unreduced field `ChainComplex.field_complex` of `c` over `ctx`.

     Raises: `MathError.Error` with `Budget` if dense dimensions exceed `MathBudget.default`. *)
  val chainComplexField : 'a RingCtx.field_ctx -> t -> 'a ChainComplex.field_complex

  (* ---- Exact integral and field homology and cohomology ---- *)

  (* `homologyZ (c, k)` computes exact integral homology `H_k(c; Z)` as a canonical `AbelianGroup.t`.

     Uses exact sparse Smith Normal Form (`SparseExactCore.sparseSnfInt`) and
     sparse rational rank so torsion invariants are returned in ascending
     divisibility order `d_1 | ... | d_m`.

     Raises: `MathError.Error` with `Budget` if sparse solver limits are exceeded.

     Equivalents: Magma V2.30 `Homology`. *)
  val homologyZ : t * int -> AbelianGroup.t

  (* `reducedHomologyZ (c, k)` computes reduced integral homology `H~_k(c; Z)` (including `k = ~1`) as `AbelianGroup.t`.

     Raises: `MathError.Error` with `Budget` if sparse solver limits are exceeded.

     Equivalents: Magma V2.30 `Homology`; Polymake `HOMOLOGY`. *)
  val reducedHomologyZ : t * int -> AbelianGroup.t

  (* `cohomologyZ (c, k)` computes exact integral cohomology `H^k(c; Z)` via dual coboundaries as `AbelianGroup.t`.

     Raises: `MathError.Error` with `Budget` if sparse solver limits are exceeded.

     Equivalents: Magma V2.30 `Cohomology`. *)
  val cohomologyZ : t * int -> AbelianGroup.t

  (* `reducedCohomologyZ (c, k)` computes reduced integral cohomology `H~^k(c; Z)` (including `k = ~1`) as `AbelianGroup.t`.

     Raises: `MathError.Error` with `Budget` if sparse solver limits are exceeded. *)
  val reducedCohomologyZ : t * int -> AbelianGroup.t

  (* `bettiNumberZ (c, k)` returns the `k`-th integral Betti number (free rank of `H_k(c; Z)`).

     Raises: `MathError.Error` with `Budget` if sparse rank limits are exceeded. *)
  val bettiNumberZ : t * int -> int

  (* `bettiNumbersZ c` returns `[beta_0, ..., beta_d]` over `Z` (`[]` when `dimension c < 0`).

     Raises: `MathError.Error` with `Budget` if sparse rank limits are exceeded. *)
  val bettiNumbersZ : t -> int list

  (* `bettiNumberField ctx (c, k)` returns `dim_K H_k(c; K)` over field `ctx`.

     Raises: `MathError.Error` with `Budget` if sparse rank limits are exceeded. *)
  val bettiNumberField : 'a RingCtx.field_ctx -> t * int -> int

  (* `bettiNumbersField ctx c` returns `[beta_0, ..., beta_d]` over field `ctx` (`[]` when `dimension c < 0`).

     Raises: `MathError.Error` with `Budget` if sparse rank limits are exceeded. *)
  val bettiNumbersField : 'a RingCtx.field_ctx -> t -> int list

  (* `homologyField ctx (c, k)` computes exact field homology `H_k(c; K)` as an abstract `VecSpace.t` over `ctx`.

     Raises: `MathError.Error` with `Budget` if sparse rank limits are exceeded.

     Equivalents: Magma V2.30 `Homology`. *)
  val homologyField : 'a RingCtx.field_ctx -> t * int -> 'a VecSpace.t

  (* `reducedHomologyField ctx (c, k)` computes reduced field homology `H~_k(c; K)` as a `VecSpace.t` over `ctx`.

     Raises: `MathError.Error` with `Budget` if sparse rank limits are exceeded. *)
  val reducedHomologyField : 'a RingCtx.field_ctx -> t * int -> 'a VecSpace.t

  (* `cohomologyField ctx (c, k)` computes exact field cohomology `H^k(c; K)` via transposed coboundaries as `VecSpace.t`.

     Raises: `MathError.Error` with `Budget` if sparse rank limits are exceeded.

     Equivalents: Magma V2.30 `Cohomology`. *)
  val cohomologyField : 'a RingCtx.field_ctx -> t * int -> 'a VecSpace.t

  (* `reducedCohomologyField ctx (c, k)` computes reduced field cohomology `H~^k(c; K)` as a `VecSpace.t` over `ctx`.

     Raises: `MathError.Error` with `Budget` if sparse rank limits are exceeded. *)
  val reducedCohomologyField : 'a RingCtx.field_ctx -> t * int -> 'a VecSpace.t

  (* ---- Simplicial maps and induced homology homomorphisms ---- *)

  (* `verifyMap {src, dst, vertexMap}` checks whether `vertexMap` defines a valid simplicial map `src -> dst`. *)
  val verifyMap : {src : t, dst : t, vertexMap : (int * int) list} -> bool

  (* `simplicialMap {src, dst, vertexMap}` constructs a validated simplicial map `src -> dst`.

     Raises: `MathError.Error` with `Domain` if `vertexMap` fails consistency or does not preserve all facets.

     Equivalents: Magma V2.30 `SimplicialMap`. *)
  val simplicialMap : {src : t, dst : t, vertexMap : (int * int) list} -> simplicial_map

  (* `mapSource f` returns the source simplicial complex of `f`. *)
  val mapSource : simplicial_map -> t

  (* `mapTarget f` returns the target simplicial complex of `f`. *)
  val mapTarget : simplicial_map -> t

  (* `applyVertex (f, v)` returns the image vertex `f(v)` in `mapTarget f`.

     Raises: `MathError.Error` with `Domain` if `v` is not a vertex of `mapSource f`. *)
  val applyVertex : simplicial_map * int -> int

  (* `applySimplex (f, sigma)` returns the canonical sorted image simplex `f(sigma)` in `mapTarget f`.

     Raises: `MathError.Error` with `Domain` if `sigma` is not a face of `mapSource f`. *)
  val applySimplex : simplicial_map * simplex -> simplex

  (* `identityMap c` returns the identity simplicial map `id : c -> c`. *)
  val identityMap : t -> simplicial_map

  (* `composeMap (f, g)` composes `f : A -> B` followed by `g : B -> C` (`v |-> g(f(v))`).

     Raises: `MathError.Error` with `Domain` if `mapTarget f` differs from `mapSource g`. *)
  val composeMap : simplicial_map * simplicial_map -> simplicial_map

  (* `chainMapZ f` constructs the oriented integral chain map `f_# : C_*(src; Z) -> C_*(dst; Z)`.

     Degenerate simplices map to zero; non-degenerate images carry the sorting
     permutation sign so `d^src_k * f_{k-1} = f_k * d^dst_k`.

     Raises: `MathError.Error` with `Budget` if dense dimensions exceed `MathBudget.default`. *)
  val chainMapZ : simplicial_map -> ChainComplex.z_chain_map

  (* `chainMapField ctx f` constructs the oriented field chain map `f_# : C_*(src; K) -> C_*(dst; K)`.

     Raises: `MathError.Error` with `Budget` if dense dimensions exceed `MathBudget.default`. *)
  val chainMapField : 'a RingCtx.field_ctx -> simplicial_map -> 'a ChainComplex.field_chain_map

  (* `inducedHomologyZ (f, k)` computes the induced homomorphism `H_k(f) : H_k(src; Z) -> H_k(dst; Z)`.

     Raises: `MathError.Error` with `Budget` if dense dimensions exceed `MathBudget.default`.

     Equivalents: Magma V2.30 `InducedHomology`. *)
  val inducedHomologyZ : simplicial_map * int -> (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom

  (* `inducedHomologyField ctx (f, k)` computes the induced linear map `H_k(f) : H_k(src; K) -> H_k(dst; K)` and its matrix.

     Raises: `MathError.Error` with `Budget` if dense dimensions exceed `MathBudget.default`.

     Equivalents: Magma V2.30 `InducedHomology`. *)
  val inducedHomologyField :
      'a RingCtx.field_ctx -> simplicial_map * int
      -> {matrix : 'a MatCtx.mat, hom : ('a vector, 'a vector) MathMap.hom}
end
