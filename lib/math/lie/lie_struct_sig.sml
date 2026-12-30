(* de Graaf structure theory of finite-dimensional Lie algebras (`H110`):
   series, radicals, Killing form, Cartan subalgebras, root spaces, Chevalley
   bases, Levi decomposition, classification, and nilpotent orbits.

   Implements the core algorithms of W. A. de Graaf's *Lie Algebras: Theory and
   Algorithms* over arbitrary exact fields `'k RingCtx.field_ctx`, including
   Dynkin-Kostant / Bala-Carter nilpotent orbit classification.

   Area: Mathematics

   Equivalents: Magma V2.30 `H110` (`Lie Algebras`), `IsLieAlgebra`,
   `DerivedSeries`, `LowerCentralSeries`, `UpperCentralSeries`,
   `SolvableRadical`, `Nilradical`, `KillingMatrix`, `IsSemisimple`,
   `IsReductive`, `IsSolvable`, `IsNilpotent`, `CartanSubalgebra`,
   `RootSpaceDecomposition`, `ChevalleyBasis`, `LeviDecomposition`,
   `SemisimpleType`, `ReductiveType`, `NilpotentOrbits`, `SL2Triple`; GAP
   4.12.1 `SLA`. *)
signature LIE_STRUCT =
sig
  (* ---- Types ---- *)

  (* Explicit Lie-theory resource budget matching `LIE_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxLieDim : int,
    maxRoots : int,
    maxWeylOrder : int,
    maxPbwDegree : int,
    maxWeightDim : int,
    maxKlLength : int,
    maxKmHeight : int
  }

  (* Canonical Cartan name handle (`CARTAN.cartan_name`, refined via `where type`). *)
  type cartan_name

  (* Root datum handle (`ROOT_DATUM.t`, refined via `where type`). *)
  type root_datum

  (* Lie algebra handle (`LIE_ALG.t`, refined via `where type`). *)
  type 'k lie_alg

  (* Lie algebra element row coordinate vector. *)
  type 'k elt = 'k vector

  (* Single nonzero root space `g_alpha` paired with its weight functional `alpha` on the Cartan basis. *)
  type 'k root_space = {
    root : 'k vector,
    basis : 'k elt list
  }

  (* Complete Cartan root-space decomposition `g = H (+) (+) g_alpha`. *)
  type 'k root_decomp = {
    cartanBasis : 'k elt list,
    rootSpaces : 'k root_space list,
    isSplit : bool
  }

  (* Canonical Chevalley basis `{x_alpha, y_alpha, h_i}` of a split semisimple or reductive Lie algebra. *)
  type 'k chevalley_basis = {
    posRootVecs : 'k elt vector,
    negRootVecs : 'k elt vector,
    cartanVecs : 'k elt vector,
    rootDatum : root_datum
  }

  (* Levi decomposition `L = S (+) Rad(L)` with semisimple Levi factor `S` and solvable radical `Rad(L)`. *)
  type 'k levi_decomp = {
    radicalBasis : 'k MatCtx.mat,
    leviBasis : 'k MatCtx.mat,
    leviSubalg : 'k lie_alg,
    radicalSubalg : 'k lie_alg
  }

  (* Jacobson-Morozov `sl_2`-triple `{e, h, f}` satisfying `[h, e] = 2e`, `[h, f] = -2f`, `[e, f] = h`. *)
  type 'k sl2_triple = {
    e : 'k elt,
    h : 'k elt,
    f : 'k elt
  }

  (* Dynkin-Kostant / Bala-Carter nilpotent orbit representative of a semisimple Lie algebra. *)
  type 'k nilpotent_orbit = {
    weightedDynkin : int vector,       (* Weighted Dynkin diagram labels in `{0, 1, 2}` on simple roots. *)
    balaCarterLabel : string,          (* Standard Bala-Carter classification label (e.g. `"A2"`, `"A2+A1"`). *)
    triple : 'k sl2_triple,            (* Representative Jacobson-Morozov `sl_2`-triple `{e, h, f}`. *)
    orbitDim : int,                    (* Dimension of the adjoint nilpotent orbit `G . e`. *)
    partitionOpt : int list option     (* Jordan partition for classical types `A_n`, `B_n`, `C_n`, `D_n`. *)
  }

  (* ---- Jacobi check, series, radicals, and Killing form ---- *)

  (* `isLieAlgebra (ctx, table)` checks exact skew-symmetry (`table[i][i] = 0`, `table[i][j] = -table[j][i]`) and the Jacobi identity.

     Equivalents: Magma V2.30 `IsLieAlgebra`. *)
  val isLieAlgebra : 'k RingCtx.field_ctx * 'k vector vector vector -> bool

  (* `derivedSeries l` computes `L^(0) = L, L^(k+1) = [L^(k), L^(k)]` until stabilization.

     Equivalents: Magma V2.30 `DerivedSeries`. *)
  val derivedSeries : 'k lie_alg -> 'k VecSpace.t list

  (* `lowerCentralSeries l` computes `L^0 = L, L^{k+1} = [L, L^k]` until stabilization.

     Equivalents: Magma V2.30 `LowerCentralSeries`. *)
  val lowerCentralSeries : 'k lie_alg -> 'k VecSpace.t list

  (* `upperCentralSeries l` computes `Z_0 = 0, Z_{k+1}/Z_k = Z(L/Z_k)` until stabilization.

     Equivalents: Magma V2.30 `UpperCentralSeries`. *)
  val upperCentralSeries : 'k lie_alg -> 'k VecSpace.t list

  (* `isAbelian l` returns `true` iff `[l, l] = 0`. *)
  val isAbelian : 'k lie_alg -> bool

  (* `isSolvable l` returns `true` iff the derived series of `l` terminates at `0`.

     Equivalents: Magma V2.30 `IsSolvable`. *)
  val isSolvable : 'k lie_alg -> bool

  (* `isNilpotent l` returns `true` iff the lower central series of `l` terminates at `0`.

     Equivalents: Magma V2.30 `IsNilpotent`. *)
  val isNilpotent : 'k lie_alg -> bool

  (* `solvableRadical l` computes the unique maximal solvable ideal `Rad(l)`.

     Equivalents: Magma V2.30 `SolvableRadical`. *)
  val solvableRadical : 'k lie_alg -> 'k VecSpace.t

  (* `nilradical l` computes the unique maximal nilpotent ideal `Nil(l)`.

     Equivalents: Magma V2.30 `Nilradical`. *)
  val nilradical : 'k lie_alg -> 'k VecSpace.t

  (* `killingForm l` returns the symmetric Killing Gram matrix `K_{ij} = tr(ad(e_i) * ad(e_j))`.

     Equivalents: Magma V2.30 `KillingMatrix`. *)
  val killingForm : 'k lie_alg -> 'k MatCtx.mat

  (* `killingEval (l, x, y)` evaluates the Killing form `kappa(x, y) = tr(ad(x) * ad(y))`. *)
  val killingEval : 'k lie_alg * 'k elt * 'k elt -> 'k

  (* `isSemisimple l` decides whether `l` is semisimple (non-degenerate Killing form in char 0, trivial solvable radical in general).

     Equivalents: Magma V2.30 `IsSemisimple`. *)
  val isSemisimple : 'k lie_alg -> bool

  (* `isReductive l` decides whether `Rad(l) = Z(l)` and `l / Z(l)` is semisimple.

     Equivalents: Magma V2.30 `IsReductive`. *)
  val isReductive : 'k lie_alg -> bool

  (* `isSimple l` decides whether `l` is non-abelian with no proper nonzero ideals. *)
  val isSimple : 'k lie_alg -> bool

  (* ---- Cartan subalgebras, root spaces, Levi, Chevalley, and nilpotent orbits ---- *)

  (* `cartanSubalgebra bdg (rng, l)` finds a Cartan subalgebra of `l` via regular-element search, threading `rng` explicitly.

     Equivalents: Magma V2.30 `CartanSubalgebra`. *)
  val cartanSubalgebra : budget -> Random.gen * 'k lie_alg -> 'k VecSpace.t * Random.gen

  (* `cartanSubalgebraDet bdg l` deterministically computes a Cartan subalgebra over infinite or sufficiently large fields.

     Raises: `MathError.Error` with `Unsupported` if the base field is too small for deterministic regular-element search. *)
  val cartanSubalgebraDet : budget -> 'k lie_alg -> 'k VecSpace.t

  (* `isSplitCartan (l, h)` returns `true` iff every element of Cartan subalgebra `h` acts with all eigenvalues in the base field. *)
  val isSplitCartan : 'k lie_alg * 'k VecSpace.t -> bool

  (* `rootSpaceDecomposition bdg (l, h)` decomposes `l` into simultaneous eigenspaces under split Cartan subalgebra `h`.

     Raises: `MathError.Error` with `Domain` if `h` is not a split Cartan subalgebra of `l`.

     Equivalents: Magma V2.30 `RootSpaceDecomposition`. *)
  val rootSpaceDecomposition : budget -> 'k lie_alg * 'k VecSpace.t -> 'k root_decomp

  (* `directSumDecomposition bdg l` decomposes semisimple or reductive `l` into simple and 1-dimensional toral ideals. *)
  val directSumDecomposition : budget -> 'k lie_alg -> 'k lie_alg list

  (* `leviDecomposition bdg l` computes a Levi subalgebra `S` with `l = S (+) Rad(l)` (char 0 via de Graaf's algorithm).

     Raises: `MathError.Error` with `Unsupported` if `l` has no Levi complement in prime characteristic.

     Equivalents: Magma V2.30 `LeviDecomposition`. *)
  val leviDecomposition : budget -> 'k lie_alg -> 'k levi_decomp

  (* `semisimpleType bdg l` identifies the canonical `CARTAN.cartan_name` of split semisimple `l`.

     Raises: `MathError.Error` with `Domain` if `l` is not semisimple or not split.

     Equivalents: Magma V2.30 `SemisimpleType`. *)
  val semisimpleType : budget -> 'k lie_alg -> cartan_name

  (* `reductiveType bdg l` identifies the semisimple Cartan name, central toral dimension, and optional root datum of reductive `l`.

     Raises: `MathError.Error` with `Domain` if `l` is not reductive.

     Equivalents: Magma V2.30 `ReductiveType`. *)
  val reductiveType :
      budget -> 'k lie_alg -> {semisimple : cartan_name, toralDim : int, rootDatumOpt : root_datum option}

  (* `chevalleyBasis bdg (l, h)` computes a canonical Chevalley basis `{x_alpha, y_alpha, h_i}` relative to split Cartan `h`.

     Raises: `MathError.Error` with `Domain` or `Unsupported` if `l` is not split reductive or char `2`/`3` degenerates.

     Equivalents: Magma V2.30 `ChevalleyBasis`. *)
  val chevalleyBasis : budget -> 'k lie_alg * 'k VecSpace.t -> 'k chevalley_basis

  (* `jordanDecomposition (l, x)` computes the abstract Jordan-Chevalley decomposition `x = x_s + x_n` in char-0 semisimple `l`.

     Raises: `MathError.Error` with `Domain` or `Unsupported` if `l` is not char-0 semisimple. *)
  val jordanDecomposition : 'k lie_alg * 'k elt -> {semisimple : 'k elt, nilpotent : 'k elt}

  (* `sl2Triple bdg (l, e)` completes nonzero nilpotent `e` in char-0 semisimple `l` to a Jacobson-Morozov `sl_2`-triple `{e, h, f}`.

     Raises: `MathError.Error` with `Domain` if `e` is zero or not ad-nilpotent.

     Equivalents: Magma V2.30 `SL2Triple`. *)
  val sl2Triple : budget -> 'k lie_alg * 'k elt -> 'k sl2_triple

  (* `weightedDynkinDiagram bdg (l, e)` computes the weighted Dynkin labels in `{0, 1, 2}` for nilpotent element `e`.

     Raises: `MathError.Error` with `Domain` if `e` is not ad-nilpotent or `l` is not split semisimple. *)
  val weightedDynkinDiagram : budget -> 'k lie_alg * 'k elt -> int vector

  (* `nilpotentOrbits bdg l` classifies all nonzero nilpotent orbits of split char-0 semisimple `l` via Dynkin-Kostant / Bala-Carter theory.

     Raises: `MathError.Error` with `Domain`, `Unsupported`, or `Budget`.

     Equivalents: Magma V2.30 `NilpotentOrbits`. *)
  val nilpotentOrbits : budget -> 'k lie_alg -> 'k nilpotent_orbit list
end
