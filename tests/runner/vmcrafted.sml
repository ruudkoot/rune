(* Bytecode that no compiler makes, each file wrong in one thing that the
   loader's check of the structure sees (docs/bytecode.md, What is checked):
   refused, with that message and status 2, before anything of it runs. The
   listings are those of tests/runner/bytecode.sml. What the loader reads
   before the code is in vmchecks.sml. *)
structure VMCrafted =
struct
  open Sh
  exception Failed of string
  fun need (ok, why) = if ok then () else raise Failed why
  fun times (n, s) = String.concat (List.tabulate (n, fn _ => s))

  (* of the stack bytecode: a name, what the message says, and the listing *)
  val stack =
    [("under", "the stack underflows at 0", ["function main 1", "POP", "UNIT", "RET"]),
     ("end", "the code runs off the end of main", ["function main 1", "UNIT"]),
     ("empty", "a function without code", ["function main 1", "function f 1", "UNIT", "RET"]),
     ("leaves", "bad jump target at 0", ["function main 1", "JUMP @f", "function f 1", "f:", "UNIT", "RET"]),
     ("handler-left", "a handler still installed where main is left at 6",
      ["function main 1", "PUSHHANDLER @h", "UNIT", "RET", "h:", "RET"]),
     ("handler-tail", "a handler still installed where main is left at",
      ["function main 1", "PUSHHANDLER @h", "UNIT", "TAILCALLK &main 1", "h:", "RET"]),
     ("handler-none", "a handler removed at 0 where none is installed", ["function main 1", "POPHANDLER", "UNIT", "RET"]),
     ("handler-ways", "handlers are installed at",
      ["function main 1", "CON0 1", "JUMPIF @a", "PUSHHANDLER @h", "a:", "UNIT", "RET", "h:", "RET"]),
     ("arity-alone", "an ARITY at 1 that follows no CLOSURE", ["function main 2", "UNIT", "ARITY 2", "RET"]),
     ("arity-jump", "bad jump target at 0",
      ["function main 2", "JUMP @a", "CLOSURE &main 0", "a:", "ARITY 2", "RET"]),
     ("arity-locals", "a closure of 2 parameters of a function of 1 locals", ["function main 1", "CLOSURE &main 0", "ARITY 2", "RET"]),
     ("arity-most", "bad operand for ARITY", ["function main 100", "CLOSURE &main 0", "ARITY 65", "RET"]),
     ("calln-most", "bad operand for CALLN", ["function main 1", times (66, "UNIT\n"), "CALLN 66", "RET"]),
     ("conn", "bad operand for CONN", ["function main 1", "CONN 1 0", "RET"]),
     ("word-below", "bad operand for SWITCHWORD", ["function main 1", "UNIT", "SWITCHWORD 1 -1", "JUMP @a", "a:", "UNIT", "RET"]),
     ("word-over", "bad operand for SWITCHWORD", ["function main 1", "UNIT", "SWITCHWORD 1 1073741824", "JUMP @a", "a:", "UNIT", "RET"]),
     ("table", "table at", ["function main 1", "UNIT", "SWITCH 2", "JUMP @a", "a:", "UNIT", "RET"]),
     (* (a name has no space in a listing) *)
     ("apply", "a function that <apply 2 1> cannot be", ["function main 1", "UNIT", "RET", "function <apply_2_1> 3", "UNIT", "RET"]),
     ("selects", "a program that makes selectors, and suspensions that run again",
      ["function main 1", "UNIT", "UNIT", "INT 0", "PRIM thunk_selector", "RET", "function f 1", "UNIT", "UPDATE", "UNIT", "RET"]),
     ("deep", "deep at", ["function main 1", "CON0 1", "JUMPIF @a", "UNIT", "a:", "UNIT", "RET"]),
     ("callk", "bad operand for CALLK", ["function main 1", "UNIT", "UNIT", "CALLK &main 2", "RET"])]

  (* and of the register one *)
  val registers =
    [("end", "the code runs off the end of main", ["function main 1", "UNIT 0"]),
     ("end-call", "the code runs off the end of main", ["function main 1", "CALL 0 0", "RESULT 0", "function f 1", "RET 0"]),
     ("empty", "a function without code", ["function main 1", "function f 1", "RET 0"]),
     ("result", "a RESULT that follows no call at 5", ["function main 1", "UNIT 0", "RESULT 0", "RET 0"]),
     ("no-result", "a call that no RESULT follows at 9", ["function main 1", "CALL 0 0", "RET 0"]),
     ("result-jump", "bad jump target at 0", ["function main 1", "JUMP @a", "CALL 0 0", "a:", "RESULT 0", "RET 0"]),
     ("catch", "a CATCH that code runs into at 5", ["function main 1", "UNIT 0", "CATCH 0", "RET 0"]),
     ("catch-jump", "bad jump target at 5", ["function main 1", "PUSHHANDLER @h", "JUMP @h", "h:", "CATCH 0", "RET 0"]),
     ("no-catch", "bad jump target at 0", ["function main 1", "PUSHHANDLER @h", "POPHANDLER", "h:", "RET 0"]),
     ("handler-left", "a handler still installed where main is left at 5",
      ["function main 1", "PUSHHANDLER @h", "RET 0", "h:", "CATCH 0", "RET 0"]),
     ("handler-tail", "a handler still installed where main is left at 5",
      ["function main 1", "PUSHHANDLER @h", "TAILCALL 0 0", "h:", "CATCH 0", "RET 0"]),
     ("handler-none", "a handler removed at 0 where none is installed", ["function main 1", "POPHANDLER", "RET 0"]),
     ("handler-ways", "handlers are installed at",
      ["function main 1", "JUMPIF 0 @a", "PUSHHANDLER @h", "a:", "RET 0", "h:", "CATCH 0", "RET 0"]),
     ("closuren-registers", "a closure of 2 parameters of a function of 1 registers", ["function main 1", "CLOSUREN 0 &main 2 0", "RET 0"]),
     ("closuren-one", "bad operand for CLOSUREN", ["function main 1", "CLOSUREN 0 &main 1 0", "RET 0"]),
     ("closuren-most", "bad operand for CLOSUREN", ["function main 100", "CLOSUREN 0 &main 65 0", "RET 0"]),
     ("calln-one", "bad operand for CALLN", ["function main 1", "CALLN 0 1 0", "RESULT 0", "RET 0"]),
     ("calln-most", "bad operand for CALLN", ["function main 1", "CALLN 0 65" ^ times (65, " 0"), "RESULT 0", "RET 0"]),
     ("conn", "bad operand for CONN", ["function main 1", "CONN 0 1 0", "RET 0"]),
     ("retn-one", "bad operand for RETN", ["function main 1", "RETN 1 0"]),
     ("retn-most", "bad operand for RETN", ["function main 1", "RETN 17" ^ times (17, " 0")]),
     ("resultx-first", "bad operand for RESULTX", ["function main 1", "RESULTX 0 0", "RET 0"]),
     ("resultx-most", "bad operand for RESULTX", ["function main 1", "RESULTX 0 16", "RET 0"]),
     ("word-below", "bad operand for SWITCHWORD", ["function main 1", "SWITCHWORD 0 1 -1", "JUMP @a", "a:", "RET 0"]),
     ("word-over", "bad operand for SWITCHWORD", ["function main 1", "SWITCHWORD 0 1 1073741824", "JUMP @a", "a:", "RET 0"]),
     ("table", "bad table of a switch at", ["function main 1", "SWITCH 0 2", "JUMP @a", "a:", "RET 0"]),
     ("table-jump", "bad jump target at 0", ["function main 1", "JUMP @t", "SWITCH 0 1", "t:", "JUMP @a", "a:", "RET 0"]),
     ("apply", "a function that <apply 2 1> cannot be", ["function main 1", "RET 0", "function <apply_2_1> 3", "RET 0"]),
     ("selects", "a program that makes selectors, and suspensions that run again",
      ["function main 1", "INT 0 0", "PRIM thunk_selector 0 0 0 0", "RET 0", "function f 1", "UPDATE 0", "RET 0"]),
     ("callk", "bad operand for CALLK", ["function main 1", "CALLK &main 2 0 0", "RESULT 0", "RET 0"])]

  (* a count that the file has not the bytes for, in each table that has one *)
  fun counts defs =
    let
      val zero = BytecodeFixture.u32 0 and one = BytecodeFixture.u32 1 and most = BytecodeFixture.u32 10000000
      val h = BytecodeFixture.header defs
      val ret = "\000"   (* HALT *)
      val f = zero ^ zero ^ one ^ zero ^ one ^ BytecodeFixture.text "f" ^ BytecodeFixture.u32 (size ret) ^ ret
    in
      [("constants", "bad constant table", h ^ most),
       ("functions", "bad function table", h ^ zero ^ zero ^ most),
       ("files", "bad file table", h ^ f ^ BytecodeFixture.u32 1000000),
       ("lines", "bad line table", h ^ f ^ zero ^ most ^ zero),
       ("names", "bad table of inlined functions", h ^ f ^ zero ^ zero ^ zero ^ most),
       ("frames", "bad table of inlined functions", h ^ f ^ zero ^ zero ^ zero ^ zero ^ most ^ zero)]
    end
  (* and the section of the representations: a function's parameters, its registers, a block's parameters *)
  fun sections defs =
    let
      fun u n = BytecodeFixture.u32 n
      val h = BytecodeFixture.header defs
      fun coded (code, section) =
        h ^ u 0 ^ u 0 ^ u 1 ^ u 0 ^ u 1 ^ BytecodeFixture.text "f" ^ u (size code) ^ code ^ times (6, u 0) ^ u 1 ^ section
      fun file section = coded ("\000", section)
    in
      [("parameters", "f has 2 parameters and 1 registers", file (u 2 ^ u 1 ^ "\000" ^ u 0 ^ u 0))]
      @ (* a tuple of nothing, which is unit, in a register said to have a pointer (REP_PTR) *)
        [("tuple", "the representation of register 0 of f disagrees with the code at 0",
          coded (BytecodeFixture.opcode (defs, "TUPLE") ^ u 0 ^ u 0 ^ "\000", u 1 ^ u 1 ^ "\006" ^ u 0 ^ u 0))]
      @ [("blocks", "bad representations section", file (u 1 ^ u 1 ^ "\000" ^ u 10000000)),
         ("loops", "bad representations section", file (u 1 ^ u 1 ^ "\000" ^ u 0 ^ u 10000000))]
    end

  fun refused {vm, defs, listings, files, directory} =
    let
      val () = mkdirs directory
      fun spaced data =
        let val (before', from) = Substring.position "<apply_2_1>" (Substring.full data)
        in if Substring.isEmpty from then data else BytecodeFixture.patched (data, Substring.size before', "<apply 2 1>") end
      fun assembled lines =
        let val listing = directory ^ "/listing"
        in write (listing, String.concat (List.map (fn l => l ^ "\n") lines));
           spaced (BytecodeFixture.assemble {opdefs = defs, primdefs = "runtime/prims.def", listing = listing}) end
      fun check (name, message, data) =
        let
          val file = directory ^ "/" ^ name
          val () = write (file ^ ".rbc", data)
          val status = Children.exec {addressSpace = NONE, cpuTime = NONE, fileSize = NONE, core = SOME 0} (unsetEnv ["FORCE_COLOR", "CLICOLOR_FORCE"])
                         {cmd = [fromRoot vm, file ^ ".rbc"], dir = SOME directory, stdin = "", stdout = file ^ ".out", stderr = file ^ ".err", timeout = 60}
        in need (status = 2 andalso String.isSubstring message (read (file ^ ".err")),
                 name ^ ": expected status 2 and " ^ message ^ "; got " ^ Int.toString status ^ ": " ^ firstLine (file ^ ".err")) end
    in
      List.app (fn (name, message, lines) => check (name, message, assembled lines)) listings;
      List.app check files;
      length listings + length files
    end
  fun run {vms, directory} =
    let
      fun one (vm, registerCode) =
        let
          val defs = if registerCode then "runtime/register/regs.def" else "runtime/stack/opcodes.def"
          val files =
            []
            @ counts defs @ (if registerCode then sections defs else [])
          val n = refused {vm = vm, defs = defs, listings = if registerCode then registers else stack,
                           files = files, directory = directory ^ "/" ^ OS.Path.file vm}
        in say ("PASS " ^ vm ^ " refuses " ^ Int.toString n ^ " files\n") end
    in List.app one vms end

end
