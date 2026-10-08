(* MLton entry point of runespec: the .mlb lists this file last. *)
val _ = OS.Process.exit (SpecMain.main (CommandLine.name (), CommandLine.arguments ()))
