(* Entry point of rscheme, the multi-standard Scheme compiler and interpreter:
   compiled by rune after the sources of rscheme.build. Rune alone builds it
   (D17). A status other than 0 and 1 is a program's own exit code, given as it is. *)
val () = RuneMainHooks.installPass
  {live = SOME (fn () => (Runtime.collect (); #live (Runtime.stats ()))),
   instructions = fn () => #instructions (Runtime.stats ()),
   allocated = fn () => #bytes (Runtime.stats ())}
val () = RuneMainHooks.installStore ()
val _ = RuneMainHooks.exitInt (ScmMain.main (CommandLine.name (), CommandLine.arguments ()))
