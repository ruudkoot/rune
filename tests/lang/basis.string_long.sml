(* Strings longer than the stack is deep: a megabyte of it here (.vmargs),
   which a list of their characters made by recursion would overflow. What is
   made of each is as long as it is, and told by its length and its ends. *)
val n = 200000
val s = CharVector.tabulate (n, fn i => if i mod 10 = 9 then #"," else #"a")
fun ends t = String.str (String.sub (t, 0)) ^ String.str (String.sub (t, size t - 1))
fun say (name, t) = print (name ^ ": " ^ Int.toString (size t) ^ " " ^ ends t ^ "\n")
fun count (name, k) = print (name ^ ": " ^ Int.toString k ^ "\n")
val comma = fn c => c = #","
val () = say ("map", String.map Char.toUpper s)
val () = say ("translate", String.translate (fn #"," => ";;" | c => str c) s)
val () = say ("toString", String.toString (String.map (fn #"," => #"\n" | c => c) s))
val () = count ("tokens", length (String.tokens comma s))
val () = count ("tokens, one each", length (String.tokens (not o comma) s))
val () = count ("fields", length (String.fields comma s))
val () = say ("concatWith", String.concatWith "--" (String.fields comma s))
val () = count ("collate", case String.collate Char.compare (s, s ^ "b") of LESS => 1 | EQUAL => 2 | GREATER => 3)
val () = count ("Substring.tokens", length (Substring.tokens (not o comma) (Substring.full s)))
val () = say ("Substring.translate", Substring.translate (fn c => str c ^ "!") (Substring.full s))
val () = say ("padLeft", StringCvt.padLeft #"x" n "right")
val () = say ("padRight", StringCvt.padRight #"x" n "left")
val () = say ("Time.fmt", Time.fmt n (Time.fromSeconds 25))
val () = print (Time.fmt (valOf Int.maxInt) Time.zeroTime handle Size => "Time.fmt: Size\n")
