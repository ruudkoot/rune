(* Size from Array.fromList (array_from_list) and Vector.fromList
   (vector_from_list) where the heap cannot hold the array under
   --heap-limit (4 MiB, its .vmargs): a list of 50,000 cells is kept, and
   arrays of it are made and kept until one is refused, however many fit
   on this engine and collector; then a vector of it is refused too, the
   list and every array kept are checked, and once the arrays go a short
   one is made. At most 40 arrays, 16 MB, so that the run stops of itself
   where it is run without the limit. *)
val big = List.tabulate (50000, fn i => i)
fun fill kept =
  if length kept = 40 then kept else (fill (Array.fromList big :: kept)) handle Size => kept
val kept = fill []
val vector = (Int.toString (Vector.length (Vector.fromList big))) handle Size => "Size"
fun intact a = Array.length a = 50000 andalso Array.sub (a, 49999) = 49999 andalso Array.sub (a, 7) = 7
val () = print ("arrays kept before Size: " ^ Bool.toString (length kept >= 1) ^ "\n")
val () = print ("a vector then: " ^ vector ^ "\n")
val () = print ("kept intact: " ^ Bool.toString (List.all intact kept andalso List.length big = 50000) ^ "\n")
val () = print ("after: " ^ Int.toString (Vector.length (Vector.fromList (List.take (big, 1000)))) ^ "\n")
