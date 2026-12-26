(* Cells whose every operation is one step, for a value that several fibers
   read and write.

   A read of a `ref` and a write that follows it are two steps: a fiber that
   reads a counter, adds to it and writes it back loses what another fiber
   added in between. An operation of this structure is one step, which no
   operation of another fiber falls inside, and the operations on all these
   cells, the elements of an `Array` included, happen in one order that every
   fiber agrees on. Of a `ref` and of an array that two fibers use at once a
   program knows less: a read gives a value that some fiber wrote there, and
   nothing is said of the order in which writes to two cells are seen.

   These cells give the others an order. Whatever a fiber wrote before it
   stored in one, to a `ref` or an array too, is seen by a fiber that has
   read from the cell what was stored: a lock made of one guards the `ref`s
   that it is held for, and a cell set to `true` when a result is ready lets
   whoever reads `true` read the result.

   An update of any other kind reads the cell for a `ticket`, works out the
   new value of the ticket's, and stores it where the cell still holds what
   the ticket is for, or begins again:

       fun update (c, f) =
         let val k = ticket c
         in if compareAndSet (c, k, f (value k)) then () else update (c, f)
         end

   A program that runs one fiber may use these cells too: to it they are
   `ref` cells of another type.

   Area: Concurrency

   Status: extension

   Deviation: `ATOMIC/not-in-the-specification`. The specification says
   nothing of programs that do several things at once. This signature is
   Rune's alone, and a program that uses it is not a portable one.

   See also: `ARRAY`, `RUNTIME.maskInterrupt` *)
signature ATOMIC =
sig
  (* A cell that holds one value.

     It is not a `ref`: `!` and `:=` do not apply to it, so that no use of
     it goes around the operations below, and it has no equality. *)
  type 'a t

  (* `new x` is a new cell that holds `x`. *)
  val new : 'a -> 'a t

  (* `get c` is what `c` holds.

     Example: `get (new 1) = 1` *)
  val get : 'a t -> 'a

  (* `set (c, x)` makes `c` hold `x`.

     Example: `let val c = new 1 in set (c, 2); get c end = 2` *)
  val set : 'a t * 'a -> unit

  (* `exchange (c, x)` makes `c` hold `x`, and is what it held before.

     Example: `let val c = new 1 val old = exchange (c, 2) in (old, get c)
     end = (1, 2)` *)
  val exchange : 'a t * 'a -> 'a

  (* A ticket for what a cell held when it was read, by which
     `compareAndSet` knows whether the cell holds it still.

     The value itself does not say so. Two equal values may be one or two,
     and which they are is no question a program can ask of a `real`, a
     tuple or a function (`RUNTIME.same`): a real read from a cell and
     compared with what the cell holds may be found another each time. *)
  type 'a ticket

  (* `ticket c` reads `c`, as `get` does, and is a ticket for what it
     held. *)
  val ticket : 'a t -> 'a ticket

  (* `value k` is the value that `k` is a ticket for.

     Example: `value (ticket (new 1)) = 1` *)
  val value : 'a ticket -> 'a

  (* `compareAndSet (c, k, x)` makes `c` hold `x` and is `true` where `c`
     holds what `k` is a ticket for; else it changes nothing and is `false`.

     It never fails without cause: where nothing was stored in `c` since
     `ticket c` made `k`, it is `true`. The other way round a cell that was
     changed, and changed back to the same value, may hold what `k` is a
     ticket for again, so `true` does not say that nothing was stored.

     Example: `let val c = new 0.1 val k = ticket c in
     (compareAndSet (c, k, value k + 1.0), compareAndSet (c, k, 0.0)) end =
     (true, false)` *)
  val compareAndSet : 'a t * 'a ticket * 'a -> bool

  (* `fetchAdd (c, n)` adds `n` to the integer that `c` holds, and is what
     `c` held before.

     Raises: `Overflow` when the sum is no `int`; `c` then holds what it
     did.

     Example: `let val c = new 5 val old = fetchAdd (c, ~2) in (old, get c)
     end = (5, 3)` *)
  val fetchAdd : int t * int -> int

  (* Arrays each of whose elements is such a cell, in the space of an
     array. *)
  structure Array :
  sig
    (* An array of cells. It is not an `ARRAY.array`, and has no
       equality. *)
    type 'a array

    (* `array (n, x)` is a new array of `n` cells that each hold `x`.

       Raises: `Size` when `n` is negative or more than `ARRAY.maxLen`. *)
    val array : int * 'a -> 'a array

    (* `length a` is the number of cells of `a`.

       Example: `length (array (3, ())) = 3` *)
    val length : 'a array -> int

    (* `get (a, i)` is what cell `i` of `a` holds; the first is cell 0.

       Raises: `Subscript` when `a` has no cell `i`.

       Example: `get (array (3, #"x"), 2) = #"x"` *)
    val get : 'a array * int -> 'a

    (* `set (a, i, x)` makes cell `i` of `a` hold `x`.

       Raises: `Subscript` when `a` has no cell `i`. *)
    val set : 'a array * int * 'a -> unit

    (* `exchange (a, i, x)` makes cell `i` of `a` hold `x`, and is what it
       held before.

       Raises: `Subscript` when `a` has no cell `i`. *)
    val exchange : 'a array * int * 'a -> 'a

    (* `ticket (a, i)` reads cell `i` of `a`, and is a ticket for what it
       held.

       Raises: `Subscript` when `a` has no cell `i`. *)
    val ticket : 'a array * int -> 'a ticket

    (* `compareAndSet (a, i, k, x)` makes cell `i` of `a` hold `x` and is
       `true` where it holds what `k` is a ticket for; else it changes
       nothing and is `false`.

       Raises: `Subscript` when `a` has no cell `i`. *)
    val compareAndSet : 'a array * int * 'a ticket * 'a -> bool
  end
end
