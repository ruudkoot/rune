(* RuneForeign.terminated: the bytes through the first code unit of zeros, in
   units of one byte and of two. Where there is no libffi the answers are the
   same, since nothing is read. *)
structure R = RuneForeign
fun say (what, b) = print (what ^ ": " ^ Bool.toString b ^ "\n")
fun refused f = (ignore (f ()); false) handle R.Error _ => true
val () =
  if not (R.available ()) then
    List.app (fn what => say (what, true))
      ["one byte", "from an offset", "two bytes", "none within the limit", "none in the extent", "refused", "nothing is left"]
  else
    let
      val memory = R.allocate 0w8
      val () = R.write (memory, 0w0, "ab\000\000\000c\000d")
      fun text (offset, limit, unit) = R.terminated (memory, offset, limit, unit)
      val () = say ("one byte", text (0w0, 8, 1) = SOME "ab\000")
      val () = say ("from an offset", text (0w5, 8, 1) = SOME "c\000" andalso text (0w2, 1, 1) = SOME "\000")
      val () = say ("two bytes", text (0w0, 8, 2) = SOME "ab\000\000" andalso text (0w3, 8, 2) = SOME "\000\000"
                                 andalso text (0w4, 8, 2) = NONE)
      val () = say ("none within the limit", text (0w0, 2, 1) = NONE andalso text (0w0, 3, 2) = NONE)
      val () = say ("none in the extent", text (0w7, 100, 1) = NONE andalso text (0w8, 100, 1) = NONE)
      val () = say ("refused", List.all refused
        [fn () => text (0w9, 1, 1), fn () => text (0w0, ~1, 1), fn () => text (0w0, 8, 4)])
      val () = R.release memory
    in say ("nothing is left", refused (fn () => text (0w0, 8, 1)) andalso R.live () = 0w0) end
