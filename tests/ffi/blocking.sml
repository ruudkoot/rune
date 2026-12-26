(* Foreign calls declared to be ones that may wait (RuneForeign.blocking;
   docs/runtime.md, Fibers): one leaves the other fibers running, and what
   ends it here is what they do meanwhile; one that is not declared runs in
   line, and nobody else does until it is over. Where the program has one
   fiber both are the same. A callback enters from neither thread. With the
   argument "leaves" the program ends while a call is under way. Compiled
   with --allow-prim. *)
structure R = RuneForeign
val stat = _prim "fiber_stat" : int -> int
fun drain () = if stat 1 > 0 then (Fiber.yield (); drain ()) else ()
fun check (name, condition) = if condition then () else raise Fail name
val one = (ignore (Fiber.spawn (fn () => ())); false) handle Fail _ => true

val library = R.openLibrary (hd (CommandLine.arguments ()))
val symbols = ref []
fun prepared (name, result, arguments) =
  let val symbol = R.symbol (library, name)
  in symbols := symbol :: !symbols; R.prepare {symbol = symbol, abi = 0, result = result, arguments = arguments} end
val waits = prepared ("rf_wait", R.SInt32, [R.Pointer, R.SInt32])
val blocking = R.blocking waits
val minute = 60000
fun int bytes = Word8.toInt (Byte.charToByte (String.sub (bytes, 0)))
fun wait (call, flag, limit) =
  let val {bytes, pointer, error} = R.invoke (call, [R.Address (SOME flag), R.Signed (Int64.fromInt limit)])
  in check ("the error is the call's", #number error = 33); int bytes end
fun flag n = let val m = R.allocate 0w4 in R.write (m, 0w0, str (Char.chr n) ^ "\000\000\000"); m end
fun set (m, n) = R.write (m, 0w0, str (Char.chr n) ^ "\000\000\000")
(* f in a fiber of its own, and what waits for what it gives *)
fun later f =
  let
    val got = ref NONE and who = ref NONE
    fun get () = case !got of SOME s => s | NONE => let val w = Fiber.wait () in who := SOME w; Fiber.park w end
  in
    ignore (Fiber.spawn (fn () => let val s = f () in got := SOME s; case !who of SOME w => ignore (Fiber.unpark (w, s)) | NONE => () end));
    get
  end
val log : string list ref = ref []
fun say s = log := s :: !log

(* what holds with one fiber and with many *)
fun common () =
  let
    val m = flag 7
    val () = check ("a call that need not wait", wait (blocking, m, minute) = 7)
    val () = set (m, 0)
    val () = check ("a call to its limit", wait (blocking, m, 5) = 0)
    val () = R.release m
    val () = check ("of what is no call", (ignore (R.blocking library); false) handle R.Error _ => true)
    val () = check ("twice declared", let val m = flag 3 in wait (R.blocking blocking, m, minute) = 3 before R.release m end)
    (* a pointer result, a real one *)
    val offset = prepared ("rf_offset", R.Pointer, [R.Pointer, R.UInt64])
    val m = R.allocate 0w8
    val () = R.write (m, 0w0, "abcdefgh")
    val p = valOf (#pointer (R.invoke (R.blocking offset, [R.Address (SOME m), R.Unsigned 0w3])))
    val () = check ("a pointer", R.read (p, 0w0, 5) = "defgh")
    val quotient = prepared ("rf_quotient", R.Float64, [R.Float64, R.Float64])
    fun third call = #bytes (R.invoke (call, [R.Real 1.0, R.Real 3.0]))
    val near = third quotient
    val () = check ("a real", third (R.blocking quotient) = near)
    (* the rounding mode is the fiber's, on whichever thread its call is made *)
    val mode = IEEEReal.getRoundingMode ()
    val () = IEEEReal.setRoundingMode IEEEReal.TO_POSINF
    val above = third quotient and its = third (R.blocking quotient)
    val () = IEEEReal.setRoundingMode mode
    val () = check ("the fiber's rounding mode", above <> near andalso its = above andalso third (R.blocking quotient) = near)
    val () = check ("an argument too few", (ignore (R.invoke (R.blocking quotient, [])); false) handle R.Error _ => true)
    val () = List.app R.release [p, m, offset, quotient]
    (* a callback gives its failure value, and is counted *)
    val apply = prepared ("rf_cb_apply", R.SInt32, [R.Pointer, R.Pointer, R.SInt32])
    val callback = R.callback {abi = 0, result = R.SInt32, arguments = [R.Pointer, R.SInt32], failure = R.Default (R.Signed 99),
                               function = fn _ => (say "entered"; R.Signed 42)}
    fun call c = int (#bytes (R.invoke (c, [R.Address (SOME callback), R.Address NONE, R.Signed 0])))
    val () = check ("no callback", call (R.blocking apply) = 99 andalso null (!log))
    val {rejected, first} = R.callbackStatus {callback = callback, reset = true}
    val () = check ("which is counted", rejected = 0w1 andalso first = SOME (if one then R.NoActivation else R.WrongThread))
    val () = check ("a callback of the other", call apply = 42 andalso !log = ["entered"])
    val () = log := []
  in List.app R.release [apply, callback] end

fun many () =
  let
    val m = flag 0
    val held = flag 0
    (* one that waits, for what another fiber does *)
    val get = later (fn () => wait (blocking, m, minute))
    val () = drain ()
    val () = check ("it is waited for", stat 10 = 1)
    val () = check ("what it was given stays", (R.release m; false) handle R.Error _ => true)
    val () = check ("and so does the call", (R.release waits; false) handle R.Error _ => true)
    val () = Runtime.collect ()
    val () = set (m, 5)
    val () = check ("it ends", get () = 5)
    (* more than there are helpers *)
    val () = set (m, 0)
    val all = List.tabulate (40, fn _ => later (fn () => wait (blocking, m, minute)))
    val () = drain ()
    val () = check ("forty are waited for", stat 10 = 40)
    val () = set (m, 6)
    val () = check ("forty end", List.all (fn get => get () = 6) all)
    (* not declared: in line *)
    val a = later (fn () => (say "begins"; ignore (wait (waits, held, 20)); say "ends"))
    val b = later (fn () => say "another")
    val () = (a (); b ())
    val () = check ("in line", List.rev (!log) = ["begins", "ends", "another"])
    (* declared: not *)
    val () = log := []
    val a = later (fn () => (say "begins"; ignore (wait (blocking, held, minute)); say "ends"))
    val b = later (fn () => (say "another"; set (held, 1)))
    val () = (a (); b ())
    val () = check ("not in line", List.rev (!log) = ["begins", "another", "ends"])
    val () = log := []
  in List.app R.release [m, held] end

val () = common ()
val () = if one then () else (common (); many (); ignore (later common ()))
val () =
  if null (tl (CommandLine.arguments ())) then
    (R.release blocking; check ("both names", not (R.isLive waits)); List.app R.release (!symbols); R.release library;
     check ("nothing is left", R.live () = 0w0))
  else if one then ()
  else (ignore (Fiber.spawn (fn () => ignore (wait (blocking, flag 0, 1000 * minute)))); drain (); check ("one is left", stat 10 = 1))
val () = print ("PASS blocking calls: " ^ (if one then "one fiber" else "many") ^ "\n")
