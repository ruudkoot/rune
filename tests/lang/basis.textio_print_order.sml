(* What a program writes to its standard output through print and through a
   stream reaches it in the order written, though neither writes at once:
   they share one buffer, which the VM keeps. The same of a second stream on
   the writer of the first, of a line longer than the buffer, and of what
   goes to the standard error in between. The child's output is a file, read
   back, so that nothing is written at a newline as on a terminal. *)
val file = "basis.textio_print_order.tmp"
fun write () =
  (print "1 print\n";
   TextIO.output (TextIO.stdOut, "2 output\n");
   print "3 pr"; TextIO.output1 (TextIO.stdOut, #"i"); print "nt\n";
   TextIO.outputSubstr (TextIO.stdOut, Substring.extract ("no 4 outputSubstr\n", 3, NONE));
   TextIO.StreamIO.output (TextIO.getOutstream TextIO.stdOut, "5 StreamIO\n");
   print (String.implode (List.tabulate (5000, fn _ => #"p")) ^ "\n");
   TextIO.output (TextIO.stdOut, "6 output\n");
   TextIO.output (TextIO.stdOut, String.implode (List.tabulate (5000, fn _ => #"o")) ^ "\n");
   print "7 print\n";
   TextIO.output (TextIO.stdErr, "");
   List.app (fn i => if i mod 2 = 0 then print (Int.toString i ^ "\n")
                     else TextIO.output (TextIO.stdOut, Int.toString i ^ "\n"))
            (List.tabulate (3000, fn i => i)))
val () =
  case Posix.Process.fork () of
    NONE =>
      let val fd = Posix.FileSys.creat (file, Posix.FileSys.S.flags [Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr])
      in
        Posix.IO.dup2 {old = fd, new = Posix.FileSys.stdout};
        write ();
        TextIO.flushOut TextIO.stdOut;
        Posix.Process.exit 0w0   (* (which writes no line of --count) *)
      end
  | SOME child => ignore (Posix.Process.waitpid (Posix.Process.W_CHILD child, []))
val ins = TextIO.openIn file
fun line () = case TextIO.inputLine ins of SOME l => l | NONE => "(the end)\n"
fun short l = if size l > 100 then String.substring (l, 0, 3) ^ "... " ^ Int.toString (size l) ^ "\n" else l
val () = List.app (fn _ => print (short (line ()))) (List.tabulate (9, fn i => i))
fun numbers i = if i = 3000 then "in order\n" else if line () = Int.toString i ^ "\n" then numbers (i + 1) else "not " ^ Int.toString i ^ "\n"
val () = print ("the numbers: " ^ numbers 0)
val () = print (line ())
val () = (TextIO.closeIn ins; OS.FileSys.remove file)
