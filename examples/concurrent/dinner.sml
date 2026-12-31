(* Five philosophers at a table with five forks, who eat with two. Each takes the
   fork on the left and the one on the right in one transaction, and waits
   while either is taken: so nobody sits with one fork for ever, and nobody
   thought of an order in which to take them.

   An actor hears of every plate and makes out the bill. *)
datatype word = Plate of int | Bill of (int list) Promise.promise

val seats = 5 and plates = 40
val forks = Vector.tabulate (seats, fn _ => Stm.new true)

fun eat seat =
  let
    val left = Vector.sub (forks, seat) and right = Vector.sub (forks, (seat + 1) mod seats)
    fun take (t, fork) = if Stm.read (t, fork) then Stm.write (t, fork, false) else Stm.retry t
  in
    Stm.atomically (fn t => (take (t, left); take (t, right)));
    Fiber.yield ();
    Stm.atomically (fn t => (Stm.write (t, left, true); Stm.write (t, right, true)))
  end

fun waiter self =
  let
    fun serve counts =
      case Actor.receive self of
        Plate seat => serve (List.tabulate (seats, fn i => List.nth (counts, i) + (if i = seat then 1 else 0)))
      | Bill answer => Promise.fulfil (answer, counts)
  in serve (List.tabulate (seats, fn _ => 0)) end

val () =
  let
    val waiter = Actor.spawn waiter
    fun dine seat = List.app (fn _ => (eat seat; Actor.send (waiter, Plate seat))) (List.tabulate (plates, fn i => i))
    val () = Scope.run (fn table => List.app (fn seat => Scope.fork (table, fn () => dine seat)) (List.tabulate (seats, fn i => i)))
    val bill = Promise.new ()
  in
    Actor.send (waiter, Bill bill);
    print ("plates: " ^ String.concatWith " " (List.map Int.toString (Promise.await bill)) ^ "\n");
    print ("forks on the table: "
           ^ Int.toString (Stm.atomically (fn t => Vector.foldl (fn (fork, n) => if Stm.read (t, fork) then n + 1 else n) 0 forks)) ^ "\n")
  end
