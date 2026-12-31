(* rt.save: a world with a file open for writing that may not be read is
   carried on, and goes on where it was in the file *)
val file = "tests/out/rt.save_write-only.txt"
val out = TextIO.openOut file
fun mode flags = Posix.FileSys.chmod (file, Posix.FileSys.S.flags flags) handle OS.SysErr _ => ()   (* (where the system has it) *)
val () = mode [Posix.FileSys.S.iwusr]
val () = TextIO.output (out, "one\n")
fun lines () =
  (TextIO.closeOut out;
   mode [Posix.FileSys.S.iwusr, Posix.FileSys.S.irusr];
   let val i = TextIO.openIn file in print (TextIO.inputAll i); TextIO.closeIn i end;
   mode [Posix.FileSys.S.iwusr])
val () =
  case Runtime.save "tests/out/rt.save_write-only.img" of
    Runtime.Saved => print "saved\n"
  | Runtime.Restored => (TextIO.output (out, "two\n"); lines ())
