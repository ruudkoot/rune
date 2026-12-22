(* The null device, /dev/null (NUL on Windows), opened for writing in every
   way there is: it takes what is written and keeps none of it. A file opened
   the same ways is emptied, or added to. *)
fun attempt name f =
  print (name ^ ": " ^ (f () handle IO.Io {function, ...} => "Io " ^ function
                                  | OS.SysErr (_, e) => (case e of SOME e => OS.errorName e | NONE => "SysErr")) ^ "\n")
structure FS = Posix.FileSys
val mode = FS.S.flags [FS.S.irusr, FS.S.iwusr]
fun text open' name = let val s = open' name in TextIO.output (s, "text\n"); TextIO.closeOut s; "written" end
fun bytes open' name =
  let val s = open' name in BinIO.output (s, Byte.stringToBytes "bytes"); BinIO.closeOut s; "written" end
fun posix flags name =
  let val fd = FS.createf (name, FS.O_WRONLY, FS.O.flags flags, mode)
      val n = Posix.IO.writeVec (fd, Word8VectorSlice.full (Byte.stringToBytes "posix"))
  in Posix.IO.close fd; Int.toString n ^ " bytes" end
fun size' name = let val s = TextIO.openIn name in Int.toString (size (TextIO.inputAll s)) ^ " to read" before TextIO.closeIn s end
fun ways name =
  (attempt "openOut" (fn () => text TextIO.openOut name); attempt "it has" (fn () => size' name);
   attempt "openAppend" (fn () => text TextIO.openAppend name); attempt "it has" (fn () => size' name);
   attempt "binary openAppend" (fn () => bytes BinIO.openAppend name); attempt "it has" (fn () => size' name);
   attempt "binary openOut" (fn () => bytes BinIO.openOut name); attempt "it has" (fn () => size' name);
   attempt "createf, trunc" (fn () => posix [FS.O.trunc] name); attempt "it has" (fn () => size' name);
   attempt "createf, excl" (fn () => posix [FS.O.excl] name))
val () = (print "the null device\n"; ways "/dev/null")
val () = (print "a file\n"; ways "tests/out/basis.textio_devnull.tmp")
val () = OS.FileSys.remove "tests/out/basis.textio_devnull.tmp"
