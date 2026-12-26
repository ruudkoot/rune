(* The interrupt's mask around a callback (docs/ffi/callbacks.md): on when it
   starts, and after it what it was before, whether the callback leaves it
   alone, opens it or shuts it. Where there is no libffi the answers are the
   same, since no callback runs. *)
fun masked () = let val was = Runtime.maskInterrupt true in ignore (Runtime.maskInterrupt was); was end
fun say (what, b) = print (what ^ ": " ^ Bool.toString b ^ "\n")
val windows = List.exists (fn (name, value) => name = "sysname" andalso value = "Windows") (Posix.ProcEnv.uname ())
val size = if #pointerBytes (RuneForeign.target ()) = 4 then RuneForeign.UInt32 else RuneForeign.UInt64
(* qsort of two bytes, whose comparator does f; what the mask was as it began *)
fun sorted f =
  if not (RuneForeign.available ()) then true else
  let
    val library = RuneForeign.openLibrary (if windows then "msvcrt.dll" else "libc.so.6")
    val symbol = RuneForeign.symbol (library, "qsort")
    val call = RuneForeign.prepare {symbol = symbol, abi = 0, result = RuneForeign.Void,
      arguments = [RuneForeign.Pointer, size, size, RuneForeign.Pointer]}
    val began = ref false
    val callback = RuneForeign.callback {abi = 0, result = RuneForeign.SInt32,
      arguments = [RuneForeign.Pointer, RuneForeign.Pointer], failure = RuneForeign.Default (RuneForeign.Signed 0),
      function = fn _ => (began := masked (); f (); RuneForeign.Signed 0)}
    val memory = RuneForeign.allocate 0w2
    val () = RuneForeign.write (memory, 0w0, "ba")
    val _ = RuneForeign.invoke (call, [RuneForeign.Address (SOME memory), RuneForeign.Unsigned 0w2,
                                       RuneForeign.Unsigned 0w1, RuneForeign.Address (SOME callback)])
  in
    List.app RuneForeign.release [memory, callback, call, symbol, library];
    !began
  end
fun set b () = ignore (Runtime.maskInterrupt b)
fun round (what, f) =
  (say (what ^ ", in it", sorted f); say (what ^ ", after it", masked ()))
val () = say ("before", masked ())
val () = round ("a callback that leaves the mask alone", fn () => ())
val () = round ("one that opens it", set false)
val () = round ("one that shuts it", set true)
val () = set true ()
val () = round ("under the mask, one that opens it", set false)
val () = set false ()
val () = say ("at the end", masked ())
