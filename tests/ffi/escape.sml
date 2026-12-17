(* An exception a callback's closure lets escape, with no trusted wrapper to
   keep it (haskell2010 M15: G09). The handler around the native call belongs
   to the frames parked below the callback's delimiter, so the VM does not
   take it: the program ends as at an uncaught exception, "in a foreign
   callback", with nothing printed. Compiled with --allow-prim. *)
val foreign = _prim "foreign" : int * Word64.word * Word64.word * string * string ->
  bool * Word64.word * string * string * int * Word32.word
val callback = _prim "foreign_callback" : string * string * (string -> string) ->
  bool * Word64.word * string * int * Word32.word
fun word (w : Word64.word) = String.implode (List.tabulate (8, fn i =>
  Char.chr (Word64.toInt (Word64.andb (Word64.>> (w, Word.fromInt (i * 8)), 0w255)))))
fun request (operation, id, metadata, bytes) =
  let val (ok, result, _, message, _, _) = foreign (operation, id, 0w0, metadata, bytes)
  in if ok then result else raise Fail message end
val i32 = Char.chr 5
val pointer = Char.chr 11
val library = request (1, 0w0, hd (CommandLine.arguments ()), "")
val apply = request (2, library, "rf_cb_apply", "")
val call = request (8, apply, String.implode [Char.chr 0, i32, pointer, pointer, i32], "")
val (made, thunk, _, _, _) = callback (String.implode [Char.chr 0, i32, pointer, i32],
  str i32 ^ word 0w0, fn _ => raise Fail "escapes its callback")
val () = if made then () else raise Fail "callback"
val () = (ignore (request (9, call, "", str pointer ^ word thunk ^ str pointer ^ word 0w0 ^ str i32 ^ word 0w1));
          print "the native call returned\n")
  handle Fail message => print ("caught below the delimiter: " ^ message ^ "\n")
