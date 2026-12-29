(* The path that Runtime.save and Runtime.restore are given is read before the
   world is stopped for them, where another worker's collection may move every
   object (docs/runtime.md, In C; runtime/prims.c). Each is asked again and
   again for a file whose name was made that moment, while the other fibers
   allocate: it is refused, busy, since they are there. What it says is why,
   as long as it had the whole name: the operation before it fails for
   another reason, which is what is read where no reason was given. *)
val sink = ref [0]
val over = ref false
val ended = Atomic.new 0
fun churn n = if !over then () else (sink := [n]; if n mod 10 = 0 then Fiber.yield () else (); churn (n + 1))
val crowd = List.tabulate (3, fn _ => Fiber.spawn (fn () => (churn 1; ignore (Atomic.fetchAdd (ended, 1)))))
fun why f = (f (); "nothing") handle OS.SysErr (_, SOME e) => OS.errorName e | OS.SysErr (s, NONE) => s
fun name n = OS.Path.concat ("no such directory", "image-" ^ Int.toString n)
fun missing n = ignore (OS.FileSys.fileSize (name n))
val asked = 40
fun ask f =
  let
    fun go (0, l) = l
      | go (n, l) =
          let val _ = why (fn () => missing n) val file = name n val w = why (fn () => f file)
          in go (n - 1, if List.exists (fn x => x = w) l then l else w :: l) end
  in String.concatWith ", " (go (asked, [])) end
val () = print ("save: " ^ ask (ignore o Runtime.save) ^ "\n")
val () = print ("restore: " ^ ask Runtime.restore ^ "\n")
val () = over := true
val () = while Atomic.get ended < 3 do Fiber.yield ()
