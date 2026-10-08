(* MLton entry point of spec-prims: the .mlb lists this file last. *)
val _ = OS.Process.exit (SpecPrims.main (CommandLine.name (), CommandLine.arguments ()))
