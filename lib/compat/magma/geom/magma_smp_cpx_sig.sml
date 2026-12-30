(* Typed Magma V2.30 simplicial complex and homology facade (`H153`: `SmpCpx`),
   wrapping `SimplicialCpx`.

   Area: Mathematics

   Equivalents: Magma V2.30 Handbook Chapter H153 (`SmpCpx`). *)
signature MAGMA_SMP_CPX =
sig
  (* ---- Construction and combinatorial invariants ---- *)

  (* `SimplicialComplex facets` constructs a canonical simplicial complex from facet lists `facets`.

     Equivalents: Magma V2.30 H153 `SimplicialComplex`. *)
  val SimplicialComplex : SimplicialCpx.simplex list -> SimplicialCpx.t

  (* `Facets c` returns the sorted inclusion-maximal facets of `c`.

     Equivalents: Magma V2.30 H153 `Facets`. *)
  val Facets : SimplicialCpx.t -> SimplicialCpx.simplex list

  (* `Vertices c` returns all distinct vertex labels of `c` in ascending order.

     Equivalents: Magma V2.30 H153 `Vertices`. *)
  val Vertices : SimplicialCpx.t -> int list

  (* `Dimension c` returns the dimension of `c` (`~2` for void, `~1` for empty).

     Equivalents: Magma V2.30 H153 `Dimension`. *)
  val Dimension : SimplicialCpx.t -> int

  (* `Faces (c, k)` returns all `k`-dimensional faces of `c`.

     Equivalents: Magma V2.30 H153 `Faces`. *)
  val Faces : SimplicialCpx.t * int -> SimplicialCpx.simplex list

  (* `fVector c` returns `[f_0, ..., f_d]` counting non-empty faces by dimension. *)
  val fVector : SimplicialCpx.t -> int list

  (* `hVector c` returns the combinatorial `h`-vector of `c`. *)
  val hVector : SimplicialCpx.t -> int list

  (* `EulerCharacteristic c` returns the Euler characteristic of `c`.

     Equivalents: Magma V2.30 H153 `EulerCharacteristic`. *)
  val EulerCharacteristic : SimplicialCpx.t -> int

  (* `IsPure c` returns `true` iff all facets of `c` have the same dimension.

     Equivalents: Magma V2.30 H153 `IsPure`. *)
  val IsPure : SimplicialCpx.t -> bool

  (* `IsFlagComplex c` returns `true` iff `c` is the clique complex of its 1-skeleton. *)
  val IsFlagComplex : SimplicialCpx.t -> bool

  (* `IsCohenMacaulay c` tests whether `c` is Cohen-Macaulay over `Q`. *)
  val IsCohenMacaulay : SimplicialCpx.t -> bool

  (* ---- Topological operations and standard complexes ---- *)

  (* `Link (c, sigma)` returns the link of simplex `sigma` in `c`.

     Equivalents: Magma V2.30 H153 `Link`. *)
  val Link : SimplicialCpx.t * SimplicialCpx.simplex -> SimplicialCpx.t

  (* `Star (c, sigma)` returns the closed star of simplex `sigma` in `c`.

     Equivalents: Magma V2.30 H153 `Star`. *)
  val Star : SimplicialCpx.t * SimplicialCpx.simplex -> SimplicialCpx.t

  (* `Prune (c, sigma)` deletes simplex `sigma` and its cofaces from `c`.

     Equivalents: Magma V2.30 H153 `Prune`. *)
  val Prune : SimplicialCpx.t * SimplicialCpx.simplex -> SimplicialCpx.t

  (* `Cone c` forms the simplicial cone over `c`.

     Equivalents: Magma V2.30 H153 `Cone`. *)
  val Cone : SimplicialCpx.t -> SimplicialCpx.t

  (* `Suspension c` forms the unreduced suspension of `c`.

     Equivalents: Magma V2.30 H153 `Suspension`. *)
  val Suspension : SimplicialCpx.t -> SimplicialCpx.t

  (* `Join (c1, c2)` forms the simplicial join `c1 * c2`.

     Equivalents: Magma V2.30 H153 `Join`. *)
  val Join : SimplicialCpx.t * SimplicialCpx.t -> SimplicialCpx.t

  (* `Product (c1, c2)` forms the Cartesian simplicial product `c1 x c2`.

     Equivalents: Magma V2.30 H153 `Product`. *)
  val Product : SimplicialCpx.t * SimplicialCpx.t -> SimplicialCpx.t

  (* `BarycentricSubdivision c` returns the first barycentric subdivision of `c`.

     Equivalents: Magma V2.30 H153 `BarycentricSubdivision`. *)
  val BarycentricSubdivision : SimplicialCpx.t -> SimplicialCpx.t

  (* `AlexanderDual (c, groundSet)` returns the combinatorial Alexander dual of `c`.

     Equivalents: Magma V2.30 H153 `AlexanderDual`. *)
  val AlexanderDual : SimplicialCpx.t * int list -> SimplicialCpx.t

  (* `Simplex n` returns the standard `n`-simplex.

     Equivalents: Magma V2.30 H153 `Simplex`. *)
  val Simplex : int -> SimplicialCpx.t

  (* `Sphere n` returns the standard triangulation of `S^n`. *)
  val Sphere : int -> SimplicialCpx.t

  (* Minimal 7-vertex triangulation of the 2-torus `T^2`.

     Equivalents: Magma V2.30 H153 `Torus`. *)
  val Torus : SimplicialCpx.t

  (* Minimal 6-vertex triangulation of `RP^2`.

     Equivalents: Magma V2.30 H153 `RealProjectivePlane`. *)
  val RealProjectivePlane : SimplicialCpx.t

  (* Minimal 8-vertex triangulation of the Klein bottle.

     Equivalents: Magma V2.30 H153 `KleinBottle`. *)
  val KleinBottle : SimplicialCpx.t

  (* `LensSpace p` returns a closed orientable 3-manifold triangulation of `L(p, 1)`.

     Equivalents: Magma V2.30 H153 `LensSpace`. *)
  val LensSpace : int -> SimplicialCpx.t

  (* `OrderComplex {elements, relations}` builds the order complex of a finite poset.

     Equivalents: Magma V2.30 H153 `OrderComplex`. *)
  val OrderComplex : {elements : int list, relations : (int * int) list} -> SimplicialCpx.t

  (* `FlagComplex adj` returns the flag (clique) complex of an undirected graph.

     Equivalents: Magma V2.30 H153 `FlagComplex`. *)
  val FlagComplex : (int * int list) list -> SimplicialCpx.t

  (* ---- Boundary matrices, homology, cohomology, and simplicial maps ---- *)

  (* `BoundaryMatrix (c, k)` returns the dense integer `k`-th boundary matrix of `c`.

     Equivalents: Magma V2.30 H153 `BoundaryMatrix`. *)
  val BoundaryMatrix : SimplicialCpx.t * int -> IntMat.t

  (* `SparseBoundaryMatrix (c, k)` returns the sparse CSR integer `k`-th boundary matrix of `c`. *)
  val SparseBoundaryMatrix : SimplicialCpx.t * int -> IntInf.int SparseExactCore.csr

  (* `Homology (c, k)` computes integral homology `H_k(c; Z)` as an `AbelianGroup.t`.

     Equivalents: Magma V2.30 H153 `Homology`. *)
  val Homology : SimplicialCpx.t * int -> AbelianGroup.t

  (* `ReducedHomology (c, k)` computes reduced integral homology `H~_k(c; Z)`.

     Equivalents: Magma V2.30 H153 `Homology`. *)
  val ReducedHomology : SimplicialCpx.t * int -> AbelianGroup.t

  (* `Cohomology (c, k)` computes integral cohomology `H^k(c; Z)` as an `AbelianGroup.t`.

     Equivalents: Magma V2.30 H153 `Cohomology`. *)
  val Cohomology : SimplicialCpx.t * int -> AbelianGroup.t

  (* `HomologyField (fctx, c, k)` computes field homology `H_k(c; K)` as a `VecSpace.t`.

     Equivalents: Magma V2.30 H153 `Homology`. *)
  val HomologyField : 'a RingCtx.field_ctx * SimplicialCpx.t * int -> 'a VecSpace.t

  (* `BettiNumbers c` returns integral Betti numbers `[beta_0, ..., beta_d]` of `c`. *)
  val BettiNumbers : SimplicialCpx.t -> int list

  (* `SimplicialMap {src, dst, vertexMap}` builds a validated simplicial map `src -> dst`.

     Equivalents: Magma V2.30 H153 `SimplicialMap`. *)
  val SimplicialMap :
      {src : SimplicialCpx.t, dst : SimplicialCpx.t, vertexMap : (int * int) list}
      -> SimplicialCpx.simplicial_map

  (* `InducedHomology (f, k)` computes `H_k(f) : H_k(src; Z) -> H_k(dst; Z)`.

     Equivalents: Magma V2.30 H153 `InducedHomology`. *)
  val InducedHomology :
      SimplicialCpx.simplicial_map * int -> (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom
end
