(* The program of the test vm-files/callback: what C calls back while debug
   mode is on. It loops, and so polls, where any loop of the VM's but the
   debugger's leaves for the debugger's; a breakpoint in it stops each time the
   program comes there, a step goes on in it and out of it into what called C,
   and a raise stops in it and then ends the callback. *)
val debugHook = _prim "rt_debug_hook" : (int -> unit) -> bool
val debugMode = _prim "rt_debug_mode" : int -> int
val debugBreak = _prim "rt_debug_break" : string * int * bool -> int
val debugStep = _prim "rt_debug_step" : int -> unit
val debugFrames = _prim "rt_debug_frames" : unit -> (int * string * string * int * int) list
val mark = _prim "rt_raise_mark" : int -> int
exception Mine

fun sum (n, a) = if n = 0 then a else sum (n - 1, a + n)
fun word32 n = String.implode (List.map (fn k => Char.chr (n div k mod 256)) [1, 256, 65536, 16777216])
fun number s = List.foldr (fn (c, n) => n * 256 + Char.ord c) 0 (String.explode s)

val calls = ref 0
val fails = ref false
fun order (p, q) =
  let
    val turns = sum (100, 0) div 5050
  in
    calls := !calls + turns;
    if !fails then raise Mine else p - q
  end
fun sorted xs =
  let
    open RuneForeign
    val n = length xs
    val sort = prepare {symbol = symbol (openLibrary "libc.so.6", "qsort"), abi = 0, result = Void, arguments = [Pointer, UInt64, UInt64, Pointer]}
    fun at p = number (read (view (p, 0w0, 0w4), 0w0, 4))
    val compare = callback {abi = 0, result = SInt32, arguments = [Pointer, Pointer], failure = Default (Signed 0),
                            function = fn [Address (SOME p), Address (SOME q)] => Signed (Int64.fromInt (order (at p, at q)))
                                        | _ => raise Fail "arguments"}
    val space = allocate (Word64.fromInt (4 * n))
    val () = write (space, 0w0, String.concat (List.map word32 xs))
    val _ = invoke (sort, [Address (SOME space), Unsigned (Word64.fromInt n), Unsigned 0w4, Address (SOME compare)])
    val s = read (space, 0w0, 4 * n)
  in
    List.tabulate (n, fn i => number (String.substring (s, 4 * i, 4)))
  end

val file = "tests/runtime/debugcallback.sml"
(* what stopped the program at which line of this file; a stop in another file, the library's, goes on out of its
   function and is not told *)
val stops = ref ([] : (int * int) list)
val steps = ref ([] : int list)   (* how each stop ends: 0 on, 1 into, 2 over, 3 out, and 4 out with no breakpoint left *)
fun hook event =
  case debugFrames () of
    (_, _, f, line, _) :: _ =>
      if f <> file then debugStep 3
      else
        (stops := (event, line) :: !stops;
         case !steps of
           [] => debugStep 0
         | 4 :: rest => (ignore (debugBreak ("", 0, false)); steps := rest; debugStep 3)
         | s :: rest => (steps := rest; debugStep s))
  | [] => print "a stop with no frame\n"

val held = ref sorted
fun show xs = String.concatWith " " (List.map Int.toString xs)
fun try (what, mode, breaks, ends) =
  let
    val () = (calls := 0; stops := []; steps := ends)
    val _ = debugBreak ("", 0, false)
    val () = List.app (fn line => if debugBreak (file, line, true) > 0 then () else print ("no code at line " ^ Int.toString line ^ "\n")) breaks
    val _ = debugMode mode
    val result = (ignore (mark ~1); show (!held [5, 3, 9, 1, 7])) handle e => exnName e
    val _ = debugMode 0
  in
    print (what ^ ": " ^ result ^ "; " ^ Int.toString (!calls) ^ " calls"
           ^ String.concat (List.map (fn (e, l) => "; " ^ Int.toString e ^ " at " ^ Int.toString l) (List.rev (!stops))) ^ "\n")
  end

val () = if debugHook hook then () else print "no debugger\n"
val () = try ("no debug mode", 0, [], [])
val () = try ("debug mode", 1, [], [])
val () = try ("a breakpoint", 1, [24], [])
val () = try ("steps", 1, [24], [1, 2, 0])
val () = try ("out of the callback", 1, [24], [0, 0, 4, 3])
val () = fails := true
val () = try ("a raise", 3, [], [])
val () = try ("an exception", 1, [], [])
