# Pillar 3 Roadmap: Lie Theory & Reductive Groups (`lib/math/lie` & `lib/compat/magma/lie`)

Sub-roadmap of [../magma.md](../magma.md) (`P3`). Implements all **12** Lie
theory and reductive algebraic group chapters of Magma V2.30 (**Part XIII**:
`H104`-`H114`, plus V2.29's new **Ch. 76** *Reductive Groups* `H76` from
Part IX, which sits naturally above root data, Coxeter/Weyl groups, and groups
of Lie type).

Depends on: **Pillar 1** (`lib/math/group`) and **Pillar 2** (`lib/math/ncalg`,
`lib/math/rep`).

---

## Magma V2.30 Chapter Coverage Ledger (`12` Chapters)

| Ch | Magma Handbook Chapter | Layer 1 Modules (`lib/math/lie`) | `lib/compat/magma/lie` | Primary Oracles |
|---|---|---|---|---|
| `H76` | Reductive Groups *(V2.29)* | `ReductiveGroup` | `MagmaGrpRed` | Magma V2.30 golden + self-check |
| `H104` | Introduction to Lie Theory | `Lie` (unified architecture & conversions) | `MagmaLie` | GAP 4.12.1 |
| `H105` | Coxeter Systems | `Cartan` | `MagmaCartan` | GAP 4.12.1, SymPy |
| `H106` | Root Systems | `RootSys` | `MagmaRootSys` | GAP 4.12.1, Magma golden |
| `H107` | Root Data | `RootDatum` | `MagmaRootDtm` | GAP, Magma golden |
| `H108` | Coxeter Groups | `CoxeterGroup` | `MagmaGrpCox` | GAP (`CHEVIE`), Magma golden |
| `H109` | Reflection Groups | `ReflectionGroup` | `MagmaGrpRfl` | GAP (`CHEVIE`), Magma golden |
| `H110` | Lie Algebras | `LieAlg`, `LieStruct`, `Uea` | `MagmaAlgLie` | GAP 4.12.1 (`SLA`), Magma golden |
| `H111` | Kac-Moody Lie Algebras | `KacMoody` | `MagmaAlgLieKM` | Magma golden + Peterson self-check |
| `H112` | Quantum Groups | `QuantumGrp` | `MagmaAlgQEA` | GAP (`QuaGroup`), Magma golden |
| `H113` | Groups of Lie Type | `GroupOfLieType` | `MagmaGrpLie` | GAP, Magma golden |
| `H114` | Representations of Lie Groups and Algebras | `LieReps` | `MagmaLieReps` | GAP, SymPy, Magma golden |

---

## Acyclic `library.build` Blueprint

```text
lib/math/lie/library.build:
  requires collections random rational math/algebra math/nt math/poly math/linalg sparse/exact math/group math/ncalg math/rep end
  (* ZERO lib/math/nf, ZERO lib/io, ZERO compat/* *)

lib/compat/magma/lie/library.build:
  requires collections random rational math/algebra math/linalg math/group math/ncalg math/lie end
```

---

## Algorithmic Specifications by Subsystem

### 1. Coxeter Systems, Root Systems & Root Data (`H105`-`H107`)
- **Cartan & Coxeter Systems (`Cartan`, `H105`):** Parsing and canonicalizing
  Cartan names (`A_n`, `B_n`, `C_n`, `D_n`, `E_6..E_8`, `F_4`, `G_2`,
  non-crystallographic `H_3, H_4, I_2(m)`, affine `A_n~..G_2~`, direct sums),
  Cartan matrices, Coxeter matrices, Coxeter graphs, Dynkin diagrams,
  fundamental/highest roots, Coxeter numbers, exponents, `isCrystallographic`,
  `isFinite`, `isAffine`, `isIrreducible`.
- **Root Systems (`RootSys`, `H106`):** Exact root/coroot generation over
  $\mathbb{Q}$ and real cyclotomic subfields (for $H_3, H_4, I_2(m)$), simple
  roots, positive/negative roots, root heights, extraspecial signs, simple
  reflections, root/weight/coroot/coweight lattices, Weyl orbits, dominance
  reduction.
- **Root Data (`RootDatum`, `H107`):** Split, twisted (diagram automorphisms
  $^2 A_n, {}^2 D_n, {}^3 D_4, {}^2 E_6, {}^2 B_2, {}^2 G_2, {}^2 F_4$), extended,
  and non-reduced ($BC_n$) root data, `isogenyType` (`Adjoint`, `SC`, custom
  sublattice of $X^*/X_*$), dual root datum, `fundamentalGroup`, and root datum
  isomorphisms/morphisms via `MathMap`.

### 2. Coxeter Groups & Reflection Groups (`H108`, `H109`)
- **Coxeter Groups (`CoxeterGroup`, `H108`):** Three interoperable immutable
  realizations (`FpCoxeter`, `PermCoxeter` on roots, `MatCoxeter` Tits
  reflection representation), reduced word normal form (Tits word problem /
  exchange condition), length function $\ell(w)$, left/right descent sets,
  **Bruhat order** (`bruhatLessOrEqual`, `bruhatDescendants`), parabolic
  subgroups & minimal coset representatives, longest element $w_0$,
  **Kazhdan-Lusztig polynomials** $P_{x,y}(q)$ and $R$-polynomials,
  Poincar\'e polynomial, and link to Artin/Braid groups (`BraidGroup`).
- **Reflection Groups (`ReflectionGroup`, `H109`):** Real finite reflection
  groups, **Shephard-Todd complex reflection groups** $G(m, p, n)$ and all 34
  exceptional groups $G_4 \dots G_{37}$ over cyclotomic fields / `AlgClosure`,
  pseudo-reflections, fundamental degrees & codegrees, reflection subgroups,
  and Steinberg invariant degrees.

### 3. Lie Algebras, Kac-Moody & Quantum Groups (`H110`-`H112`)
- **Lie Algebras (`LieAlg`, `LieStruct`, `Uea`, `H110`):**
  - Constructors: structure-constant Lie algebras over any `FieldCtx`, matrix
    Lie algebras $[A, B] = AB - BA$, Chevalley/split simple & reductive Lie
    algebras from `RootDatum`, Cartan-type modular Lie algebras ($W, S, H, K$),
    and finitely presented Lie algebras (Hall/Shirshov basis up to degree
    bound -> `Decided | Undetermined`).
  - Structure theory (de Graaf): `isLieAlgebra` (Jacobi check), derived/lower/
    upper central series, `solvableRadical`, `nilradical`, `killingForm`,
    `isSemisimple`, `isReductive`, `isSolvable`, `isNilpotent`,
    `cartanSubalgebra` (regular elements in char 0 & char $p$),
    `rootSpaceDecomposition`, `chevalleyBasis`, `leviDecomposition`,
    `semisimpleType` / `reductiveType`, **Dynkin-Kostant / Bala-Carter
    nilpotent orbits** (`nilpotentOrbits`), and **Universal Enveloping
    Algebras** (`Uea`: PBW basis multiplication via Chevalley commutation).
- **Kac-Moody Lie Algebras (`KacMoody`, `H111`):** Generalized Cartan matrices
  (finite, affine, indefinite), real vs imaginary roots, root multiplicities
  via **Peterson's / Berman-Moody recursive formula**, affine Lie algebras
  $\widehat{\mathfrak{g}}$ (central extension + derivation), Weyl-Kac
  character truncation.
- **Quantum Groups (`QuantumGrp`, `H112`):** de Graaf's algorithms for
  quantized universal enveloping algebras $U_q(\mathfrak{g})$ over $\mathbb{Q}(q)$,
  Lusztig PBW bases, **Lusztig canonical bases** (`canonicalElements`,
  bar-involution), Lusztig braid group automorphisms $T_i$, crystal bases, and
  quantum $R$-matrices on finite-dimensional representations.

### 4. Groups of Lie Type, Reductive Groups & Lie Representations (`H76`, `H113`, `H114`)
- **Groups of Lie Type (`GroupOfLieType`, `H113`):** Chevalley and twisted
  Steinberg/Suzuki/Ree groups $G(K)$ over any `FieldCtx` (using Steinberg
  generators $x_\alpha(t), h_\chi(u), n_w$ and **Chevalley commutator
  relations**), **Bruhat canonical normal form** (`bruhatForm`), `order` over
  $\mathbb{F}_q$, `standardRepresentation`, `adjointRepresentation`,
  `highestWeightRepresentation`, algebraic homomorphisms, and Frobenius maps.
- **Reductive Groups (`ReductiveGroup`, `H76` -- V2.29):** Linear algebraic
  reductive groups over fields (symplectic, orthogonal, unitary, inner & outer
  forms), connected component of the identity, root datum & Cartan name,
  splitting field, maximal tori, and inner-form classification via Galois
  cohomology / quaternion algebras.
- **Representations of Lie Groups and Algebras (`LieReps`, `H114`):**
  Highest-weight modules $V(\lambda)$ over simple/reductive Lie algebras
  (explicit matrix construction via UEA / Verma quotients), **Weyl dimension
  formula**, **Freudenthal weight multiplicity algorithm**, `dominantWeights`,
  `lieRepresentationDecomposition` (Klimyk / Brauer-Klimyk **tensor product**
  decomposition), symmetric/exterior powers & **plethysm**, **branching rules**
  to regular & maximal subalgebras, **Littelmann / Kashiwara crystal graphs**
  (`crystalGraph`, Kashiwara operators $\tilde{e}_i, \tilde{f}_i$).

---

## Vertical-Slice Verification Matrix & 16 MiB Bomb Bounds

- **Primary Local Offline Oracles:**
  - **GAP 4.12.1** (+ `SLA`, `QuaGroup`, `CHEVIE` where installed): Cartan/
    root systems, Chevalley Lie algebras, Levi/Killing/Cartan subalgebras,
    highest-weight dimensions & weight multiplicities, Weyl groups.
  - **SymPy**: Dynkin/Cartan matrices, Lie algebra dimensions.
- **Magma V2.30 Golden Fixtures (`tests/external/magma/golden/lie.json`):**
  Kazhdan-Lusztig polynomials, Shephard-Todd complex reflection groups,
  nilpotent orbits, Lusztig canonical basis elements, twisted Steinberg/Ree
  Bruhat normal forms, branching/plethysm decompositions, V2.29
  `ReductiveGroup` splitting fields and Cartan names.
- **Self-Verifiers:** Jacobi identity $[x,[y,z]] + [y,[z,x]] + [z,[x,y]] = 0$;
  Cartan inner-product integrality $2\langle \alpha,\beta\rangle/\langle \beta,\beta\rangle \in \mathbb{Z}$;
  Chevalley commutator identities in $G(K)$; Weyl character formula matching
  explicit weight-space dimensions; Bruhat uniqueness; crystal operator
  $\tilde{f}_i \tilde{e}_i = \mathrm{id}$.
- **16 MiB Bomb Bounds:** High-weight Freudenthal requests, deep FP-Lie
  algebra Hall-basis bounds, and high-rank quantum canonical basis queries
  halt cleanly under budget inside 16 MiB fixed heap.

---

## Milestone DAG (`P3.M0`-`P3.M7`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P3.M0** | Draft and verify verbatim `lib/math/lie/*_sig.sml` and `lib/compat/magma/lie/*_sig.sml` with `rune --typecheck-only` & `runedoc --lint` | `P2.M7` |
| **P3.M1** | `Cartan` (`H105`), `RootSys` (`H106`), `RootDatum` (`H107`) | `P3.M0` |
| **P3.M2** | `CoxeterGroup` (`H108`: Bruhat, Kazhdan-Lusztig), `ReflectionGroup` (`H109`: real + Shephard-Todd) | `P3.M1` |
| **P3.M3** | `LieAlg`, `LieStruct`, `Uea` (`H110`: structure, Killing, Cartan, Levi, Chevalley, nilpotent orbits, PBW UEA) | `P3.M1`, `P3.M2` |
| **P3.M4** | `KacMoody` (`H111`), `QuantumGrp` (`H112`: $U_q(\mathfrak{g})$, Lusztig canonical bases, braid actions, $R$-matrices) | `P3.M3` |
| **P3.M5** | `GroupOfLieType` (`H113`: Chevalley/twisted, Bruhat form), `ReductiveGroup` (`H76`), `LieReps` (`H114`: Freudenthal, tensor, branching, plethysm, crystals) | `P3.M2`, `P3.M3` |
| **P3.M6** | Typed `lib/compat/magma/lie` facade (`MagmaCartan`, `MagmaRootSys`, `MagmaRootDtm`, `MagmaGrpCox`, `MagmaGrpRfl`, `MagmaAlgLie`, `MagmaAlgLieKM`, `MagmaAlgQEA`, `MagmaGrpLie`, `MagmaGrpRed`, `MagmaLieReps`) | `P3.M4`, `P3.M5` |
| **P3.M7** | Pillar 3 vertical-slice verification gate: GAP + SymPy + Magma V2.30 golden `magmaconf`, `props.sml`, 16 MiB bombs, `runedoc`, `make check-docs` | `P3.M6` |
