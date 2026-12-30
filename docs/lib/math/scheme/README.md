# Algebraic Geometry and Schemes

Pure Standard ML '97 algebraic geometry covering schemes, coherent sheaves,
algebraic curves, singularity resolution graphs, algebraic surfaces, certified
numerical Riemann surfaces, polarised varieties, and toric varieties (`H122`\-`H129`).

\#\# Modules

- [`SCHEME_BUDGET`](sig/SCHEME_BUDGET.md): Explicit resource ceilings across Groebner eliminations,
  iterated blowups, sheaf cohomology twists, point searches, certified
  quadrature, and toric fan subdivisions.
- [`SCHEME`](sig/SCHEME.md) (`H122`): Affine, projective, weighted projective, and
  product-projective ambient spaces and subschemes, dimension, degree,
  arithmetic genus, primary/irreducible decomposition, singular subschemes,
  set operations, blowups, finite-field/rational/algebraic-closure points.
- [`SCHEME_MAP`](sig/SCHEME_MAP.md) (`H122`): Regular morphisms and rational maps between schemes,
  evaluation, composition, base loci, graphs, images, pullbacks, and inverses.
- [`LINEAR_SYSTEM`](sig/LINEAR_SYSTEM.md) (`H122`): Linear systems of hypersurfaces, base loci,
  subsystems through points with multiplicities, and induced rational maps.
- [`SHEAF`](sig/SHEAF.md) (`H123`): Coherent sheaves represented by graded `P_MODULE.pmodule`
  handles, saturation, structure and canonical sheaves, Serre twists, global
  sections, Serre-Grothendieck sheaf cohomology `h^i(F(n))`, Euler
  characteristics, and `sheafHom`.
- [`ALG_CURVE`](sig/ALG_CURVE.md) (`H124`): Algebraic curves bridging [`SCHEME`](sig/SCHEME.md) and `AlgFunField`:
  geometric and arithmetic genus, singularities, places, divisors, Riemann-Roch
  spaces, canonical maps, hyperelliptic tests, Weierstrass points,
  automorphism groups, isomorphism testing, and rational parametrization.
- [`RES_GRAPH`](sig/RES_GRAPH.md) (`H125`): Embedded desingularization of plane curve singularities
  via iterated blowups and `NewtonPoly` Puiseux branches, dual resolution
  graphs, intersection matrices, and Eisenbud-Neumann splice diagrams.
- [`ALG_SURFACE`](sig/ALG_SURFACE.md) (`H126`): Algebraic surfaces, surface invariants `(p_g, q, K^2, chi)`, Beck-Schicho formal desingularization, adjoint linear systems,
  Kodaira-Enriques classification, contraction of `(-1)`\-curves, Del Pezzo
  surfaces of degrees `1..9`, rational surface parametrization, and K3 models.
- [`RIEMANN_SURF`](sig/RIEMANN_SURF.md) (`H127`): Neurohr's certified numerical Riemann surfaces over
  `ComplexBall` and `RealBall`, branch points and monodromy permutations,
  Tretkoff-Tretkoff canonical symplectic homology bases, certified big and
  small period matrices, Abel-Jacobi maps, and endomorphism rings with Rosati
  involution.
- [`POLARISED_VAR`](sig/POLARISED_VAR.md) (`H128`): Brown-Kasprzyk orbifold Riemann-Roch, baskets of
  cyclic quotient singularities, K3/Fano 3-fold/Calabi-Yau 3-fold Hilbert
  series, Hilbert numerators, and canonical graded ring families.
- [`TORIC_VAR`](sig/TORIC_VAR.md) (`H129`): Brown-Kasprzyk toric geometry over `Cone` and
  `Polytope`, dual lattices `(N, M)`, Cox rings, Weil and Cartier divisors,
  class and Picard groups, section-polytope Riemann-Roch bases, Mori and Nef
  cones, star-subdivision resolutions, and toric morphisms.

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`ALG_CURVE`](sig/ALG_CURVE.md) | Algebraic curves bridging [`SCHEME`](sig/SCHEME.md) and `AlgFunField`: genera, singularities, places, divisors, Riemann-Roch spaces, canonical maps, and parametrization. |
| [`ALG_SURFACE`](sig/ALG_SURFACE.md) | Algebraic surfaces: invariants `(p_g, q, K^2, chi)`, Beck-Schicho formal desingularization, Kodaira-Enriques classification, Del Pezzo 1-9, and K3. |
| [`LINEAR_SYSTEM`](sig/LINEAR_SYSTEM.md) | Linear systems of hypersurfaces on projective and affine ambient spaces: sections, base loci, subsystems with point multiplicities, and maps. |
| [`POLARISED_VAR`](sig/POLARISED_VAR.md) | Brown-Kasprzyk polarised varieties, orbifold Riemann-Roch, baskets of cyclic quotient singularities, and K3, Fano, and Calabi-Yau Hilbert series. |
| [`RES_GRAPH`](sig/RES_GRAPH.md) | Embedded desingularization of plane curve singularities, dual resolution graphs, intersection matrices, and Eisenbud-Neumann splice diagrams. |
| [`RIEMANN_SURF`](sig/RIEMANN_SURF.md) | Certified numerical Riemann surfaces over `ComplexBall` and `RealBall`: monodromy, Tretkoff-Tretkoff homology, period matrices, and Abel-Jacobi. |
| [`SCHEME`](sig/SCHEME.md) | Algebraic schemes over arbitrary exact fields: affine, projective, weighted projective, and product-projective ambients and subschemes. |
| [`SCHEME_BUDGET`](sig/SCHEME_BUDGET.md) | Explicit resource ceilings for algebraic geometry engines across schemes, sheaves, curves, surfaces, Riemann surfaces, and toric varieties. |
| [`SCHEME_MAP`](sig/SCHEME_MAP.md) | Polynomial morphisms and rational maps between algebraic schemes: evaluation, composition, base loci, graphs, images, pullbacks, and inverses. |
| [`SHEAF`](sig/SHEAF.md) | Coherent sheaves on projective schemes represented by graded polynomial modules, with saturation, twists, `sheafHom`, and Serre-Grothendieck cohomology. |
| [`TORIC_VAR`](sig/TORIC_VAR.md) | Brown-Kasprzyk toric varieties over `Cone` and `Polytope`: fans, dual lattices, Cox rings, Weil/Cartier divisors, Mori/Nef cones, and resolutions. |

---

<sub>Generated by runedoc; do not edit.</sub>
