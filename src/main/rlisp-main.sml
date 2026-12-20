(* Entry point of rlisp, the ANSI Common Lisp compiler and interpreter:
   compiled by rune after the sources of rlisp.build. Rune alone builds it. *)
val () = RuneMainHooks.installPass
  {live = SOME (fn () => (Runtime.collect (); #live (Runtime.stats ()))),
   instructions = fn () => #instructions (Runtime.stats ()),
   allocated = fn () => #bytes (Runtime.stats ())}
val () = RuneMainHooks.installStore ()
val _ = RuneMainHooks.exitInt (ClMain.main (CommandLine.name (), CommandLine.arguments ()))
