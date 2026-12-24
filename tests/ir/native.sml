(* dump: --passes= --target=registers --native --dump-after=native *)
(* The native back end (lib/native; ir-and-optimization M13): each function
   of the program made into x86-64 code -- its size, its entry from the
   registers (a known call's), its frame in the value stack, the room its
   entry claims -- the helpers the code calls, and at each call's landing
   the bytecode's pc the frame shows there and the slots live there. sum
   has no landing: its self tail call is a jump back, whose poll is the
   allocation of the pair it passes (no helper poll), and its
   arithmetic's slow paths call primitives, not functions. Across apply's
   call through the closure only x is live (slot 1: 2), across safe's call
   of sum in the handler nothing; the top level's two calls share a
   position and take the run's first two pcs, the closure live across the
   first. *)
exception E
fun sum (n, acc) = if n = 0 then acc else sum (n - 1, acc + n)
fun apply (f, x) = f x + x
fun safe n = (if n < 0 then raise E else sum (n, 0)) handle E => 0
val r = apply (fn y => y * 2, safe 10)
