(* Results' values in the VM's return area (mid-proposals M6; docs/ir.md,
   Results in globals): on the register target a function whose results
   went through globals returns them with RETN, and a call reads them with
   RESULTX after its RESULT, only the fields some call reads.
   - stats returns a 6-tuple of which every field is read: places 1 to 5;
   - tri a triple of which calls read the first and the third, and polar
     one of which calls read all three: the places are those of every
     function of as many fields, as the globals were, so tri fills two;
   - wide16 a tuple of 16 fields, the most the area takes (places 1 to
     15), and wide17 one of 17, which keeps its tuple, on the stack target
     too, so that both VMs allocate alike;
   - mk constructors of 1, 2 and 3 fields and a nullary one, which calls
     read in full: a Dot returns one value, and the places stay as the last
     RETN left them, which a call reads and does not use; next a datatype
     whose calls take apart Word, of two fields, and not Num, of three:
     two places, so a Num returns its first two fields;
   - guarded calls swapLoop in tail position inside a handler: a call and a
     return of its value, the callee's places still there when loop reads
     them;
   - polar returns a real and a string after its first field, and split
     raises an exception out of a function that returns several.
   Every function calls itself, so that none is inlined. *)
fun stats (xs : int list) : int * int * int * int * int * int =
  case xs of
    [] => (0, 0, 0, 0, 0, 0)
  | x :: rest =>
      let val (n, s, mn, mx, ev, od) = stats rest
      in (n + 1, s + x, if n = 0 orelse x < mn then x else mn, if n = 0 orelse x > mx then x else mx,
          if x mod 2 = 0 then ev + 1 else ev, if x mod 2 = 1 then od + 1 else od) end
fun tri n = if n < 2 then (n, n * 5, n * 3) else (n, n * 7, #3 (tri (n - 1)) + n)
fun wide16 n =
  if n = 0 then (0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15)
  else let val (a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15) = wide16 (n - 1)
       in (a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a0 + n) end
fun wide17 n =
  if n = 0 then (0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16)
  else let val (a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16) = wide17 (n - 1)
       in (a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a0 + n) end
datatype shape = Circle of int | Rect of int * int | Tri of int * int * int | Dot
fun mk n = if n mod 4 = 0 then Circle n else if n mod 4 = 1 then Rect (n, n + 1)
           else if n mod 4 = 2 then Tri (n, n + 1, n + 2) else if n > 100 then mk (n - 100) else Dot
fun area s = case s of Circle r => 3 * r * r | Rect (a, b) => a * b | Tri (a, b, c) => a + b + c | Dot => 0
datatype token = Num of int * string * int | Word of string * int | End
fun next (s : string, i : int) : token =
  if i >= size s then End
  else if String.sub (s, i) = #" " then next (s, i + 1)
  else if Char.isDigit (String.sub (s, i)) then Num (Char.ord (String.sub (s, i)) - 48, "digit", i)
  else Word (String.str (String.sub (s, i)), i)
fun tokens (s, i, acc) =
  case next (s, i) of
    Word (w, j) => tokens (s, j + 1, w :: acc)
  | End => String.concatWith "," (rev acc)
  | _ => tokens (s, i + 1, "#" :: acc)
fun swapLoop (0, a, b) = (a, b)
  | swapLoop (n, a, b) = swapLoop (n - 1, b, a + b mod 1000)
fun guarded (n, a, b) = if n > 20 then guarded (n - 20, a, b) else (swapLoop (n, a, b)) handle Overflow => (0, 0)
fun divmod (a, b) = if a < b then (0, a) else let val (q, r) = divmod (a - b, b) in (q + 1, r) end
fun polar (n : int) : int * real * string =
  if n <= 0 then (0, 1.5, "")
  else let val (k, x, s) = polar (n - 1) in (k + n, x * 2.0, s ^ Int.toString n) end
fun split (n : int) : int * int =
  if n < 0 then raise Fail "negative"
  else if n < 10 then (n, 0)
  else let val (d, r) = split (n div 10) in (d, r * 10 + n mod 10) end
fun loop (i, acc) =
  if i = 0 then acc
  else
    let
      val (q, r) = divmod (i, 13)
      val (a, b) = guarded (i mod 37, i, q)
      val s = mk i
    in loop (i - 1, acc + q + r + a + b + area s) end
val (n, s, mn, mx, ev, od) = stats (List.tabulate (500, fn i => (i * 37) mod 101))
val () = print (String.concatWith " " (List.map Int.toString [n, s, mn, mx, ev, od]) ^ "\n")
val (t0, _, t2) = tri 30
val () = print (Int.toString t0 ^ " " ^ Int.toString t2 ^ "\n")
val (w0, _, _, _, _, _, _, _, _, _, _, _, _, _, _, w15) = wide16 40
val (x0, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, x16) = wide17 40
val () = print (String.concatWith " " (List.map Int.toString [w0, w15, x0, x16]) ^ "\n")
val () = print (tokens ("a1 b22 c", 0, []) ^ "\n")
val () = print (Int.toString (loop (3000, 0)) ^ "\n")
val (k, x, str) = polar 12
val () = print (Int.toString k ^ " " ^ Real.toString x ^ " " ^ str ^ "\n")
val (d, r) = split 90817
val () = print (Int.toString d ^ " " ^ Int.toString r ^ "\n")
val () = (ignore (split ~5); print "no exception\n") handle Fail m => print (m ^ "\n")
