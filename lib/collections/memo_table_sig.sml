(* Tables from integers to values that a program may lose at any time: what
   it has computed already, kept as long as there is room.

   Tables belong to a *group*, which holds them to one bound. When an entry
   more would pass it, every table of the group is emptied, and filling them
   begins again. No order of use is kept, since that costs more than most of
   the answers are worth, and tables that answer for each other are never out
   of step.

   A table asks nothing else of a key than that it is not negative. A key of
   two parts is the program's to pack. An answer may depend on nothing that
   its key leaves out.

   Area: Data structures, binary, and I/O

   Implementation: `MEMO_TABLE/layout`. Two arrays, of keys and of values, at
   most two thirds full, searched from the place that a multiplication gives
   to the first free one; a table that was never added to has no storage.
   `find` allocates nothing. The key has the bits of an `int`, so two numbers
   of 31 bits fit where an `int` has 63.

   See also: `LRU_CACHE`, `HASH_TABLE` *)
signature MEMO_TABLE =
sig
  (* Tables that are emptied together. *)
  type group

  (* A table of values of type `'a`. *)
  type 'a table

  (* ---- Groups ---- *)

  (* `group bound` is a group without tables that holds at most `bound`
     entries.

     Raises: `Domain` if `bound < 1`. *)
  val group : int -> group

  (* `bound g` is how many entries the tables of `g` may hold together. *)
  val bound : group -> int

  (* `setBound (g, n)` makes `n` the bound of `g`. The tables are emptied if
     they hold more.

     Raises: `Domain` if `n < 1`. *)
  val setBound : group * int -> unit

  (* `held g` is how many entries the tables of `g` hold together. It is never
     more than `bound g`.

     Example:
       `let
          val g = MemoTable.group 100
          val squares = MemoTable.table (g, ~1)
          val names = MemoTable.table (g, "")
        in
          MemoTable.add (squares, 5, 25); MemoTable.add (names, 5, "five"); MemoTable.held g = 2
        end` *)
  val held : group -> int

  (* `emptied g` is how many times the bound had the tables of `g` emptied. *)
  val emptied : group -> int

  (* `empty g` empties every table of `g`. *)
  val empty : group -> unit

  (* `onEmpty (g, f)` has `f ()` run each time the tables of `g` are emptied,
     by the bound or by `empty`: for what the program keeps in another way and
     may not outlive them. It runs after they are empty, in the order in which
     such functions were given. *)
  val onEmpty : group * (unit -> unit) -> unit

  (* ---- Tables ---- *)

  (* `table (g, none)` is an empty table of the group `g`, which keeps it as
     long as the group lives. `none` is what `find` gives for a key that is
     not there. *)
  val table : group * 'a -> 'a table

  (* `find (t, k)` is the value that `t` has for `k`, or the `none` it was made
     with. A value that is itself `none` cannot be told from one that is not
     there.

     Example:
       `let
          val t = MemoTable.table (MemoTable.group 10, ~1)
        in
          MemoTable.add (t, 5, 25); (MemoTable.find (t, 5), MemoTable.find (t, 6)) = (25, ~1)
        end` *)
  val find : 'a table * int -> 'a

  (* `add (t, k, v)` gives `k` the value `v` in `t`, in place of the one it
     had. If the group is at its bound, all its tables are emptied first.

     Raises: `Domain` if `k < 0`.

     Example:
       `let
          val t = MemoTable.table (MemoTable.group 1, ~1)
        in
          MemoTable.add (t, 5, 25); MemoTable.add (t, 6, 36);
          (MemoTable.find (t, 5), MemoTable.find (t, 6)) = (~1, 36)
        end` *)
  val add : 'a table * int * 'a -> unit

  (* `size t` is how many entries `t` holds. *)
  val size : 'a table -> int
end
