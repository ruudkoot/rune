(* The Basis's caps are the heap's longest objects (runtime/gc/gc.h, LONGEST),
   read when the library is loaded (rt_max_length): on a 64-bit VM what 2^46
   bytes hold with the header, 70,368,744,177,656 bytes and 8,796,093,022,207
   elements of 8 bytes, a length past 2^32 - 1 taking the escape; on a 32-bit
   one what the largest huge chunk holds with the header, 2,147,418,104 bytes
   and 268,427,263 elements. A request past one raises Size before anything is made, and a
   length a bound lets through is one the VM can make, memory allowing.
   What is printed is the same on both widths (test-portability). *)
val () = print (Bool.toString (String.maxSize = 70368744177656 orelse String.maxSize = 2147418104) ^ "\n")
val () = print (Bool.toString (Array.maxLen = 8796093022207 orelse Array.maxLen = 268427263) ^ "\n")
fun try name f = print (name ^ ": " ^ ((ignore (f ()); "made") handle Size => "Size") ^ "\n")
val () = try "CharVector.tabulate" (fn () => CharVector.tabulate (String.maxSize + 1, fn _ => #"a"))
val () = try "StringCvt.padLeft" (fn () => StringCvt.padLeft #" " (String.maxSize + 1) "")
val () = try "Word8Vector.tabulate" (fn () => Word8Vector.tabulate (Word8Vector.maxLen + 1, fn _ => 0w0))
val () = try "Word8Array.array" (fn () => Word8Array.array (Word8Array.maxLen + 1, 0w0))
val () = try "Array.array" (fn () => Array.array (Array.maxLen + 1, 0))
val () = try "Vector.tabulate" (fn () => Vector.tabulate (Vector.maxLen + 1, fn _ => 0))
val () = try "RealArray.array" (fn () => RealArray.array (RealArray.maxLen + 1, 0.0))
val () = print (Bool.toString (CharVector.maxLen = String.maxSize andalso Word8Array.maxLen = String.maxSize
                               andalso CharArray.maxLen = String.maxSize) ^ "\n")
val () = print (Bool.toString (Vector.maxLen = Array.maxLen andalso RealArray.maxLen = Array.maxLen
                               andalso IntArray.maxLen = Array.maxLen) ^ "\n")
