(* Entry point of runespec for the self-hosted build: compiled by rune after the sources in sources-spec.txt. *)
val _ = OS.Process.exit (SpecMain.main (CommandLine.name (), CommandLine.arguments ()))
