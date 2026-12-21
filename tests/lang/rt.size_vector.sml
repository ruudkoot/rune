(* Size from the copy an array is made a vector by (array_to_vector), which
   Array.vector makes, where the heap cannot hold it under --heap-limit
   (16 MiB, its .vmargs): an array of 1,100,000 fields (8.8 MB) is kept; an
   array of 700,000 (5.6 MB) fits but not the vector Array.vector copies it
   to, and Array.vector of the kept one does not fit at all. Vector.tabulate
   of 700,000 fits: it makes its vector where its array lies, with no copy
   (array_freeze, the ir-and-optimization roadmap's M10). *)
val wrong = ref 0
fun check (name, got, want) =
  if got = want then () else (wrong := !wrong + 1; print (name ^ ": " ^ got ^ ", not " ^ want ^ "\n"))
val keep = Array.array (1100000, 1)
fun round k =
  let
    val x = (k, "x" ^ Int.toString k)
    val got = Int.toString (Vector.length (Array.vector (Array.array (700000, k)))) handle Size => "Size " ^ #2 x
    val got2 = Int.toString (Vector.length (Array.vector keep)) handle Size => "Size " ^ Int.toString (#1 x)
    val got3 = Int.toString (Vector.length (Vector.tabulate (700000, fn i => i + k))) handle Size => "Size"
  in
    check ("copy " ^ Int.toString k, got, "Size x" ^ Int.toString k);
    check ("vector " ^ Int.toString k, got2, "Size " ^ Int.toString k);
    check ("tabulate " ^ Int.toString k, got3, "700000");
    check ("small " ^ Int.toString k, Int.toString (Vector.length (Vector.tabulate (2000, fn i => i))), "2000")
  end
val () = List.app round (List.tabulate (4, fn k => k))
val () = check ("kept", Int.toString (Array.foldl op+ 0 keep), "1100000")
val () = print ("12 requests, " ^ Int.toString (!wrong) ^ " wrong\n")
