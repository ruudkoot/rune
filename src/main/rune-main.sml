(* Entry point for the self-hosted build: compiled by rune after the sources of rune.build. *)
val () = RuneMainHooks.installPass
  {live = SOME (fn () => (Runtime.collect (); #live (Runtime.stats ()))),
   instructions = fn () => #instructions (Runtime.stats ()),
   allocated = fn () => #bytes (Runtime.stats ())}
val () = RuneMainHooks.installStore ()
val _ = OS.Process.exit (Serve.main (CommandLine.name (), CommandLine.arguments ()))
