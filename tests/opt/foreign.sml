(* Runtime.restore of an image of another program: the run becomes the
   other world, in a native executable too, which has no native code for it
   and carries it on in the JIT (docs/native.md, Images). The oracle exe's
   @images runs it. *)
val () = (Runtime.restore "tests/out/rt.save_first.img"; print "restored\n")
         handle OS.SysErr (_, SOME e) => print ("refused: " ^ OS.errorName e ^ "\n")
