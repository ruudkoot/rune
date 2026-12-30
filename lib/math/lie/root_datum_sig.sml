(* Split, twisted, extended, and non-reduced crystallographic root data
   (`H107`) with explicit isogeny lattices, fundamental groups, duality, and
   `MathMap` morphisms.

   Supports adjoint, simply connected, and custom intermediate sublattice
   isogenies, twisted diagram automorphisms (`2A_n`, `2D_n`, `3D_4`, `2E_6`,
   `2B_2`, `2G_2`, `2F_4`), toral extensions (`GL_n`), and non-reduced `BC_n`
   root data.

   Area: Mathematics

   Equivalents: Magma V2.30 `H107` (`Root Data`), `RootDatum`,
   `TwistedRootDatum`, `ToralRootDatum`, `ExtendedRootDatum`, `IsogenyType`,
   `IsAdjoint`, `IsSimplyConnected`, `IsTwisted`, `IsReduced`, `Dual`,
   `FundamentalGroup`, `IsogenyGroup`, `CoisogenyGroup`, `DirectSum`,
   `IsIsomorphic`, `IsIsogenous`. *)
signature ROOT_DATUM =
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

  (* Coxeter/Cartan system handle (`CARTAN.t`, refined via `where type`). *)
  type cartan_t

  (* Canonical Cartan name handle (`CARTAN.cartan_name`, refined via `where type`). *)
  type cartan_name

  (* Root system handle (`ROOT_SYS.t`, refined via `where type`). *)
  type root_sys

  (* Isogeny specification selecting the character lattice `X` between root lattice `Q` and weight lattice `P`. *)
  datatype isogeny_type =
      Adjoint                    (* Adjoint root datum (`X = Q`, trivial center, maximal fundamental group). *)
    | SC                         (* Simply connected root datum (`X = P`, trivial fundamental group). *)
    | CustomIsogeny of IntMat.t  (* Intermediate sublattice `Q <= X <= P` given by row basis matrix in weight coordinates. *)

  (* Twist specification for split vs twisted root data (`2A_n`, `2D_n`, `3D_4`, `2E_6`, `2B_2`, `2G_2`, `2F_4`). *)
  datatype twist_spec =
      Split                                    (* Untwisted split root datum (trivial diagram action). *)
    | Twisted of {order : int, perm : Perm.t}  (* Twisted root datum with diagram automorphism `perm` of order `2` or `3`. *)

  (* Immutable crystallographic root datum `(X, Phi, Y, Phi^v)`. *)
  type t

  (* Morphism of root data induced by a lattice homomorphism `phi : X_1 -> X_2` and dual `phi^* : Y_2 -> Y_1`. *)
  type datum_hom = {
    domain : t,
    codomain : t,
    weightMap : (IntInf.int vector, IntInf.int vector) MathMap.hom,
    coweightMap : (IntInf.int vector, IntInf.int vector) MathMap.hom,
    matrix : IntMat.t,
    isIsogeny : bool
  }

  (* ---- Construction and transforms ---- *)

  (* `fromName bdg (text, isog)` builds a root datum from Cartan name `text` (including twisted prefixes like `"2A3"` or `"3D4"`) and `isog`.

     Raises: `MathError.Error` with `Domain` or `Budget` on non-crystallographic, invalid, or oversized types.

     Equivalents: Magma V2.30 `RootDatum`. *)
  val fromName : budget -> string * isogeny_type -> t

  (* `fromCartan bdg (c, isog)` builds a split root datum from finite crystallographic `c` and isogeny `isog`.

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val fromCartan : budget -> cartan_t * isogeny_type -> t

  (* `fromCartanMatrix bdg (mat, isog)` builds a split root datum from finite Cartan matrix `mat` and isogeny `isog`.

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val fromCartanMatrix : budget -> IntMat.t * isogeny_type -> t

  (* `fromRootsAndCoroots bdg {simpleRoots, simpleCoroots}` builds a root datum from integral matrices `A, B` with `A * B^T` a finite Cartan matrix.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget`. *)
  val fromRootsAndCoroots : budget -> {simpleRoots : IntMat.t, simpleCoroots : IntMat.t} -> t

  (* `twisted bdg (text, isog, twist)` constructs a twisted root datum (`2A_n`, `2D_n`, `3D_4`, `2E_6`, `2B_2`, `2G_2`, `2F_4`).

     Raises: `MathError.Error` with `Domain` if `twist` does not preserve the Cartan matrix or isogeny lattice.

     Equivalents: Magma V2.30 `TwistedRootDatum`. *)
  val twisted : budget -> string * isogeny_type * twist_spec -> t

  (* `toral d` constructs the pure `d`-dimensional toral root datum (rank `0`, dimension `d`).

     Raises: `MathError.Error` with `Domain` if `d < 0`.

     Equivalents: Magma V2.30 `ToralRootDatum`. *)
  val toral : int -> t

  (* `extended bdg (rd, toralDim)` extends `rd` by a `toralDim`-dimensional central torus (e.g., `GL_n` from `SL_n`).

     Raises: `MathError.Error` with `Domain` if `toralDim < 0`.

     Equivalents: Magma V2.30 `ExtendedRootDatum`. *)
  val extended : budget -> t * int -> t

  (* `nonReducedBC bdg (n, isog)` builds the non-reduced root datum of type `BC_n` (`n >= 1`).

     Raises: `MathError.Error` with `Domain` or `Budget` if `n < 1`. *)
  val nonReducedBC : budget -> int * isogeny_type -> t

  (* `directSum (rd1, rd2)` builds the orthogonal direct sum `rd1 (+) rd2`.

     Equivalents: Magma V2.30 `DirectSum`. *)
  val directSum : t * t -> t

  (* `dual rd` swaps `(X, Phi)` with `(Y, Phi^v)`, exchanging `Adjoint` with `SC` and `B_n` with `C_n`.

     Equivalents: Magma V2.30 `Dual`. *)
  val dual : t -> t

  (* `toAdjoint rd` returns the adjoint root datum in the isogeny class of `rd`. *)
  val toAdjoint : t -> t

  (* `toSimplyConnected rd` returns the simply connected root datum in the isogeny class of `rd`. *)
  val toSimplyConnected : t -> t

  (* `subDatum bdg (rd, rootIndices)` constructs the root subdatum generated by `rootIndices` in the same lattice `X`.

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val subDatum : budget -> t * int list -> t

  (* ---- Inspection, lattices, fundamental group, and twisted invariants ---- *)

  (* `rank rd` returns the semisimple rank (number of simple roots). *)
  val rank : t -> int

  (* `dimension rd` returns the lattice rank `dim X = dim Y >= rank rd`. *)
  val dimension : t -> int

  (* `toralRank rd` returns the central torus rank `dimension rd - rank rd`. *)
  val toralRank : t -> int

  (* `cartan rd` returns the underlying `CARTAN.t` descriptor of `rd`. *)
  val cartan : t -> cartan_t

  (* `cartanName rd` returns the canonical `CARTAN.cartan_name` (including twist metadata). *)
  val cartanName : t -> cartan_name

  (* `cartanMatrix rd` returns the integral Cartan matrix `simpleRoots * simpleCoroots^T`. *)
  val cartanMatrix : t -> IntMat.t

  (* `rootSystem rd` extracts the underlying crystallographic `ROOT_SYS.t`. *)
  val rootSystem : t -> root_sys

  (* `isogenyType rd` returns the `isogeny_type` classification of `rd`.

     Equivalents: Magma V2.30 `IsogenyType`. *)
  val isogenyType : t -> isogeny_type

  (* `isAdjoint rd` returns `true` iff `X` equals the root lattice `Q(Phi)` (on the semisimple part).

     Equivalents: Magma V2.30 `IsAdjoint`. *)
  val isAdjoint : t -> bool

  (* `isSimplyConnected rd` returns `true` iff `X` equals the full weight lattice `P(Phi)`.

     Equivalents: Magma V2.30 `IsSimplyConnected`. *)
  val isSimplyConnected : t -> bool

  (* `isSemisimple rd` returns `true` iff `rank rd = dimension rd`. *)
  val isSemisimple : t -> bool

  (* `isIrreducible rd` returns `true` iff `rd` has positive rank and a single irreducible component. *)
  val isIrreducible : t -> bool

  (* `isReduced rd` returns `true` iff `rd` is reduced (`false` for `BC_n`).

     Equivalents: Magma V2.30 `IsReduced`. *)
  val isReduced : t -> bool

  (* `isSplit rd` returns `true` iff `twistSpec rd = Split`. *)
  val isSplit : t -> bool

  (* `isTwisted rd` returns `true` iff `twistSpec rd` is non-trivial.

     Equivalents: Magma V2.30 `IsTwisted`. *)
  val isTwisted : t -> bool

  (* `twistSpec rd` returns the twist descriptor (`Split` or `Twisted`). *)
  val twistSpec : t -> twist_spec

  (* `twistOrder rd` returns `1` for split data, or `2`/`3` for twisted data. *)
  val twistOrder : t -> int

  (* `twistedRank rd` returns the number of twist orbits of simple roots (relative rank). *)
  val twistedRank : t -> int

  (* `twistedOrbits rd` partitions simple root indices `1..rank rd` into orbits of the twist automorphism. *)
  val twistedOrbits : t -> int list list

  (* `simpleRoots rd` returns the integral `rank x dimension` matrix of simple roots in `X`. *)
  val simpleRoots : t -> IntMat.t

  (* `simpleCoroots rd` returns the integral `rank x dimension` matrix of simple coroots in `Y`. *)
  val simpleCoroots : t -> IntMat.t

  (* `numPosRoots rd` returns the count `N` of positive roots. *)
  val numPosRoots : t -> int

  (* `numRoots rd` returns `2 * numPosRoots rd`. *)
  val numRoots : t -> int

  (* `roots rd` returns all integral root vectors in `X`. *)
  val roots : t -> IntInf.int vector vector

  (* `coroots rd` returns all integral coroot vectors in `Y`. *)
  val coroots : t -> IntInf.int vector vector

  (* `fundamentalGroup rd` computes the algebraic fundamental group `P(Phi) / X` as a finite `AbelianGroup.t`.

     Equivalents: Magma V2.30 `FundamentalGroup`. *)
  val fundamentalGroup : t -> AbelianGroup.t

  (* `isogenyGroup rd` computes the isogeny quotient `X / Z*Phi` as an `AbelianGroup.t`.

     Equivalents: Magma V2.30 `IsogenyGroup`. *)
  val isogenyGroup : t -> AbelianGroup.t

  (* `coisogenyGroup rd` computes the coisogeny quotient `Y / Z*Phi^v` (isomorphic to the center) as an `AbelianGroup.t`.

     Equivalents: Magma V2.30 `CoisogenyGroup`. *)
  val coisogenyGroup : t -> AbelianGroup.t

  (* `lieConstantN (rd, i, j)` returns the Chevalley structure constant `N_{alpha_i, alpha_j}` for root indices `i, j`. *)
  val lieConstantN : t * int * int -> IntInf.int

  (* `chevalleySign (rd, i, j)` returns the canonical Chevalley commutator base sign in `{~1, 0, 1}`. *)
  val chevalleySign : t * int * int -> int

  (* ---- Morphisms and isomorphisms (`MathMap`) ---- *)

  (* `homFromMatrix (src, dst, mat)` validates lattice matrix `mat : X_src -> X_dst` and builds a root datum morphism.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `mat` does not preserve roots/coroots. *)
  val homFromMatrix : t * t * IntMat.t -> datum_hom

  (* `identityHom rd` returns the identity morphism on `rd`. *)
  val identityHom : t -> datum_hom

  (* `composeHom (h1, h2)` composes root datum morphisms `h1 : A -> B` and `h2 : B -> C` in diagrammatic order.

     Raises: `MathError.Error` with `Domain` if codomain of `h1` differs from domain of `h2`. *)
  val composeHom : datum_hom * datum_hom -> datum_hom

  (* `isIsomorphic (rd1, rd2)` decides isomorphism of root data, returning `SOME isoHom` if isomorphic else `NONE`.

     Equivalents: Magma V2.30 `IsIsomorphic`. *)
  val isIsomorphic : t * t -> datum_hom option

  (* `isIsogenous (rd1, rd2)` decides isogeny of root data, returning `SOME isogHom` if isogenous else `NONE`.

     Equivalents: Magma V2.30 `IsIsogenous`. *)
  val isIsogenous : t * t -> datum_hom option
end
