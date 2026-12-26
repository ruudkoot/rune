(* requires: Atomic *)
(* A ticket is for the very value a cell held, whatever that value is made
   of and wherever the ticket goes between the read and the swap: each loop
   below reads a cell for a ticket, works out the next value of the
   ticket's, and swaps, and counts the swaps that fail, of which there are
   none where nothing else stores. The same loop on the values, by
   Runtime.same, has no such promise: a real may be boxed again, and a tuple
   made again. *)
fun line s = print (s ^ "\n")

(* n updates of c, each in one function; ~1 where a swap fails for ever *)
fun updates (c, f, n) =
  let
    fun go (0, failed) = failed
      | go (n, failed) =
          let val k = Atomic.ticket c
          in if Atomic.compareAndSet (c, k, f (Atomic.value k)) then go (n - 1, failed)
             else if failed = 1000 then ~1 else go (n, failed + 1)
          end
  in go (n, 0) end
fun report (name, failed, value) = line (name ^ ": " ^ Int.toString failed ^ " failed, " ^ value)

(* a real that fits the word of a value, and ones that need a box: 2 to the
   20th, and 1.0E200 doubled ten times *)
val c = Atomic.new 1.0
val () = report ("reals", updates (c, fn x => x * 2.0, 20), Real.toString (Atomic.get c))
val c = Atomic.new 1.0E200
val () = report ("large reals", updates (c, fn x => x * 2.0, 10), Real.toString (Atomic.get c))
(* ints at the end of their range, which some machines box *)
val c = Atomic.new (valOf Int.maxInt - 5)
val () = report ("large ints", updates (c, fn x => x + 1, 5), Bool.toString (Atomic.get c = valOf Int.maxInt))
(* a pair of Fibonacci's, taken apart and made again *)
val c = Atomic.new (0, 1)
val () = report ("pairs", updates (c, fn (a, b) => (b, a + b), 20),
                 let val (a, b) = Atomic.get c in Int.toString a ^ " " ^ Int.toString b end)
val c = Atomic.new {low = 1.5, high = 1.0E300}
val () = report ("records of reals", updates (c, fn {low, high} => {low = low + 0.5, high = high}, 3),
                 Real.toString (#low (Atomic.get c)))
val c = Atomic.new ""
val () = report ("strings", updates (c, fn s => s ^ "ab", 3), Atomic.get c)
val c = Atomic.new (fn (x : int) => x)
val () = report ("functions", updates (c, fn f => fn x => f (x + 1), 7), Int.toString (Atomic.get c 0))
val c = Atomic.new []
val () = report ("lists", updates (c, fn xs => length xs :: xs, 4), String.concatWith " " (map Int.toString (Atomic.get c)))

(* the same in a loop of the program's own, with the cell's type known, where
   the compiler knows the most of the value *)
val total = Atomic.new 0.25
fun add (0, failed) = failed
  | add (n, failed) =
      let
        val k = Atomic.ticket total
        val sum = Atomic.value k + 1.0E100
      in
        if Atomic.compareAndSet (total, k, sum) then add (n - 1, failed) else add (n, failed + 1)
      end
val () = report ("a known cell", add (3, 0), Real.toString (Atomic.get total))
val point = Atomic.new (1.0, 2.0)
fun move (0, failed) = failed
  | move (n, failed) =
      let
        val k = Atomic.ticket point
        val (x, y) = Atomic.value k
      in
        if Atomic.compareAndSet (point, k, (x + y, x)) then move (n - 1, failed) else move (n, failed + 1)
      end
val () = report ("a known pair", move (3, 0),
                 let val (x, y) = Atomic.get point in Real.toString x ^ " " ^ Real.toString y end)

(* an array of cells *)
val a = Atomic.Array.array (4, 1.0E10)
fun fill (0, failed) = failed
  | fill (n, failed) =
      let
        val i = n mod 4
        val k = Atomic.Array.ticket (a, i)
      in
        if Atomic.Array.compareAndSet (a, i, k, Atomic.value k * 10.0) then fill (n - 1, failed) else fill (n, failed + 1)
      end
val () = report ("an array", fill (10, 0), String.concatWith " " (List.tabulate (4, fn i => Real.toString (Atomic.Array.get (a, i)))))

(* tickets that travel: in a tuple, a list, a closure, an array, a ref and
   through a function that is given them, with objects made and collections
   between the read and the swap, which move what they are for *)
val cells = List.tabulate (5, fn i => Atomic.new (real i + 0.1, Int.toString i))
val tickets = map (fn c => (c, Atomic.ticket c)) cells
fun garbage 0 = 0 | garbage n = length (List.tabulate (100, fn i => (i, n))) - 100 + garbage (n - 1)
val () = Runtime.collect ()
val () = line ("garbage: " ^ Int.toString (garbage 100))
val () = Runtime.collect ()
val swapped = map (fn (c, k) => let val (x, s) = Atomic.value k in Atomic.compareAndSet (c, k, (x + 1.0, s ^ "!")) end) tickets
val again = map (fn (c, k) => Atomic.compareAndSet (c, k, (0.0, ""))) tickets
val () = line ("swapped: " ^ String.concatWith " " (map Bool.toString swapped))
val () = line ("again: " ^ String.concatWith " " (map Bool.toString again))
val () = line ("held: " ^ String.concatWith " " (map (fn c => let val (x, s) = Atomic.get c in Real.toString x ^ s end) cells))
val c = Atomic.new 1.0E99
val held = ref (Atomic.ticket c)
val stored = Array.array (3, !held)
fun later k = fn x => Atomic.compareAndSet (c, k, x)
val () = line ("later: " ^ Bool.toString (later (Array.sub (stored, 2)) 2.0E99) ^ " " ^ Bool.toString (later (!held) 3.0E99)
               ^ " " ^ Real.toString (Atomic.value (!held)) ^ " " ^ Real.toString (Atomic.get c))

(* the other operations *)
val () = line ("exchanged: " ^ Real.toString (Atomic.exchange (c, 5.0E99)) ^ " " ^ Real.toString (Atomic.get c))
val () = line ("counted: " ^ Int.toString (let val n = Atomic.new 40 val was = Atomic.fetchAdd (n, 2) in was + Atomic.get n end))
