(* rt.restore: in the world of an image the collector's return barrier is
   where the frames it was read with have their watermark, also where the
   program that restores it ran compiled code, whose barrier the image does
   not know: without it a minor collection takes what a frame below has held
   since for looked at, and loses it. The options have the heap checked at
   every collection, also where `runevm --restore` carries the world on. *)
val img = "tests/out/rt.restore_barrier.img"
val sink : int list ref = ref []
fun churn 0 = () | churn k = (sink := [k]; churn (k - 1))
val () =
  case Runtime.save img of
    Runtime.Saved => (churn 5000; print "saved\n"; Runtime.restore img)
  | Runtime.Restored => (churn 100; Runtime.collect (); print "restored\n")
val () = churn 100
val () = print ("over: " ^ Int.toString (hd (!sink)) ^ "\n")
