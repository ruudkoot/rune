(* A request the heap cannot hold under --heap-limit (its .vmargs: 16 MiB)
   raises Size, from the primitive that asked, after the collection that
   tried to make room, and the program carries on. The handler and the code
   after it use values of every representation made before the request,
   more of them than a machine has registers, a few frames below the
   handler; the collection that came first has moved the young ones. Each
   answer is compared with the same formula worked out without a raise. *)

fun big n = Array.array (n, 0)
fun deeper (d, n) = if d = 0 then Array.length (big n) else 1 + deeper (d - 1, n)

fun describe (k, i0, i1, i2, i3, i4, i5, i6, i7, i8, i9, r, s, l, c, f, t) =
  String.concat
    [Int.toString (i0 + i1 + i2 + i3 + i4 + i5 + i6 + i7 + i8 + i9), " ",
     Real.toString r, " ", s, " ", Int.toString (List.foldl op+ 0 l), " ",
     Int.toString (!c), " ", Int.toString (f k), " ", #1 t, Int.toString (#2 t)]

fun attempt (k : int) (n : int) =
  let
    val i0 = k * 7 + 3 val i1 = k + 11 val i2 = k * k val i3 = k - 5
    val i4 = k * 3 val i5 = k + 101 val i6 = k * 13 val i7 = k + 7
    val i8 = k * 17 val i9 = k + 19
    val r = real k * 1.5
    val s = "s" ^ Int.toString k
    val l = List.tabulate (k mod 13 + 1, fn j => j + k)
    val c = ref (k + 1)
    val f = fn x => x + k + i3
    val t = ("t" ^ Int.toString (k mod 5), k * 2)
    val got =
      Int.toString (deeper (k mod 4, n))
      handle Size => "Size " ^ describe (k, i0, i1, i2, i3, i4, i5, i6, i7, i8, i9, r, s, l, c, f, t)
  in
    c := !c + 1;
    got ^ " | " ^ Int.toString (!c + i9 + #2 t) ^ " " ^ s
  end

fun expected (k : int) =
  let
    val i0 = k * 7 + 3 val i1 = k + 11 val i2 = k * k val i3 = k - 5
    val i4 = k * 3 val i5 = k + 101 val i6 = k * 13 val i7 = k + 7
    val i8 = k * 17 val i9 = k + 19
    val r = real k * 1.5
    val s = "s" ^ Int.toString k
    val l = List.tabulate (k mod 13 + 1, fn j => j + k)
    val c = ref (k + 1)
    val f = fn x => x + k + i3
    val t = ("t" ^ Int.toString (k mod 5), k * 2)
    val got = "Size " ^ describe (k, i0, i1, i2, i3, i4, i5, i6, i7, i8, i9, r, s, l, c, f, t)
  in
    c := !c + 1;
    got ^ " | " ^ Int.toString (!c + i9 + #2 t) ^ " " ^ s
  end

(* garbage between attempts, so that the collections have something to move *)
val keep = ref ([] : string list)
fun churn k = keep := List.tabulate (50, fn j => Int.toString (j * k)) @ List.take (!keep, Int.min (length (!keep), 50))

val rounds = 20
fun run (k, wrong) =
  if k = rounds then wrong
  else
    let
      val () = churn k
      val g = attempt k 5000000      (* 40 MB of fields: more than the limit *)
      val small = attempt k 1000     (* fits: the program carries on *)
      val bad = (if g = expected k then 0 else 1) + (if String.isPrefix "100" small then 0 else 1)
    in
      if bad > 0 then print ("round " ^ Int.toString k ^ ": " ^ g ^ " / " ^ small ^ "\n") else ();
      run (k + 1, wrong + bad)
    end
val wrong = run (0, 0)
val () = print (Int.toString rounds ^ " refused, " ^ Int.toString wrong ^ " wrong\n")
val () = print (attempt 3 5000000 ^ "\n")
val () = print ("heap within the limit: " ^ Bool.toString (#heapSize (Runtime.stats ()) <= 16777216) ^ "\n")
