(* A cell that is full or empty, Haskell's `MVar`: taking its value waits while
   it is empty, and putting one in waits while it is full.

   So it is a value that fibers share, which each takes, changes and puts back
   (`modify`), or a place where one hands values to another.

   Those who wait are served in the order in which they came.

   In a function that foreign code has called back any operation may raise `Fail`,
   as those of a `CHANNEL` may (`concurrent/channel`), and has done nothing then.

   Area: Concurrency

   Status: extension

   See also: `MUTEX`, `CHANNEL` *)
signature MVAR =
sig
  (* A cell for one value of the type `'a`. *)
  type 'a mvar

  (* `empty ()` is a cell without a value. *)
  val empty : unit -> 'a mvar

  (* `new x` is a cell with the value `x`. *)
  val new : 'a -> 'a mvar

  (* `take m` is the value of `m`, which it leaves empty, once it has one.

     Where somebody waits to put a value in, it has that at once.

     Raises: `SML90.Interrupt` where an interrupt comes while it waits.

     Example: `let val m = new 1 val a = take m in put (m, a + 1); take m end = 2` *)
  val take : 'a mvar -> 'a

  (* `put (m, x)` gives `m` the value `x`, once it is empty.

     Raises: `SML90.Interrupt` where an interrupt comes while it waits; `x` is
     not put in then. *)
  val put : 'a mvar * 'a -> unit

  (* `read m` is the value of `m`, once it has one, and leaves it there.

     It is one step, and no `take` with a `put` after it. Where fibers wait, the
     value that is put in goes to all who wait to read one up to the first who
     waits to take one, and to that.

     Raises: `SML90.Interrupt` where an interrupt comes while it waits.

     Example: `let val m = new 1 in (read m, read m) end = (1, 1)` *)
  val read : 'a mvar -> 'a

  (* `modify (m, f)` takes the value `x` of `m` and puts `f x` in.

     Where `f x` raises an exception `x` is put back, whatever exception that is,
     and it is raised.
     While `f` is done the cell is empty, and what others do to it waits, but
     that a `put` of theirs may come before this one's: it is one step where
     all who use the cell put in no more than they took.

     Raises: `SML90.Interrupt` where an interrupt comes while it waits for the
     value.

     Example: `let val m = new 1 in modify (m, fn x => x + 1); read m end = 2` *)
  val modify : 'a mvar * ('a -> 'a) -> unit

  (* `tryTake m` is `SOME` of the value of `m`, which it leaves empty, and
     `NONE` where it has none.

     Example: `let val m = new 1 val a = tryTake m in (a, tryTake m) end = (SOME 1,
     NONE)` *)
  val tryTake : 'a mvar -> 'a option

  (* `tryPut (m, x)` gives `m` the value `x` and is true, or is false where
     it has one.

     Example: `let val m = empty () val a = tryPut (m, 1) in (a, tryPut (m, 2), read
     m) end = (true, false, 1)` *)
  val tryPut : 'a mvar * 'a -> bool
end
