(* One stream that several fibers use (lib/basis/streamio_fn.sml,
   imperativeio_fn.sml, runelock.sml): each output is whole, each element is
   read once, and who waits for a stream that another uses waits alone, in
   the order in which they came. The readers and writers here give the worker
   away in the middle of what they do, as one that waits for a file does. *)
val stat = _prim "fiber_stat" : int -> int
val live = 0 val ready = 1 val outside = 10
fun drain () = if stat ready > 0 then (Fiber.yield (); drain ()) else ()
fun say s = print (s ^ "\n")
(* two fibers that each write one thing and then read the other's: a call of
   the runtime between, so that of two workers' at least one sees both *)
fun met () = ignore ((_prim "fiber_stat" : int -> int) 0)
fun later f =
  let
    val got = ref NONE and who = ref NONE
    fun get () = case !got of SOME s => s | NONE => let val w = Fiber.wait () in who := SOME w; met (); if isSome (!got) then () else Fiber.park w; get () end
  in
    ignore (Fiber.spawn (fn () =>
      let
        val s = f () handle SML90.Interrupt => "interrupted" | IO.Io {function, cause, ...} => function ^ ": " ^ exnMessage cause | e => exnName e
      in got := SOME s; met (); case !who of SOME w => ignore (Fiber.unpark (w, ())) | NONE => () end));
    get
  end
fun upto n = List.tabulate (n, fn i => i)
fun lines s = String.tokens (fn c => c = #"\n") s
val catches = Runtime.catchInterrupt ()

(* a writer that keeps what it is given and yields before and after *)
fun keeper () =
  let
    val kept = ref ([] : string list) and nap = ref (fn () => ())
    fun put s = (Fiber.yield (); !nap (); kept := s :: !kept; Fiber.yield (); size s)
    val w = TextPrimIO.WR
      {name = "kept", chunkSize = 16, writeVec = SOME (put o CharVectorSlice.vector), writeArr = SOME (put o CharArraySlice.vector),
       writeVecNB = NONE, writeArrNB = NONE, block = NONE, canOutput = NONE, getPos = NONE, setPos = NONE, endPos = NONE, verifyPos = NONE,
       close = fn () => (), ioDesc = NONE}
  in (w, nap, fn () => String.concat (List.rev (!kept))) end
fun stream mode = let val (w, nap, kept) = keeper () in (TextIO.mkOutstream (TextIO.StreamIO.mkOutstream (w, mode)), nap, kept) end

(* ---- outputs: whole, whatever the mode *)
fun writers (name, mode) =
  let
    val (out, _, kept) = stream mode
    fun line (k, i) = "fiber " ^ Int.toString k ^ " writes " ^ Int.toString i ^ "\n"
    val all = List.concat (List.map (fn k => List.map (fn i => line (k, i)) (upto 20)) (upto 4))
    fun writes k = List.app (fn i => TextIO.output (out, line (k, i))) (upto 20)
    val () = List.app (fn k => ignore (Fiber.spawn (fn () => writes k))) (upto 4)
    val () = drain ()
    val () = TextIO.closeOut out
    val got = List.map (fn l => l ^ "\n") (lines (kept ()))
    val ok = List.length got = 80 andalso List.all (fn l => List.exists (fn x => x = l) got) all
    val mixed = not (ListPair.allEq (op =) (got, all))
  in say (name ^ ": whole lines " ^ Bool.toString ok ^ ", of several at once " ^ Bool.toString mixed) end
(* the lock itself: a fiber that an interrupt waits for asks for one that
   another has and nobody waits for, and leaves it as it was, so that it is
   given back as one is that nobody waits for *)
val () =
  let
    val refused = (Fail "alone", Fail "its own")
    val l = ref 0 and go = ref false
    fun take () = (_prim "lock_take" : int ref * (exn * exn) -> unit) (l, refused)
    fun give () = (_prim "lock_give" : int ref -> unit) l
    val _ = Fiber.spawn (fn () => (take (); while not (!go) do Fiber.yield (); give ()))
    val () = Fiber.yield ()
    val a = later (fn () => (Fiber.interrupt (Fiber.self ()); take (); give (); "had it"))
    val a = a ()
    val () = go := true
    val () = Fiber.yield ()
    val b = later (fn () => (take (); give (); "had it")) ()
  in take (); say ("a lock: " ^ a ^ ", another " ^ b ^ ", and the first " ^ Bool.toString (!l <> 0)); give () end
val () = writers ("no buffer", IO.NO_BUF)
val () = writers ("a buffer of a line", IO.LINE_BUF)
val () = writers ("a buffer", IO.BLOCK_BUF)

(* a file's own stream, on a pipe that is full now and then *)
structure P = Posix.IO
fun name fd = "/dev/fd/" ^ SysWord.fmt StringCvt.DEC (Posix.FileSys.fdToWord fd)
val () =
  let
    val p = P.pipe ()
    val out = TextIO.openOut (name (#outfd p)) and inp = TextIO.openIn (name (#infd p))
    val () = List.app P.close [#infd p, #outfd p]
    val fill = CharVector.tabulate (7000, fn i => Char.chr (97 + i mod 26))
    fun line (k, i) = Int.toString k ^ " " ^ Int.toString i ^ " " ^ fill
    val left = ref 3
    fun writes k =
      (List.app (fn i => (TextIO.output (out, line (k, i) ^ "\n"); if i mod 4 = 0 then Fiber.yield () else ())) (upto 10);
       left := !left - 1; if !left = 0 then TextIO.closeOut out else ())
    val () = List.app (fn k => ignore (Fiber.spawn (fn () => writes k))) (upto 3)
    (* and three that read it: each line whole and once, and to each reader the lines of a writer in their order *)
    val seen = Array.array (3 * 10, 0) and ok = ref true
    fun reads last =
      case TextIO.inputLine inp of
        NONE => "over"
      | SOME l =>
          (case String.tokens (fn c => c = #" " orelse c = #"\n") l of
             [k, i, f] =>
               let val k = valOf (Int.fromString k) val i = valOf (Int.fromString i) val at = 10 * k + i
               in
                 Array.update (seen, at, Array.sub (seen, at) + 1);
                 if f = fill andalso i > Array.sub (last, k) then Array.update (last, k, i) else ok := false
               end
           | _ => ok := false;
           reads last)
    val r = List.map (fn _ => later (fn () => reads (Array.array (3, ~1)))) (upto 3)
    val over = List.map (fn f => f ()) r
  in say ("a file: each line once " ^ Bool.toString (Array.all (fn n => n = 1) seen) ^ ", whole and in order " ^ Bool.toString (!ok) ^ ", " ^ String.concatWith " " over) end

(* ---- input from a reader that yields: each element once *)
fun giver (text, chunk) =
  let
    val at = ref 0 and inside = ref 0 and twice = ref false
    fun get n =
      let
        val () = (inside := !inside + 1; if !inside > 1 then twice := true else ())
        val () = Fiber.yield ()
        val k = Int.min (Int.min (n, chunk), size text - !at)
        val s = String.substring (text, !at, k)
      in at := !at + k; Fiber.yield (); inside := !inside - 1; s end
    val r = TextPrimIO.RD
      {name = "given", chunkSize = chunk, readVec = SOME get, readArr = NONE, readVecNB = NONE, readArrNB = NONE, block = NONE,
       canInput = NONE, avail = fn () => NONE, getPos = NONE, setPos = NONE, endPos = NONE, verifyPos = NONE, close = fn () => (), ioDesc = NONE}
  in (TextIO.StreamIO.mkInstream (r, ""), fn () => !twice) end
val text = String.concat (List.map (fn i => "line " ^ Int.toString i ^ "\n") (upto 16))
(* how often each character occurs *)
fun counts s = let val a = Array.array (256, 0) in CharVector.app (fn c => Array.update (a, ord c, Array.sub (a, ord c) + 1)) s; Array.vector a end
fun readers (name, f) =
  let
    val (s, twice) = giver (text, 7)
    val inp = TextIO.mkInstream s
    val got = ref ([] : string list)
    fun go () = case f inp of "" => () | s => (got := s :: !got; go ())
    val () = List.app (fn _ => ignore (Fiber.spawn go)) (upto 3)
    val () = drain ()
    val once = counts (String.concat (!got)) = counts text and pieces = List.all (fn s => String.isSubstring s text) (!got)
  in say (name ^ ": each once " ^ Bool.toString once ^ ", in pieces of the text " ^ Bool.toString pieces ^ ", its reader by one at a time " ^ Bool.toString (not (twice ()))) end
val () = readers ("input1", fn s => case TextIO.input1 s of SOME c => str c | NONE => "")
val () = readers ("inputN", fn s => TextIO.inputN (s, 11))
val () = readers ("input", TextIO.input)
val () = readers ("inputLine", fn s => getOpt (TextIO.inputLine s, ""))
(* a functional stream read by several is one stream *)
val () =
  let
    val (s, _) = giver (text, 7)
    fun all () = let val (v, _) = TextIO.StreamIO.inputAll s in Bool.toString (v = text) end
    val got = List.map (fn _ => later all) (upto 3)
  in say ("one functional stream: " ^ String.concatWith " " (List.map (fn f => f ()) got)) end

(* ---- one who is interrupted with the stream, and one who waits for it *)
fun soon f = (ignore (Posix.Process.alarm (Time.fromSeconds 1)); f ())
val () =
  let
    val (out, nap, kept) = stream IO.NO_BUF
    val () = nap := (fn () => OS.Process.sleep (Time.fromSeconds 1000))
    val a = later (fn () => soon (fn () => (TextIO.output (out, "never\n"); "WRONG")))
    val b = later (fn () => (TextIO.output (out, "second\n"); "written"))
    val () = drain ()
    val () = nap := (fn () => ())
    val a = a () and b = b ()
  in say ("the one that has it: " ^ a ^ ", " ^ b ^ ", " ^ String.toString (kept ())) end
val () =
  let
    val (out, nap, kept) = stream IO.NO_BUF
    val go = ref NONE
    val () = nap := (fn () => let val w = Fiber.wait () in go := SOME w; Fiber.park w end)
    val a = later (fn () => (TextIO.output (out, "first\n"); "written"))
    val () = drain ()
    val () = nap := (fn () => ())
    val b = later (fn () => soon (fn () => (TextIO.output (out, "never\n"); "WRONG")))
    val c = later (fn () => (TextIO.output (out, "third\n"); "written"))
    val b = b ()
    val () = ignore (Fiber.unpark (valOf (!go), ()))
    val a = a () and c = c ()
  in say ("one that waits for it: " ^ b ^ ", " ^ a ^ ", " ^ c ^ ", " ^ String.toString (kept ())) end

(* ---- its own writer uses it: an error, and not a wait without end *)
val () =
  let
    val (out, nap, kept) = stream IO.NO_BUF
    val () = nap := (fn () => (nap := (fn () => ()); TextIO.output (out, "inner\n")))
    val a = later (fn () => (TextIO.output (out, "outer\n"); "WRONG"))
    val a = a ()
    val () = TextIO.output (out, "after\n")
  in say ("by its own writer: " ^ a ^ ", " ^ String.toString (kept ())) end

(* closed by one while another waits for it *)
val () =
  let
    val (out, nap, kept) = stream IO.BLOCK_BUF
    val () = TextIO.output (out, "kept\n")
    val a = later (fn () => (TextIO.closeOut out; "closed"))
    val b = later (fn () => (TextIO.output (out, "late\n"); "WRONG"))
    val a = a () and b = b ()
  in say ("closed: " ^ a ^ ", " ^ b ^ ", " ^ String.toString (kept ())) end
val () = OS.Process.atExit (fn () => print "at the end\n")
val () = List.app (fn k => ignore (Fiber.spawn (fn () => OS.Process.atExit (fn () => print ("of fiber " ^ Int.toString k ^ "\n"))))) (upto 2)
val () = drain ()
val () = say (Int.toString (stat live) ^ " fiber is left, " ^ Int.toString (stat outside) ^ " waits")
