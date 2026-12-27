(* IntInf.scan reads the digits of a long number in blocks and joins those:
   every length about the blocks' edges, in each radix, held to the number
   made digit by digit; zeros in front, signs, and what is left of the
   stream. *)
structure I = IntInf
val radixes = [(StringCvt.BIN,2),(StringCvt.OCT,8),(StringCvt.DEC,10),(StringCvt.HEX,16)]
fun value c = if Char.isDigit c then ord c - 48 else ord c - 87
fun byDigit (r,s) =
  CharVector.foldl (fn (c,n) => I.+ (I.* (n,I.fromInt r),I.fromInt (value c))) (I.fromInt 0) s
fun scan (radix,s) = valOf (StringCvt.scanString (I.scan radix) s)
fun repeat (n,c) = CharVector.tabulate (n,fn _ => c)
fun digit (r,d) = String.sub ("0123456789abcdef",d mod r)
fun mixed (r,n) = CharVector.tabulate (n,fn i => digit (r,i * i + 7 * i div 3 + n))
fun right (radix,r) s =
  let val n = byDigit (r,s)
  in scan (radix,s) = n andalso scan (radix,"~" ^ s) = I.~ n end
fun every (low,high) f = low > high orelse (f low andalso every (low + 1,high) f)
val () = List.app (fn way as (_,r) =>
  print (Int.toString r ^ ": " ^ Bool.toString (every (0,260) (fn n =>
    right way ("1" ^ mixed (r,n)) andalso right way ("1" ^ repeat (n,#"0")) andalso
    right way (repeat (n + 1,digit (r,r - 1))) andalso right way (repeat (n,#"0") ^ "1" ^ mixed (r,70)))) ^ "\n")) radixes

(* what is left, by the index of the reader *)
fun reader s i = if i < size s then SOME (String.sub (s,i),i + 1) else NONE
fun rest s = case I.scan StringCvt.DEC (reader s) 0 of
    NONE => "NONE"
  | SOME (n,i) => I.toString n ^ ", then " ^ Int.toString (size s - i)
val long = "123456789012345678901234567890123456789012345678901234567890"
val () = List.app (fn s => print (rest s ^ "\n"))
  [long, "  ~" ^ long ^ ".5", "+" ^ long ^ "a", "-" ^ repeat (80,#"0") ^ "7 ", repeat (80,#"0"), "~x" ^ long]
