(* RuneForeign.blocking: a call declared to be one that may wait is the call
   it was, and enters no callback. Where there is no libffi the answers are
   the same, since no call is made. *)
structure R = RuneForeign
fun say (what, b) = print (what ^ ": " ^ Bool.toString b ^ "\n")
val windows = List.exists (fn (name, value) => name = "sysname" andalso value = "Windows") (Posix.ProcEnv.uname ())
val size = if #pointerBytes (R.target ()) = 4 then R.UInt32 else R.UInt64
fun refused f = (ignore (f ()); false) handle R.Error _ => true
val made = R.available ()
fun holds f = not made orelse f ()

val library = if made then SOME (R.openLibrary (if windows then "msvcrt.dll" else "libc.so.6")) else NONE
fun prepared (name, result, arguments) =
  let val symbol = R.symbol (valOf library, name)
  in (symbol, R.prepare {symbol = symbol, abi = 0, result = result, arguments = arguments}) end
fun word bytes = CharVector.foldr (fn (c, n) => 256 * n + ord c) 0 bytes

val () = say ("the answer is the call's", holds (fn () =>
  let
    val (symbol, strlen) = prepared ("strlen", size, [R.Pointer])
    val waits = R.blocking strlen
    val memory = R.allocate 0w8
    val () = R.write (memory, 0w0, "seven..\000")
    fun length call = word (#bytes (R.invoke (call, [R.Address (SOME memory)])))
    val same = length strlen = 7 andalso length waits = 7 andalso length (R.blocking waits) = 7
    val few = refused (fn () => R.invoke (waits, []))
    val () = List.app R.release [memory, waits]
  in same andalso few andalso not (R.isLive strlen) andalso (R.release symbol; true) end))
val () = say ("a library is no call", holds (fn () => refused (fn () => R.blocking (valOf library))))

(* qsort of two bytes, whose comparator says that it was entered *)
val () = say ("no callback is entered", holds (fn () =>
  let
    val (symbol, qsort) = prepared ("qsort", R.Void, [R.Pointer, size, size, R.Pointer])
    val entered = ref 0
    val callback = R.callback {abi = 0, result = R.SInt32, arguments = [R.Pointer, R.Pointer], failure = R.Default (R.Signed 0),
                               function = fn _ => (entered := !entered + 1; R.Signed 0)}
    val memory = R.allocate 0w2
    val () = R.write (memory, 0w0, "ba")
    fun sort call = ignore (R.invoke (call, [R.Address (SOME memory), R.Unsigned 0w2, R.Unsigned 0w1, R.Address (SOME callback)]))
    fun rejected () = #rejected (R.callbackStatus {callback = callback, reset = true}) > 0w0
    val () = sort (R.blocking qsort)
    val not_then = !entered = 0 andalso rejected ()
    val () = sort qsort
    val but_then = !entered > 0 andalso not (rejected ())
    val () = List.app R.release [memory, callback, qsort, symbol]
  in not_then andalso but_then end))
val () = Option.app R.release library
val () = say ("nothing is left", holds (fn () => R.live () = 0w0))
