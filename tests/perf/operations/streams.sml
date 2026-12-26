(* MODE N: operations on a file of the directory the program runs in, which
   it removes at the end: N lines or characters written, or what was written
   read N times over, 20,000 lines of 15 characters. What a pass costs beside
   its operations -- the file opened and closed -- is part of the price. *)
val (mode, n) =
  case CommandLine.arguments () of
    [mode, n] => (mode, valOf (Int.fromString n))
  | _ => raise Fail "streams expects MODE N"
val file = "streams.txt"
val line = "a line of text\n"
fun times n f = let fun go i = if i = n then () else (f (); go (i + 1)) in go 0 end
fun writing f = let val out = TextIO.openOut file in f out; TextIO.closeOut out end
fun passes f =
  (writing (fn out => times 20000 (fn () => TextIO.output (out, line)));
   times n (fn () => let val ins = TextIO.openIn file in f ins; TextIO.closeIn ins end))
val () =
  case mode of
    "output" => writing (fn out => let fun go i = if i = n then () else (TextIO.output (out, line); go (i + 1)) in go 0 end)
  | "output1" => writing (fn out => let fun go i = if i = n then () else (TextIO.output1 (out, #"x"); go (i + 1)) in go 0 end)
  | "input1" => passes (fn ins => let fun go () = case TextIO.input1 ins of SOME _ => go () | NONE => () in go () end)
  | "inputLine" => passes (fn ins => let fun go () = case TextIO.inputLine ins of SOME _ => go () | NONE => () in go () end)
  | "inputAll" => passes (fn ins => ignore (TextIO.inputAll ins))
  | "binOutput1" =>
      let
        val out = BinIO.openOut file
        fun go i = if i = n then () else (BinIO.output1 (out, 0w120); go (i + 1))
      in go 0; BinIO.closeOut out end
  | "binInput1" =>
      (writing (fn out => times 20000 (fn () => TextIO.output (out, line)));
       times n (fn () =>
         let
           val ins = BinIO.openIn file
           fun go () = case BinIO.input1 ins of SOME _ => go () | NONE => ()
         in go (); BinIO.closeIn ins end))
  | _ => raise Fail ("streams has no mode " ^ mode)
val () = OS.FileSys.remove file
val () = print (mode ^ " " ^ Int.toString n ^ " done\n")
