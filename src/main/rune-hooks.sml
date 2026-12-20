(* Shared UnitStore stat/lstat, Pass telemetry, and exit-status hook wiring for
   compiler and documentation entry points. Kept 6-host SML '97 portable so
   host builds of rune.build compile it cleanly without Runtime.stats. *)
structure RuneMainHooks =
struct
  fun installUnitStoreStat () : unit =
    UnitStore.stat := (fn p =>
      (let val st = Posix.FileSys.stat p
       in SOME (UnitStore.stampOf {dev = Posix.FileSys.devToWord (Posix.FileSys.ST.dev st),
                                   ino = Posix.FileSys.inoToWord (Posix.FileSys.ST.ino st),
                                   size = Posix.FileSys.ST.size st,
                                   mtime = Posix.FileSys.ST.mtime st,
                                   ctime = Posix.FileSys.ST.ctime st})
       end)
      handle OS.SysErr _ => NONE | Overflow => NONE)

  fun installUnitStoreLstat () : unit =
    UnitStore.lstat := SOME (fn p =>
      let val st = Posix.FileSys.lstat p
      in
        (if Posix.FileSys.ST.isLink st then UnitStore.Link
         else if Posix.FileSys.ST.isDir st then UnitStore.Directory
         else UnitStore.File,
         Posix.FileSys.ST.size st, Posix.FileSys.ST.mtime st)
      end)

  fun installStore () : unit =
    (installUnitStoreStat (); installUnitStoreLstat ())

  fun installPass {live : (unit -> int) option, instructions : unit -> int, allocated : unit -> int} : unit =
    (Option.app (fn f => Pass.liveBytes := f) live;
     Pass.instructions := instructions;
     Pass.allocated := allocated)

  fun exitInt (status : int) : 'a =
    if status = 0 then OS.Process.exit OS.Process.success
    else if status = 1 then OS.Process.exit OS.Process.failure
    else (TextIO.flushOut TextIO.stdOut; TextIO.flushOut TextIO.stdErr;
          Posix.Process.exit (Word8.fromInt (status mod 256)))
end
