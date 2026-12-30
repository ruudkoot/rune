# Coding Theory

<!-- Area: Mathematics -->

Pure Standard ML '97 coding theory, algebraic-geometric codes, quantum
error-correcting codes, and pseudo-random bit sequence generators implementing
Magma V2.30 Chapters `H165`-`H172`.

## Modules

- `CodeBudget` (`CODE_BUDGET`): Explicit resource ceilings capping codeword
  enumeration, Brouwer-Zimmermann minimum-weight search nodes, and iterative
  belief-propagation iterations safely inside a 16 MiB fixed-heap VM.
- `LinCode` (`LIN_CODE`, `H165`): Linear `[n, k]` codes over arbitrary
  `FiniteField.field` in Magma row-vector convention (`G * H^T = 0`), canonical
  standard form, duals, puncture/shorten/extend/Plotkin/direct-sum/hull
  constructions, algebraic families (Hamming, Simplex, binary and ternary
  Golay, cyclic, constacyclic, BCH, Reed-Solomon, GRS, Reed-Muller, Quadratic
  Residue, classical Goppa), Brouwer-Zimmermann minimum weight, exact weight
  enumerators with MacWilliams transform, coset leaders and covering radius,
  syndrome and Berlekamp-Massey/Forney algebraic decoding, nauty automorphism
  groups and monomial equivalence via `GraphIso.canonicalNauty`, classical
  bounds, and built-in BKLC bounds with a pure lookup hook.
- `AgCode` (`AG_CODE`, `H166`): Algebraic-geometric Goppa evaluation codes
  `C_L(D, G)` and differential residue codes `C_Omega(D, G)` over global
  function fields from `lib/math/funfield`, certifying exact Residue Theorem
  duality `C_L(D, G)^perp = C_Omega(D, G)`, built-in Hermitian, elliptic, and
  genus-0 rational (GRS) AG code families, designed minimum distance, and
  Skorobogatov-Vladut algebraic error-locator decoding up to
  `floor((d* - 1 - g) / 2)` errors.
- `LdpcCode` (`LDPC_CODE`, `H167`): Sparse binary parity-check codes backed
  directly by `SparseExactCore.csr`, Gallager, Margulis, and quasi-cyclic
  constructions, Tanner graphs via `lib/graph`, exact girth and degree
  distributions, and bounded LLR sum-product and normalized min-sum belief
  propagation decoding.
- `RingCode` (`RING_CODE`, `H168`): Linear codes over `Zn` (`Z/mZ`) and
  `GaloisRing` (`GR(p^k, r)`), canonical row-Howell normal form, exact
  cardinality, dual codes, Hamming/Lee/Euclidean weight distributions,
  complete weight enumerators, and MacWilliams transforms.
- `Z4Code` (`Z4_CODE`, `H169`): Linear codes over `Z/4Z` with type `(k1, k2)`
  standard form, duals, exact Gray map isometry `Z_4^n -> F_2^(2n)`,
  octacode (Nordstrom-Robinson), Kerdock, Preparata, `Z_4`-Reed-Muller, and
  `Z_4`-Hadamard constructions, Lee/Euclidean/symmetrized weight enumerators,
  and nauty permutation and monomial automorphism groups.
- `AddCode` (`ADD_CODE`, `H170`): `K`-additive codes over finite extension
  fields `F_{q^r}` with trace-Euclidean, trace-Hermitian, and symplectic inner
  products, duals, self-orthogonality, weight enumerators, minimum weight, and
  automorphism groups.
- `QuantumCode` (`QUANTUM_CODE`, `H171`): Calderbank-Rains-Shor-Sloane
  stabilizer codes `[[n, k, d]]_q` in symplectic `(H_x | H_z)` and additive
  `F_{q^2}` views, CSS construction, 5-qubit, Steane, Shor, quantum Golay,
  toric, surface, and quasi-cyclic quantum codes, symplectic weight enumerators
  `(A, B)` verified by the quantum MacWilliams identity, exact quantum minimum
  distance, and BKQC bounds.
- `Lfsr` (`LFSR`, `H172`): Linear feedback shift registers over arbitrary
  `FiniteField.field`, exact algebraic period via connection polynomial order,
  Berlekamp-Massey linear complexity, shrinking and alternating-step
  generators, decimation, periodic auto/cross-correlation, and SHA-1 digest
  bridging directly to `Sha1` in `lib/digest`.
