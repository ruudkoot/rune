(* MODE N: N operations of one kind, each in a loop of its own, whose price is
   part of the operation's. What is written goes to standard output, and which
   mode ran, to standard error. *)
val (mode, n) =
  case CommandLine.arguments () of
    [mode, n] => (mode, valOf (Int.fromString n))
  | _ => raise Fail "basics expects MODE N"
val line = "a line of text\n"
val () =
  case mode of
    "assign" =>
      let val r = ref 0 fun go i = if i = n then () else (r := !r + 1; go (i + 1))
      in go 0; print (Int.toString (!r) ^ "\n") end
  | "output" => let fun go i = if i = n then () else (TextIO.output (TextIO.stdOut, line); go (i + 1)) in go 0 end
  | "output1" => let fun go i = if i = n then () else (TextIO.output1 (TextIO.stdOut, #"x"); go (i + 1)) in go 0 end
  | "print" => let fun go i = if i = n then () else (print line; go (i + 1)) in go 0 end
  | _ => raise Fail ("basics has no mode " ^ mode)
val () = TextIO.output (TextIO.stdErr, mode ^ " " ^ Int.toString n ^ " done\n")
