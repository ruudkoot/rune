(* Magma V2.30 typed compatibility facades for Linear Codes over Finite Fields
   (`H165`), Algebraic-Geometric Codes (`H166`), LDPC Codes (`H167`), Linear
   Codes over Finite Rings (`H168`), Linear Codes over `Z_4` (`H169`), Additive
   Codes (`H170`), Quantum Codes (`H171`), Pseudo-Random Bit Sequences
   (`H172`), and Linear Programming (`H173`).

   Wraps `CodeBudget`, `LinCode`, `AgCode`, `LdpcCode`, `RingCode`, `Z4Code`,
   `AddCode`, `QuantumCode`, `Lfsr`, `PolytopeBudget`, and `LpBridge` with
   exact Magma V2.30 intrinsic names.

   Area: Mathematics

   Equivalents: Magma V2.30 `H165` (`Linear Codes over Finite Fields`), `H166`
   (`Algebraic-Geometric Codes`), `H167` (`Low Density Parity Check Codes`),
   `H168` (`Linear Codes over Finite Rings`), `H169` (`Linear Codes over Z_4`),
   `H170` (`Additive Codes`), `H171` (`Quantum Codes`), `H172` (`Pseudo-Random
   Bit Sequences`), `H173` (`Linear Programming`). *)

(* Magma V2.30 Linear Codes over Finite Fields compatibility facade (`H165`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H165` (`LinearCode`, `StandardForm`, `Dual`,
   `PunctureCode`, `ShortenCode`, `ExtendCode`, `PlotkinSum`, `DirectSum`,
   `Hull`, `HammingCode`, `SimplexCode`, `GolayCode`, `CyclicCode`,
   `ConstaCyclicCode`, `BCHCode`, `ReedSolomonCode`, `GRSCode`,
   `ReedMullerCode`, `QRCode`, `GoppaCode`, `MinimumWeight`,
   `WeightDistribution`, `WeightEnumerator`, `MacWilliamsTransform`,
   `CosetLeaders`, `CoveringRadius`, `Decode`, `AutomorphismGroup`,
   `PermutationGroup`, `IsEquivalent`, `BKLC`). *)
signature MAGMA_CODE_FLD =
sig
  (* Linear code handle (`LinCode.t`, refined via `where type`). *)
  type code

  (* Codeword vector over `FiniteField.elt` (`LinCode.codeword`). *)
  type codeword = LinCode.codeword

  (* Polynomial over `FiniteField.elt` (`LinCode.poly`). *)
  type poly = LinCode.poly

  (* Weight distribution (`LinCode.weight_dist`). *)
  type weight_dist = LinCode.weight_dist

  (* Minimum weight result (`LinCode.min_weight_result`). *)
  type min_weight_result = LinCode.min_weight_result

  (* Partial Brouwer-Zimmermann bounds (`LinCode.min_weight_partial`). *)
  type min_weight_partial = LinCode.min_weight_partial

  (* Automorphism group summary (`LinCode.aut_group`). *)
  type aut_group = LinCode.aut_group

  (* Systematic standard-form descriptor (`LinCode.standard_form`). *)
  type standard_form = LinCode.standard_form

  (* BKLC minimum-distance interval (`LinCode.bklc_entry`). *)
  type bklc_entry = LinCode.bklc_entry

  (* External BKLC lookup hook (`LinCode.bklc_hook`). *)
  type bklc_hook = LinCode.bklc_hook

  (* Coding-theory resource budget (`CodeBudget.t`). *)
  type budget = CodeBudget.t

  (* Default coding-theory budget (`CodeBudget.default`). *)
  val DefaultBudget : budget

  (* Tight 16 MiB fixed-heap budget (`CodeBudget.strict16MiB`). *)
  val Strict16MiBBudget : budget

  (* `LinearCode (f, g)` builds the linear code over `f` spanned by rows of `g`. *)
  val LinearCode : FiniteField.field * FiniteField.elt MatCtx.mat -> code

  (* `LinearCodeFromParityCheck (f, h)` builds `{c : c * h^T = 0}` over `f`. *)
  val LinearCodeFromParityCheck : FiniteField.field * FiniteField.elt MatCtx.mat -> code

  (* `ZeroCode (f, n)` constructs the `[n, 0]` zero code over `f`. *)
  val ZeroCode : FiniteField.field * int -> code

  (* `UniverseCode (f, n)` constructs the `[n, n, 1]` ambient code over `f`. *)
  val UniverseCode : FiniteField.field * int -> code

  (* `RepetitionCode (f, n)` constructs the `[n, 1, n]` repetition code over `f`. *)
  val RepetitionCode : FiniteField.field * int -> code

  (* `ZeroSumCode (f, n)` constructs the `[n, n - 1, 2]` zero-sum code over `f`. *)
  val ZeroSumCode : FiniteField.field * int -> code

  (* `BaseField c` returns the underlying `FiniteField.field` of `c`. *)
  val BaseField : code -> FiniteField.field

  (* `Length c` returns the block length `n` of `c`. *)
  val Length : code -> int

  (* `Dimension c` returns the dimension `k` of `c`. *)
  val Dimension : code -> int

  (* `Redundancy c` returns `n - k`. *)
  val Redundancy : code -> int

  (* `Cardinality c` returns `q^k`. *)
  val Cardinality : code -> IntInf.int

  (* `InformationRate c` returns `k / n`. *)
  val InformationRate : code -> Rational.t

  (* `GeneratorMatrix c` returns the canonical RREF generator matrix of `c`. *)
  val GeneratorMatrix : code -> FiniteField.elt MatCtx.mat

  (* `ParityCheckMatrix c` returns the canonical RREF parity-check matrix of `c`. *)
  val ParityCheckMatrix : code -> FiniteField.elt MatCtx.mat

  (* `Pivots c` returns pivot column indices of `GeneratorMatrix c`. *)
  val Pivots : code -> int vector

  (* `StandardForm c` returns systematic `[I_k | A]` standard form of `c`. *)
  val StandardForm : code -> standard_form

  (* `Equal (c1, c2)` tests equality of linear codes `c1` and `c2`. *)
  val Equal : code * code -> bool

  (* `IsSubcode (sub, sup)` returns `true` iff `sub <= sup`. *)
  val IsSubcode : code * code -> bool

  (* `Member (c, v)` tests whether `v` is a codeword of `c`. *)
  val Member : code * codeword -> bool

  (* `Encode (c, msg)` encodes information vector `msg` into a codeword of `c`. *)
  val Encode : code * codeword -> codeword

  (* `Syndrome (c, v)` computes the syndrome `v * H^T`. *)
  val Syndrome : code * codeword -> codeword

  (* `Weight v` returns the Hamming weight of `v`. *)
  val Weight : codeword -> int

  (* `Distance (u, v)` returns the Hamming distance between `u` and `v`. *)
  val Distance : codeword * codeword -> int

  (* `ApplyPermutation (p, v)` applies 1-based right-action permutation `p` to `v`. *)
  val ApplyPermutation : Perm.t * codeword -> codeword

  (* `PermuteCode (p, c)` permutes the coordinates of `c` by `p`. *)
  val PermuteCode : Perm.t * code -> code

  (* `Dual c` returns the orthogonal dual code `C^perp`. *)
  val Dual : code -> code

  (* `IsSelfOrthogonal c` returns `true` iff `C <= C^perp`. *)
  val IsSelfOrthogonal : code -> bool

  (* `IsSelfDual c` returns `true` iff `C = C^perp`. *)
  val IsSelfDual : code -> bool

  (* `PunctureCode (c, coords)` punctures `c` at 0-based positions `coords`. *)
  val PunctureCode : code * int list -> code

  (* `ShortenCode (c, coords)` shortens `c` at 0-based positions `coords`. *)
  val ShortenCode : code * int list -> code

  (* `ExtendCode c` extends `c` with an overall parity-check coordinate. *)
  val ExtendCode : code -> code

  (* `PlotkinSum (c1, c2)` forms the Plotkin `(u | u + v)` code. *)
  val PlotkinSum : code * code -> code

  (* `DirectSum (c1, c2)` forms the direct sum `[n1 + n2, k1 + k2]`. *)
  val DirectSum : code * code -> code

  (* `Sum (c1, c2)` computes `c1 + c2`. *)
  val Sum : code * code -> code

  (* `Meet (c1, c2)` computes `c1 cap c2`. *)
  val Meet : code * code -> code

  (* `Hull c` returns `C cap C^perp`. *)
  val Hull : code -> code

  (* `Subcode (c, gens)` builds the subcode of `c` spanned by `gens`. *)
  val Subcode : code * codeword list -> code

  (* `HammingCode (f, r)` constructs the Hamming code of redundancy `r` over `f`. *)
  val HammingCode : FiniteField.field * int -> code

  (* `SimplexCode (f, r)` constructs the simplex code dual to `HammingCode (f, r)`. *)
  val SimplexCode : FiniteField.field * int -> code

  (* `GolayCodeBinary23 ()` constructs the `[23, 12, 7]` binary Golay code `G_23`. *)
  val GolayCodeBinary23 : unit -> code

  (* `GolayCodeBinary24 ()` constructs the `[24, 12, 8]` extended binary Golay code `G_24`. *)
  val GolayCodeBinary24 : unit -> code

  (* `GolayCodeTernary11 ()` constructs the `[11, 6, 5]` ternary Golay code `G_11`. *)
  val GolayCodeTernary11 : unit -> code

  (* `GolayCodeTernary12 ()` constructs the `[12, 6, 6]` extended ternary Golay code `G_12`. *)
  val GolayCodeTernary12 : unit -> code

  (* `CyclicCode (f, n, genPoly)` constructs the cyclic code of length `n` generated by `genPoly`. *)
  val CyclicCode : FiniteField.field * int * poly -> code

  (* `ConstaCyclicCode (f, n, lambda, genPoly)` constructs the `lambda`-constacyclic code. *)
  val ConstaCyclicCode : FiniteField.field * int * FiniteField.elt * poly -> code

  (* `BCHCode spec` constructs a BCH code from `{field, length, delta, b}`. *)
  val BCHCode : {field : FiniteField.field, length : int, delta : int, b : int} -> code

  (* `ReedSolomonCode (f, d)` constructs the narrow-sense `[q - 1, q - d, d]` Reed-Solomon code. *)
  val ReedSolomonCode : FiniteField.field * int -> code

  (* `GRSCode (f, spec)` constructs a generalized Reed-Solomon code over `f`. *)
  val GRSCode : FiniteField.field * {evalPoints : FiniteField.elt vector, multipliers : FiniteField.elt vector, dimension : int} -> code

  (* `ReedMullerCode (r, m)` constructs the binary Reed-Muller code `RM(r, m)`. *)
  val ReedMullerCode : int * int -> code

  (* `QRCode (f, p)` constructs the cyclic quadratic residue code of prime length `p`. *)
  val QRCode : FiniteField.field * int -> code

  (* `GoppaCode spec` constructs the classical subfield-subcode Goppa code. *)
  val GoppaCode : {
    baseField : FiniteField.field,
    extField : FiniteField.field,
    goppaPoly : poly,
    support : FiniteField.elt vector
  } -> code

  (* `MinimumWeight bdg c` computes exact minimum Hamming weight via Brouwer-Zimmermann. *)
  val MinimumWeight : budget -> code -> (min_weight_result, min_weight_partial) MathError.decision

  (* `WeightDistribution bdg c` computes exact weight distribution `[(w, A_w)]`. *)
  val WeightDistribution : budget -> code -> weight_dist

  (* `WeightEnumerator bdg c` returns the weight enumerator polynomial in `Z[x]`. *)
  val WeightEnumerator : budget -> code -> IntPoly.t

  (* `MacWilliamsTransform spec` transforms a weight distribution to its dual via Krawtchouk polynomials. *)
  val MacWilliamsTransform : {q : IntInf.int, length : int, card : IntInf.int, weightDist : weight_dist} -> weight_dist

  (* `CosetLeaders bdg c` enumerates minimum-weight coset leaders `(syndrome, leader)`. *)
  val CosetLeaders : budget -> code -> (codeword * codeword) list

  (* `CoveringRadius bdg c` computes the exact covering radius of `c`. *)
  val CoveringRadius : budget -> code -> int

  (* `SyndromeDecode bdg (c, r)` decodes received word `r` via coset-leader lookup. *)
  val SyndromeDecode : budget -> code * codeword -> codeword option

  (* `DecodeBchRs spec r` runs Berlekamp-Massey/Forney algebraic BCH/RS decoding on `r`. *)
  val DecodeBchRs : {
    code : code,
    extField : FiniteField.field,
    alpha : FiniteField.elt,
    b : int,
    t : int
  } -> codeword -> codeword option

  (* `AutomorphismGroup bdg c` computes the monomial automorphism group of `c` via nauty. *)
  val AutomorphismGroup : budget -> code -> aut_group

  (* `PermutationGroup bdg c` computes the coordinate permutation automorphism subgroup of `c`. *)
  val PermutationGroup : budget -> code -> aut_group

  (* `IsEquivalent bdg (c1, c2)` tests monomial equivalence of `c1` and `c2`. *)
  val IsEquivalent : budget -> code * code -> bool

  (* `SingletonBound (n, k)` returns the Singleton upper bound on distance. *)
  val SingletonBound : int * int -> int

  (* `HammingBound (q, n, k)` returns the Hamming sphere-packing upper bound. *)
  val HammingBound : IntInf.int * int * int -> int

  (* `PlotkinBound (q, n, k)` returns the linear Plotkin upper bound. *)
  val PlotkinBound : IntInf.int * int * int -> int

  (* `GriesmerBound (q, k, d)` returns the Griesmer lower bound on length `n`. *)
  val GriesmerBound : IntInf.int * int * int -> int

  (* `GilbertVarshamovLinearBound (q, n, k)` returns the Varshamov existence lower bound. *)
  val GilbertVarshamovLinearBound : IntInf.int * int * int -> int

  (* `BKLC hookOpt (q, n, k)` returns best-known linear code distance bounds `[dMin, dMax]`. *)
  val BKLC : bklc_hook option -> IntInf.int * int * int -> bklc_entry
end

(* Magma V2.30 Algebraic-Geometric Codes compatibility facade (`H166`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H166` (`AlgebraicGeometricCode`,
   `AlgebraicGeometricDualCode`, `Dual`, `HermitianCode`, `FunctionField`,
   `Places`, `Divisor`, `Genus`, `DesignedMinimumDistance`, `GoppaDecode`). *)
signature MAGMA_CODE_ALG =
sig
  (* Algebraic-geometric code handle (`AgCode.t`, refined via `where type`). *)
  type code

  (* Evaluation vs differential AG code tag (`AgCode.kind`). *)
  type kind = AgCode.kind

  (* Codeword row vector (`AgCode.codeword`). *)
  type codeword = AgCode.codeword

  (* Skorobogatov-Vladut decoding witness (`AgCode.decode_result`). *)
  type decode_result = AgCode.decode_result

  (* `AlgebraicGeometricCode spec` constructs evaluation AG code `C_L(D, G)`. *)
  val AlgebraicGeometricCode : {
    field : FiniteField.field,
    places : FiniteField.elt Places.place vector,
    divisor : FiniteField.elt Divisor.divisor
  } -> code

  (* `AlgebraicGeometricDualCode spec` constructs differential AG code `C_Omega(D, G)`. *)
  val AlgebraicGeometricDualCode : {
    field : FiniteField.field,
    places : FiniteField.elt Places.place vector,
    divisor : FiniteField.elt Divisor.divisor
  } -> code

  (* `Dual c` returns the geometric dual AG code (`C_Omega` <-> `C_L`). *)
  val Dual : code -> code

  (* `HermitianCode (q, m)` constructs the Hermitian code `C_L(D, m * P_oo)` over `F_{q^2}`. *)
  val HermitianCode : int * int -> code

  (* `HermitianDualCode (q, m)` constructs the Hermitian differential code `C_Omega(D, m * P_oo)`. *)
  val HermitianDualCode : int * int -> code

  (* `EllipticCode spec` constructs a one-point Weierstrass elliptic AG code. *)
  val EllipticCode : {
    field : FiniteField.field,
    a1 : FiniteField.elt,
    a2 : FiniteField.elt,
    a3 : FiniteField.elt,
    a4 : FiniteField.elt,
    a6 : FiniteField.elt,
    m : int
  } -> code

  (* `EllipticShortCode spec` constructs a one-point short-Weierstrass elliptic AG code. *)
  val EllipticShortCode : {
    field : FiniteField.field,
    a : FiniteField.elt,
    b : FiniteField.elt,
    m : int
  } -> code

  (* `RationalAGCode spec` constructs a genus-0 rational AG code (GRS code). *)
  val RationalAGCode : {
    field : FiniteField.field,
    evalPoints : FiniteField.elt vector,
    multipliers : FiniteField.elt vector option,
    dimension : int
  } -> code

  (* `Kind c` returns `EvalCode` or `DiffCode`. *)
  val Kind : code -> kind

  (* `BaseField c` returns the base finite field of `c`. *)
  val BaseField : code -> FiniteField.field

  (* `FunctionField c` returns the global algebraic function field of `c`. *)
  val FunctionField : code -> FiniteField.elt AlgFunField.field

  (* `Places c` returns the evaluation places `P_1, ..., P_n`. *)
  val Places : code -> FiniteField.elt Places.place vector

  (* `SupportDivisor c` returns `D = P_1 + ... + P_n`. *)
  val SupportDivisor : code -> FiniteField.elt Divisor.divisor

  (* `Divisor c` returns the defining divisor `G`. *)
  val Divisor : code -> FiniteField.elt Divisor.divisor

  (* `Genus c` returns the genus `g` of the underlying function field. *)
  val Genus : code -> int

  (* `Length c` returns the block length `n`. *)
  val Length : code -> int

  (* `Dimension c` returns the dimension `k`. *)
  val Dimension : code -> int

  (* `DesignedMinimumDistance c` returns the Goppa designed minimum distance `d*`. *)
  val DesignedMinimumDistance : code -> int

  (* `DecodingRadius c` returns the Skorobogatov-Vladut decoding radius. *)
  val DecodingRadius : code -> int

  (* `ToLinearCode c` projects `c` to its canonical `LinCode.t`. *)
  val ToLinearCode : code -> LinCode.t

  (* `GeneratorMatrix c` returns the canonical RREF generator matrix of `c`. *)
  val GeneratorMatrix : code -> FiniteField.elt MatCtx.mat

  (* `ParityCheckMatrix c` returns the canonical RREF parity-check matrix of `c`. *)
  val ParityCheckMatrix : code -> FiniteField.elt MatCtx.mat

  (* `Member (c, v)` tests whether `v` is a codeword of `c`. *)
  val Member : code * codeword -> bool

  (* `Encode (c, msg)` encodes information vector `msg` in `c`. *)
  val Encode : code * codeword -> codeword

  (* `EvalFunction (c, f)` evaluates `f` at `Places c`. *)
  val EvalFunction : code * FiniteField.elt AlgFunField.elt -> codeword

  (* `ResidueDifferential (c, w)` computes local residues of `w` at `Places c`. *)
  val ResidueDifferential : code * FiniteField.elt Divisor.differential -> codeword

  (* `GoppaDecode (c, received)` decodes `received` via Skorobogatov-Vladut. *)
  val GoppaDecode : code * codeword -> codeword option

  (* `GoppaDecodeWithInfo (c, received)` decodes `received` returning full error-locator diagnostics. *)
  val GoppaDecodeWithInfo : code * codeword -> decode_result option

  (* `GoppaDecodeWithDivisor (c, auxDiv, received)` decodes `received` using explicit auxiliary divisor `auxDiv`. *)
  val GoppaDecodeWithDivisor : code * FiniteField.elt Divisor.divisor * codeword -> decode_result option
end

(* Magma V2.30 Low Density Parity Check Codes compatibility facade (`H167`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H167` (`LDPCCode`, `GallagerCode`, `MargulisCode`,
   `LDPCDensity`, `TannerGraph`, `LDPCGirth`, `LDPCDecode`). *)
signature MAGMA_CODE_LDPC =
sig
  (* Sparse binary LDPC code handle (`LdpcCode.t`, refined via `where type`). *)
  type code

  (* Belief-propagation decoding result (`LdpcCode.bp_result`). *)
  type bp_result = LdpcCode.bp_result

  (* Tanner-graph degree distribution (`LdpcCode.degree_dist`). *)
  type degree_dist = LdpcCode.degree_dist

  (* `LDPCCode h` wraps sparse binary CSR parity-check matrix `h`. *)
  val LDPCCode : bool SparseExactCore.csr -> code

  (* `FromTriplets spec` builds an LDPC code from 0-based `(check, var)` nonzero positions. *)
  val FromTriplets : {rows : int, cols : int, ones : (int * int) list} -> code

  (* `GallagerCode bdg spec` builds a deterministic regular Gallager LDPC code. *)
  val GallagerCode : CodeBudget.t -> {n : int, colWeight : int, rowWeight : int, seed : Word64.word} -> code

  (* `MargulisCode bdg p` constructs the `(3, 6)`-regular Margulis LDPC code for prime `p >= 5`. *)
  val MargulisCode : CodeBudget.t -> int -> code

  (* `QuasiCyclicCode bdg spec` builds a lifted quasi-cyclic LDPC code. *)
  val QuasiCyclicCode : CodeBudget.t -> {circulantSize : int, shifts : int option vector vector} -> code

  (* `ParityCheckMatrix c` returns the sparse CSR parity-check matrix `H`. *)
  val ParityCheckMatrix : code -> bool SparseExactCore.csr

  (* `Length c` returns the block length `n`. *)
  val Length : code -> int

  (* `NumberOfChecks c` returns the number of parity checks `m`. *)
  val NumberOfChecks : code -> int

  (* `NumberOfNonZeroEntries c` returns the number of 1-entries in `H`. *)
  val NumberOfNonZeroEntries : code -> int

  (* `LDPCDensity c` returns the exact rational matrix density `nnz / (m * n)`. *)
  val LDPCDensity : code -> Rational.t

  (* `DesignRate c` returns the exact design rate `max(0, n - m) / n`. *)
  val DesignRate : code -> Rational.t

  (* `ExactRank bdg c` computes the exact GF(2) rank of `H`. *)
  val ExactRank : CodeBudget.t -> code -> int

  (* `TannerGraph c` returns the bipartite Tanner graph of `c`. *)
  val TannerGraph : code -> GraphCsr.t

  (* `LDPCGirth c` returns the shortest cycle length in `TannerGraph c`, or `NONE`. *)
  val LDPCGirth : code -> int option

  (* `DegreeDistribution c` returns variable-node and check-node degree histograms. *)
  val DegreeDistribution : code -> degree_dist

  (* `Syndrome (c, v)` computes the binary syndrome `H * v^T`. *)
  val Syndrome : code * bool vector -> bool vector

  (* `IsCodeword (c, v)` returns `true` iff `H * v^T = 0`. *)
  val IsCodeword : code * bool vector -> bool

  (* `ToLinearCode bdg c` converts a small LDPC code to a dense binary `LinCode.t`. *)
  val ToLinearCode : CodeBudget.t -> code -> LinCode.t

  (* `BSCLlrs spec` converts BSC received bits and crossover probability to channel LLRs. *)
  val BSCLlrs : {crossover : real, received : bool vector} -> real vector

  (* `LDPCDecode bdg (c, llrs)` runs LLR sum-product belief-propagation decoding. *)
  val LDPCDecode : CodeBudget.t -> code * real vector -> bp_result

  (* `LDPCDecodeMinSum bdg opts (c, llrs)` runs normalized min-sum belief-propagation decoding. *)
  val LDPCDecodeMinSum : CodeBudget.t -> {scale : real} -> code * real vector -> bp_result
end

(* Magma V2.30 Linear Codes over Finite Rings compatibility facade (`H168`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H168` (`LinearCode`, `GeneratorMatrix`,
   `ParityCheckMatrix`, `Dual`, `WeightDistribution`, `LeeWeightDistribution`,
   `EuclideanWeightDistribution`, `CompleteWeightEnumerator`,
   `MacWilliamsTransform`). *)
signature MAGMA_CODE_RNG =
sig
  (* Ring code handle (`RingCode.t`, refined via `where type`). *)
  type code

  (* Alphabet ring descriptor (`RingCode.ring_kind`). *)
  type ring_kind = RingCode.ring_kind

  (* Ring element (`RingCode.elem`). *)
  type elem = RingCode.elem

  (* Codeword vector (`RingCode.codeword`). *)
  type codeword = RingCode.codeword

  (* Weight distribution (`RingCode.weight_dist`). *)
  type weight_dist = RingCode.weight_dist

  (* Complete weight enumerator (`RingCode.complete_weight_enum`). *)
  type complete_weight_enum = RingCode.complete_weight_enum

  (* `LinearCodeZn (r, m)` builds the linear code over `Z/mZ` generated by rows of `m`. *)
  val LinearCodeZn : Zn.ring * IntMat.t -> code

  (* `LinearCodeGR (r, rows)` builds the linear code over `GaloisRing` `r` generated by `rows`. *)
  val LinearCodeGR : GaloisRing.ring * GaloisRing.elt MatCtx.mat -> code

  (* `FromParityCheckZn (r, h)` builds `{c : c * h^T = 0}` over `Zn` ring `r`. *)
  val FromParityCheckZn : Zn.ring * IntMat.t -> code

  (* `FromParityCheckGR (r, h)` builds `{c : c * h^T = 0}` over `GaloisRing` `r`. *)
  val FromParityCheckGR : GaloisRing.ring * GaloisRing.elt MatCtx.mat -> code

  (* `AlphabetRing c` returns the underlying `ring_kind` of `c`. *)
  val AlphabetRing : code -> ring_kind

  (* `RingOrder c` returns `|R|`. *)
  val RingOrder : code -> IntInf.int

  (* `Length c` returns the block length `n`. *)
  val Length : code -> int

  (* `NumberOfGenerators c` returns the row count of the canonical row-Howell generator matrix. *)
  val NumberOfGenerators : code -> int

  (* `Cardinality c` returns the exact codeword count `|C|`. *)
  val Cardinality : code -> IntInf.int

  (* `GeneratorMatrix c` returns the canonical row-Howell generator matrix. *)
  val GeneratorMatrix : code -> elem MatCtx.mat

  (* `ParityCheckMatrix c` returns the canonical row-Howell parity-check matrix. *)
  val ParityCheckMatrix : code -> elem MatCtx.mat

  (* `Equal (c1, c2)` tests equality of ring codes `c1` and `c2`. *)
  val Equal : code * code -> bool

  (* `IsSubcode (sub, sup)` returns `true` iff `sub <= sup`. *)
  val IsSubcode : code * code -> bool

  (* `Member (c, v)` tests whether `v` belongs to `c`. *)
  val Member : code * codeword -> bool

  (* `Dual c` returns the orthogonal dual code `C^perp`. *)
  val Dual : code -> code

  (* `IsSelfOrthogonal c` tests whether `C <= C^perp`. *)
  val IsSelfOrthogonal : code -> bool

  (* `IsSelfDual c` tests whether `C = C^perp`. *)
  val IsSelfDual : code -> bool

  (* `Codewords bdg c` enumerates all codewords of `c` within `bdg`. *)
  val Codewords : CodeBudget.t -> code -> codeword list

  (* `HammingWeight v` returns the Hamming weight of `v`. *)
  val HammingWeight : codeword -> int

  (* `LeeWeight (rk, v)` returns the Lee weight of `v` over `rk`. *)
  val LeeWeight : ring_kind * codeword -> int

  (* `EuclideanWeight (rk, v)` returns the Euclidean weight of `v` over `rk`. *)
  val EuclideanWeight : ring_kind * codeword -> int

  (* `WeightDistribution bdg c` computes the exact Hamming weight distribution of `c`. *)
  val WeightDistribution : CodeBudget.t -> code -> weight_dist

  (* `LeeWeightDistribution bdg c` computes the exact Lee weight distribution of `c`. *)
  val LeeWeightDistribution : CodeBudget.t -> code -> weight_dist

  (* `EuclideanWeightDistribution bdg c` computes the exact Euclidean weight distribution of `c`. *)
  val EuclideanWeightDistribution : CodeBudget.t -> code -> weight_dist

  (* `MinimumWeight bdg c` returns the exact minimum nonzero Hamming weight of `c`. *)
  val MinimumWeight : CodeBudget.t -> code -> int

  (* `MinimumLeeWeight bdg c` returns the exact minimum nonzero Lee weight of `c`. *)
  val MinimumLeeWeight : CodeBudget.t -> code -> int

  (* `MinimumEuclideanWeight bdg c` returns the exact minimum nonzero Euclidean weight of `c`. *)
  val MinimumEuclideanWeight : CodeBudget.t -> code -> int

  (* `CompleteWeightEnumerator bdg c` computes the exact complete weight enumerator of `c`. *)
  val CompleteWeightEnumerator : CodeBudget.t -> code -> complete_weight_enum

  (* `MacWilliamsTransform spec` transforms a Hamming weight distribution over a Frobenius ring. *)
  val MacWilliamsTransform : {ringOrder : IntInf.int, length : int, card : IntInf.int, weightDist : weight_dist} -> weight_dist

  (* `VerifyMacWilliamsComplete bdg (c, cDual)` certifies the exact complete MacWilliams identity over `Z/mZ`. *)
  val VerifyMacWilliamsComplete : CodeBudget.t -> code * code -> bool
end

(* Magma V2.30 Linear Codes over Z_4 compatibility facade (`H169`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H169` (`LinearCode`, `Z4Type`, `StandardForm`,
   `Dual`, `GrayMap`, `GrayMapImage`, `HasLinearGrayMapImage`, `LeeWeight`,
   `LeeDistance`, `LeeWeightDistribution`, `LeeWeightEnumerator`,
   `EuclideanWeight`, `SymmetrizedWeightEnumerator`, `Octacode`, `KerdockCode`,
   `PreparataCode`, `ReedMullerCodeZ4`, `HadamardCodeZ4`, `PermutationGroup`,
   `AutomorphismGroup`). *)
signature MAGMA_CODE_Z4 =
sig
  (* `Z_4`-linear code handle (`Z4Code.t`, refined via `where type`). *)
  type code

  (* Codeword vector over `{0, 1, 2, 3}` (`Z4Code.codeword`). *)
  type codeword = Z4Code.codeword

  (* Weight distribution (`Z4Code.weight_dist`). *)
  type weight_dist = Z4Code.weight_dist

  (* Symmetrized weight enumerator term (`Z4Code.swe_term`). *)
  type swe_term = Z4Code.swe_term

  (* Hammons-Kumar `(k1, k2)` standard form (`Z4Code.standard_form`). *)
  type standard_form = Z4Code.standard_form

  (* Automorphism group summary (`Z4Code.aut_group`). *)
  type aut_group = Z4Code.aut_group

  (* `LinearCode g` builds the `Z_4`-linear code generated by rows of `g` modulo `4`. *)
  val LinearCode : IntMat.t -> code

  (* `FromParityCheck h` builds `{c in Z_4^n : c * h^T = 0 (mod 4)}`. *)
  val FromParityCheck : IntMat.t -> code

  (* `Length c` returns the block length `n`. *)
  val Length : code -> int

  (* `Z4Type c` returns `(k1, k2)` where `|C| = 4^k1 * 2^k2`. *)
  val Z4Type : code -> int * int

  (* `Cardinality c` returns `4^k1 * 2^k2`. *)
  val Cardinality : code -> IntInf.int

  (* `GeneratorMatrix c` returns the canonical row-Howell generator matrix over `Z_4`. *)
  val GeneratorMatrix : code -> IntMat.t

  (* `ParityCheckMatrix c` returns the canonical row-Howell parity-check matrix over `Z_4`. *)
  val ParityCheckMatrix : code -> IntMat.t

  (* `StandardForm c` returns the systematic `(k1, k2)` standard form of `c`. *)
  val StandardForm : code -> standard_form

  (* `Dual c` returns the `Z_4`-orthogonal dual code `C^perp`. *)
  val Dual : code -> code

  (* `Equal (c1, c2)` tests equality of `Z_4` codes `c1` and `c2`. *)
  val Equal : code * code -> bool

  (* `IsSelfOrthogonal c` tests whether `C <= C^perp`. *)
  val IsSelfOrthogonal : code -> bool

  (* `IsSelfDual c` tests whether `C = C^perp`. *)
  val IsSelfDual : code -> bool

  (* `Member (c, v)` tests whether `v` belongs to `c`. *)
  val Member : code * codeword -> bool

  (* `Codewords bdg c` enumerates all codewords of `c` within `bdg`. *)
  val Codewords : CodeBudget.t -> code -> codeword list

  (* `GrayMap v` maps `Z_4^n` isometrically to `F_2^(2n)`. *)
  val GrayMap : codeword -> bool vector

  (* `GrayInverse b` maps `F_2^(2n)` back to `Z_4^n`. *)
  val GrayInverse : bool vector -> codeword

  (* `GrayMapImage bdg c` computes the binary Gray image of `c`. *)
  val GrayMapImage : CodeBudget.t -> code -> bool vector list

  (* `HasLinearGrayMapImage c` tests in polynomial time whether the Gray image of `c` is binary linear. *)
  val HasLinearGrayMapImage : code -> bool

  (* `LeeWeight v` returns the Lee weight of `v`. *)
  val LeeWeight : codeword -> int

  (* `LeeDistance (u, v)` returns the Lee distance between `u` and `v`. *)
  val LeeDistance : codeword * codeword -> int

  (* `EuclideanWeight v` returns the Euclidean weight of `v`. *)
  val EuclideanWeight : codeword -> int

  (* `LeeWeightDistribution bdg c` computes the exact Lee weight distribution of `c`. *)
  val LeeWeightDistribution : CodeBudget.t -> code -> weight_dist

  (* `LeeWeightEnumerator bdg c` returns the Lee weight enumerator polynomial in `Z[y]`. *)
  val LeeWeightEnumerator : CodeBudget.t -> code -> IntPoly.t

  (* `EuclideanWeightDistribution bdg c` computes the Euclidean weight distribution of `c`. *)
  val EuclideanWeightDistribution : CodeBudget.t -> code -> weight_dist

  (* `SymmetrizedWeightEnumerator bdg c` computes `SWE(x, y, z)` of `c`. *)
  val SymmetrizedWeightEnumerator : CodeBudget.t -> code -> swe_term list

  (* `MacWilliamsLee spec` applies the Lee MacWilliams transform to a `Z_4` Lee distribution. *)
  val MacWilliamsLee : {length : int, card : IntInf.int, leeDist : weight_dist} -> weight_dist

  (* `MinimumLeeWeight bdg c` returns the exact minimum nonzero Lee weight of `c`. *)
  val MinimumLeeWeight : CodeBudget.t -> code -> int

  (* `MinimumEuclideanWeight bdg c` returns the exact minimum nonzero Euclidean weight of `c`. *)
  val MinimumEuclideanWeight : CodeBudget.t -> code -> int

  (* `Octacode ()` constructs the length-8 self-dual Octacode. *)
  val Octacode : unit -> code

  (* `KerdockCode m` constructs the `Z_4`-linear Kerdock code `K(m)` (odd `m >= 3`). *)
  val KerdockCode : int -> code

  (* `PreparataCode m` constructs the `Z_4`-linear Preparata code `P(m)` (odd `m >= 3`). *)
  val PreparataCode : int -> code

  (* `ReedMullerCodeZ4 (r, m)` constructs the quaternary Reed-Muller code `ZRM(r, m)`. *)
  val ReedMullerCodeZ4 : int * int -> code

  (* `HadamardCodeZ4 (delta, m)` constructs the `Z_4`-linear Hadamard code. *)
  val HadamardCodeZ4 : int * int -> code

  (* `PermutationGroup bdg c` computes `Aut_perm(c) <= S_n` via nauty. *)
  val PermutationGroup : CodeBudget.t -> code -> aut_group

  (* `AutomorphismGroup bdg c` computes the signed monomial automorphism group of `c` via nauty. *)
  val AutomorphismGroup : CodeBudget.t -> code -> aut_group
end

(* Magma V2.30 Additive Codes compatibility facade (`H170`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H170` (`AdditiveCode`, `GeneratorMatrix`, `Dual`,
   `TraceDual`, `HermitianDual`, `SymplecticDual`, `IsSelfOrthogonal`,
   `IsSelfDual`, `WeightDistribution`, `WeightEnumerator`, `MinimumWeight`,
   `PermutationGroup`). *)
signature MAGMA_CODE_ADD =
sig
  (* `K`-additive code handle (`AddCode.t`, refined via `where type`). *)
  type code

  (* Codeword vector over `extField` (`AddCode.codeword`). *)
  type codeword = AddCode.codeword

  (* Bilinear inner product kind (`AddCode.inner_product`). *)
  type inner_product = AddCode.inner_product

  (* Weight distribution (`AddCode.weight_dist`). *)
  type weight_dist = AddCode.weight_dist

  (* Exact minimum Hamming weight result (`AddCode.min_weight_result`). *)
  type min_weight_result = AddCode.min_weight_result

  (* Partial minimum-weight bounds (`AddCode.min_weight_partial`). *)
  type min_weight_partial = AddCode.min_weight_partial

  (* Permutation automorphism group (`AddCode.aut_group`). *)
  type aut_group = AddCode.aut_group

  (* `AdditiveCode spec` constructs the `baseField`-additive code in `extField^length`. *)
  val AdditiveCode : {
    extField : FiniteField.field,
    baseField : FiniteField.field,
    length : int,
    gens : codeword list
  } -> code

  (* `FromLinearCode (baseField, linCode)` views an `extField`-linear code as `baseField`-additive. *)
  val FromLinearCode : FiniteField.field * LinCode.t -> code

  (* `ExtensionField c` returns `F = F_{q^r}`. *)
  val ExtensionField : code -> FiniteField.field

  (* `BaseField c` returns `K = F_q`. *)
  val BaseField : code -> FiniteField.field

  (* `ExtensionDegree c` returns `[F : K]`. *)
  val ExtensionDegree : code -> int

  (* `Length c` returns the block length `n`. *)
  val Length : code -> int

  (* `KDimension c` returns the `K`-dimension `k_K`. *)
  val KDimension : code -> int

  (* `Cardinality c` returns `|K|^(k_K)`. *)
  val Cardinality : code -> IntInf.int

  (* `GeneratorMatrix c` returns the `k_K`-by-`n` generator matrix over `F`. *)
  val GeneratorMatrix : code -> FiniteField.elt MatCtx.mat

  (* `BaseMatrix c` returns the canonical RREF `k_K`-by-`(n * r)` matrix over `K`. *)
  val BaseMatrix : code -> FiniteField.elt MatCtx.mat

  (* `Equal (c1, c2)` tests equality of additive codes `c1` and `c2`. *)
  val Equal : code * code -> bool

  (* `IsSubcode (sub, sup)` returns `true` iff `sub <= sup`. *)
  val IsSubcode : code * code -> bool

  (* `Member (c, v)` tests whether `v` lies in `c`. *)
  val Member : code * codeword -> bool

  (* `Weight v` returns the Hamming weight of `v` over `F`. *)
  val Weight : codeword -> int

  (* `InnerProduct (c, ip, u, v)` evaluates inner product `ip` of `u` and `v`. *)
  val InnerProduct : code * inner_product * codeword * codeword -> FiniteField.elt

  (* `Dual (ip, c)` computes the dual additive code under `ip`. *)
  val Dual : inner_product * code -> code

  (* `TraceDual c` computes the trace-Euclidean dual of `c`. *)
  val TraceDual : code -> code

  (* `HermitianDual c` computes the trace-Hermitian dual of `c`. *)
  val HermitianDual : code -> code

  (* `SymplecticDual c` computes the symplectic dual of `c`. *)
  val SymplecticDual : code -> code

  (* `IsSelfOrthogonal (ip, c)` returns `true` iff `c <= Dual (ip, c)`. *)
  val IsSelfOrthogonal : inner_product * code -> bool

  (* `IsSelfDual (ip, c)` returns `true` iff `c = Dual (ip, c)`. *)
  val IsSelfDual : inner_product * code -> bool

  (* `WeightDistribution bdg c` computes the exact Hamming weight distribution over `F^n`. *)
  val WeightDistribution : CodeBudget.t -> code -> weight_dist

  (* `WeightEnumerator bdg c` returns the weight enumerator polynomial in `Z[x]`. *)
  val WeightEnumerator : CodeBudget.t -> code -> IntPoly.t

  (* `MinimumWeight bdg c` computes the exact minimum nonzero Hamming weight of `c`. *)
  val MinimumWeight : CodeBudget.t -> code -> (min_weight_result, min_weight_partial) MathError.decision

  (* `PermutationGroup bdg c` computes `Aut_perm(c) <= S_n` via nauty. *)
  val PermutationGroup : CodeBudget.t -> code -> aut_group
end

(* Magma V2.30 Quantum Codes compatibility facade (`H171`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H171` (`QuantumCode`, `CSSCode`,
   `StabilizerMatrix`, `NormalizerCode`, `MinimumWeight`,
   `WeightDistribution`, `QuantumWeightEnumerator`, `QuantumSingletonBound`,
   `BKQC`). *)
signature MAGMA_QECC =
sig
  (* Quantum stabilizer code handle (`QuantumCode.t`, refined via `where type`). *)
  type code

  (* Symplectic Pauli vector `(xPart, zPart)` (`QuantumCode.pauli_vec`). *)
  type pauli_vec = QuantumCode.pauli_vec

  (* Univariate polynomial over `FiniteField.elt` (`QuantumCode.poly`). *)
  type poly = QuantumCode.poly

  (* Symplectic weight distribution (`QuantumCode.weight_dist`). *)
  type weight_dist = QuantumCode.weight_dist

  (* Stabilizer/normalizer distribution pair (`QuantumCode.quantum_weight_dist`). *)
  type quantum_weight_dist = QuantumCode.quantum_weight_dist

  (* Exact quantum minimum distance result (`QuantumCode.min_dist_result`). *)
  type min_dist_result = QuantumCode.min_dist_result

  (* Partial quantum minimum distance bounds (`QuantumCode.min_dist_partial`). *)
  type min_dist_partial = QuantumCode.min_dist_partial

  (* BKQC distance interval (`QuantumCode.bkqc_entry`). *)
  type bkqc_entry = QuantumCode.bkqc_entry

  (* `IsCommuting (f, hx, hz)` tests symplectic commutation `hx * hz^T - hz * hx^T = 0`. *)
  val IsCommuting : FiniteField.field * FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat -> bool

  (* `QuantumCode (f, hx, hz)` constructs a stabilizer code from commuting `(hx | hz)`. *)
  val QuantumCode : FiniteField.field * FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat -> code

  (* `FromAdditiveCode addCode` builds a stabilizer code from a symplectic self-orthogonal additive code. *)
  val FromAdditiveCode : AddCode.t -> code

  (* `ToAdditiveCode qc` exposes `qc` as a symplectic self-orthogonal `F_q`-additive code over `F_{q^2}`. *)
  val ToAdditiveCode : code -> AddCode.t

  (* `CSSCode (c1, c2)` builds the CSS quantum code from classical codes with `c2 <= c1`. *)
  val CSSCode : LinCode.t * LinCode.t -> code

  (* `CSSCodeFromDualOrthogonal c` builds `CSSCode (c, Dual c)` when `C^perp <= C`. *)
  val CSSCodeFromDualOrthogonal : LinCode.t -> code

  (* `FiveQubitCode ()` builds the perfect `[[5, 1, 3]]_2` stabilizer code. *)
  val FiveQubitCode : unit -> code

  (* `SteaneCode ()` builds the `[[7, 1, 3]]_2` CSS Steane code. *)
  val SteaneCode : unit -> code

  (* `ShorCode ()` builds the `[[9, 1, 3]]_2` degenerate Shor code. *)
  val ShorCode : unit -> code

  (* `GolayQuantumCode ()` builds the `[[23, 1, 7]]_2` CSS quantum Golay code. *)
  val GolayQuantumCode : unit -> code

  (* `ToricCode l` builds Kitaev's `[[2*l^2, 2, l]]_2` toric code (`l >= 2`). *)
  val ToricCode : int -> code

  (* `SurfaceCode l` builds the planar `[[l^2 + (l-1)^2, 1, l]]_2` surface code (`l >= 2`). *)
  val SurfaceCode : int -> code

  (* `QuantumQuasiCyclicCode spec` builds a generalized-bicycle CSS quantum code. *)
  val QuantumQuasiCyclicCode : {
    field : FiniteField.field,
    circulantSize : int,
    polyA : poly,
    polyB : poly
  } -> code

  (* `BaseField qc` returns the base finite field `F_q`. *)
  val BaseField : code -> FiniteField.field

  (* `Length qc` returns the number of physical qudits `n`. *)
  val Length : code -> int

  (* `Dimension qc` returns the number of logical qudits `k`. *)
  val Dimension : code -> int

  (* `StabilizerRank qc` returns `n - k`. *)
  val StabilizerRank : code -> int

  (* `StabilizerMatrix qc` returns `(hx, hz)`. *)
  val StabilizerMatrix : code -> FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat

  (* `NormalizerCode qc` returns `(nx, nz)` spanning the symplectic dual `C^perp_s`. *)
  val NormalizerCode : code -> FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat

  (* `IsCSS qc` tests whether `qc` splits into pure X-type and Z-type stabilizers. *)
  val IsCSS : code -> bool

  (* `SymplecticWeight v` returns the symplectic weight of Pauli vector `v`. *)
  val SymplecticWeight : pauli_vec -> int

  (* `SymplecticInnerProduct (f, u, v)` computes `u_x . v_z - u_z . v_x`. *)
  val SymplecticInnerProduct : FiniteField.field * pauli_vec * pauli_vec -> FiniteField.elt

  (* `InStabilizer (qc, v)` tests whether `v` lies in the stabilizer `C`. *)
  val InStabilizer : code * pauli_vec -> bool

  (* `InNormalizer (qc, v)` tests whether `v` lies in the normalizer `C^perp_s`. *)
  val InNormalizer : code * pauli_vec -> bool

  (* `QuantumMacWilliams spec` transforms stabilizer distribution `A` to normalizer `B`. *)
  val QuantumMacWilliams : {
    q : IntInf.int,
    length : int,
    stabilizerCard : IntInf.int,
    aDist : weight_dist
  } -> weight_dist

  (* `WeightDistribution bdg qc` computes exact `(A, B)` symplectic weight distributions. *)
  val WeightDistribution : CodeBudget.t -> code -> quantum_weight_dist

  (* `QuantumWeightEnumerator bdg qc` returns `(A(z), B(z))` as `IntPoly.t` polynomials. *)
  val QuantumWeightEnumerator : CodeBudget.t -> code -> IntPoly.t * IntPoly.t

  (* `MinimumWeight bdg qc` computes the exact quantum minimum distance `d` and purity flag. *)
  val MinimumWeight : CodeBudget.t -> code -> (min_dist_result, min_dist_partial) MathError.decision

  (* `QuantumSingletonBound (n, k)` returns `((n - k) div 2) + 1`. *)
  val QuantumSingletonBound : int * int -> int

  (* `QuantumHammingBound (q, n, k)` returns the pure quantum Hamming upper bound. *)
  val QuantumHammingBound : IntInf.int * int * int -> int

  (* `BKQC (q, n, k)` returns the built-in BKQC distance interval `[dMin, dMax]`. *)
  val BKQC : IntInf.int * int * int -> bkqc_entry
end

(* Magma V2.30 Pseudo-Random Bit Sequences compatibility facade (`H172`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H172` (`LFSRStep`, `LFSRSequence`,
   `BerlekampMassey`, `ShrinkingGenerator`, `AlternatingStepGenerator`,
   `Decimation`, `AutoCorrelation`, `CrossCorrelation`, `SHA1`). *)
signature MAGMA_PSEUDO_RANDOM =
sig
  (* LFSR state handle (`Lfsr.t`, refined via `where type`). *)
  type lfsr

  (* Berlekamp-Massey synthesis result (`Lfsr.bm_result`). *)
  type bm_result = Lfsr.bm_result

  (* `Init (f, connPoly, initState)` creates an LFSR over `f`. *)
  val Init : FiniteField.field * FiniteField.elt PolyCtx.poly * FiniteField.elt vector -> lfsr

  (* `InitBits (connCoeffs, initState)` creates a binary `F_2` LFSR. *)
  val InitBits : bool vector * bool vector -> lfsr

  (* `BaseField r` returns the finite field of `r`. *)
  val BaseField : lfsr -> FiniteField.field

  (* `ConnectionPolynomial r` returns the normalized connection polynomial `C(x)` of `r`. *)
  val ConnectionPolynomial : lfsr -> FiniteField.elt PolyCtx.poly

  (* `State r` returns the current shift-register state vector. *)
  val State : lfsr -> FiniteField.elt vector

  (* `Degree r` returns the register length `L`. *)
  val Degree : lfsr -> int

  (* `LFSRStep r` advances `r` by one cycle returning `(output, nextLfsr)`. *)
  val LFSRStep : lfsr -> FiniteField.elt * lfsr

  (* `LFSRStepN (r, k)` advances `r` by `k` cycles returning `(outputs, nextLfsr)`. *)
  val LFSRStepN : lfsr * int -> FiniteField.elt vector * lfsr

  (* `LFSRSequence (r, k)` generates `k` output elements from `r`. *)
  val LFSRSequence : lfsr * int -> FiniteField.elt vector

  (* `LFSRSequenceBits (r, k)` generates `k` Boolean output bits from a binary LFSR. *)
  val LFSRSequenceBits : lfsr * int -> bool vector

  (* `Period r` computes the exact eventual period of `r`. *)
  val Period : lfsr -> IntInf.int

  (* `BerlekampMassey (f, seq)` computes linear complexity and minimal connection polynomial over `f`. *)
  val BerlekampMassey : FiniteField.field * FiniteField.elt vector -> bm_result

  (* `BerlekampMasseyBits seq` runs Berlekamp-Massey over `F_2` on Boolean bits. *)
  val BerlekampMasseyBits : bool vector -> {linearComplexity : int, connectionCoeffs : bool vector}

  (* `ShrinkingGenerator spec` generates binary bits via a shrinking generator. *)
  val ShrinkingGenerator : {control : lfsr, data : lfsr, length : int, maxSteps : int} -> bool vector

  (* `AlternatingStepGenerator spec` generates binary bits via an alternating-step generator. *)
  val AlternatingStepGenerator : {control : lfsr, lfsr1 : lfsr, lfsr2 : lfsr, length : int} -> bool vector

  (* `Decimation (seq, start, step)` extracts `seq[start + i * step]` within bounds. *)
  val Decimation : 'a vector * int * int -> 'a vector

  (* `PeriodicDecimation (seq, start, step, count)` extracts `count` cyclically decimated elements. *)
  val PeriodicDecimation : 'a vector * int * int * int -> 'a vector

  (* `AutoCorrelation (seq, shift)` computes the exact periodic binary autocorrelation. *)
  val AutoCorrelation : bool vector * int -> int

  (* `CrossCorrelation (a, b, shift)` computes the exact periodic binary cross-correlation. *)
  val CrossCorrelation : bool vector * bool vector * int -> int

  (* `SHA1 bytes` computes the 20-byte FIPS 180-4 SHA-1 digest. *)
  val SHA1 : Word8Vector.vector -> Word8Vector.vector

  (* `SHA1Hex text` computes the 40-character lowercase hexadecimal SHA-1 digest of `text`. *)
  val SHA1Hex : string -> string
end

(* Magma V2.30 Linear Programming compatibility facade (`H173`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H173` (`LPProcess`, `AddConstraints`,
   `SetObjectiveFunction`, `SetLowerBound`, `SetUpperBound`, `UnsetBounds`,
   `SetIntegerSolutionVariables`, `MaximalSolution`, `MinimalSolution`,
   `MaximalIntegerSolution`, `MinimalIntegerSolution`,
   `MaximalZeroOneSolution`, `MinimalZeroOneSolution`). *)
signature MAGMA_LP =
sig
  (* Immutable LP / MILP handle (`LpBridge.lp`, refined via `where type`). *)
  type lp

  (* Linear constraint relation (`LpBridge.rel`). *)
  type rel = LpBridge.rel

  (* Variable integrality kind (`LpBridge.var_kind`). *)
  type var_kind = LpBridge.var_kind

  (* Optimization sense (`LpBridge.sense`). *)
  type sense = LpBridge.sense

  (* Termination status (`LpBridge.status`). *)
  type status = LpBridge.status

  (* Single linear constraint row (`LpBridge.constraint_row`). *)
  type constraint_row = LpBridge.constraint_row

  (* Exact rational LP / MILP solution (`LpBridge.solution`). *)
  type solution = LpBridge.solution

  (* Floating-point LP solution (`LpBridge.float_solution`). *)
  type float_solution = LpBridge.float_solution

  (* Polytope / branch-and-bound budget (`PolytopeBudget.t`). *)
  type budget = PolytopeBudget.t

  (* Default LP / MILP budget (`PolytopeBudget.default`). *)
  val DefaultBudget : budget

  (* Tight 16 MiB fixed-heap LP / MILP budget (`PolytopeBudget.strict16MiB`). *)
  val Strict16MiBBudget : budget

  (* `LPProcess n` constructs an immutable LP with `n` non-negative continuous variables. *)
  val LPProcess : int -> lp

  (* `LPProcessUnbounded n` constructs an immutable LP with `n` unbounded continuous variables. *)
  val LPProcessUnbounded : int -> lp

  (* `FromMatrix spec` constructs an LP directly from matrix inequalities and objective. *)
  val FromMatrix : {
    lhs : RatMat.t,
    relations : rel vector,
    rhs : Rational.t vector,
    objective : Rational.t vector,
    nonNegative : bool
  } -> lp

  (* `NumberOfVariables p` returns the decision variable count. *)
  val NumberOfVariables : lp -> int

  (* `NumberOfConstraints p` returns the explicit linear constraint count. *)
  val NumberOfConstraints : lp -> int

  (* `ObjectiveFunction p` returns the linear objective vector. *)
  val ObjectiveFunction : lp -> Rational.t vector

  (* `Constraints p` returns all explicit linear constraints in insertion order. *)
  val Constraints : lp -> constraint_row list

  (* `LowerBounds p` returns optional lower bounds per variable. *)
  val LowerBounds : lp -> Rational.t option vector

  (* `UpperBounds p` returns optional upper bounds per variable. *)
  val UpperBounds : lp -> Rational.t option vector

  (* `VariableKinds p` returns the integrality kind of each variable. *)
  val VariableKinds : lp -> var_kind vector

  (* `AddVariable p` appends a new non-negative continuous variable. *)
  val AddVariable : lp -> lp

  (* `AddConstraint (p, coeffs, rel, rhs)` appends one linear constraint. *)
  val AddConstraint : lp * Rational.t vector * rel * Rational.t -> lp

  (* `AddConstraints (p, rows)` appends multiple linear constraints. *)
  val AddConstraints : lp * (Rational.t vector * rel * Rational.t) list -> lp

  (* `SetObjectiveFunction (p, c)` sets the linear objective vector to `c`. *)
  val SetObjectiveFunction : lp * Rational.t vector -> lp

  (* `SetObjectiveConstant (p, c0)` sets the constant objective offset to `c0`. *)
  val SetObjectiveConstant : lp * Rational.t -> lp

  (* `SetLowerBound (p, j, boundOpt)` sets or clears the lower bound of variable `j`. *)
  val SetLowerBound : lp * int * Rational.t option -> lp

  (* `SetUpperBound (p, j, boundOpt)` sets or clears the upper bound of variable `j`. *)
  val SetUpperBound : lp * int * Rational.t option -> lp

  (* `UnsetBounds p` removes all variable lower and upper bounds. *)
  val UnsetBounds : lp -> lp

  (* `SetVariableKind (p, j, k)` sets the integrality kind of variable `j`. *)
  val SetVariableKind : lp * int * var_kind -> lp

  (* `SetIntegerSolutionVariables (p, vars)` marks variables `vars` as `Integer`. *)
  val SetIntegerSolutionVariables : lp * int list -> lp

  (* `SetBinarySolutionVariables (p, vars)` marks variables `vars` as `Binary`. *)
  val SetBinarySolutionVariables : lp * int list -> lp

  (* `SolveWithBudget budget (sense, p)` solves `p` over `RationalSimplex` under `budget`. *)
  val SolveWithBudget : budget -> sense * lp -> solution

  (* `MaximalSolution p` maximizes `p` over `RationalSimplex`. *)
  val MaximalSolution : lp -> solution

  (* `MaximalSolutionWithBudget budget p` maximizes `p` under `budget`. *)
  val MaximalSolutionWithBudget : budget -> lp -> solution

  (* `MinimalSolution p` minimizes `p` over `RationalSimplex`. *)
  val MinimalSolution : lp -> solution

  (* `MinimalSolutionWithBudget budget p` minimizes `p` under `budget`. *)
  val MinimalSolutionWithBudget : budget -> lp -> solution

  (* `MaximalFloatSolution p` maximizes the continuous relaxation of `p` via `FloatSimplex`. *)
  val MaximalFloatSolution : lp -> float_solution

  (* `MaximalFloatSolutionWithBudget budget p` maximizes via `FloatSimplex` under `budget`. *)
  val MaximalFloatSolutionWithBudget : budget -> lp -> float_solution

  (* `MinimalFloatSolution p` minimizes the continuous relaxation of `p` via `FloatSimplex`. *)
  val MinimalFloatSolution : lp -> float_solution

  (* `MinimalFloatSolutionWithBudget budget p` minimizes via `FloatSimplex` under `budget`. *)
  val MinimalFloatSolutionWithBudget : budget -> lp -> float_solution

  (* `MaximalIntegerSolution p` maximizes `p` with all variables constrained to integers. *)
  val MaximalIntegerSolution : lp -> solution

  (* `MaximalIntegerSolutionWithBudget budget p` maximizes integer `p` under `budget`. *)
  val MaximalIntegerSolutionWithBudget : budget -> lp -> solution

  (* `MinimalIntegerSolution p` minimizes `p` with all variables constrained to integers. *)
  val MinimalIntegerSolution : lp -> solution

  (* `MinimalIntegerSolutionWithBudget budget p` minimizes integer `p` under `budget`. *)
  val MinimalIntegerSolutionWithBudget : budget -> lp -> solution

  (* `MaximalZeroOneSolution p` maximizes `p` with all variables constrained to `{0, 1}`. *)
  val MaximalZeroOneSolution : lp -> solution

  (* `MaximalZeroOneSolutionWithBudget budget p` maximizes 0-1 `p` under `budget`. *)
  val MaximalZeroOneSolutionWithBudget : budget -> lp -> solution

  (* `MinimalZeroOneSolution p` minimizes `p` with all variables constrained to `{0, 1}`. *)
  val MinimalZeroOneSolution : lp -> solution

  (* `MinimalZeroOneSolutionWithBudget budget p` minimizes 0-1 `p` under `budget`. *)
  val MinimalZeroOneSolutionWithBudget : budget -> lp -> solution
end
