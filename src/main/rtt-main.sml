(* Entry point of rtt, compiled by rune after the sources of rtt.build. Rune
   alone builds it. Its exit code is a verdict (Verdict of language/cic), so an
   output that cannot be written ends it with the code for none. *)
val status = RttMain.main (CommandLine.arguments ())
val status = (TextIO.flushOut TextIO.stdOut; TextIO.flushOut TextIO.stdErr; status)
             handle _ => Verdict.noAnswer
val _ = Posix.Process.exit (Word8.fromInt status)
