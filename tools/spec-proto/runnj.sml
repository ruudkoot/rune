(* runnj.sml -- the entry point for SML/NJ's ml-build *)
structure RunNJ =
struct
  fun entry (_ : string, args : string list) = (Main.main args; OS.Process.success)
end
