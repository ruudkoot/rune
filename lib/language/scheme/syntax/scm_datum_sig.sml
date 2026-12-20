(* Scheme external datum representation and spanned syntax nodes
   (docs/plans/language/scheme.md, M4).

   Covers the full numeric literal tower (exact integers/rationals, binary64
   flonums, exact/inexact complex numbers), bytevectors, pairs, vectors,
   datum label definitions/references for cyclic and shared graphs, and
   source-spanned datum wrappers.

   Area: Compiler and languages *)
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
