(* R6RS `(rnrs enums)` enumeration universes and enumeration sets
   (docs/plans/language/scheme.md, M7).

   Area: Languages *)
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

(* Implements: SCM_ENUMS *)
structure ScmEnums :> SCM_ENUMS =
struct
  structure V = ScmVal

  datatype 'a enum_res =
      EnumOk of 'a
    | EnumErr of string

  fun dedupPreserve (xs : string list) : string vector * int StringMap.map =
    let
      fun loop ([], _, acc, idxMap) = (Vector.fromList (List.rev acc), idxMap)
        | loop (s :: rest, idx, acc, idxMap) =
            if Option.isSome (StringMap.find (idxMap, s)) then
              loop (rest, idx, acc, idxMap)
            else
              loop (rest, idx + 1, s :: acc, StringMap.insert (idxMap, s, idx))
    in
      loop (xs, 0, [], StringMap.empty)
    end

  fun makeEnumeration (syms : string list) : V.scm_val =
    let
      val (vec, idxMap) = dedupPreserve syms
      val univ = V.EnumUniverse {
        id = V.freshEnumId (),
        symbols = vec,
        indexMap = idxMap
      }
      val bits = Vector.tabulate (Vector.length vec, fn _ => true)
    in
      V.EnumSet (univ, bits)
    end

  fun enumSetUniverse (V.EnumSet (univ as V.EnumUniverse u, _)) =
        EnumOk (V.EnumSet (univ, Vector.tabulate (Vector.length (#symbols u), fn _ => true)))
    | enumSetUniverse _ = EnumErr "enum-set-universe: expected enum-set"

  fun enumSetIndexer (V.EnumSet (V.EnumUniverse u, _)) =
        EnumOk (fn sym => StringMap.find (#indexMap u, sym))
    | enumSetIndexer _ = EnumErr "enum-set-indexer: expected enum-set"

  fun enumSetConstructor (V.EnumSet (univ as V.EnumUniverse u, _)) =
        EnumOk (fn syms =>
          let
            val n = Vector.length (#symbols u)
            val arr = Array.array (n, false)
            fun mark [] = EnumOk (V.EnumSet (univ, Vector.tabulate (n, fn i => Array.sub (arr, i))))
              | mark (s :: rest) =
                  case StringMap.find (#indexMap u, s) of
                    SOME idx => (Array.update (arr, idx, true); mark rest)
                  | NONE => EnumErr ("enum-set-constructor: symbol " ^ s ^ " not in universe")
          in
            mark syms
          end)
    | enumSetConstructor _ = EnumErr "enum-set-constructor: expected enum-set"

  fun enumSetToList (V.EnumSet (V.EnumUniverse u, bits)) =
        let
          val syms = #symbols u
          val n = Vector.length syms
          fun loop (i, acc) =
            if i < 0 then acc
            else if Vector.sub (bits, i) then loop (i - 1, Vector.sub (syms, i) :: acc)
            else loop (i - 1, acc)
        in
          EnumOk (loop (n - 1, []))
        end
    | enumSetToList _ = EnumErr "enum-set->list: expected enum-set"

  fun isEnumSetMember (sym : string, V.EnumSet (V.EnumUniverse u, bits)) =
        (case StringMap.find (#indexMap u, sym) of
           SOME idx => EnumOk (Vector.sub (bits, idx))
         | NONE => EnumOk false)
    | isEnumSetMember _ = EnumErr "enum-set-member?: expected enum-set"

  fun isEnumSetSubset (V.EnumSet (V.EnumUniverse u1, b1), V.EnumSet (V.EnumUniverse u2, b2)) =
        let
          val syms1 = #symbols u1
          val univSubset =
            Vector.all (fn s => Option.isSome (StringMap.find (#indexMap u2, s))) syms1
          val elemsSubset =
            let
              val n = Vector.length syms1
              fun loop i =
                if i >= n then true
                else if Vector.sub (b1, i) then
                  case StringMap.find (#indexMap u2, Vector.sub (syms1, i)) of
                    SOME j => Vector.sub (b2, j) andalso loop (i + 1)
                  | NONE => false
                else loop (i + 1)
            in
              loop 0
            end
        in
          EnumOk (univSubset andalso elemsSubset)
        end
    | isEnumSetSubset _ = EnumErr "enum-set-subset?: expected enum-sets"

  fun isEnumSetEq (s1, s2) =
    case (isEnumSetSubset (s1, s2), isEnumSetSubset (s2, s1)) of
      (EnumOk true, EnumOk true) => EnumOk true
    | (EnumOk _, EnumOk _) => EnumOk false
    | (EnumErr m, _) => EnumErr m
    | (_, EnumErr m) => EnumErr m

  fun sameUniverseOp (who : string, f : bool * bool -> bool,
                      V.EnumSet (univ1 as V.EnumUniverse u1, b1),
                      V.EnumSet (V.EnumUniverse u2, b2)) =
        if #id u1 <> #id u2 then
          EnumErr (who ^ ": enum-sets must belong to the same universe")
        else
          EnumOk (V.EnumSet (univ1, Vector.tabulate (Vector.length b1, fn i =>
            f (Vector.sub (b1, i), Vector.sub (b2, i)))))
    | sameUniverseOp (who, _, _, _) = EnumErr (who ^ ": expected enum-sets")

  fun enumSetUnion (a, b) = sameUniverseOp ("enum-set-union", fn (x, y) => x orelse y, a, b)
  fun enumSetIntersection (a, b) = sameUniverseOp ("enum-set-intersection", fn (x, y) => x andalso y, a, b)
  fun enumSetDifference (a, b) = sameUniverseOp ("enum-set-difference", fn (x, y) => x andalso not y, a, b)

  fun enumSetComplement (V.EnumSet (univ, bits)) =
        EnumOk (V.EnumSet (univ, Vector.map not bits))
    | enumSetComplement _ = EnumErr "enum-set-complement: expected enum-set"

  fun enumSetProjection (V.EnumSet (V.EnumUniverse u1, b1), V.EnumSet (univ2 as V.EnumUniverse u2, _)) =
        let
          val syms2 = #symbols u2
          val n2 = Vector.length syms2
          val outBits =
            Vector.tabulate (n2, fn j =>
              let val s = Vector.sub (syms2, j) in
                case StringMap.find (#indexMap u1, s) of
                  SOME i => Vector.sub (b1, i)
                | NONE => false
              end)
        in
          EnumOk (V.EnumSet (univ2, outBits))
        end
    | enumSetProjection _ = EnumErr "enum-set-projection: expected enum-sets"
end
