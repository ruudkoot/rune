# Algebraic Topology

<!-- Area: Mathematics -->

Pure Standard ML '97 algebraic topology for finite abstract simplicial
complexes, providing canonical maximal-facet representations, topological
constructions, standard triangulated manifolds, exact sparse boundary
matrices, integral and field homology and cohomology, simplicial maps with
induced homology homomorphisms, and Reisner Cohen-Macaulay tests.

## Modules

- `SimplicialCpx` (`SIMPLICIAL_CPX`): Immutable abstract simplicial complexes
  over integer vertices stored by canonical inclusion-maximal facets (Magma
  V2.30 Chapter `H153`), supporting face enumeration, `skeleton`, `fVector`,
  `hVector`, Euler characteristics, purity, flag-complex detection,
  Cohen-Macaulay testing via Reisner's criterion over `Q`, `Z`, or arbitrary
  `RingCtx.field_ctx`, `connectedComponents`, `link`, `star`, `deletion`,
  `cone`, `suspension`, `join`, Cartesian `product`, `union`, `intersection`,
  `barycentricSubdivision`, `alexanderDual`, and `minimalNonFaces`. Includes
  standard constructors (`simplex`, `sphere`, `ball`, 7-vertex `torus`,
  6-vertex `realProjectivePlane`, 8-vertex `kleinBottle`, 3-manifold
  `lensSpace` and `lensSpacePQ`, poset `orderComplex`, graph `cliqueComplex`
  and `flagComplex`, and rational metric `vietorisRips`), sparse and dense
  boundary matrices (`SparseExactCore.csr`, `IntMat.t`, `MatCtx.mat`) in
  row-action convention, exact integral homology and cohomology
  (`AbelianGroup.t`) via `SparseExactCore.sparseSnfInt`, field homology and
  cohomology (`VecSpace.t`), and simplicial maps with induced homomorphisms
  on integral and field homology (`ChainComplex`, `MathMap.hom`).

## Quick start

    (* Load via `rune --library collections --library rational --library math/algebra --library math/linalg --library sparse/exact --library math/topology` *)
    val rp2 = SimplicialCpx.realProjectivePlane
    val h1 = SimplicialCpx.homologyZ (rp2, 1)
    val fVec = SimplicialCpx.fVector rp2
    val cmQ = SimplicialCpx.isCohenMacaulay rp2
    val cmF2 = SimplicialCpx.isCohenMacaulayField (#field RingCtx.gf2FiniteFieldCtx) rp2
