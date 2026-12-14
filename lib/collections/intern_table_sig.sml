(* Bijective dense integer interning tables mapping keys to `0 .. count - 1`.

   Area: Data structures and binary *)
signature INTERN_TABLE =
sig
  (* The interned key type. *)
  type key

  (* A mutable bijective interning table mapping `key` <-> dense `int` IDs. *)
  type table

  (* `create hint` allocates an empty interning table sized for roughly `hint` keys.

     Example: `let val t = StringIntern.create 8 val a = StringIntern.intern (t, "foo") val b = StringIntern.intern (t, "foo") in a = b andalso StringIntern.get (t, a) = "foo" end` *)
  val create : int -> table

  (* `intern (t, k)` returns the existing dense ID of `k`, or assigns the next sequential ID. *)
  val intern : table * key -> int

  (* `lookup (t, k)` returns `SOME id` if `k` is interned in `t`, or `NONE`. *)
  val lookup : table * key -> int option

  (* `get (t, id)` returns the key assigned dense ID `id`.

     Raises: `Subscript` if `id < 0` or `id >= count t`. *)
  val get : table * int -> key

  (* `count t` returns the number of distinct keys interned in `t`. *)
  val count : table -> int

  (* `toVector t` snapshots all interned keys in ID order `0 .. count t - 1`. *)
  val toVector : table -> key vector

  (* `fromVector v` constructs an interning table pre-populated with keys of `v` in order. *)
  val fromVector : key vector -> table
end
