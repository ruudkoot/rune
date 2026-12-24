(* What the compiler's reader of the stack bytecode (src/isa/rbc.sml) and
   its check (src/isa/rbccheck.sml) say of a file: `accepted`, status 0, or
   why it is refused, status 1. The oracle rbc-refusals
   (tests/runner/oracles.sml) gives it files written by hand. *)
fun bytesOf file =
  let val ins = BinIO.openIn file
  in Byte.bytesToString (BinIO.inputAll ins) before BinIO.closeIn ins end

fun refused why = (print (why ^ "\n"); OS.Process.exit OS.Process.failure)

val () =
  case CommandLine.arguments () of
    [file] => ((RbcCheck.check (Rbc.read (bytesOf file)); print "accepted\n")
               handle Rbc.Bad why => refused why | RbcCheck.Refused why => refused why)
  | _ => (TextIO.output (TextIO.stdErr, "usage: rbcread FILE\n"); OS.Process.exit OS.Process.failure)
