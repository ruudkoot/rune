(* Objects of 6,000 bytes, which are the nursery's and not the large-object
   space's, through a nursery that ends a little past a piece
   (runtime/gc/nursery.c, nursery_cut): each is whole, wherever it lay. *)
fun make i = CharVector.tabulate (6000, fn k => Char.chr (97 + (i + k) mod 26))
fun whole (i, s) = size s = 6000 andalso String.sub (s, 0) = Char.chr (97 + i mod 26) andalso String.sub (s, 5999) = Char.chr (97 + (i + 5999) mod 26)
fun go (i, kept, bad) =
  if i = 1000 then bad
  else
    let val kept = (i, make i) :: (if length kept = 5 then List.take (kept, 4) else kept)
    in go (i + 1, kept, if List.all whole kept then bad else bad + 1) end
val () = print (Int.toString (go (0, [], 0)) ^ " of 1000 broken\n")
