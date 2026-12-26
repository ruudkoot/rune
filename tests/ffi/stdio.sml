(* What C prints by stdio and what the program prints reach the standard
   output in the order they were printed in, and nobody flushes
   (docs/runtime.md, The files): the program before the library is open,
   between two calls and in a callback in the middle of a C function that
   prints; a write longer than a buffer; the standard error, which is made
   the same file here, after both; and what waits where the run ends. The
   whole output is compared (check.sml, stdioOutput). *)
val () = print "program before the library\n"
val library = RuneForeign.openLibrary (hd (CommandLine.arguments ()))
val say = RuneForeign.prepare {symbol = RuneForeign.symbol (library, "rf_cb_say"), abi = 0, result = RuneForeign.SInt32,
  arguments = [RuneForeign.Pointer, RuneForeign.Pointer, RuneForeign.SInt32]}
val self = ref (NONE : RuneForeign.resource option)
fun call n = ignore (RuneForeign.invoke (say,
  [RuneForeign.Address (!self), RuneForeign.Address NONE, RuneForeign.Signed (Int64.fromInt n)]))
(* 2 and 1 call the function again from the callback *)
fun entered n =
  (print ("callback " ^ Int.toString n ^ " by print\n");
   if n > 0 then call (n - 1) else ();
   TextIO.output (TextIO.stdOut, "callback " ^ Int.toString n ^ " by a stream\n"))
val callback = RuneForeign.callback {abi = 0, result = RuneForeign.SInt32,
  arguments = [RuneForeign.Pointer, RuneForeign.SInt32], failure = RuneForeign.Default (RuneForeign.Signed ~1),
  function = fn [_, RuneForeign.Signed n] => (entered (Int64.toInt n); RuneForeign.Signed 0)
              | _ => raise Fail "callback arguments"}
val () = self := SOME callback
val () = print "program before C\n"
val () = call 0
val () = print "program between two calls\n"
val () = call 2
val () = print (CharVector.tabulate (9999, fn _ => #"x") ^ "\n")
val () = call 0
val () = Posix.IO.dup2 {old = Posix.FileSys.stdout, new = Posix.FileSys.stderr}
val () = TextIO.output (TextIO.stdErr, "error after C\n")
val () = print "program before the error\n"
val () = TextIO.output (TextIO.stdErr, "error after the program\n")
val () = call 0
val () = print "program at the end\n"
