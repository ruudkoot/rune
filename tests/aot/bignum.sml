(* Arithmetic on large numbers in native code: by GMP where the runtime has
   it, else by the runtime's own, which prints the same. *)
val op ^^ = IntInf.pow
infix 8 ^^
fun big (s : string) : IntInf.int = valOf (IntInf.fromString s)
(* a number by its digits' count and its ends, or whole where it is short *)
fun show (what, n : IntInf.int) =
  let
    val s = IntInf.toString n
    val k = size s
  in
    print (what ^ " " ^ (if k <= 60 then s
                         else String.substring (s, 0, 20) ^ ".." ^ String.extract (s, k - 20, NONE) ^ " (" ^ Int.toString k ^ ")") ^ "\n")
  end
(* one word, two, thirty, and past where GMP's multiplication changes its method *)
val pairs = [(3 ^^ 20, 7 ^^ 9), (3 ^^ 70, ~7 ^^ 31), (~3 ^^ 1201, 7 ^^ 356), (3 ^^ 5001, ~7 ^^ 1501), (3 ^^ 9000, 7 ^^ 1801)]
fun each (k, (a, b)) =
  let fun it (what, n) = show (what ^ Int.toString k, n)
  in
    it ("add ", a + b); it ("sub ", a - b); it ("mul ", a * b);
    it ("div ", a div b); it ("mod ", a mod b); it ("quot ", IntInf.quot (a, b)); it ("rem ", IntInf.rem (a, b));
    it ("and ", IntInf.andb (a, b)); it ("or ", IntInf.orb (a, b)); it ("xor ", IntInf.xorb (a, b)); it ("not ", IntInf.notb a);
    it ("shl ", IntInf.<< (b, 0w1000)); it ("shr ", IntInf.~>> (a, 0w65));
    print ("order " ^ Int.toString k ^ " " ^ Bool.toString (a < b) ^ " " ^ Bool.toString (a = b + (a - b)) ^ " "
           ^ Bool.toString (a = (a div b) * b + a mod b) ^ "\n");
    (* (reading a number is quadratic in its digits, with GMP too) *)
    if k > 3 then () else
    print ("read " ^ Int.toString k ^ " " ^ Bool.toString (big (IntInf.toString a) = a andalso big (IntInf.toString b) = b) ^ "\n")
  end
val _ = List.foldl (fn (p, k) => (each (k, p); k + 1)) 1 pairs
fun fact (n : int, a : IntInf.int) = if n = 0 then a else fact (n - 1, a * IntInf.fromInt n)
val () = show ("fact 1000", fact (1000, 1))
val () = (ignore (3 ^^ 100 div (3 ^^ 50 - 3 ^^ 50)); print "no Div\n") handle Div => print "Div\n"
