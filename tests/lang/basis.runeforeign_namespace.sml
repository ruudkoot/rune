(* The program's own namespace, and a callback called as a function
   (haskell2010 M15: G02, G07). *)
val () = if not (RuneForeign.available ()) then () else
  let fun signed (result : RuneForeign.result) =
        Word64.toLargeIntX (PackWord64Little.subVec (Byte.stringToBytes (#bytes result), 0))
      fun refused action = (action (); false) handle RuneForeign.Error _ => true
      val program = RuneForeign.openProgram ()
      val absSymbol = RuneForeign.symbol (program, "abs")
      val absCall = RuneForeign.prepare {symbol = absSymbol, abi = 0, result = RuneForeign.SInt32,
        arguments = [RuneForeign.SInt32]}
      val () = if signed (RuneForeign.invoke (absCall, [RuneForeign.Signed ~42])) = 42 then ()
        else raise Fail "abs in the program's namespace"
      val () = if refused (fn () => RuneForeign.release program) then () else raise Fail "namespace retained"
      val doubled = RuneForeign.callback {abi = 0, result = RuneForeign.SInt32, arguments = [RuneForeign.SInt32],
        failure = RuneForeign.Default (RuneForeign.Signed ~1),
        function = fn [RuneForeign.Signed n] => RuneForeign.Signed (Int64.* (n, 2)) | _ => raise Fail "arguments"}
      val direct = RuneForeign.prepare {symbol = doubled, abi = 0, result = RuneForeign.SInt32,
        arguments = [RuneForeign.SInt32]}
      val () = if signed (RuneForeign.invoke (direct, [RuneForeign.Signed 21])) = 42 then ()
        else raise Fail "a callback called as a function"
      val () = if refused (fn () => ignore (RuneForeign.prepare {symbol = doubled, abi = 0,
          result = RuneForeign.SInt32, arguments = []})) then ()
        else raise Fail "a callback called by another signature"
  in List.app RuneForeign.release [direct, doubled, absCall, absSymbol, program] end
val () = print "the program's namespace resolves names, and a callback is a function\n"
