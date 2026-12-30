(* Chevalley and twisted Steinberg, Suzuki, and Ree groups of Lie type `G(K)`
   (`H113`) over arbitrary exact fields `'k RingCtx.field_ctx`.

   Represents elements in canonical Bruhat normal form `u_1 * h * n_w * u_2`
   built from Steinberg generators `x_alpha(t)`, `h_chi(u)`, `n_w` and exact
   Chevalley commutator relations, with Steinberg finite-field orders, standard,
   adjoint, and highest-weight representations, and Frobenius / graph maps.

   Area: Mathematics

   Equivalents: Magma V2.30 `H113` (`Groups of Lie Type`), `GroupOfLieType`,
   `TwistedGroupOfLieType`, `Bruhat`, `Order`, `FactoredOrder`,
   `StandardRepresentation`, `AdjointRepresentation`,
   `HighestWeightRepresentation`, `FrobeniusMap`, `GraphAutomorphism`; GAP
   4.12.1 `SimpleGroup`. *)
signature GROUP_OF_LIE_TYPE =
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

  (* Root datum handle (`ROOT_DATUM.t`, refined via `where type`). *)
  type root_datum

  (* Coxeter/Weyl group handle (`COXETER_GROUP.t`, refined via `where type`). *)
  type coxeter_grp

  (* Group representation handle (`GRP_REP.t`, refined via `where type`). *)
  type ('g, 'k) grp_rep

  (* Single unipotent root-subgroup factor `x_{rootIdx}(param)`. *)
  type 'k root_factor = {
    rootIdx : int,
    param : 'k
  }

  (* Torus element `h(u_1, ..., u_d)` given by nonzero coordinates in `K^*`. *)
  type 'k torus_factor = 'k vector

  (* Canonical Bruhat decomposition `g = u1 * h * n_w * u2` with `u1 in U`, `h in H`, `w in W`, `u2 in U_w`. *)
  type 'k bruhat_form = {
    u1 : 'k root_factor list,
    h : 'k torus_factor,
    w : int vector,
    u2 : 'k root_factor list
  }

  (* Chevalley or twisted group of Lie type `G(K)` over `'k RingCtx.field_ctx`. *)
  type 'k t

  (* Immutable group element stored in canonical Bruhat normal form. *)
  type 'k elt

  (* ---- Construction and inspection ---- *)

  (* `make bdg (rd, ctx)` constructs the split Chevalley group of Lie type `G(rd, ctx)`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `rd` is twisted (use `twisted` or `overFiniteField`).

     Equivalents: Magma V2.30 `GroupOfLieType`. *)
  val make : budget -> root_datum * 'k RingCtx.field_ctx -> 'k t

  (* `fromName bdg (name, ctx)` builds the adjoint split Chevalley group for Cartan name `name` over `ctx`.

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val fromName : budget -> string * 'k RingCtx.field_ctx -> 'k t

  (* `twisted bdg {datum, field, fieldAuto, autoOrder}` builds a twisted Steinberg, Suzuki, or Ree group over `field`.

     Raises: `MathError.Error` with `Domain` if `autoOrder` does not match the twist of `datum`.

     Equivalents: Magma V2.30 `TwistedGroupOfLieType`. *)
  val twisted :
      budget -> {
        datum : root_datum,
        field : 'k RingCtx.field_ctx,
        fieldAuto : 'k -> 'k,
        autoOrder : int
      } -> 'k t

  (* `overFiniteField bdg (rd, ffCtx)` builds split or twisted `G(rd, F_q)` automatically deriving the Frobenius twist when twisted.

     Raises: `MathError.Error` with `Domain` or `Budget` if finite-field degree is incompatible with the twist order. *)
  val overFiniteField : budget -> root_datum * 'k RingCtx.finite_field_ctx -> 'k t

  (* `rootDatum g` returns the underlying `ROOT_DATUM.t` of `g`. *)
  val rootDatum : 'k t -> root_datum

  (* `field g` returns the base `RingCtx.field_ctx` of `g`. *)
  val field : 'k t -> 'k RingCtx.field_ctx

  (* `weylGroup g` returns the Weyl group `W` of `g` as a `COXETER_GROUP.t`. *)
  val weylGroup : 'k t -> coxeter_grp

  (* `rank g` returns the semisimple rank of `g`. *)
  val rank : 'k t -> int

  (* `isTwisted g` returns `true` iff `g` is a twisted Steinberg, Suzuki, or Ree group. *)
  val isTwisted : 'k t -> bool

  (* ---- Steinberg generators, Bruhat normal form, and group arithmetic ---- *)

  (* `identity g` returns the identity element `1` of `g`. *)
  val identity : 'k t -> 'k elt

  (* `rootSubgroupElt (g, rootIdx, tVal)` builds Steinberg root element `x_{rootIdx}(tVal)`.

     Raises: `MathError.Error` with `Domain` if `rootIdx` is out of range. *)
  val rootSubgroupElt : 'k t * int * 'k -> 'k elt

  (* `torusElt (g, coords)` builds torus element `h(coords)` with nonzero coordinates in `K^*`.

     Raises: `MathError.Error` with `DimensionMismatch` or `DivByZero` if length mismatches or any coordinate is `0`. *)
  val torusElt : 'k t * 'k torus_factor -> 'k elt

  (* `weylElt (g, word)` builds extended Weyl-group element `n_w` for 1-based Coxeter word `word`.

     Raises: `MathError.Error` with `Domain` if any word entry is out of range. *)
  val weylElt : 'k t * int vector -> 'k elt

  (* `fromBruhat (g, bf)` validates and normalizes Bruhat decomposition `bf` into a canonical element of `g`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `DivByZero`. *)
  val fromBruhat : 'k t * 'k bruhat_form -> 'k elt

  (* `bruhatForm (g, x)` extracts the unique canonical Bruhat normal form `u1 * h * n_w * u2` of `x`.

     Equivalents: Magma V2.30 `Bruhat`. *)
  val bruhatForm : 'k t * 'k elt -> 'k bruhat_form

  (* `generators g` returns canonical Steinberg generators (`x_i(1)`, `n_i`, and torus generators) of `g`. *)
  val generators : 'k t -> 'k elt list

  (* `equal (g, x, y)` tests exact equality `x = y` via canonical Bruhat normal forms. *)
  val equal : 'k t * 'k elt * 'k elt -> bool

  (* `isIdentity (g, x)` tests whether `x = 1` in `g`. *)
  val isIdentity : 'k t * 'k elt -> bool

  (* `mul bdg (g, x, y)` multiplies `x * y` and collects back into canonical Bruhat normal form via Chevalley relations. *)
  val mul : budget -> 'k t * 'k elt * 'k elt -> 'k elt

  (* `inv bdg (g, x)` computes `x^-1` in canonical Bruhat normal form. *)
  val inv : budget -> 'k t * 'k elt -> 'k elt

  (* `pow bdg (g, x, k)` computes `x^k` in `g`. *)
  val pow : budget -> 'k t * 'k elt * IntInf.int -> 'k elt

  (* `conjugate bdg (g, x, y)` computes `y^-1 * x * y` in `g`. *)
  val conjugate : budget -> 'k t * 'k elt * 'k elt -> 'k elt

  (* `commutator bdg (g, x, y)` computes `x^-1 * y^-1 * x * y` in `g`. *)
  val commutator : budget -> 'k t * 'k elt * 'k elt -> 'k elt

  (* `chevalleyCommutator (g, alphaIdx, tVal, betaIdx, uVal)` expands `[x_alpha(tVal), x_beta(uVal)]` as ordered root factors.

     Raises: `MathError.Error` with `Domain` if `alphaIdx + betaIdx = 0` or indices are out of range. *)
  val chevalleyCommutator : 'k t * int * 'k * int * 'k -> 'k root_factor list

  (* `orderFinite (g, q)` computes the exact Steinberg group order `|G(F_q)|` (including twisted Steinberg, Suzuki, and Ree groups).

     Raises: `MathError.Error` with `Domain` if `q < 2` or incompatible with Suzuki/Ree characteristic.

     Equivalents: Magma V2.30 `Order`. *)
  val orderFinite : 'k t * IntInf.int -> IntInf.int

  (* `factoredOrderFinite (g, q)` computes the prime-power factorization of `orderFinite (g, q)`.

     Equivalents: Magma V2.30 `FactoredOrder`. *)
  val factoredOrderFinite : 'k t * IntInf.int -> (IntInf.int * int) list

  (* `random bdg (rng, drawScalar, g)` samples a random element of `g` threading `rng` explicitly. *)
  val random : budget -> Random.gen * (Random.gen -> 'k * Random.gen) * 'k t -> 'k elt * Random.gen

  (* `groupCtx bdg g` exposes `g` as a first-class `RingCtx.group_ctx` guarded by `bdg`. *)
  val groupCtx : budget -> 'k t -> 'k elt RingCtx.group_ctx

  (* `toString (g, x)` formats `x` in canonical Bruhat Steinberg word notation. *)
  val toString : 'k t * 'k elt -> string

  (* ---- Representations, homomorphisms, and Frobenius / graph maps ---- *)

  (* `standardRepresentation bdg g` constructs the natural/standard finite-dimensional matrix representation of `g`.

     Equivalents: Magma V2.30 `StandardRepresentation`. *)
  val standardRepresentation : budget -> 'k t -> ('k elt, 'k) grp_rep

  (* `adjointRepresentation bdg g` constructs the adjoint representation of `g` on its Chevalley Lie algebra.

     Equivalents: Magma V2.30 `AdjointRepresentation`. *)
  val adjointRepresentation : budget -> 'k t -> ('k elt, 'k) grp_rep

  (* `highestWeightRepresentation bdg (g, lambda)` builds the Weyl/highest-weight representation of `g` for dominant `lambda`.

     Raises: `MathError.Error` with `Domain` if `lambda` is not dominant integral.

     Equivalents: Magma V2.30 `HighestWeightRepresentation`. *)
  val highestWeightRepresentation :
      budget -> 'k t * IntInf.int vector -> (('k elt, 'k) grp_rep, int) MathError.decision

  (* `algebraicHom (src, dst, fieldHom)` lifts field homomorphism `fieldHom : K -> L` to a group homomorphism `G(K) -> G(L)`.

     Raises: `MathError.Error` with `Domain` if `src` and `dst` have incompatible root data. *)
  val algebraicHom : 'k t * 'l t * ('k -> 'l) -> ('k elt, 'l elt) MathMap.hom

  (* `frobeniusMap (g, fieldAuto)` constructs the Frobenius endomorphism induced by field endomorphism `fieldAuto : K -> K`.

     Equivalents: Magma V2.30 `FrobeniusMap`. *)
  val frobeniusMap : 'k t * ('k -> 'k) -> ('k elt, 'k elt) MathMap.hom

  (* `graphAutomorphism (g, perm)` constructs the diagram automorphism of `g` induced by Dynkin permutation `perm`.

     Raises: `MathError.Error` with `Domain` if `perm` is not a valid diagram automorphism of `rootDatum g`.

     Equivalents: Magma V2.30 `GraphAutomorphism`. *)
  val graphAutomorphism : 'k t * Perm.t -> ('k elt, 'k elt) MathMap.hom
end
