(* A local function that is polymorphic, in a function put in place of its
   calls: its type variable is bound once wherever the code comes to stand
   (the compile checks it: --lint). *)

(* inner is polymorphic, captures k and is a value at two types; wrap is put
   in place of its calls, one inside another, and gives 2 k () *)
fun many (f, x, i) = if i <= 0 then f x else many (f, x, i - 1)
fun wrap (n : int, k : unit -> int) =
  let fun inner y = (k (), [y])
  in #1 (many (inner, 1, n)) + #1 (many (inner, true, n)) end
fun go m = wrap (m, fn () => wrap (m + 1, fn () => wrap (m + 2, fn () => m)))
val () = print (Int.toString (go (!(ref 3))) ^ " " ^ Int.toString (go (!(ref 1))) ^ "\n")
