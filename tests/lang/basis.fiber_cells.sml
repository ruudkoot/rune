(* Fiber: the cell that is filled once, as the documentation of FIBER has
   it, and a computation written over such cells: each Fibonacci number is
   the sum that a fiber makes of the two before, which it may have to wait
   for. Where the program runs one fiber alone, spawn raises, and what the
   fiber would have done is done at once: the cells are then filled in an
   order that asks for no wait, and the program prints the same. *)
datatype 'a state = Empty of 'a Fiber.wait list | Full of 'a
fun read c =
  let val k = Atomic.ticket c
  in case Atomic.value k of
       Full x => x
     | Empty ws =>
         let val w = Fiber.wait ()
         in if Atomic.compareAndSet (c, k, Empty (w :: ws)) then Fiber.park w
            else read c
         end
  end
fun fill (c, x) =
  case Atomic.exchange (c, Full x) of
    Empty ws => List.app (fn w => ignore (Fiber.unpark (w, x))) ws
  | Full _ => ()

fun spawn f = ignore (Fiber.spawn f) handle Fail _ => f ()

val n = 80
val cells : IntInf.int state Atomic.t vector =
  Vector.tabulate (n + 1, fn _ => Atomic.new (Empty []))
fun cell i = Vector.sub (cells, i)
fun work i =
  let val a = read (cell (i - 1)) and b = read (cell (i - 2))
  in fill (cell i, a + b) end
val () = fill (cell 0, 0)
val () = fill (cell 1, 1)
fun each i = if i > n then () else (spawn (fn () => work i); each (i + 1))
val () = each 2
val () = print (IntInf.toString (read (cell n)) ^ "\n")

(* many that read one cell, before it is filled where there are fibers *)
val gate : string state Atomic.t = Atomic.new (Empty [])
val sum = Atomic.new (Empty [])
val total = Atomic.new 0 and left = Atomic.new 50
fun reader () =
  (ignore (Atomic.fetchAdd (total, size (read gate)));
   if Atomic.fetchAdd (left, ~1) = 1 then fill (sum, Atomic.get total) else ())
val several = (ignore (Fiber.spawn (fn () => ())); true) handle Fail _ => false
val () = if several then () else fill (gate, "four")
val () = List.app (fn _ => spawn reader) (List.tabulate (50, fn i => i))
val () = if several then (Fiber.yield (); fill (gate, "four")) else ()
val () = print (Int.toString (read sum) ^ "\n")
