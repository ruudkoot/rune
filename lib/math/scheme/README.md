# Algebraic Geometry and Schemes

<!-- Area: Mathematics -->

Pure Standard ML '97 algebraic geometry covering schemes, coherent sheaves,
algebraic curves, singularity resolution graphs, algebraic surfaces, certified
numerical Riemann surfaces, polarised varieties, and toric varieties (`H122`-`H129`).

## Modules

- `SCHEME_BUDGET`: Explicit resource ceilings across Groebner eliminations,
  iterated blowups, sheaf cohomology twists, point searches, certified
  quadrature, and toric fan subdivisions.
- `SCHEME` (`H122`): Affine, projective, weighted projective, and
  product-projective ambient spaces and subschemes, dimension, degree,
  arithmetic genus, primary/irreducible decomposition, singular subschemes,
  set operations, blowups, finite-field/rational/algebraic-closure points.
- `SCHEME_MAP` (`H122`): Regular morphisms and rational maps between schemes,
  evaluation, composition, base loci, graphs, images, pullbacks, and inverses.
- `LINEAR_SYSTEM` (`H122`): Linear systems of hypersurfaces, base loci,
  subsystems through points with multiplicities, and induced rational maps.
- `SHEAF` (`H123`): Coherent sheaves represented by graded `P_MODULE.pmodule`
  handles, saturation, structure and canonical sheaves, Serre twists, global
  sections, Serre-Grothendieck sheaf cohomology `h^i(F(n))`, Euler
  characteristics, and `sheafHom`.
- `ALG_CURVE` (`H124`): Algebraic curves bridging `SCHEME` and `AlgFunField`:
  geometric and arithmetic genus, singularities, places, divisors, Riemann-Roch
  spaces, canonical maps, hyperelliptic tests, Weierstrass points,
  automorphism groups, isomorphism testing, and rational parametrization.
- `RES_GRAPH` (`H125`): Embedded desingularization of plane curve singularities
  via iterated blowups and `NewtonPoly` Puiseux branches, dual resolution
  graphs, intersection matrices, and Eisenbud-Neumann splice diagrams.
- `ALG_SURFACE` (`H126`): Algebraic surfaces, surface invariants `(p_g, q,
  K^2, chi)`, Beck-Schicho formal desingularization, adjoint linear systems,
  Kodaira-Enriques classification, contraction of `(-1)`-curves, Del Pezzo
  surfaces of degrees `1..9`, rational surface parametrization, and K3 models.
- `RIEMANN_SURF` (`H127`): Neurohr's certified numerical Riemann surfaces over
  `ComplexBall` and `RealBall`, branch points and monodromy permutations,
  Tretkoff-Tretkoff canonical symplectic homology bases, certified big and
  small period matrices, Abel-Jacobi maps, and endomorphism rings with Rosati
  involution.
- `POLARISED_VAR` (`H128`): Brown-Kasprzyk orbifold Riemann-Roch, baskets of
  cyclic quotient singularities, K3/Fano 3-fold/Calabi-Yau 3-fold Hilbert
  series, Hilbert numerators, and canonical graded ring families.
- `TORIC_VAR` (`H129`): Brown-Kasprzyk toric geometry over `Cone` and
  `Polytope`, dual lattices `(N, M)`, Cox rings, Weil and Cartier divisors,
  class and Picard groups, section-polytope Riemann-Roch bases, Mori and Nef
  cones, star-subdivision resolutions, and toric morphisms.
