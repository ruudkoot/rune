(* rt.race: what a read of a cell gives that somebody else writes meanwhile
   (docs/ir.md, What fibers share). One fiber runs here, and `other` is what
   another might do between two of its steps: a function the compiler does
   not know, called at that place. Each shape is one that a rule of the
   contract keeps, and gives what the steps give in the order they are
   written. *)
fun line s = print (s ^ "\n")
val int = Int.toString
val other : (unit -> unit) ref = ref (fn () => ())
fun meanwhile f = other := f
fun step () = !other ()

(* a store that writes back what was read is made: what the other wrote
   between is gone *)
fun writeBack (a : int ref, b : int ref) =
  let val x = !a
  in step (); b := 1; a := x end
val a = ref 5 and b = ref 0
val () = meanwhile (fn () => a := 6)
val () = (writeBack (a, b); line ("written back: " ^ int (!a) ^ " " ^ int (!b)))

(* a read after the other's step is a read of its own, and one before a
   later write does not see that write *)
fun reads (a : int ref) =
  let
    val x = !a
    val () = step ()
    val y = !a
    val () = a := 100
  in (x, y, !a) end
val () = meanwhile (fn () => a := !a + 1)
val () = line (let val (x, y, z) = reads a in "read again: " ^ int x ^ " " ^ int y ^ " " ^ int z end)

(* one read, one value: what is tested is what is used, whatever is written
   after the read *)
datatype shape = Empty | Circle of real | Named of string * int
val cell = ref (Circle 2.0)
fun describe () =
  case !cell of
    Empty => (step (); "empty")
  | Circle r => (step (); "circle " ^ Real.toString (r * r))
  | Named (s, n) => (step (); s ^ int n)
val () = meanwhile (fn () => cell := (case !cell of Circle _ => Named ("n", 3) | Named _ => Empty | Empty => Circle 1.0E10))
val () = line (String.concatWith ", " (List.tabulate (4, fn _ => describe ())))

(* what a partial application reads, it reads when it is made *)
fun since (a : int ref) = let val was = !a in fn n => n - was end
val f = since a
val () = a := 40
val g = since a
val () = line ("since: " ^ int (f 101) ^ " " ^ int (g 101))

(* a ref made for a loop of the fiber's own is its own, and one that is
   given to somebody is not *)
fun count (r : int ref, n) = if n = 0 then !r else (r := !r + n; count (r, n - 1))
fun shared (r : int ref, n) = if n = 0 then !r else (r := !r + n; step (); shared (r, n - 1))
val () = line ("own: " ^ int (count (ref 0, 10)))
val r = ref 0
val () = meanwhile (fn () => r := !r * 2)
val () = line ("shared: " ^ int (shared (r, 4)))

(* an element of an array is such a cell, and a vector made of the array has
   what each held: values of each kind of representation, written while the
   last is still in use *)
val reals = Array.tabulate (6, fn i => if i mod 2 = 0 then real i else 1.0E300)
val () = meanwhile (fn () => Array.modify (fn x => x / 2.0) reals)
val old = Array.vector reals
val x = Array.sub (reals, 1)
val () = step ()
val () = line ("a vector: " ^ String.concatWith " " (List.map Real.toString (Vector.foldr op :: [] old)))
val () = line ("its array: " ^ String.concatWith " " (List.map Real.toString (Array.foldr op :: [] reals)) ^ ", read before: " ^ Real.toString x)

(* atomic operations keep the order of what stands around them *)
val flag = Atomic.new false
val data = ref 0
val () = meanwhile (fn () => if Atomic.get flag then data := !data + 1 else ())
fun publish (data : int ref) =
  let
    val () = data := 7
    val old = !data
    val was = Atomic.exchange (flag, true)
    val () = step ()
  in (was, old, !data) end
val () = line (let val (was, x, y) = publish data in "published: " ^ Bool.toString was ^ " " ^ int x ^ " " ^ int y end)
