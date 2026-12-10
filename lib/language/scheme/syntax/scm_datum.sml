(* Scheme external datum representation and spanned syntax nodes
   (docs/plans/language/scheme.md, M4).

   Covers the full numeric literal tower (exact integers/rationals, binary64
   flonums, exact/inexact complex numbers), bytevectors, pairs, vectors,
   datum label definitions/references for cyclic and shared graphs, and
   source-spanned datum wrappers.

   Area: Languages *)
signature SCM_DATUM =
sig
  (* ---- Numeric literals ---- *)

  (* Exact integer or canonical reduced rational `(num, den)` with `den > 1`. *)
  datatype exact_num =
      ExInt of IntInf.int
    | ExRat of IntInf.int * IntInf.int

  (* Real numeric literal: exact integer/rational or inexact binary64 flonum. *)
  datatype real_lit =
      LitExact of exact_num
    | LitInexact of real

  (* Scheme numeric literal: real or rectangular complex `(re, im)`. *)
  datatype num_lit =
      LitReal of real_lit
    | LitComp of real_lit * real_lit

  (* ---- Datums and spanned wrappers ---- *)

  (* Unspanned Scheme datum, including `#n=`/`#n#` graph nodes. *)
  datatype datum =
      DNull
    | DBool of bool
    | DChar of int
    | DStr of string
    | DSym of string
    | DNum of num_lit
    | DBytevec of Word8Vector.vector
    | DPair of datum * datum
    | DVec of datum vector
    | DLabelDef of int * datum
    | DLabelRef of int

  (* Spanned datum node paired with its source span at every level. *)
  datatype spanned_node =
      SNull
    | SBool of bool
    | SChar of int
    | SStr of string
    | SSym of string
    | SNum of num_lit
    | SBytevec of Word8Vector.vector
    | SPair of spanned * spanned
    | SVec of spanned vector
    | SLabelDef of int * spanned
    | SLabelRef of int

  (* A datum node annotated with its source span. *)
  and spanned = Spanned of spanned_node * ScmSource.span

  (* ---- Conversions and structural equality ---- *)

  (* `spanOf sp` returns the source span attached to `sp`. *)
  val spanOf : spanned -> ScmSource.span

  (* `nodeOf sp` returns the underlying node of `sp`. *)
  val nodeOf : spanned -> spanned_node

  (* `toDatum sp` strips all source spans from `sp`. *)
  val toDatum : spanned -> datum

  (* `fromDatum d` wraps `d` with `ScmSource.noSpan` at every node. *)
  val fromDatum : datum -> spanned

  (* `realLitEq (a, b)` tests structural equality of `real_lit` values,
     distinguishing `+0.0` from `-0.0` and treating identically signed NaNs
     as equal. *)
  val realLitEq : real_lit * real_lit -> bool

  (* `numLitEq (a, b)` tests structural equality of `num_lit` values. *)
  val numLitEq : num_lit * num_lit -> bool

  (* `equal (a, b)` tests structural equality of two datums. *)
  val equal : datum * datum -> bool
end

(* Implements: SCM_DATUM *)
structure ScmDatum :> SCM_DATUM =
struct
  datatype exact_num =
      ExInt of IntInf.int
    | ExRat of IntInf.int * IntInf.int

  datatype real_lit =
      LitExact of exact_num
    | LitInexact of real

  datatype num_lit =
      LitReal of real_lit
    | LitComp of real_lit * real_lit

  datatype datum =
      DNull
    | DBool of bool
    | DChar of int
    | DStr of string
    | DSym of string
    | DNum of num_lit
    | DBytevec of Word8Vector.vector
    | DPair of datum * datum
    | DVec of datum vector
    | DLabelDef of int * datum
    | DLabelRef of int

  datatype spanned_node =
      SNull
    | SBool of bool
    | SChar of int
    | SStr of string
    | SSym of string
    | SNum of num_lit
    | SBytevec of Word8Vector.vector
    | SPair of spanned * spanned
    | SVec of spanned vector
    | SLabelDef of int * spanned
    | SLabelRef of int

  and spanned = Spanned of spanned_node * ScmSource.span

  fun spanOf (Spanned (_, sp)) = sp
  fun nodeOf (Spanned (n, _)) = n

  fun toDatum (Spanned (n, _)) =
    case n of
      SNull => DNull
    | SBool b => DBool b
    | SChar c => DChar c
    | SStr s => DStr s
    | SSym s => DSym s
    | SNum v => DNum v
    | SBytevec bv => DBytevec bv
    | SPair (a, d) => DPair (toDatum a, toDatum d)
    | SVec v => DVec (Vector.map toDatum v)
    | SLabelDef (id, d) => DLabelDef (id, toDatum d)
    | SLabelRef id => DLabelRef id

  fun fromDatum (d : datum) : spanned =
    let
      val ns = ScmSource.noSpan
    in
      case d of
        DNull => Spanned (SNull, ns)
      | DBool b => Spanned (SBool b, ns)
      | DChar c => Spanned (SChar c, ns)
      | DStr s => Spanned (SStr s, ns)
      | DSym s => Spanned (SSym s, ns)
      | DNum v => Spanned (SNum v, ns)
      | DBytevec bv => Spanned (SBytevec bv, ns)
      | DPair (a, b) => Spanned (SPair (fromDatum a, fromDatum b), ns)
      | DVec v => Spanned (SVec (Vector.map fromDatum v), ns)
      | DLabelDef (id, x) => Spanned (SLabelDef (id, fromDatum x), ns)
      | DLabelRef id => Spanned (SLabelRef id, ns)
    end

  fun exactEq (ExInt a, ExInt b) = IntInf.compare (a, b) = EQUAL
    | exactEq (ExRat (n1, d1), ExRat (n2, d2)) =
        IntInf.compare (n1, n2) = EQUAL andalso IntInf.compare (d1, d2) = EQUAL
    | exactEq _ = false

  fun realEq (a : real, b : real) : bool =
    if Real.isNan a andalso Real.isNan b then
      Real.signBit a = Real.signBit b
    else
      Real.== (a, b) andalso Real.signBit a = Real.signBit b

  fun realLitEq (LitExact a, LitExact b) = exactEq (a, b)
    | realLitEq (LitInexact a, LitInexact b) = realEq (a, b)
    | realLitEq _ = false

  fun numLitEq (LitReal a, LitReal b) = realLitEq (a, b)
    | numLitEq (LitComp (r1, i1), LitComp (r2, i2)) =
        realLitEq (r1, r2) andalso realLitEq (i1, i2)
    | numLitEq _ = false

  fun bytevecEq (a : Word8Vector.vector, b : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length a
      fun loop i =
        if i >= n then true
        else Word8Vector.sub (a, i) = Word8Vector.sub (b, i) andalso loop (i + 1)
    in
      n = Word8Vector.length b andalso loop 0
    end

  fun equal (a : datum, b : datum) : bool =
    case (a, b) of
      (DNull, DNull) => true
    | (DBool x, DBool y) => x = y
    | (DChar x, DChar y) => x = y
    | (DStr x, DStr y) => x = y
    | (DSym x, DSym y) => x = y
    | (DNum x, DNum y) => numLitEq (x, y)
    | (DBytevec x, DBytevec y) => bytevecEq (x, y)
    | (DPair (a1, d1), DPair (a2, d2)) => equal (a1, a2) andalso equal (d1, d2)
    | (DVec v1, DVec v2) =>
        let
          val n = Vector.length v1
          fun loop i =
            if i >= n then true
            else equal (Vector.sub (v1, i), Vector.sub (v2, i)) andalso loop (i + 1)
        in
          n = Vector.length v2 andalso loop 0
        end
    | (DLabelDef (n1, d1), DLabelDef (n2, d2)) => n1 = n2 andalso equal (d1, d2)
    | (DLabelRef n1, DLabelRef n2) => n1 = n2
    | _ => false
end
