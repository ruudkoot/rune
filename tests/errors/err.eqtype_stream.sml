(* the imperative streams are abstract, though they are cells: IMPERATIVE_IO
   has "type instream" and "type outstream" *)
val same = TextIO.stdOut = TextIO.stdOut
