(* Entry point of rprolog, the ISO Prolog compiler with SWI-Prolog extensions:
   compiled by rune after the sources of rprolog.build. Rune alone builds it
   (D17). A status other than 0 and 1 is a program's own, from `halt/1`, given
   as it is. *)
val () = RuneMainHooks.installPass
  {live = SOME (fn () => (Runtime.collect (); #live (Runtime.stats ()))),
   instructions = fn () => #instructions (Runtime.stats ()),
   allocated = fn () => #bytes (Runtime.stats ())}
val () = RuneMainHooks.installStore ()
val _ = RuneMainHooks.exitInt (RprologMain.main (CommandLine.name (), CommandLine.arguments ()))
