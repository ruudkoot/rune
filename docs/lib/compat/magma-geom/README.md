# Magma Geometry, Algebraic Geometry, Polytopes, and Topology Facade

Typed Magma V2.30 compatibility facades covering all 12 Pillar 6 Handbook
chapters across Algebraic Geometry (`H122`\-`H129`), Simplicial Complexes
(`H153`), Finite Planes (`H154`), Incidence Geometry (`H155`), and Convex
Polytopes and Polyhedra (`H156`), strictly isolated from `compat/pari*`.

\#\# Modules

- [`MAGMA_SCHEME`](sig/MAGMA_SCHEME.md) (`H122`): Affine, projective, weighted projective, and
  product-projective schemes, scheme maps, and linear systems.
- [`MAGMA_SHEAF`](sig/MAGMA_SHEAF.md) (`H123`): Coherent sheaves, twists, saturation, global
  sections, Serre-Grothendieck sheaf cohomology, and canonical sheaves.
- [`MAGMA_CRV`](sig/MAGMA_CRV.md) (`H124`): Algebraic curves, function fields, genera,
  singularities, places, divisors, Riemann-Roch spaces, canonical maps,
  hyperelliptic models, Weierstrass points, automorphisms, and parametrization.
- [`MAGMA_GRPH_RES`](sig/MAGMA_GRPH_RES.md) (`H125`): Dual resolution graphs, intersection matrices,
  Puiseux branches, and Eisenbud-Neumann splice diagrams.
- [`MAGMA_ALG_SRF`](sig/MAGMA_ALG_SRF.md) (`H126`): Algebraic surfaces, Beck-Schicho formal
  desingularization, surface invariants, Kodaira-Enriques classification,
  Del Pezzo surfaces of degrees `1..9`, rational parametrization, and K3 models.
- [`MAGMA_RIE_SRF`](sig/MAGMA_RIE_SRF.md) (`H127`): Neurohr certified numerical Riemann surfaces over
  `ComplexBall`, monodromy, Tretkoff-Tretkoff homology, big and small period
  matrices, Abel-Jacobi maps, and endomorphism rings with Rosati involution.
- [`MAGMA_GRD_RNG`](sig/MAGMA_GRD_RNG.md) (`H128`): Brown-Kasprzyk polarised varieties, cyclic quotient
  singularity baskets, orbifold Hilbert series, and K3/Fano/Calabi-Yau families.
- [`MAGMA_TORIC`](sig/MAGMA_TORIC.md) (`H129`): Brown-Kasprzyk toric varieties, fans, Cox rings,
  Weil and Cartier divisors, Picard and class groups, Riemann-Roch bases,
  Mori/Nef cones, resolutions, and toric morphisms.
- [`MAGMA_SMP_CPX`](sig/MAGMA_SMP_CPX.md) (`H153`): Abstract simplicial complexes, topological
  operations, standard manifolds, sparse boundary matrices, exact integral and
  field homology/cohomology, and induced homology maps.
- [`MAGMA_PLANE`](sig/MAGMA_PLANE.md) (`H154`): Finite projective, affine, translation, Hughes, and
  Hall planes, arcs, ovals, unitals, Baer subplanes, and collineation groups.
- [`MAGMA_INC_GEOM`](sig/MAGMA_INC_GEOM.md) (`H155`): Buekenhout-Tits incidence and coset geometries,
  residues, truncations, diagrams, and automorphism/correlation groups.
- [`MAGMA_POLYHEDRA`](sig/MAGMA_POLYHEDRA.md) (`H156`): Cones, fans, polytopes, general polyhedra,
  Hilbert bases, Ehrhart polynomials and series, lattice points, polar duals,
  and reflexive polytope lookups via `MathTables.polytopeHook`.

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`MAGMA_ALG_SRF`](sig/MAGMA_ALG_SRF.md) | Typed Magma V2.30 algebraic surface facade (`H126`: `Srfc`), wrapping `ALG_SURFACE` desingularization, Kodaira-Enriques, Del Pezzo 1-9, and K3. |
| [`MAGMA_CRV`](sig/MAGMA_CRV.md) | Typed Magma V2.30 algebraic curve facade (`H124`: `Crv`), wrapping `ALG_CURVE` genera, places, divisors, Riemann-Roch, canonical maps, and more. |
| [`MAGMA_GRD_RNG`](sig/MAGMA_GRD_RNG.md) | Typed Magma V2.30 polarised varieties and graded rings facade (`H128`: `GRDB`), wrapping `POLARISED_VAR` baskets and orbifold Hilbert series. |
| [`MAGMA_GRPH_RES`](sig/MAGMA_GRPH_RES.md) | Typed Magma V2.30 resolution graph and splice diagram facade (`H125`: `GrphRes`, `GrphSpl`), wrapping `RES_GRAPH`. |
| [`MAGMA_INC_GEOM`](sig/MAGMA_INC_GEOM.md) | Typed Magma V2.30 Buekenhout-Tits incidence and coset geometry facade (`H155`: `IncGeom`, `CosetGeom`), wrapping `IncidenceGeom`. |
| [`MAGMA_PLANE`](sig/MAGMA_PLANE.md) | Typed Magma V2.30 finite projective and affine plane facade (`H154`: `PlaneProj`, `PlaneAff`), wrapping `FinitePlane`. |
| [`MAGMA_POLYHEDRA`](sig/MAGMA_POLYHEDRA.md) | Typed Magma V2.30 convex polytopes, cones, fans, and polyhedra facade (`H156`: `TorCon`, `TorFan`, `TorPol`), wrapping `Cone`, `Polytope`, and `Polyhedron`. |
| [`MAGMA_RIE_SRF`](sig/MAGMA_RIE_SRF.md) | Typed Magma V2.30 certified numerical Riemann surface facade (`H127`: `RieSrf`), wrapping `RIEMANN_SURF` periods, Abel-Jacobi, and endomorphisms. |
| [`MAGMA_SCHEME`](sig/MAGMA_SCHEME.md) | Typed Magma V2.30 schemes, scheme maps, and linear systems facade (`H122`), wrapping `SCHEME`, `SCHEME_MAP`, and `LINEAR_SYSTEM`. |
| [`MAGMA_SHEAF`](sig/MAGMA_SHEAF.md) | Typed Magma V2.30 coherent sheaf facade (`H123`: `ShfCoh`), wrapping `SHEAF` saturation, twists, sections, `SheafHom`, and cohomology. |
| [`MAGMA_SMP_CPX`](sig/MAGMA_SMP_CPX.md) | Typed Magma V2.30 simplicial complex and homology facade (`H153`: `SmpCpx`), wrapping `SimplicialCpx`. |
| [`MAGMA_TORIC`](sig/MAGMA_TORIC.md) | Typed Magma V2.30 toric geometry facade (`H129`: `TorVar`), wrapping `TORIC_VAR` fans, Cox rings, divisors, Mori/Nef cones, and resolutions. |

---

<sub>Generated by runedoc; do not edit.</sub>
