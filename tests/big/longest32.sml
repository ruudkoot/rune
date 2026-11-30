(* make check-big's case for a 32-bit VM (the lifting-limits roadmap's M5, D5 B and D7): an object of the
   longest length at start, a byte array of Word8Array.maxLen (2,147,418,104 bytes, what the largest huge chunk
   holds with the header), its first and last bytes; then a second while the first lives, a mapping no 32-bit
   address space has room for: Size, and the program carries on with the first intact. On a 64-bit VM the
   longest is 2^46 less a header and the second would be made: the program says so and stops (check-big runs it on
   bin/runevm32 and bin/runevm-stack32). *)
val n = Word8Array.maxLen
val () =
  if n <> 2147418104 then print ("not a 32-bit VM: Word8Array.maxLen " ^ Int.toString n ^ "\n")
  else
    let
      val a = Word8Array.array (n, 0w7)
      val () = Word8Array.update (a, n - 1, 0w9)
      val second = (ignore (Word8Array.array (n, 0w1)); "made") handle Size => "Size"
      val intact = Word8Array.sub (a, 0) = 0w7 andalso Word8Array.sub (a, n - 2) = 0w7
                   andalso Word8Array.sub (a, n - 1) = 0w9
    in print (Int.toString n ^ " " ^ second ^ " " ^ Bool.toString intact ^ "\n") end
