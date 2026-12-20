(* Dense integer-keyed mutable stamp table, keeping bucket-array backing
   storage for O(1) session storage swaps and O(min(range, buckets)) range
   operations while avoiding flat-build collisions with `lib/collections`.

   Area: Compiler and languages *)
signature STAMP_TABLE =
sig
  (* Mutable dense stamp-keyed map supporting O(1) session storage swaps and range rollback. *)
  type 'a table

  (* Opaque snapshot of a table's backing storage for session switching. *)
  type 'a storage

  (* `table cap` allocates a fresh stamp table with initial bucket capacity `cap`. *)
  val table : int -> 'a table

  (* `find (t, k)` returns `SOME v` if stamp `k` is bound in `t`, or `NONE`.

     Example: `let val t = StampTable.table 8 in StampTable.insert (t, 3, "x"); StampTable.find (t, 3) end = SOME "x"` *)
  val find : 'a table * int -> 'a option

  (* `insert (t, k, v)` binds or overwrites stamp `k` in place with `v`. *)
  val insert : 'a table * int * 'a -> unit

  (* `remove (t, k)` removes stamp `k` from `t` if present. *)
  val remove : 'a table * int -> unit

  (* `clear t` removes all entries from `t`. *)
  val clear : 'a table -> unit

  (* `app f t` invokes `f (k, v)` for each binding in `t`. *)
  val app : (int * 'a -> unit) -> 'a table -> unit

  (* `update (t, k, f)` sets stamp `k` to `f (find (t, k))` in a single bucket lookup. *)
  val update : 'a table * int * ('a option -> 'a) -> unit

  (* `bump (t, k)` increments the integer count at stamp `k` (initializing to `1` if absent). *)
  val bump : int table * int -> unit

  (* `copy t` returns an independent shallow copy of `t` with fresh buckets and binding cells. *)
  val copy : 'a table -> 'a table

  (* `restore (dst, src)` replaces `dst`'s contents in place from `src` without sharing buckets or cells. *)
  val restore : 'a table * 'a table -> unit

  (* `saveStorage t` captures `t`'s backing storage handle in O(1). *)
  val saveStorage : 'a table -> 'a storage

  (* `restoreStorage (t, st)` swaps `t`'s backing storage handle to `st` in O(1). *)
  val restoreStorage : 'a table * 'a storage -> unit

  (* `removeRange (t, lo, hi)` removes all stamps `k` with `lo <= k < hi`. *)
  val removeRange : 'a table * int * int -> unit

  (* `copyRange (t, lo, hi)` returns a fresh table holding all bindings in `t` with `lo <= k < hi`. *)
  val copyRange : 'a table * int * int -> 'a table
end

(* Implements: STAMP_TABLE *)
structure StampTable :> STAMP_TABLE =
struct
  type 'a table = {buckets : (int * 'a ref) list array ref, count : int ref}
  type 'a storage = (int * 'a ref) list array * int

  fun table n =
    let
      fun pow2 s = if s >= n then s else pow2 (2 * s)
    in
      {buckets = ref (Array.array (pow2 16, [])), count = ref 0}
    end

  fun copy ({buckets, count} : 'a table) : 'a table =
    {buckets = ref (Array.tabulate (Array.length (!buckets), fn i =>
       List.map (fn (k, cell) => (k, ref (!cell))) (Array.sub (!buckets, i)))), count = ref (!count)}

  fun restore ({buckets, count} : 'a table, source : 'a table) =
    let val cloned = copy source
    in buckets := !(#buckets cloned); count := !(#count cloned) end

  fun saveStorage ({buckets, count} : 'a table) : 'a storage = (!buckets, !count)
  fun restoreStorage ({buckets, count} : 'a table, (saved, size) : 'a storage) =
    (buckets := saved; count := size)

  fun slot (buckets, k) = k mod Array.length buckets

  fun lookup ([], _) = NONE
    | lookup ((k', r) :: rest, k : int) = if k = k' then SOME r else lookup (rest, k)

  fun find ({buckets, ...} : 'a table, k) =
    let val b = !buckets
    in
      case lookup (Array.sub (b, slot (b, k)), k) of
        SOME r => SOME (!r)
      | NONE => NONE
    end

  (* twice the buckets once there are twice as many keys *)
  fun grow ({buckets, count} : 'a table) =
    if !count <= 2 * Array.length (!buckets) then ()
    else
      let
        val old = !buckets
        val new = Array.array (2 * Array.length old, [])
      in
        Array.app (List.app (fn e as (k, _) =>
                               let val i = slot (new, k) in Array.update (new, i, e :: Array.sub (new, i)) end))
                  old;
        buckets := new
      end

  fun insert (t as {buckets, count} : 'a table, k, v) =
    let
      val b = !buckets
      val i = slot (b, k)
    in
      case lookup (Array.sub (b, i), k) of
        SOME r => r := v
      | NONE => (Array.update (b, i, (k, ref v) :: Array.sub (b, i)); count := !count + 1; grow t)
    end

  fun remove ({buckets, count} : 'a table, k) =
    let
      val b = !buckets
      val i = slot (b, k)
      fun drop ([], acc, found) = (List.rev acc, found)
        | drop ((e as (k', _)) :: rest, acc, found) =
            if k' = k then drop (rest, acc, true)
            else drop (rest, e :: acc, found)
      val (kept, found) = drop (Array.sub (b, i), [], false)
    in
      if found then (Array.update (b, i, kept); count := !count - 1) else ()
    end

  fun clear ({buckets, count} : 'a table) =
    (buckets := Array.array (Array.length (!buckets), []); count := 0)

  fun app f ({buckets, ...} : 'a table) =
    Array.app (List.app (fn (k, r) => f (k, !r))) (!buckets)

  fun update (t as {buckets, count} : 'a table, k, f) =
    let
      val b = !buckets
      val i = slot (b, k)
    in
      case lookup (Array.sub (b, i), k) of
        SOME r => r := f (SOME (!r))
      | NONE => (Array.update (b, i, (k, ref (f NONE)) :: Array.sub (b, i)); count := !count + 1; grow t)
    end

  fun bump (t, k) = update (t, k, fn SOME n => n + 1 | NONE => 1)

  (* key by key where the range is the smaller, else bucket by bucket *)
  fun removeRange ({buckets, count} : 'a table, lo, hi) =
    let
      val b = !buckets
      fun out i =
        let
          val (gone, kept) = List.partition (fn (k, _) => k >= lo andalso k < hi) (Array.sub (b, i))
        in
          case gone of
            [] => ()
          | _ => (Array.update (b, i, kept); count := !count - List.length gone)
        end
      fun keys k = if k >= hi then () else (out (slot (b, k)); keys (k + 1))
      fun all i = if i >= Array.length b then () else (out i; all (i + 1))
    in
      if hi <= lo then () else if hi - lo < Array.length b then keys lo else all 0
    end

  (* key by key where the range is the smaller, else bucket by bucket *)
  fun copyRange (source as {buckets, ...} : 'a table, lo, hi) : 'a table =
    let
      val t = table 16
      val b = !buckets
      fun bucket i = List.app (fn (k, cell) => if k >= lo andalso k < hi then insert (t, k, !cell) else ()) (Array.sub (b, i))
      fun keys k = if k >= hi then () else ((case find (source, k) of SOME v => insert (t, k, v) | NONE => ()); keys (k + 1))
      fun all i = if i >= Array.length b then () else (bucket i; all (i + 1))
    in
      (if hi <= lo then () else if hi - lo < Array.length b then keys lo else all 0); t
    end
end
