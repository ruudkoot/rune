(* A string past String.maxSize raises Size, and String.maxSize is the
   longest string the heap's largest object holds (1,014,845,440 bytes with
   its header, on every width): a length the bound lets through is one the
   VM can make, so that no length between the two ends the run. *)
val () = print (Int.toString String.maxSize ^ "\n")
fun try name f = print (name ^ ": " ^ ((ignore (f ()); "made") handle Size => "Size") ^ "\n")
val () = try "CharVector.tabulate" (fn () => CharVector.tabulate (String.maxSize + 1, fn _ => #"a"))
val () = try "StringCvt.padLeft" (fn () => StringCvt.padLeft #" " (String.maxSize + 1) "")
val () = try "Word8Vector.tabulate" (fn () => Word8Vector.tabulate (Word8Vector.maxLen + 1, fn _ => 0w0))
val () = print (Bool.toString (CharVector.maxLen = String.maxSize) ^ "\n")
