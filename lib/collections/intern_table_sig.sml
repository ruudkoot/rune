(* Bijective dense integer interning tables mapping keys to `0 .. size - 1`.

   Area: Data structures, binary, and I/O *)
signature INTERN_TABLE =
sig
  (* The interned key type. *)
  type key

  (* A mutable bijective interning table mapping `key` <-> dense `int` IDs. *)
  type table

  (* Raised by `lookup` when a key is not interned. *)
  exception NotFound

  (* `new hint` allocates an empty interning table sized for roughly `hint` keys.

     Example: `let val t = StringIntern.new 8 val a = StringIntern.intern (t, "foo") val b = StringIntern.intern (t, "foo") in a = b andalso StringIntern.get (t, a) = "foo" end` *)
  val new : int -> table

  (* `intern (t, k)` returns the existing dense ID of `k`, or assigns the next sequential ID. *)
  val intern : table * key -> int

  (* `find (t, k)` returns `SOME id` if `k` is interned in `t`, or `NONE`. *)
  val find : table * key -> int option

  (* `lookup (t, k)` returns the dense ID assigned to `k` in `t`.

     Raises: `NotFound` if `k` is not interned. *)
  val lookup : table * key -> int

  (* `get (t, id)` returns the key assigned dense ID `id`.

     Raises: `Subscript` if `id < 0` or `id >= size t`. *)
  val get : table * int -> key

  (* `size t` returns the number of distinct keys interned in `t`. *)
  val size : table -> int

  (* `isEmpty t` is `true` iff no keys are interned in `t`. *)
  val isEmpty : table -> bool

  (* `toVector t` snapshots all interned keys in ID order `0 .. size t - 1`. *)
  val toVector : table -> key vector

  (* `fromVector v` constructs an interning table pre-populated with keys of `v` in order. *)
  val fromVector : key vector -> table
end
