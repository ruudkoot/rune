(* Size from each primitive that makes an object of the size it is asked
   for, where the heap cannot hold it under --heap-limit (16 MiB, its
   .vmargs): String.^ (string_concat, and a chain of three and of four,
   which -O1 joins at once: string_concat3 and string_concat4),
   String.concat (string_concat_list),
   Vector.concat (vector_concat_list), Word8Array.array and
   CharVector.tabulate (bytes_new), RealArray.array (reals_new),
   Array.array (array_new). Each is caught; the
   handler uses values made before the request, and a small request of the
   same kind succeeds after it. *)
val s = CharVector.tabulate (5000000, fn i => Char.chr (97 + i mod 26))   (* 5 MB *)
val v = Vector.tabulate (640000, fn i => i)                               (* 5 MB of fields *)
val wrong = ref 0
fun check (name, got, want) =
  if got = want then () else (wrong := !wrong + 1; print (name ^ ": " ^ got ^ ", not " ^ want ^ "\n"))

fun attempt (name, req : unit -> int, small : unit -> int) k =
  let
    val a = k * 31 + 7
    val l = List.tabulate (k mod 7 + 2, fn j => j * k)
    val t = (Int.toString k, real k / 4.0)
    val got = Int.toString (req ()) handle Size => "Size " ^ Int.toString (a + List.foldl op+ 0 l) ^ " " ^ #1 t ^ " " ^ Real.toString (#2 t)
    val want = "Size " ^ Int.toString (k * 31 + 7 + List.foldl op+ 0 (List.tabulate (k mod 7 + 2, fn j => j * k)))
               ^ " " ^ Int.toString k ^ " " ^ Real.toString (real k / 4.0)
  in
    check (name ^ " " ^ Int.toString k, got, want);
    check (name ^ " small " ^ Int.toString k, Int.toString (small ()), "1000");
    check (name ^ " after " ^ Int.toString k, Int.toString (String.size s + Vector.length v), "5640000")
  end

(* each request twice what is live: more than the heap holds beside it *)
val cases =
  [("String.^", fn () => String.size (s ^ s), fn () => String.size (String.substring (s, 0, 500) ^ String.substring (s, 0, 500))),
   ("three", fn () => String.size (s ^ "x" ^ s), fn () => String.size (String.substring (s, 0, 499) ^ "xy" ^ String.substring (s, 0, 499))),
   ("four", fn () => String.size (s ^ "x" ^ s ^ "y"), fn () => String.size (String.substring (s, 0, 499) ^ "x" ^ String.substring (s, 0, 499) ^ "y")),
   ("String.concat", fn () => String.size (String.concat [s, "x", s]), fn () => String.size (String.concat [String.substring (s, 0, 999), "x"])),
   ("Vector.concat", fn () => Vector.length (Vector.concat [v, v]),
    fn () => Vector.length (Vector.concat [VectorSlice.vector (VectorSlice.slice (v, 0, SOME 500)), VectorSlice.vector (VectorSlice.slice (v, 0, SOME 500))])),
   ("Word8Array.array", fn () => Word8Array.length (Word8Array.array (20000000, 0w1)), fn () => Word8Array.length (Word8Array.array (1000, 0w1))),
   ("CharVector.tabulate", fn () => String.size (CharVector.tabulate (20000000, fn _ => #"z")), fn () => String.size (CharVector.tabulate (1000, fn _ => #"z"))),
   ("RealArray.array", fn () => RealArray.length (RealArray.array (3000000, 1.5)), fn () => RealArray.length (RealArray.array (1000, 1.5))),
   ("Array.array", fn () => Array.length (Array.array (3000000, "x")), fn () => Array.length (Array.array (1000, "x")))]

val () = List.app (fn c => List.app (attempt c) (List.tabulate (4, fn k => k))) cases
val () = print (Int.toString (List.length cases * 4) ^ " requests, " ^ Int.toString (!wrong) ^ " wrong\n")
