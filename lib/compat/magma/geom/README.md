# Magma Geometry, Algebraic Geometry, Polytopes, and Topology Facade

<!-- Area: Mathematics -->

Typed Magma V2.30 compatibility facades covering all 12 Pillar 6 Handbook
chapters across Algebraic Geometry (`H122`-`H129`), Simplicial Complexes
(`H153`), Finite Planes (`H154`), Incidence Geometry (`H155`), and Convex
Polytopes and Polyhedra (`H156`), strictly isolated from `compat/pari*`.

## Modules

- `MAGMA_SCHEME` (`H122`): Affine, projective, weighted projective, and
  product-projective schemes, scheme maps, and linear systems.
- `MAGMA_SHEAF` (`H123`): Coherent sheaves, twists, saturation, global
  sections, Serre-Grothendieck sheaf cohomology, and canonical sheaves.
- `MAGMA_CRV` (`H124`): Algebraic curves, function fields, genera,
  singularities, places, divisors, Riemann-Roch spaces, canonical maps,
  hyperelliptic models, Weierstrass points, automorphisms, and parametrization.
- `MAGMA_GRPH_RES` (`H125`): Dual resolution graphs, intersection matrices,
  Puiseux branches, and Eisenbud-Neumann splice diagrams.
- `MAGMA_ALG_SRF` (`H126`): Algebraic surfaces, Beck-Schicho formal
  desingularization, surface invariants, Kodaira-Enriques classification,
  Del Pezzo surfaces of degrees `1..9`, rational parametrization, and K3 models.
- `MAGMA_RIE_SRF` (`H127`): Neurohr certified numerical Riemann surfaces over
  `ComplexBall`, monodromy, Tretkoff-Tretkoff homology, big and small period
  matrices, Abel-Jacobi maps, and endomorphism rings with Rosati involution.
- `MAGMA_GRD_RNG` (`H128`): Brown-Kasprzyk polarised varieties, cyclic quotient
  singularity baskets, orbifold Hilbert series, and K3/Fano/Calabi-Yau families.
- `MAGMA_TORIC` (`H129`): Brown-Kasprzyk toric varieties, fans, Cox rings,
  Weil and Cartier divisors, Picard and class groups, Riemann-Roch bases,
  Mori/Nef cones, resolutions, and toric morphisms.
- `MAGMA_SMP_CPX` (`H153`): Abstract simplicial complexes, topological
  operations, standard manifolds, sparse boundary matrices, exact integral and
  field homology/cohomology, and induced homology maps.
- `MAGMA_PLANE` (`H154`): Finite projective, affine, translation, Hughes, and
  Hall planes, arcs, ovals, unitals, Baer subplanes, and collineation groups.
- `MAGMA_INC_GEOM` (`H155`): Buekenhout-Tits incidence and coset geometries,
  residues, truncations, diagrams, and automorphism/correlation groups.
- `MAGMA_POLYHEDRA` (`H156`): Cones, fans, polytopes, general polyhedra,
  Hilbert bases, Ehrhart polynomials and series, lattice points, polar duals,
  and reflexive polytope lookups via `MathTables.polytopeHook`.
