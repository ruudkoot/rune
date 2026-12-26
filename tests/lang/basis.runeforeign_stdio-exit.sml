(* A flush of the program's standard output writes what C printed by stdio
   as well, so that Posix.Process.exit, which writes nothing, loses nothing
   that was printed before the flush (docs/runtime.md, The files). *)
val () = print "1 the program\n"
val () =
  if not (RuneForeign.available ()) then print "2 C\n" else
  let
    val windows = List.exists (fn (name, value) => name = "sysname" andalso value = "Windows") (Posix.ProcEnv.uname ())
    val library = RuneForeign.openLibrary (if windows then "msvcrt.dll" else "libc.so.6")
    val puts = RuneForeign.prepare {symbol = RuneForeign.symbol (library, "puts"), abi = 0, result = RuneForeign.SInt32,
      arguments = [RuneForeign.Pointer]}
    val text = RuneForeign.allocate 0w4
  in RuneForeign.write (text, 0w0, "2 C\000"); ignore (RuneForeign.invoke (puts, [RuneForeign.Address (SOME text)])) end
val () = TextIO.flushOut TextIO.stdOut
val () = Posix.Process.exit 0w3
