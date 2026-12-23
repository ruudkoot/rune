(* The general apply path in a tail call (nat_h_apply), of a partial
   application whose arguments with the call's are more than the slots of
   the frame they are moved down onto: the closure that comes with them is
   put in the frame's header before they are moved over it. nine's digits
   are its arguments', the last the most significant. *)
fun nine a b c d e f g h i = a + 10 * (b + 10 * (c + 10 * (d + 10 * (e + 10 * (f + 10 * (g + 10 * (h + 10 * i)))))))
fun one (k : int -> int, x) = k x
val fs = List.map (fn i => if i mod 2 = 0 then nine i 2 3 4 5 6 7 8 else (fn x => x + i)) [0, 1, 2, 3]
fun show k = print (Int.toString (k ()) ^ "\n")
val () = List.app (fn k => show (fn () => one (k, 9))) fs
val gs = List.map (fn k => fn () => one (k, 9)) fs
val () = List.app show gs
(* and out of a handler, whose frame it leaves *)
exception E
val hs = List.map (fn k => fn x => (if x > 5 then raise E else x) handle E => one (k, x)) fs
val () = List.app (fn h => show (fn () => h 9)) hs
