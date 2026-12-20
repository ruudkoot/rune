(* Entry point of rhc, the haskell98 roadmap's compiler: compiled by rune
   after the sources of rhc.build. Rune alone builds it (D42). A status
   other than 0 and 1 is a program's own, from `exit`, given as it is. *)
val () = RuneMainHooks.installPass
  {live = NONE,
   instructions = fn () => #instructions (Runtime.stats ()),
   allocated = fn () => #bytes (Runtime.stats ())}
val () = RuneMainHooks.installStore ()
val _ = RuneMainHooks.exitInt (RhcMain.main (CommandLine.name (), CommandLine.arguments ()))
