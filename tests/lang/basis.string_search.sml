(* A search makes a string only where the first character of what is sought
   stands, so that one through a long text without it leaves nothing behind.
   It made one at every place. *)
val text = String.implode (List.tabulate (1000, fn i => Char.chr (Char.ord #"a" + i mod 20)))
fun search word =
  let
    val was = #objects (Runtime.stats ())
    val found = String.isSubstring word text
    val made = #objects (Runtime.stats ()) - was
  in
    print (word ^ ": " ^ Bool.toString found ^ (if made < 100 then "\n" else ", with many strings made\n"))
  end
val () = List.app search ["zebra", "tab", "tac", "abcdefghijklmnopqrst", "z"]
