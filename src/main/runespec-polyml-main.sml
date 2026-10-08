(* Poly/ML entry point of runespec: polyc exports `main`. *)
fun main () = OS.Process.exit (SpecMain.main (CommandLine.name (), CommandLine.arguments ()))
