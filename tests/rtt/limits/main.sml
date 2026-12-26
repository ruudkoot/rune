(* The command `rtt check` of the test rtt/limits, on the kernel that is
   beside this file. What is no verdict ends it as it ends rtt. *)
val () =
  Posix.Process.exit
    (Word8.fromInt
       ((case Options.parse (CommandLine.arguments ()) of
           Options.Check c => (Check.run c before TextIO.flushOut TextIO.stdOut)
         | _ => raise Fail "this is `rtt check` alone")
        handle e => (TextIO.output (TextIO.stdErr, exnMessage e ^ "\n"); Verdict.noAnswer)))
