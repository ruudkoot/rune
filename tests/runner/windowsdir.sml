(* Windows test storage is selected in SML; cmd/wslpath/cksum are bounded
   OS/path/CRC adapters. The worktree identity retains the old directory name. *)
structure WindowsDir =
struct
  open Sh
  exception Unavailable of string
  (* WSL's own failure to reach the Windows program it was to start: under
     load its wait for the program's connection ends (accept4, ETIMEDOUT),
     and it says so on the standard error in the program's place and ends
     with 1. No program of Rune's writes that line, so such a run, and no
     other, is made again, three times at most; each is a line of
     windows/wsl-retries of the run. *)
  fun unreached (status,stdout,stderr)=
    status=1 andalso stdout="" andalso String.isPrefix "<3>WSL (" stderr andalso String.isSubstring "UtilAcceptVsock" stderr
  fun reached name (stdout,stderr) start =
    let fun go n=
          let val status=start ()
          in if n<3 andalso unreached (status,read stdout,read stderr) then
               (mkdirs (run ^ "/windows");append (run ^ "/windows/wsl-retries",name ^ ": " ^ firstLine stderr ^ "\n");
                OS.Process.sleep (Time.fromSeconds (IntInf.fromInt (5*n)));go (n+1))
             else status end
    in go 1 end
  fun work ()=run ^ "/windows-directory/" ^ SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
  fun command name cwd input args =
    let val dir=work ()
        val ()=mkdirs dir
        val stdout=dir ^ "/" ^ name ^ ".out" and stderr=dir ^ "/" ^ name ^ ".err"
        val status=reached name (stdout,stderr) (fn () =>
             Children.exec {addressSpace=NONE,cpuTime=SOME 30,fileSize=SOME (1024*1024),core=SOME 0} (fn e => e)
             {cmd=args,dir=SOME cwd,stdin=input,stdout=stdout,stderr=stderr,timeout=30})
    in if status=0 then read stdout
       else raise Unavailable ("Windows path operation failed: " ^ name ^ ": exit " ^ Int.toString status ^ ": " ^ firstLine stderr) end
  fun directory () =
    let val override=env ("RUNE_WINDOWS_DIR","")
        fun executable path=OS.FileSys.access (path,[OS.FileSys.A_EXEC]) andalso not (isDir path) handle OS.SysErr _ => false
        val directory=if override<>"" then override else
          let val paths=List.map (fn directory => OS.Path.concat (if directory="" then "." else directory,"cmd.exe"))
                                   (String.fields (fn ch => ch = #":") (env ("PATH","")))
              val cmd=case List.find executable paths of SOME path => OS.FileSys.fullPath path | NONE => "/mnt/c/Windows/System32/cmd.exe"
              val temp=Hosts.trim (String.translate (fn #"\r" => "" | ch => str ch)
                             (command "temp" "/mnt/c" "" [cmd,"/c","echo %TEMP%"]))
              val ()=if temp<>"" then () else raise Unavailable "Windows TEMP is empty"
              val temp=Hosts.trim (command "wslpath" root "" ["wslpath","-u",temp])
              val tree=OS.FileSys.realPath root
              val input=work () ^ "/tree"
              val ()=write (input,tree)
              val crc=case String.tokens Char.isSpace (command "crc" root input ["cksum"]) of sum :: _ => sum | [] => raise Unavailable "empty worktree CRC"
              val ()=if CharVector.all Char.isDigit crc then () else raise Unavailable "invalid worktree CRC"
          in temp ^ "/rune-test-windows/" ^ OS.Path.file tree ^ "-" ^ crc end
        val ()=mkdirs directory handle OS.SysErr _ => raise Unavailable "Windows test directory cannot be created"
    in OS.FileSys.fullPath directory end
  (* program directory path: the Windows program at path, as a copy on
     Windows' disk, under directory. Windows reads a program on the Linux
     side through WSL's file server each time it starts, and the VM starts
     itself again for every fork: Posix.Process's test took 243 s so and
     takes 15 s from the copy (2026-12-22, load 45). The copy is named by the
     program's size and time, so a VM built again is copied again, and is
     moved into place whole, since tests that run at once ask for it at once.
     A path that is not a program of Windows is given back. *)
  fun program directory path =
    if not (String.isSuffix ".exe" path) orelse not (exists path) then path else
    let val file=OS.Path.file path
        val stamp=Position.toString (OS.FileSys.fileSize path) ^ "-" ^ IntInf.toString (Time.toMicroseconds (OS.FileSys.modTime path))
        val dir=directory ^ "/programs/" ^ stamp
        val copy=dir ^ "/" ^ file
        val partial=copy ^ "." ^ SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
        fun write () =
          let val input=BinIO.openIn path
              val output=BinIO.openOut partial
              fun loop () = let val bytes=BinIO.inputN (input,65536)
                            in if Word8Vector.length bytes=0 then () else (BinIO.output (output,bytes);loop ()) end
              fun close () = (BinIO.closeIn input;BinIO.closeOut output)
          in (loop () handle e => (close ();raise e));close ();
             if OS.FileSys.access (partial,[OS.FileSys.A_EXEC]) then () else
               Posix.FileSys.chmod (partial,Posix.FileSys.S.flags [Posix.FileSys.S.irwxu]);
             (* Windows does not replace a program that runs: then another
                test has put the same bytes there. *)
             OS.FileSys.rename {old=partial,new=copy} handle e as OS.SysErr _ =>
               (OS.FileSys.remove partial handle OS.SysErr _ => ();if exists copy then () else raise e) end
    in if exists copy then () else (mkdirs dir;write ());copy end
end
