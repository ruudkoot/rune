(* Entry point of rscheme, the multi-standard Scheme compiler and interpreter:
   compiled by rune after the sources of rscheme.build. Rune alone builds it
   (D17). A status other than 0 and 1 is a program's own exit code, given as it is. *)
val () = Pass.liveBytes := (fn () => (Runtime.collect (); #live (Runtime.stats ())))
val () = Pass.instructions := (fn () => #instructions (Runtime.stats ()))
val () = Pass.allocated := (fn () => #bytes (Runtime.stats ()))
val () = UnitStore.stat := (fn p =>
  (let val st = Posix.FileSys.stat p
   in SOME (UnitStore.stampOf {dev = Posix.FileSys.devToWord (Posix.FileSys.ST.dev st),
                               ino = Posix.FileSys.inoToWord (Posix.FileSys.ST.ino st), size = Posix.FileSys.ST.size st,
                               mtime = Posix.FileSys.ST.mtime st, ctime = Posix.FileSys.ST.ctime st})
   end)
  handle OS.SysErr _ => NONE | Overflow => NONE)
val () = UnitStore.lstat := SOME (fn p =>
  let val st = Posix.FileSys.lstat p
  in
    (if Posix.FileSys.ST.isLink st then UnitStore.Link else if Posix.FileSys.ST.isDir st then UnitStore.Directory else UnitStore.File,
     Posix.FileSys.ST.size st, Posix.FileSys.ST.mtime st)
  end)
val status = ScmMain.main (CommandLine.name (), CommandLine.arguments ())
val _ =
  if status = 0 then OS.Process.exit OS.Process.success
  else if status = 1 then OS.Process.exit OS.Process.failure
  else (TextIO.flushOut TextIO.stdOut; TextIO.flushOut TextIO.stdErr; Posix.Process.exit (Word8.fromInt (status mod 256)))
