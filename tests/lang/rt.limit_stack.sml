(* A stack that passes --stack-size (its .vmargs: 1 MiB) raises the
   exception the program asked for with Runtime.catchStackLimit, at the next
   call, rather than ending the run (docs/runtime.md, Limits a program
   catches). A recursion a million deep passes the limit; the exception is
   caught a few frames up, by a handler whose code and the code after it use
   values made before (ints, a real, strings, a list, a tuple), more than
   the machine has registers; the program arms the limit again and
   recurses again, ten rounds, the last through a handler of Div at every
   level, each of which passes the exception on. Then a recursion within
   the limit and a loop of tail calls (rt.limit_stack-once: a limit the
   program has not armed again ends the run). A million frames, tens of
   MB, so that the run ends of itself where it is run without the limit. *)
exception Overflowed
fun deep n = if n = 0 then 0 else 1 + deep (n - 1)
fun deepH n = if n = 0 then 0 else (1 + deepH (n - 1)) handle Div => 0
fun deepT (n, acc) = if n = 0 then acc else deepT (n - 1, n :: acc)   (* a tail loop *)
val bad = ref 0
fun check (name, got, want) =
  if got = want then () else (bad := !bad + 1; print ("FAIL " ^ name ^ ": " ^ got ^ " want " ^ want ^ "\n"))
fun describe (k, i0, i1, i2, i3, i4, i5, i6, i7, i8, i9, r, s, l, t) =
  String.concat [Int.toString (i0 + i1 + i2 + i3 + i4 + i5 + i6 + i7 + i8 + i9), " ", Real.toString r, " ", s, " ",
                 Int.toString (List.foldl op+ 0 l), " ", #1 t, Int.toString (#2 t), " ", Int.toString k]
fun attempt (k, f) =
  let
    val i0 = k * 7 + 3 val i1 = k + 11 val i2 = k * k val i3 = k - 5
    val i4 = k * 3 val i5 = k + 101 val i6 = k * 13 val i7 = k + 7
    val i8 = k * 17 val i9 = k + 19
    val r = real k * 1.5
    val s = "s" ^ Int.toString k
    val l = List.tabulate (k mod 13 + 1, fn j => j + k)
    val t = ("t" ^ Int.toString (k mod 5), k * 2)
    val armed = Runtime.catchStackLimit Overflowed
    val got = (Int.toString (f 1000000)) handle Overflowed => "caught " ^ describe (k, i0, i1, i2, i3, i4, i5, i6, i7, i8, i9, r, s, l, t)
  in Bool.toString armed ^ " " ^ got ^ " | " ^ Int.toString (i9 + #2 t) ^ " " ^ s end
fun expected k =
  let
    val i0 = k * 7 + 3 val i1 = k + 11 val i2 = k * k val i3 = k - 5
    val i4 = k * 3 val i5 = k + 101 val i6 = k * 13 val i7 = k + 7
    val i8 = k * 17 val i9 = k + 19
    val r = real k * 1.5
    val s = "s" ^ Int.toString k
    val l = List.tabulate (k mod 13 + 1, fn j => j + k)
    val t = ("t" ^ Int.toString (k mod 5), k * 2)
  in "true caught " ^ describe (k, i0, i1, i2, i3, i4, i5, i6, i7, i8, i9, r, s, l, t) ^ " | " ^ Int.toString (i9 + #2 t) ^ " " ^ s end
(* a few frames between the handler and the recursion *)
fun via (0, k, f) = attempt (k, f)
  | via (d, k, f) = via (d - 1, k, f) ^ ""
val () = List.app (fn k => check ("round " ^ Int.toString k, via (k mod 3, k, if k = 9 then deepH else deep), expected k))
                  (List.tabulate (10, fn k => k))
(* the program carries on: a recursion within the limit, and a tail loop *)
val () = check ("within", Int.toString (deep 2000), "2000")
val () = check ("tail", Int.toString (length (deepT (100000, []))), "100000")
val () = print ("10 stack limits caught, " ^ Int.toString (!bad) ^ " wrong\n")
