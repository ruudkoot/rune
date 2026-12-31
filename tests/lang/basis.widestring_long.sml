(* Wide strings longer than the stack is deep, as basis.string_long has it for
   the strings of 8-bit characters. *)
val n = 100000
val comma = fn c => c = WideChar.chr 44
val w = WideCharVector.tabulate (n, fn i => WideChar.chr (if i mod 10 = 9 then 44 else 955))
fun say (name, k) = print (name ^ ": " ^ Int.toString k ^ "\n")
val () = say ("translate", WideString.size (WideString.translate (fn c => WideString.implode [c, c]) w))
val () = say ("toString", size (WideString.toString w))
val () = say ("toCString", size (WideString.toCString (WideString.map (fn _ => WideChar.chr 65) w)))
val () = say ("tokens", length (WideString.tokens comma w))
val () = say ("concatWith", WideString.size (WideString.concatWith (WideString.str (WideChar.chr 32)) (WideString.tokens comma w)))
val () = say ("WideSubstring.tokens", length (WideSubstring.tokens comma (WideSubstring.full w)))
val () = say ("WideSubstring.translate", WideString.size (WideSubstring.translate WideString.str (WideSubstring.full w)))
val () = say ("padRight", WideString.size (WideStringCvt.padRight (WideChar.chr 46) n (WideString.str (WideChar.chr 955))))
val out = WideTextIO.openOut "wide-long.txt"
val () = (WideTextIO.output (out, w); WideTextIO.closeOut out)
val () = say ("written", Position.toInt (OS.FileSys.fileSize "wide-long.txt"))
val () = OS.FileSys.remove "wide-long.txt"
