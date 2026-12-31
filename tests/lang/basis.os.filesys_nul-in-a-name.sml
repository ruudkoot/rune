(* A name with a NUL inside names nothing: OS.SysErr with inval, and nothing is
   done to what the part before the NUL names, by every call that names
   something of the system's; a variable of the environment of such a name
   there is not. *)
fun try name f =
  print (name ^ ": " ^ (f () handle OS.SysErr (_, SOME e) => OS.errorName e
                                  | OS.SysErr (_, NONE) => "SysErr NONE"
                                  | IO.Io {cause = OS.SysErr (_, SOME e), ...} => "Io " ^ OS.errorName e
                                  | e => exnName e) ^ "\n")
val dir = "tests/out/nul-in-a-name"
fun gone f = (f () : unit) handle OS.SysErr _ => ()
val file = dir ^ "/file"
val cut = file ^ "\000more"
val () = List.app (fn f => gone (fn () => OS.FileSys.remove (dir ^ f))) ["/file", "/other"]
val () = List.app (fn d => gone (fn () => OS.FileSys.rmDir (dir ^ d))) ["/inner", ""]   (* (what a run that failed has left) *)
val () = OS.FileSys.mkDir dir
val () = let val out = TextIO.openOut file in TextIO.output (out, "text\n"); TextIO.closeOut out end
fun done _ = "done"
val () = try "isDir" (fn () => Bool.toString (OS.FileSys.isDir (dir ^ "\000more")))
val () = try "access" (fn () => Bool.toString (OS.FileSys.access (cut, [])))
val () = try "fileSize" (fn () => Position.toString (OS.FileSys.fileSize cut))
val () = try "rename" (fn () => done (OS.FileSys.rename {old = file, new = dir ^ "/other\000more"}))
val () = try "remove" (fn () => done (OS.FileSys.remove cut))
val () = try "mkDir" (fn () => done (OS.FileSys.mkDir (dir ^ "/inner\000more")))
val () = try "openDir" (fn () => done (OS.FileSys.openDir (dir ^ "\000more")))
val () = try "openIn" (fn () => done (TextIO.closeIn (TextIO.openIn cut)))
val () = try "openOut" (fn () => done (TextIO.closeOut (TextIO.openOut cut)))
val () = try "openAppend" (fn () => done (BinIO.closeOut (BinIO.openAppend cut)))
val () = try "system" (fn () => done (OS.Process.system "exit 0\000more"))
val () = try "getEnv" (fn () => case OS.Process.getEnv "PATH\000more" of NONE => "NONE" | SOME _ => "SOME")
val () = try "save" (fn () => done (Runtime.save (dir ^ "/image\000more")))
val () = try "restore" (fn () => done (Runtime.restore cut))
(* the file is there, whole, and nothing beside it *)
val () = let val i = TextIO.openIn file in print (TextIO.inputAll i); TextIO.closeIn i end
val () = OS.FileSys.remove file
val () = try "rmDir" (fn () => done (OS.FileSys.rmDir dir))
