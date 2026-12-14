(* Mutable resizing hash tables without unspecified-order iteration.

   Omits bucket-order traversal by design so hash layouts never leak into
   deterministic outputs across builds or hosts.

   Area: Data structures and binary *)
signature HASH_TABLE =
sig
  (* The table's key type. *)
  type key

  (* A mutable resizing hash table mapping `key` to `'a`. *)
  type 'a table

  (* Raised by `lookup` when a key is absent. *)
  exception NotFound

  (* `create hint` allocates an empty table sized for roughly `hint` entries.

     Example: `let val t = StringTable.create 16 in StringTable.insert (t, "k", 7); StringTable.find (t, "k") = SOME 7 end` *)
  val create : int -> 'a table

  (* `size t` returns the number of live entries in `t`. *)
  val size : 'a table -> int

  (* `isEmpty t` is `true` iff `t` has zero entries. *)
  val isEmpty : 'a table -> bool

  (* `find (t, k)` returns `SOME v` if `k` is bound to `v` in `t`, or `NONE`. *)
  val find : 'a table * key -> 'a option

  (* `lookup (t, k)` returns the value bound to `k` in `t`.

     Raises: `NotFound` if `k` is absent. *)
  val lookup : 'a table * key -> 'a

  (* `member (t, k)` is `true` iff `k` is bound in `t`. *)
  val member : 'a table * key -> bool

  (* `insert (t, k, v)` binds `k` to `v` in `t`, overwriting any previous value. *)
  val insert : 'a table * key * 'a -> unit

  (* `update (t, k, f)` replaces `k`'s binding with `f (find (t, k))` in one lookup. *)
  val update : 'a table * key * ('a option -> 'a) -> unit

  (* `remove (t, k)` removes `k` from `t` and returns its previous value, or `NONE`. *)
  val remove : 'a table * key -> 'a option

  (* `clear t` removes all entries from `t`. *)
  val clear : 'a table -> unit

  (* `copy t` creates an independent shallow copy of `t`. *)
  val copy : 'a table -> 'a table
end
