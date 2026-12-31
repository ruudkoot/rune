(* NAG Mark 31.1 Chapter M01 sorting, ranking, reordering, and searching
   compatibility facade.

   Implements: NAG_M01 *)
structure NagM01 :> NAG_M01 =
struct
  datatype sort_order = Ascending | Descending

  type tie_method = Rank.tie_method

  fun checkNoNan (v : real vector) : unit =
    if Vector.exists Real.isNan v then raise Domain else ()

  fun realCmp (a : real, b : real) : order =
    if Real.isNan a orelse Real.isNan b then raise Domain
    else Real.compare (a, b)

  fun dirCmp (cmp : 'a * 'a -> order) (ord : sort_order) : 'a * 'a -> order =
    case ord of
      Ascending => cmp
    | Descending => (fn (a, b) => cmp (b, a))

  fun m01ca ord v =
    (checkNoNan v;
     VectorSort.sort (dirCmp Real.compare ord) v)

  val nag_real_sort = m01ca

  fun m01cb ord v =
    VectorSort.sort (dirCmp Int.compare ord) v

  val nag_int_sort = m01cb

  fun m01da ord v =
    case ord of
      Ascending => Rank.orderReal v
    | Descending => (checkNoNan v; Rank.orderBy (fn (a, b) => Real.compare (b, a)) v)

  val nag_real_rank = m01da

  fun m01db ord v =
    Rank.orderBy (dirCmp Int.compare ord) v

  val nag_int_rank = m01db

  fun m01dc ord v =
    Rank.orderBy (dirCmp String.compare ord) v

  val nag_string_rank = m01dc

  val nag_real_ranks = Rank.rankReal
  val nag_rank_by = Rank.rankBy

  val m01ea = Rank.applyPerm
  val nag_reorder_vector = Rank.applyPerm

  fun m01eb (p : int vector, v : int vector) : int vector =
    Rank.applyPerm (p, v)

  val nag_reorder_int_vector = m01eb

  fun m01nb (v : real vector, key : real) : int option =
    if Real.isNan key then raise Domain
    else BinarySearch.find realCmp (v, key)

  val nag_real_bsearch = m01nb

  fun nag_real_lower_bound (v : real vector, key : real) : int =
    if Real.isNan key then raise Domain
    else BinarySearch.lowerBound realCmp (v, key)

  fun m01nc (v : string vector, key : string) : int option =
    BinarySearch.find String.compare (v, key)

  val nag_string_bsearch = m01nc

  val m01za = Rank.invertPerm
  val nag_invert_perm = Rank.invertPerm
  val m01zb = Rank.isValidPerm
  val nag_check_perm = Rank.isValidPerm
end
