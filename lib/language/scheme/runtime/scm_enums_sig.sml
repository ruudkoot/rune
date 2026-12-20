(* R6RS `(rnrs enums)` enumeration universes and enumeration sets
   (docs/plans/language/scheme.md, M7).

   Area: Compiler and languages *)
signature SCM_ENUMS =
sig
  (* Result of an enumeration operation: either a value or an error message. *)
  datatype 'a enum_res =
      EnumOk of 'a
    | EnumErr of string

  (* `makeEnumeration syms` creates an enumeration set over the universe `syms`. *)
  val makeEnumeration : string list -> ScmVal.scm_val

  (* `enumSetUniverse s` returns the full universe set containing `s`. *)
  val enumSetUniverse : ScmVal.scm_val -> ScmVal.scm_val enum_res

  (* `enumSetIndexer s` returns the symbol-to-index lookup function for `s`. *)
  val enumSetIndexer : ScmVal.scm_val -> (string -> int option) enum_res

  (* `enumSetConstructor s` returns a constructor function for subsets of `s`'s universe. *)
  val enumSetConstructor : ScmVal.scm_val -> (string list -> ScmVal.scm_val enum_res) enum_res

  (* `enumSetToList s` returns the ordered list of symbol names in `s`. *)
  val enumSetToList : ScmVal.scm_val -> string list enum_res

  (* `isEnumSetMember (sym, s)` tests whether `sym` belongs to `s`. *)
  val isEnumSetMember : string * ScmVal.scm_val -> bool enum_res

  (* `isEnumSetSubset (a, b)` tests whether `a` is a subset of `b`. *)
  val isEnumSetSubset : ScmVal.scm_val * ScmVal.scm_val -> bool enum_res

  (* `isEnumSetEq (a, b)` tests whether `a` and `b` have equal universes and members. *)
  val isEnumSetEq : ScmVal.scm_val * ScmVal.scm_val -> bool enum_res

  (* `enumSetUnion (a, b)` returns the union of compatible enumeration sets `a` and `b`. *)
  val enumSetUnion : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val enum_res

  (* `enumSetIntersection (a, b)` returns the intersection of `a` and `b`. *)
  val enumSetIntersection : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val enum_res

  (* `enumSetDifference (a, b)` returns elements of `a` not in `b`. *)
  val enumSetDifference : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val enum_res

  (* `enumSetComplement s` returns the complement of `s` within its universe. *)
  val enumSetComplement : ScmVal.scm_val -> ScmVal.scm_val enum_res

  (* `enumSetProjection (a, b)` projects `a` onto the universe of `b`. *)
  val enumSetProjection : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val enum_res
end
