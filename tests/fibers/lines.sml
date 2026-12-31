(* Fibers that write to one stream over a file, whose buffer is the stream's
   own (lib/basis/streamio_fn.sml, output and output1), and that was written
   to before the program had a fiber, when an output asks for no lock: at
   every turn a writer can be given, each line is whole and there once, and
   the lines of a writer are in its order. *)
val stat = _prim "fiber_stat" : int -> int
fun drain () = if stat 1 > 0 then (Fiber.yield (); drain ()) else ()
(* what `writers`, each a fiber of its own, leave in a file that begins with `first` *)
fun written (first, writers) =
  let
    val name = OS.FileSys.tmpName ()
    val out = TextIO.openOut name
    val () = TextIO.output (out, first)
    val () = List.app (fn w => ignore (Fiber.spawn (fn () => w out))) writers
    val () = drain ()
    val () = TextIO.closeOut out
    val inp = TextIO.openIn name
    val got = TextIO.inputAll inp
  in TextIO.closeIn inp; OS.FileSys.remove name; got end

val per = 25   (* (at each output a run under stress collects) *)
fun line (k, i) = String.str (Char.chr (97 + k)) ^ StringCvt.padLeft #"0" 90 (Int.toString i) ^ "\n"
val all = List.tabulate (3, fn k => List.tabulate (per, fn i => line (k, i)))
val got = written ("first\n", List.map (fn ls => fn out => List.app (fn l => TextIO.output (out, l)) ls) all)
val lines = String.tokens (fn c => c = #"\n") got
fun of' k = List.filter (fn l => String.sub (l, 0) = Char.chr (97 + k)) (List.tl lines)
val () = print ("output: " ^ Int.toString (List.length lines) ^ " lines after " ^ List.hd lines)
val () = List.app (fn (k, ls) => print (if List.map (fn l => l ^ "\n") (of' k) = ls then ", whole and in order" else ", WRONG")) (ListPair.zip ([0, 1, 2], all))

val got = written ("", List.map (fn c => fn out => let fun go 0 = () | go n = (TextIO.output1 (out, c); go (n - 1)) in go 400 end) [#"x", #"y"])
fun count c = CharVector.foldl (fn (d, n) => if c = d then n + 1 else n) 0 got
val () = print ("\noutput1: " ^ Int.toString (count #"x") ^ " and " ^ Int.toString (count #"y") ^ " of " ^ Int.toString (size got) ^ "\n")
