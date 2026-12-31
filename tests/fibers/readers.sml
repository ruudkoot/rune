(* Fibers that read one stream (lib/basis/imperativeio_fn.sml): each element is
   given once, and in the order of the stream to each that reads. The stream
   was read a character at a time by the only fiber before, which has its place
   in a piece in a way of its own; and it is read by functions that take one
   character, some, a line, and none. *)
fun met () = ignore ((_prim "fiber_stat" : int -> int) 0)
fun own (n, piece) =
  let
    val at = ref 0
    fun next k =
      let val i = !at val k = Int.min (k, Int.min (piece, n - i))
      in at := i + k; CharVector.tabulate (k, fn j => Char.chr ((i + j) mod 23)) end
    val reader = TextPrimIO.RD {name = "own", chunkSize = piece, readVec = SOME next, readArr = NONE, readVecNB = NONE, readArrNB = NONE,
                                block = NONE, canInput = NONE, avail = fn () => NONE, getPos = NONE, setPos = NONE, endPos = NONE,
                                verifyPos = NONE, close = fn () => (), ioDesc = NONE}
  in TextIO.mkInstream (TextIO.StreamIO.mkInstream (reader, "")) end

(* the ways to read: what is read next, "" at the end *)
fun one strm = case TextIO.input1 strm of SOME c => str c | NONE => ""
fun some strm = TextIO.inputN (strm, 3)
fun looks strm = (ignore (TextIO.lookahead strm); ignore (TextIO.endOfStream strm); one strm)
fun line strm = getOpt (TextIO.inputLine strm, "")

(* n characters to the readers, after the first ones by the only fiber; the
   newline that inputLine adds to an end without one is not the stream's *)
fun run (name, n, piece, first, readers) =
  let
    val strm = own (n, piece)
    val counts = Array.array (23, 0)
    val before' = CharVector.tabulate (first, fn _ => valOf (TextIO.input1 strm))
    val main = Fiber.wait ()
    val left = Atomic.new (length readers)
    val got = List.map (fn _ => ref ([] : string list)) readers
    fun reads (read, into) =
      let fun go () = case read strm of "" => () | s => (into := s :: !into; met (); go ())
      in go (); if Atomic.fetchAdd (left, ~1) = 1 then ignore (Fiber.unpark (main, ())) else () end
    val () = ListPair.app (fn (read, into) => ignore (Fiber.spawn (fn () => reads (read, into)))) (readers, got)
    val () = Fiber.park main
    fun count s = CharVector.app (fn c => Array.update (counts, ord c, Array.sub (counts, ord c) + 1)) s
    val () = (count before'; List.app (fn r => List.app count (!r)) got)
    fun expected i = n div 23 + (if i < n mod 23 then 1 else 0)
    val wrong = Array.foldli (fn (i, k, w) => if k = expected i then w else w + 1) 0 counts
  in print (name ^ ": " ^ Int.toString wrong ^ " wrong\n") end

val () = run ("one at a time", 40, 7, 3, [one, one])
val () = run ("in every way", 60, 5, 2, [one, some, looks, one])
val () = run ("lines", 46 + 11, 20, 1, [line, one, line])
val () = run ("a piece as they begin", 26, 10, 10, [one, one, some])
