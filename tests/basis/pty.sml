(* requires: Pty Subprocess Posix OS List SysWord Byte Word8VectorSlice String *)
(* Rune's owned pseudo-terminals: every session has borrowed numeric
   descriptors and an ordinary child, which its caller reaps. *)
structure TestPty =
struct
  val windows=List.exists (fn (key,value) => key="sysname" andalso value="Windows") (Posix.ProcEnv.uname ())
  val shell=if windows then valOf (OS.Process.getEnv "COMSPEC") else "/bin/sh"
  val args=if windows then [shell,"/d","/c","exit 0"] else ["sh","-c","exit 0"]
  fun start ()=Pty.spawn {program=shell,args=args,env=NONE,dir=NONE,columns=80,rows=24}
  fun withSession f=let val s=start () val result=(f s handle e => (Pty.close s;ignore (Subprocess.wait (SOME (Pty.process s)));raise e))
                   in ignore (Subprocess.wait (SOME (Pty.process s)));Pty.close s;result end
  val ()=T.check ("Pty.spawn/dimensions",fn () =>
       (ignore (Pty.spawn {program=shell,args=args,env=NONE,dir=NONE,columns=0,rows=24});false) handle Domain => true)
  val ()=T.check ("Pty.input/borrowed-number",fn () => withSession (fn s => Pty.input s>=0))
  val ()=T.check ("Pty.output/borrowed-number",fn () => withSession (fn s => Pty.output s>=0))
  val ()=T.check ("Pty.process/ordinary-child",fn () => withSession (fn s => Pty.process s>0))
  val ()=T.check ("Pty.resize/new-window",fn () => withSession (fn s => (Pty.resize (s,{columns=100,rows=30});true)))
  (* where standard input is closed the master may be descriptor 0, which is
     the child's terminal in the child *)
  fun withoutInput () =
       let
         val kept=Posix.IO.dup Posix.FileSys.stdin
         val ()=Posix.IO.close Posix.FileSys.stdin
         fun back ()=(Posix.IO.dup2 {old=kept,new=Posix.FileSys.stdin};Posix.IO.close kept)
         val s=Pty.spawn {program=shell,args=["sh","-c","read x; echo got $x"],env=NONE,dir=NONE,columns=80,rows=24}
               handle e => (back ();raise e)
         fun fd n=Posix.FileSys.wordToFD (SysWord.fromInt n)
         val _=Posix.IO.writeVec (fd (Pty.output s),Word8VectorSlice.full (Byte.stringToBytes "line\n"))
         fun all acc=
              if String.isSubstring "got line" acc then acc
              else case Byte.bytesToString (Posix.IO.readVec (fd (Pty.input s),1000)) handle OS.SysErr _ => "" of
                     "" => acc
                   | more => all (acc^more)
         val got=all ""
       in ignore (Subprocess.wait (SOME (Pty.process s)));Pty.close s;back ();String.isSubstring "got line" got end
  val ()=T.skipUnless (not windows,"a descriptor's number is the child's on POSIX")
              (fn () => T.check ("Pty.spawn/without-standard-input",withoutInput))
  fun closed () =
       let val s=start () val _=Subprocess.wait (SOME (Pty.process s))
           val ()=(Pty.close s;Pty.close s)
       in s end
  val ()=T.check ("Pty.close/idempotent",fn () => (ignore (closed ());true))
  val ()=T.check ("Pty.Closed/input-after-close",fn () =>
       (ignore (Pty.input (closed ()));false) handle Pty.Closed => true)
end
