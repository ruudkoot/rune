(* A callback from C among fibers whose turns end (docs/runtime.md, Fibers):
   while one runs, its C frames lie on the worker's stack, so its fiber
   keeps the worker for as long as it computes, however many slices that is,
   and the others get their turns once it has returned. C's qsort calls the
   comparison, which computes for many a slice and looks whether another
   fiber has run meanwhile; two others do nothing but count. A build without
   the foreign functions has nothing to show. Named libc.so.6, so for this
   system alone. *)
fun sum (n, a) = if n = 0 then a else sum (n - 1, a + n)
fun word32 n = String.implode (List.map (fn k => Char.chr (n div k mod 256)) [1, 256, 65536, 16777216])
fun number s = List.foldr (fn (c, n) => n * 256 + Char.ord c) 0 (String.explode s)

val stop = Atomic.new false
val steps = Atomic.new 0
fun busy () = if Atomic.get stop then () else (ignore (Atomic.fetchAdd (steps, 1)); busy ())

val calls = ref 0 and disturbed = ref 0
fun compare (p, q) =
  let
    val before' = Atomic.get steps
    val _ = sum (5000, 0)
  in
    calls := !calls + 1;
    if Atomic.get steps = before' then () else disturbed := !disturbed + 1;
    p - q
  end

fun sorted xs =
  let
    open RuneForeign
    val n = List.length xs
    val libc = openLibrary "libc.so.6"
    val sort = prepare {symbol = symbol (libc, "qsort"), abi = 0, result = Void,
                        arguments = [Pointer, UInt64, UInt64, Pointer]}
    fun at p = number (read (view (p, 0w0, 0w4), 0w0, 4))
    val callback =
      callback {abi = 0, result = SInt32, arguments = [Pointer, Pointer], failure = Default (Signed 0),
                function = fn [Address (SOME p), Address (SOME q)] => Signed (Int64.fromInt (compare (at p, at q)))
                            | _ => raise Fail "arguments"}
    val space = allocate (Word64.fromInt (4 * n))
    val () = write (space, 0w0, String.concat (List.map word32 xs))
    val _ = invoke (sort, [Address (SOME space), Unsigned (Word64.fromInt n), Unsigned 0w4, Address (SOME callback)])
    val s = read (space, 0w0, 4 * n)
  in
    List.tabulate (n, fn i => number (String.substring (s, 4 * i, 4)))
  end

val n = 40
fun check () = not (RuneForeign.available ()) orelse sorted (List.tabulate (n, fn i => i * 7 mod n)) = List.tabulate (n, fn i => i)

val _ = Fiber.spawn busy
val _ = Fiber.spawn busy
val right = check ()
(* the others run between two calls, at the latest now *)
fun wait () = if Atomic.get steps > 0 then () else (Fiber.yield (); wait ())
val () = wait ()
val () = Atomic.set (stop, true)
val () = print ("sorted: " ^ Bool.toString (right andalso (not (RuneForeign.available ()) orelse !calls >= n - 1)) ^ "\n")
val () = print ("callbacks in which another fiber ran: " ^ Int.toString (!disturbed) ^ "\n")
