(* run.sml -- the entry point for MLton and Rune *)
structure Run =
struct
  val () = Main.main (CommandLine.arguments ())
end
