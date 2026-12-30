# Coding Theory

Pure Standard ML '97 coding theory, algebraic-geometric codes, quantum
error-correcting codes, and pseudo-random bit sequence generators implementing
Magma V2.30 Chapters `H165`\-`H172`.

\#\# Modules

- [`CodeBudget`](str/CodeBudget.md) ([`CODE_BUDGET`](sig/CODE_BUDGET.md)): Explicit resource ceilings capping codeword
  enumeration, Brouwer-Zimmermann minimum-weight search nodes, and iterative
  belief-propagation iterations safely inside a 16 MiB fixed-heap VM.
- [`LinCode`](str/LinCode.md) ([`LIN_CODE`](sig/LIN_CODE.md), `H165`): Linear `[n, k]` codes over arbitrary
  `FiniteField.field` in Magma row-vector convention (`G * H^T = 0`), canonical
  standard form, duals, puncture/shorten/extend/Plotkin/direct-sum/hull
  constructions, algebraic families (Hamming, Simplex, binary and ternary
  Golay, cyclic, constacyclic, BCH, Reed-Solomon, GRS, Reed-Muller, Quadratic
  Residue, classical Goppa), Brouwer-Zimmermann minimum weight, exact weight
  enumerators with MacWilliams transform, coset leaders and covering radius,
  syndrome and Berlekamp-Massey/Forney algebraic decoding, nauty automorphism
  groups and monomial equivalence via `GraphIso.canonicalNauty`, classical
  bounds, and built-in BKLC bounds with a pure lookup hook.
- [`AgCode`](str/AgCode.md) ([`AG_CODE`](sig/AG_CODE.md), `H166`): Algebraic-geometric Goppa evaluation codes
  `C_L(D, G)` and differential residue codes `C_Omega(D, G)` over global
  function fields from `lib/math/funfield`, certifying exact Residue Theorem
  duality `C_L(D, G)^perp = C_Omega(D, G)`, built-in Hermitian, elliptic, and
  genus-0 rational (GRS) AG code families, designed minimum distance, and
  Skorobogatov-Vladut algebraic error-locator decoding up to
  `floor((d* - 1 - g) / 2)` errors.
- [`LdpcCode`](str/LdpcCode.md) ([`LDPC_CODE`](sig/LDPC_CODE.md), `H167`): Sparse binary parity-check codes backed
  directly by `SparseExactCore.csr`, Gallager, Margulis, and quasi-cyclic
  constructions, Tanner graphs via `lib/graph`, exact girth and degree
  distributions, and bounded LLR sum-product and normalized min-sum belief
  propagation decoding.
- [`RingCode`](str/RingCode.md) ([`RING_CODE`](sig/RING_CODE.md), `H168`): Linear codes over `Zn` (`Z/mZ`) and
  `GaloisRing` (`GR(p^k, r)`), canonical row-Howell normal form, exact
  cardinality, dual codes, Hamming/Lee/Euclidean weight distributions,
  complete weight enumerators, and MacWilliams transforms.
- [`Z4Code`](str/Z4Code.md) ([`Z4_CODE`](sig/Z4_CODE.md), `H169`): Linear codes over `Z/4Z` with type `(k1, k2)`
  standard form, duals, exact Gray map isometry `Z_4^n -> F_2^(2n)`,
  octacode (Nordstrom-Robinson), Kerdock, Preparata, `Z_4`\-Reed-Muller, and
  `Z_4`\-Hadamard constructions, Lee/Euclidean/symmetrized weight enumerators,
  and nauty permutation and monomial automorphism groups.
- [`AddCode`](str/AddCode.md) ([`ADD_CODE`](sig/ADD_CODE.md), `H170`): `K`\-additive codes over finite extension
  fields `F_{q^r}` with trace-Euclidean, trace-Hermitian, and symplectic inner
  products, duals, self-orthogonality, weight enumerators, minimum weight, and
  automorphism groups.
- [`QuantumCode`](str/QuantumCode.md) ([`QUANTUM_CODE`](sig/QUANTUM_CODE.md), `H171`): Calderbank-Rains-Shor-Sloane
  stabilizer codes `[[n, k, d]]_q` in symplectic `(H_x | H_z)` and additive
  `F_{q^2}` views, CSS construction, 5-qubit, Steane, Shor, quantum Golay,
  toric, surface, and quasi-cyclic quantum codes, symplectic weight enumerators
  `(A, B)` verified by the quantum MacWilliams identity, exact quantum minimum
  distance, and BKQC bounds.
- [`Lfsr`](str/Lfsr.md) ([`LFSR`](sig/LFSR.md), `H172`): Linear feedback shift registers over arbitrary
  `FiniteField.field`, exact algebraic period via connection polynomial order,
  Berlekamp-Massey linear complexity, shrinking and alternating-step
  generators, decimation, periodic auto/cross-correlation, and SHA-1 digest
  bridging directly to `Sha1` in `lib/digest`.

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`ADD_CODE`](sig/ADD_CODE.md) | `K`\-additive codes over finite extension fields `F_{q^r}` (`K = F_q`), with trace-Euclidean, trace-Hermitian, and symplectic inner products, duals, self-orthogonality, exact weight enumerators, minimum Hamming weights, and nauty permutation automorphism groups (Magma V2.30 Chapter `H170`). |
| [`AG_CODE`](sig/AG_CODE.md) | Algebraic-geometric Goppa codes `C_L(D, G)` and differential residue codes `C_Omega(D, G)` over global algebraic function fields `F / F_q`, following Magma V2.30 Chapter `H166`. |
| [`CODE_BUDGET`](sig/CODE_BUDGET.md) | Resource budgets for coding-theory algorithms paired with `MathBudget.t`. |
| [`LDPC_CODE`](sig/LDPC_CODE.md) | Low-Density Parity-Check (LDPC) binary codes stored directly in `SparseExactCore.csr`, with Gallager, Margulis, and quasi-cyclic constructions, Tanner graphs via `lib/graph`, exact girth and degree distributions, and iterative LLR sum-product and normalized min-sum belief-propagation decoding (Magma V2.30 Chapter `H167`). |
| [`LFSR`](sig/LFSR.md) | Linear feedback shift registers (LFSRs), exact algebraic periods, Berlekamp-Massey linear complexity, shrinking and alternating-step stream generators, decimation, periodic correlations, and SHA-1 digests bridging directly to `Sha1` in `lib/digest` (Magma V2.30 Chapter `H172`). |
| [`LIN_CODE`](sig/LIN_CODE.md) | Linear `[n, k]` error-correcting codes over arbitrary finite fields `FiniteField.field` following Magma V2.30 Chapter `H165` row-vector conventions (`G * H^T = 0`). |
| [`QUANTUM_CODE`](sig/QUANTUM_CODE.md) | Quantum stabilizer error-correcting codes `[[n, k, d]]_q` via the Calderbank-Rains-Shor-Sloane (CRSS) symplectic framework `(H_x \| H_z)` and additive `F_{q^2}` Hermitian view, CSS constructions, famous built-in stabilizer codes, symplectic weight enumerators `(A(z), B(z))` with the quantum MacWilliams identity, exact quantum minimum distance, and BKQC bounds (Magma V2.30 Chapter `H171`). |
| [`RING_CODE`](sig/RING_CODE.md) | Linear codes over finite integer residue rings `Zn` (`Z/mZ`) and finite Galois rings `GaloisRing` (`GR(p^k, r)`), with canonical row-Howell normal forms, exact cardinalities, dual codes, Hamming/Lee/Euclidean weight distributions, complete weight enumerators, and MacWilliams identities (Magma V2.30 Chapter `H168`). |
| [`Z4_CODE`](sig/Z4_CODE.md) | Linear codes over `Z_4 = Z/4Z`: type `(k1, k2)` standard form, dual codes, exact Gray map isometry `Z_4^n -> F_2^(2n)`, Lee/Euclidean/symmetrized weight enumerators, Octacode (Nordstrom-Robinson), Kerdock, Preparata, `Z_4`\-Reed-Muller, and `Z_4`\-Hadamard constructions, and nauty automorphism groups (Magma V2.30 Chapter `H169`). |

---

<sub>Generated by runedoc; do not edit.</sub>
