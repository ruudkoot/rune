(* C's stdio and the program's streams on one standard output and one
   standard input (docs/runtime.md, The files): what each prints comes in
   the order it was printed in, though nobody flushes, and what the one has
   read of a file the other reads on from. Only the C library is called. *)
val foreign = RuneForeign.available ()
val windows = List.exists (fn (name, value) => name = "sysname" andalso value = "Windows") (Posix.ProcEnv.uname ())
val () = print "1 the program, before a library is open\n"

(* puts s and getchar (): C's, and where there is no foreign interface the
   same of the program's own, so that the test says the same; a library asked
   for in vain leaves the streams C's all the same *)
val (puts, getchar, close) =
  if not foreign then
    (ignore (RuneForeign.openLibrary "none") handle RuneForeign.Error _ => ();
     (fn s => print (s ^ "\n"),
      fn () => case TextIO.input1 TextIO.stdIn of SOME c => Char.ord c | NONE => ~1,
      fn () => ()))
  else
    let
      val library = RuneForeign.openLibrary (if windows then "msvcrt.dll" else "libc.so.6")
      fun function (name, arguments) =
        let val symbol = RuneForeign.symbol (library, name)
        in (RuneForeign.prepare {symbol = symbol, abi = 0, result = RuneForeign.SInt32, arguments = arguments}, symbol) end
      val (cPuts, putsSymbol) = function ("puts", [RuneForeign.Pointer])
      val (cGetchar, getcharSymbol) = function ("getchar", [])
      fun puts s =
        let val text = RuneForeign.allocate (Word64.fromInt (size s + 1))
        in RuneForeign.write (text, 0w0, s ^ "\000");
           ignore (RuneForeign.invoke (cPuts, [RuneForeign.Address (SOME text)]));
           RuneForeign.release text end
      fun getchar () =
        Word64.toIntX (PackWord64Little.subVec (Byte.stringToBytes (#bytes (RuneForeign.invoke (cGetchar, []))), 0))
    in
      (puts, getchar, fn () => List.app RuneForeign.release [cPuts, cGetchar, putsSymbol, getcharSymbol, library])
    end

val () = puts "2 C"
val () = print "3 the program, by print\n"
val () = puts "4 C"
val () = puts "5 C"
val () = TextIO.output (TextIO.stdOut, "6 the program, by a stream\n")
val () = puts "7 C"

(* a file of 3,000 lines of eight bytes, more than a block of either, made
   the standard input *)
val name = OS.FileSys.tmpName ()
fun line n = StringCvt.padLeft #"0" 7 (Int.toString n) ^ "\n"
val () =
  let val out = TextIO.openOut name
  in List.app (fn n => TextIO.output (out, line n)) (List.tabulate (3000, fn n => n)); TextIO.closeOut out end
val () =
  let val file = Posix.FileSys.openf (name, Posix.FileSys.O_RDONLY, Posix.FileSys.O.flags [])
  in Posix.IO.dup2 {old = file, new = Posix.FileSys.stdin}; Posix.IO.close file end

(* C reads a character, and ahead: the program goes on with the next *)
val () = print ("C reads " ^ Int.toString (getchar () - 48) ^ "\n")
val () = print ("the program reads " ^ valOf (TextIO.inputLine TextIO.stdIn))
val () = print ("the program reads " ^ valOf (TextIO.inputLine TextIO.stdIn))
(* The program has a block, of which its stream keeps what is not read yet;
   C reads on after it, and the program after that. *)
val () = print ("the program reads " ^ valOf (TextIO.inputLine TextIO.stdIn))
val c = getchar ()
val rest = TextIO.inputAll TextIO.stdIn
val () = print ("in all " ^ Int.toString (1 + 23 + 1 + size rest) ^ " bytes, the last " ^
                String.extract (rest, size rest - 8, NONE))
val () = print ("both at the end: " ^ Bool.toString (getchar () < 0 andalso TextIO.endOfStream TextIO.stdIn) ^ "\n")
val () = (Posix.IO.close Posix.FileSys.stdin; OS.FileSys.remove name; close ())
val () = print "the program, the library closed\n"
