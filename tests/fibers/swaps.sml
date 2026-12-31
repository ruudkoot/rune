(* Cells that fibers of several workers store into at once by each of the
   operations of Atomic, while collections move what is stored: the cells are
   old and what they are given is young, so a store that a minor collection is
   not told of is a cell that holds what another allocation has put there
   since, which was meant for another cell; and the sum of what many fibers
   added at once is what each added. Each operation has cells of its own, 64
   that lie together, since what tells a collection of a store tells it of what
   lies beside it too. *)
val fibers = 6 and rounds = 3000 and each = 64
val ncells = 3 * each
datatype item = Item of {cell : int, n : int, digits : int list}
fun item (cell, n) = Item {cell = cell, n = n, digits = [n mod 10, n div 10 mod 10, n div 100 mod 10]}

val cells = Vector.tabulate (ncells, fn i => Atomic.new (item (i, i)))
val sum = Atomic.new 0 and bad = Atomic.new 0 and swapped = Atomic.new 0 and ended = Atomic.new 0
fun add (c, n) = ignore (Atomic.fetchAdd (c, n))
fun check (i, Item {cell, n, digits}) =
  if cell = i andalso digits = [n mod 10, n div 10 mod 10, n div 100 mod 10] then () else add (bad, 1)

fun swap (i, n) =
  let
    val c = Vector.sub (cells, i)
    val k = Atomic.ticket c
  in check (i, Atomic.value k); if Atomic.compareAndSet (c, k, item (i, n)) then add (swapped, 1) else swap (i, n) end
fun one f =
  let
    fun go 0 = add (ended, 1)
      | go n =
          let val i = n mod 3 * each + (n * 7 + f) mod each and j = (n * 5 + f) mod ncells
          in
            (case n mod 3 of
               0 => swap (i, n)
             | 1 => check (i, Atomic.exchange (Vector.sub (cells, i), item (i, n)))
             | _ => Atomic.set (Vector.sub (cells, i), item (i, n)));
            check (j, Atomic.get (Vector.sub (cells, j)));
            add (sum, 1); add (sum, n);
            go (n - 1)
          end
  in go rounds end
val () = List.app (fn f => ignore (Fiber.spawn (fn () => one f))) (List.tabulate (fibers, fn f => f))
fun until f = if f () then () else (Fiber.yield (); until f)
val () = until (fn () => Atomic.get ended = fibers)
val () = Vector.appi (fn (i, c) => check (i, Atomic.get c)) cells
val () = print (Int.toString (Atomic.get bad) ^ " cells were wrong, the sum is "
                ^ (if Atomic.get sum = fibers * (rounds + rounds * (rounds + 1) div 2) then "right" else "wrong")
                ^ ", and " ^ Int.toString (Atomic.get swapped) ^ " swaps came about\n")
