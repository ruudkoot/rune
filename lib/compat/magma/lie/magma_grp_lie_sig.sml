(* Typed Magma V2.30 group of Lie type compatibility facade (`H113`:
   `MagmaGrpLie`), wrapping `GROUP_OF_LIE_TYPE` for Chevalley and twisted
   Steinberg/Suzuki/Ree groups, Bruhat normal forms, orders, and representations.

   Area: Mathematics

   Equivalents: Magma V2.30 `H113` (`Groups of Lie Type`), `GroupOfLieType`,
   `TwistedGroupOfLieType`, `RootDatum`, `BaseRing`, `WeylGroup`, `Order`,
   `FactoredOrder`, `Bruhat`, `StandardRepresentation`,
   `AdjointRepresentation`, `HighestWeightRepresentation`, `FrobeniusMap`,
   `GraphAutomorphism`. *)
signature MAGMA_GRP_LIE =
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
  type root_dtm

  (* Coxeter/Weyl group handle (`COXETER_GROUP.t`, refined via `where type`). *)
  type weyl_grp

  (* Group of Lie type handle (`GROUP_OF_LIE_TYPE.t`, refined via `where type`). *)
  type 'k grp

  (* Group of Lie type element handle (`GROUP_OF_LIE_TYPE.elt`, refined via `where type`). *)
  type 'k elt

  (* Bruhat normal form matching `GROUP_OF_LIE_TYPE.bruhat_form`. *)
  type 'k bruhat_form = {
    u1 : {rootIdx : int, param : 'k} list,
    h : 'k vector,
    w : int vector,
    u2 : {rootIdx : int, param : 'k} list
  }

  (* Group representation handle (`GROUP_OF_LIE_TYPE.grp_rep`, refined via `where type`). *)
  type ('g, 'k) grp_rep

  (* Default Lie-theory resource budget. *)
  val DefaultBudget : budget

  (* ---- Construction, Bruhat normal form, arithmetic, and representations ---- *)

  (* `GroupOfLieType bdg (rd, ctx)` builds the split Chevalley group `G(rd, ctx)`.

     Raises: `MathError.Error` with `Domain` or `Budget`.

     Equivalents: Magma V2.30 `GroupOfLieType`. *)
  val GroupOfLieType : budget -> root_dtm * 'k RingCtx.field_ctx -> 'k grp

  (* `GroupOfLieTypeByName bdg (name, ctx)` builds the adjoint split Chevalley group for Cartan name `name`. *)
  val GroupOfLieTypeByName : budget -> string * 'k RingCtx.field_ctx -> 'k grp

  (* `TwistedGroupOfLieType bdg (rd, ctx, fieldAuto, autoOrder)` builds a twisted Steinberg, Suzuki, or Ree group.

     Equivalents: Magma V2.30 `TwistedGroupOfLieType`. *)
  val TwistedGroupOfLieType : budget -> root_dtm * 'k RingCtx.field_ctx * ('k -> 'k) * int -> 'k grp

  (* `GroupOfLieTypeFinite bdg (rd, ffCtx)` builds split or twisted `G(rd, F_q)` over finite field `ffCtx`. *)
  val GroupOfLieTypeFinite : budget -> root_dtm * 'k RingCtx.finite_field_ctx -> 'k grp

  (* `RootDatum g` returns the underlying `ROOT_DATUM.t` of `g`. *)
  val RootDatum : 'k grp -> root_dtm

  (* `BaseRing g` returns the base `RingCtx.field_ctx` of `g`. *)
  val BaseRing : 'k grp -> 'k RingCtx.field_ctx

  (* `WeylGroup g` returns the Weyl group of `g`. *)
  val WeylGroup : 'k grp -> weyl_grp

  (* `Identity g` returns the identity element `1` of `g`. *)
  val Identity : 'k grp -> 'k elt

  (* `RootSubgroupElement (g, rootIdx, tVal)` builds Steinberg generator `x_{rootIdx}(tVal)`. *)
  val RootSubgroupElement : 'k grp * int * 'k -> 'k elt

  (* `TorusElement (g, coords)` builds torus element `h(coords)` in `g`. *)
  val TorusElement : 'k grp * 'k vector -> 'k elt

  (* `WeylElement (g, word)` builds extended Weyl element `n_w` for 1-based Coxeter word `word`. *)
  val WeylElement : 'k grp * int vector -> 'k elt

  (* `Bruhat (g, x)` returns `(u1, h, w, u2)` for the canonical Bruhat normal form of `x`.

     Equivalents: Magma V2.30 `Bruhat`. *)
  val Bruhat : 'k grp * 'k elt -> 'k bruhat_form

  (* `Mul bdg (g, x, y)` multiplies `x * y` in canonical Bruhat normal form. *)
  val Mul : budget -> 'k grp * 'k elt * 'k elt -> 'k elt

  (* `Inv bdg (g, x)` computes `x^-1` in canonical Bruhat normal form. *)
  val Inv : budget -> 'k grp * 'k elt -> 'k elt

  (* `Order (g, q)` computes exact `|G(F_q)|`. *)
  val Order : 'k grp * IntInf.int -> IntInf.int

  (* `FactoredOrder (g, q)` computes the prime-power factorization of `|G(F_q)|`. *)
  val FactoredOrder : 'k grp * IntInf.int -> (IntInf.int * int) list

  (* `StandardRepresentation bdg g` constructs the standard representation of `g`. *)
  val StandardRepresentation : budget -> 'k grp -> ('k elt, 'k) grp_rep

  (* `AdjointRepresentation bdg g` constructs the adjoint representation of `g`. *)
  val AdjointRepresentation : budget -> 'k grp -> ('k elt, 'k) grp_rep

  (* `HighestWeightRepresentation bdg (g, lambda)` constructs the highest-weight representation for dominant `lambda`. *)
  val HighestWeightRepresentation :
      budget -> 'k grp * IntInf.int vector -> (('k elt, 'k) grp_rep, int) MathError.decision

  (* `FrobeniusMap (g, fieldAuto)` constructs the Frobenius endomorphism induced by `fieldAuto`. *)
  val FrobeniusMap : 'k grp * ('k -> 'k) -> ('k elt, 'k elt) MathMap.hom

  (* `GraphAutomorphism (g, perm)` constructs the diagram automorphism induced by `perm`. *)
  val GraphAutomorphism : 'k grp * Perm.t -> ('k elt, 'k elt) MathMap.hom
end
