(* MODE N: N looks at pieces of strings, vectors and arrays of 1,000 elements,
   none of which is to copy what it looks at. Each is in a loop of its own,
   whose price is part of the operation's. *)
val (mode, n) =
  case CommandLine.arguments () of
    [mode, n] => (mode, valOf (Int.fromString n))
  | _ => raise Fail "pieces expects MODE N"
val text = CharVector.tabulate (1000, fn i => Char.chr (97 + i mod 7))
val wide = WideCharVector.tabulate (1000, fn i => WideChar.chr (97 + i mod 7))
val piece = Substring.substring (text, 1, 998)
val other = Substring.substring (text, 8, 992)
val array = ArraySlice.slice (Array.tabulate (1000, fn i => i), 1, SOME 998)
val vector = VectorSlice.slice (Vector.tabulate (1000, fn i => i), 1, SOME 998)
val bytes = Word8Array.array (1000, 0w0)
val found = ref 0
fun times f = let fun go i = if i = n then () else ((if f () then found := !found + 1 else ()); go (i + 1)) in go 0 end
val () =
  case mode of
    "string-isSubstring" => times (fn () => String.isSubstring "abd" text)
  | "isSubstring" => times (fn () => Substring.isSubstring "abd" piece)
  | "position" => times (fn () => Substring.size (#2 (Substring.position "abd" piece)) = 0)
  | "isSuffix" => times (fn () => Substring.isSuffix "abd" piece)
  | "compare" => times (fn () => Substring.compare (piece, other) = GREATER)
  | "wide-isSubstring" => times (fn () => WideString.isSubstring (WideString.implode [#"a", #"b", #"d"]) wide)
  | "slice-vector" => times (fn () => Vector.length (ArraySlice.vector array) = 0)
  | "slice-mapi" => times (fn () => Vector.length (VectorSlice.mapi (fn (i, x) => i + x) vector) = 0)
  | "pack" => times (fn () => (Byte.packString (bytes, 1, piece); false))
  | _ => raise Fail ("pieces has no mode " ^ mode)
val () = TextIO.output (TextIO.stdErr, mode ^ " " ^ Int.toString n ^ " done " ^ Int.toString (!found) ^ "\n")
