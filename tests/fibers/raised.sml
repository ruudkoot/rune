(* What a function that foreign code calls back raises comes out of the call
   that the foreign code was called by, whatever other fibers do that call
   foreign functions too: each fiber has C's qsort call a comparison that
   raises an exception of its own, over and over, and gets that one and no
   other's (RuneForeign.activation). Some comparisons sleep first, in place,
   and no other worker may call meanwhile. A build without the foreign functions, or
   without a libc.so.6, has nothing to show. *)
exception Mine of int * int
fun sort () =
  let
    open RuneForeign
    val libc = openLibrary "libc.so.6"
    val sort = prepare {symbol = symbol (libc, "qsort"), abi = 0, result = Void, arguments = [Pointer, UInt64, UInt64, Pointer]}
    val space = allocate 0w16
    val () = write (space, 0w0, "bbbbaaaaddddcccc")
  in
    fn compare =>
      let
        val f = callback {abi = 0, result = SInt32, arguments = [Pointer, Pointer], failure = Default (Signed 0), function = fn _ => compare ()}
      in
        (ignore (invoke (sort, [Address (SOME space), Unsigned 0w4, Unsigned 0w4, Address (SOME f)])); release f)
        handle e => (release f; raise e)
      end
  end
val fibers = 4 and rounds = 60
val wrong = Atomic.new 0 and over = Atomic.new 0
(* how often a sort asks that raises nothing, whose comparisons say `equal` *)
fun asked (sorts, first) = let val n = ref 0 in sorts (fn () => (first (); n := !n + 1; RuneForeign.Signed 0)); !n end
fun one (k, often) () =
  let
    val sorts = sort ()
    fun rest n () = if n mod 10 = 0 then OS.Process.sleep (Time.fromMicroseconds 100) else ()
    fun go 0 = ()
      | go n =
          (* every third raises nothing, and must get nothing and be asked as often as any *)
          let
            val right = if n mod 3 = 0 then asked (sorts, rest n) = often
                        else (sorts (fn () => (rest n (); raise Mine (k, n))); false) handle Mine (k', n') => k' = k andalso n' = n
          in if right then () else ignore (Atomic.fetchAdd (wrong, 1)); go (n - 1) end
  in go rounds; ignore (Atomic.fetchAdd (over, 1)) end
fun until () = if Atomic.get over < fibers then (Fiber.yield (); until ()) else ()
val () =
  if RuneForeign.available () andalso ((ignore (RuneForeign.openLibrary "libc.so.6"); true) handle RuneForeign.Error _ => false) then
    let val often = asked (sort (), fn () => ())
    in List.app (fn k => ignore (Fiber.spawn (one (k, often)))) (List.tabulate (fibers, fn k => k)); until () end
  else ()
val () = print ("another's exception, or none: " ^ Int.toString (Atomic.get wrong) ^ " times\n")
