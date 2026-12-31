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
     ("table-handler", "bad jump target at 0",
      ["function main 1", "PUSHHANDLER @t", "SWITCH 0 1", "t:", "JUMP @h", "POPHANDLER", "RET 0", "h:", "CATCH 0", "RET 0"]),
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
      @ [("representation", "bad representations section", file (u 1 ^ u 1 ^ "\200" ^ u 0 ^ u 0)),
         ("block", "bad representations section", file (u 1 ^ u 1 ^ "\000" ^ u 1 ^ u 0 ^ u 1 ^ u 7 ^ u 0))]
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

  (* ---- images: a world as Runtime.save writes it (docs/bytecode.md, Resource limits and images), changed *)

  (* the heap of an image: where its objects begin, each with its kind and
     its length. It is found by its size, a multiple of 8, that so many
     bytes of objects follow. *)
  type object = {at : int, kind : int, len : int}
  fun number (data, at, n) =
    let fun go (k, acc) = if k = 0 then acc else go (k - 1, acc * 256 + IntInf.fromInt (Char.ord (String.sub (data, at + k - 1))))
    in go (n, 0) end
  fun small (data, at, n) = let val v = number (data, at, n) in if v > 100000000 then ~1 else IntInf.toInt v end
  fun heap data : {objects : object list, ends : int} =
    let
      (* what an object takes in the image after its header of 7 bytes, and in the heap after its of 8 *)
      fun sizes (kind, len) =
        if List.exists (fn k => k = kind) [1, 2, 3, 5, 6, 7, 8, 14, 15] then SOME (9 * len, 8 * len)
        else if kind = 4 orelse kind = 12 then SOME (len, len)
        else if kind = 10 orelse kind = 11 then SOME (8, 8)
        else if kind = 13 then SOME (8 * len, 8 * len)
        else NONE
      fun objects (at, left, acc) =
        if left = 0 then SOME {objects = List.rev acc, ends = at}
        else if left < 0 orelse at + 7 > size data then NONE
        else
          let val kind = Char.ord (String.sub (data, at)) and len = small (data, at + 3, 4)
          in
            if len < 0 then NONE
            else case sizes (kind, len) of
                   NONE => NONE
                 | SOME (there, here) => objects (at + 7 + there, left - 8 - Int.max (8, (here + 7) div 8 * 8), {at = at, kind = kind, len = len} :: acc)
          end
      fun from at =
        if at > 4000 orelse at + 8 > size data then raise Failed "no heap in the image"
        else
          let val used = small (data, at, 8)
          in
            if used < 256 orelse used mod 8 <> 0 then from (at + 1)
            else case objects (at + 8, used, []) of SOME h => h | NONE => from (at + 1)
          end
    in from 60 end
  fun patched (data, changes) = List.foldl (fn ((at, new), d) => BytecodeFixture.patched (d, at, new)) data changes
  fun le8 n = BytecodeFixture.le 8 n

  (* An image's world is refused, or goes on to an end that a program has:
     whatever is changed in it, the loop, which looks at every value it
     takes, meets nothing that it was not told of. *)
  val ends = [0, 1, 2]
  fun given {vm, directory} =
    let
      val run = ref 0
      fun at (name, image) =
        let
          val () = run := !run + 1
          val file = directory ^ "/" ^ name
          val () = write (file ^ ".img", image)
          val status = Children.exec {addressSpace = NONE, cpuTime = SOME 20, fileSize = SOME 10000000, core = SOME 0}
                         (setEnv ("ASAN_OPTIONS", "detect_leaks=0:exitcode=99:allocator_may_return_null=1"))
                         {cmd = fromRoot vm :: (if String.isSubstring "stack" (OS.Path.file vm) then [] else ["--jit=off"])
                                @ ["--heap-limit", "200000000", "--restore", file ^ ".img"], dir = SOME directory,
                          stdin = "", stdout = file ^ ".out", stderr = file ^ ".err", timeout = 20}
        in (status, read (file ^ ".err")) end
    in at end
  (* before anything of it runs: a fatal error is the running program's *)
  fun refusedImage at (name, image) =
    case at (name, image) of
      (status, err) =>
        if status = 2 andalso not (String.isSubstring "fatal error" err) then ()
        else raise Failed (name ^ ": expected a refusal with status 2, got " ^ Int.toString status ^ ": " ^ String.toString (String.substring (err, 0, Int.min (200, size err))))

  fun images {vm, prog, directory} =
    let
      val () = mkdirs directory
      val at = given {vm = vm, directory = directory}
      val status = Children.exec {addressSpace = NONE, cpuTime = NONE, fileSize = NONE, core = SOME 0} (fn e => e)
                     {cmd = [fromRoot vm, prog, "kept", "kept.img"], dir = SOME directory, stdin = "", stdout = directory ^ "/kept.out",
                      stderr = directory ^ "/kept.err", timeout = 60}
      val () = need (status = 0, "no world to change: " ^ firstLine (directory ^ "/kept.err"))
      val data = read (directory ^ "/kept.img")
      val () = need (#1 (at ("whole", data)) = 0, "the world does not go on")
      val {objects, ends} = heap data
      fun one (what, p) = case List.find p objects of SOME (ob : object) => ob | NONE => raise Failed ("no " ^ what ^ " in the world")
      fun of' k (ob : object) = #kind ob = k
      (* the array of five strings that the program keeps, a ref, a closure, an exception and its constructor *)
      val array = one ("array", fn ob => of' 6 ob andalso #len ob = 5)
      val reference = one ("ref", of' 5) and closure = one ("closure", of' 3)
      val exn' = one ("exception", of' 7) and con = one ("exception's constructor", of' 8)
      val string = one ("string", of' 4)
      fun kind (ob : object, k) = patched (data, [(#at ob, str (Char.chr k))])
      fun length (ob : object, n) = patched (data, [(#at ob + 3, BytecodeFixture.le 4 n)])
      fun field (ob : object, i) = #at ob + 7 + 9 * i
      fun value (ob, i, tag, w) = patched (data, [(field (ob, i), str (Char.chr tag) ^ le8 w)])
      val pointer = Char.ord (String.sub (data, field (array, 0)))
      val points = number (data, field (array, 0) + 1, 8)
      val () = need (number (data, field (closure, 0) + 1, 8) mod 2 = 1, "a closure's function is no immediate")
      val immediate = Char.ord (String.sub (data, field (closure, 0)))
      (* pointers to what is no object *)
      val changed =
        [("inside", value (array, 0, pointer, points + 8)), ("odd", value (array, 0, pointer, points + 1)), ("near", value (array, 0, pointer, points + 2)),
         ("null", value (array, 0, pointer, 18446744073709551615)), ("beyond", value (array, 0, pointer, 1073741824))]
        (* a length whose bytes 32 bits do not hold *)
        @ [("length", length (array, 536870912))]
        (* objects that their kind, their length or what their code relies on makes none *)
        @ [("length-more", length (array, 6)), ("length-less", length (array, 4)),
           ("ref-none", patched (String.substring (data, 0, #at reference + 7) ^ String.extract (data, #at reference + 16, NONE),
                                 [(#at reference + 3, BytecodeFixture.u32 0)])),
           ("kind-none", kind (string, 0)), ("kind-gone", kind (string, 9)), ("kind-over", kind (string, 16)), ("tag", value (array, 0, 77, 1)),
           ("function", value (closure, 0, immediate, 2000000001)), ("function-none", value (closure, 0, pointer, points)),
           ("exception", value (exn', 0, pointer, points)), ("constructor", value (con, 0, immediate, 1))]
      val () = List.app (refusedImage at) changed
      (* the frames, each its function, where the call it waits for returned to in the one below, its base and its
         closure, and then the one handler, where it goes, the stack there and its frame: found after the heap by their shape *)
      fun framesAt p =
        let
          fun record i = p + 12 + 24 * i
          fun base i = small (data, record i + 8, 8)
          val n = if p + 64 > size data then raise Failed "no frames in the world" else small (data, p + 4, 8) + 1
          fun rising i = i >= n orelse (base i > base (i - 1) andalso rising (i + 1))
        in
          if n > 1 andalso n < 20 andalso small (data, p, 4) = 1 andalso record n + 28 <= size data andalso small (data, record 0, 4) = 0
             andalso base 0 = 0 andalso rising 1 andalso small (data, record n, 8) = 1
          then (record (n - 1), record n) else framesAt (p + 1)
        end
      val (frame, handlers) = framesAt ends
      fun more (at, bytes) = patched (data, [(at, BytecodeFixture.le bytes (number (data, at, bytes) + 1))])
      val stopped =
        [("frame-function", patched (data, [(frame, BytecodeFixture.u32 1000000)])), ("frame-return", more (frame + 4, 4)), ("frame-base", more (frame + 8, 8)),
         ("handler-code", more (handlers + 8, 4)), ("handler-stack", more (handlers + 12, 8)), ("handler-frame", more (handlers + 20, 8)),
         ("handler-gone", patched (String.substring (data, 0, handlers + 8) ^ String.extract (data, handlers + 28, NONE), [(handlers, le8 0)]))]
      val () = List.app (refusedImage at) stopped
      (* and cut short: before its heap, in it and after *)
      val cuts = [20, 60, #at array, #at array + 9, ends, ends + 3, (ends + size data) div 2, size data - 9, size data - 1]
      val () = List.app (fn n => refusedImage at ("cut" ^ Int.toString n, String.substring (data, 0, n))) cuts
    in say ("PASS " ^ vm ^ " refuses its images\n") end

  (* The same whatever four bytes of an image are changed: n images, the
     same at every run (a linear congruential sequence). Its code is left
     as it is: what is asked of it is asked of a file's, and another
     instruction may be a call of the system's. *)
  fun mutants {vm, prog, directory, n} =
    let
      val () = mkdirs directory
      val at = given {vm = vm, directory = directory}
      val status = Children.exec {addressSpace = NONE, cpuTime = NONE, fileSize = NONE, core = SOME 0} (fn e => e)
                     {cmd = [fromRoot vm, prog, "kept", "kept.img"], dir = SOME directory, stdin = "", stdout = directory ^ "/kept.out",
                      stderr = directory ^ "/kept.err", timeout = 60}
      val () = need (status = 0, "no world to change: " ^ firstLine (directory ^ "/kept.err"))
      val data = read (directory ^ "/kept.img")
      val file = read prog
      val codeAt = BytecodeFixture.codeAt file
      val codeLen = small (file, codeAt - 4, 4)
      val (before', from) = Substring.position (String.substring (file, codeAt, 64)) (Substring.full data)
      val () = need (not (Substring.isEmpty from), "the program's code is not in the image")
      val code = Substring.size before'
      val seed = ref (20261231 : IntInf.int)
      fun draw k = (seed := (!seed * 1103515245 + 12345) mod 2147483648; IntInf.toInt ((!seed div 65536) mod IntInf.fromInt k))
      (* half of them before the code and what comes after it, by the bytes; half anywhere *)
      fun place () =
        let val p = (if draw 2 = 0 then draw 1000 else draw 32768 * draw 32768) mod (size data - 4)
        in if p + 4 > code andalso p < code + codeLen then place () else p end
      fun new p =
        let val was = number (data, p, 4)
        in case draw 12 of
             0 => 0 | 1 => 1 | 2 => 4294967295 | 3 => 2147483647 | 4 => 2147483648 | 5 => 4294967288
           | 6 => IntInf.fromInt (draw 32768 * 65536 + draw 32768)
           | k => (was + List.nth ([1, 4294967295, 8, 4294967288, 64], k - 7)) mod 4294967296
        end
      fun one k =
        let
          val p = place ()
          val w = new p
          val (status, err) = at ("mutant", patched (data, [(p, BytecodeFixture.le 4 w)]))
          fun has s = String.isSubstring s err
        in
          (* 124: it goes on for ever, which a program may *)
          need ((List.exists (fn s => s = status) ends orelse status = 124) andalso not (has "AddressSanitizer") andalso not (has "runtime error"),
                "mutant " ^ Int.toString k ^ ", " ^ IntInf.toString w ^ " at " ^ Int.toString p ^ ": status " ^ Int.toString status ^ ": "
                ^ String.toString (String.substring (err, 0, Int.min (300, size err))));
          if status = 2 then 1 else 0
        end
      val stopped = List.foldl (fn (k, acc) => one k + acc) 0 (List.tabulate (n, fn k => k))
    in say ("PASS " ^ vm ^ " takes " ^ Int.toString n ^ " changed images, and stops with status 2 at " ^ Int.toString stopped ^ "\n") end

  (* ---- native code made ahead of time, whose tables are held to the file; its code is run as it stands *)
  fun natives {vm, prog, directory} =
    let
      val () = mkdirs directory
      val data = read (OS.Path.base prog ^ ".nat")
      fun u at = small (data, at, 4)
      (* 44 bytes of a head, whose last five numbers but one count what follows: the helpers, each where its slot is and its name; the
         reals; then each function's seven numbers, the last how many landings it has *)
      val nhelp = u 32 and nreal = u 36
      fun helpers (0, at) = at | helpers (n, at) = helpers (n - 1, at + 8 + u (at + 4))
      val first = helpers (nhelp, 44) + 8 * nreal
      fun put (at, n) = patched (data, [(at, BytecodeFixture.le 4 n)])
      val cases =
        [("slot", put (44, 4294967288)), ("name", put (48, 4294967280)), ("landings", put (first + 24, 4294967295)),
         ("need", put (first + 20, 4294967295)), ("frame", put (first + 16, 2147483647)),
         ("landing", put (first + 28, 2147483632)),
         ("function", put (first, 4294967295)), ("start", put (first + 4, 4294967280))]
        @ List.map (fn n => ("cut" ^ Int.toString n, String.substring (data, 0, n))) [10, 43, 47, first - 1, first + 11, first + 29, size data - 1]
      fun checked (want, command) (name, nat) =
        let
          val file = directory ^ "/" ^ name
          val () = write (file ^ ".nat", nat)
          val status = Children.exec {addressSpace = NONE, cpuTime = NONE, fileSize = NONE, core = SOME 0} (fn e => e)
                         {cmd = command file, dir = SOME directory, stdin = "", stdout = file ^ ".out", stderr = file ^ ".err", timeout = 60}
        in need (status = want, name ^ ": expected status " ^ Int.toString want ^ ", got " ^ Int.toString status ^ ": " ^ firstLine (file ^ ".err")) end
      fun check want = checked (want, fn file => [fromRoot vm, "--native=" ^ file ^ ".nat", prog, "live"])
    in
      check 0 ("whole", data);
      (* it is read to its end, and its size not asked, which a pipe does not say *)
      checked (0, fn file => ["/bin/sh", "-c", "cat \"$1\" | \"$2\" --native=/dev/stdin \"$3\" live", "sh", file ^ ".nat", fromRoot vm, prog])
              ("pipe", data);
      List.app (check 2) cases;
      say ("PASS " ^ vm ^ " refuses " ^ Int.toString (List.length cases) ^ " files of native code\n")
    end

  (* ---- a unit without the section of the representations, for a program that has it, whose compiled code goes by it:
     refused, the program as it was, which loads the unit as it is made after it *)

  (* where the section begins, after the code and the tables of the files, the lines and the inlined functions, and where it ends *)
  fun section data =
    let
      fun u at = small (data, at, 4)
      fun texts (0, at) = at | texts (n, at) = texts (n - 1, at + 4 + u at)
      val code = BytecodeFixture.codeAt data
      val files = code + u (code - 4)
      val lines = texts (u files, files + 4)
      val names = lines + 8 + u (lines + 4)
      val frames = texts (u names, names + 4)
      val from = frames + 8 + u (frames + 4)
      fun blocks (0, at) = at | blocks (n, at) = blocks (n - 1, at + 8 + 4 * u (at + 4))
      fun functions (0, at) = at
        | functions (n, at) =
            let val loops = blocks (u (at + 8 + u (at + 4)), at + 12 + u (at + 4))
            in functions (n - 1, loops + 4 + 4 * u loops) end
    in (from, functions (u from, from + 4)) end
  fun unit {vm, prog, file, output, directory} =
    let
      val () = mkdirs directory
      val data = read file
      val (from, ends) = section data
      val () = need (small (data, from, 4) > 0, "the unit has no section of the representations")
      val bare = directory ^ "/bare.rbu"
      val () = write (bare, String.substring (data, 0, from) ^ BytecodeFixture.u32 0 ^ String.extract (data, ends, NONE))
      val status = Children.exec {addressSpace = NONE, cpuTime = NONE, fileSize = NONE, core = SOME 0} (fn e => e)
                     {cmd = [fromRoot vm, prog, "units", bare, file], dir = SOME directory, stdin = "", stdout = directory ^ "/unit.out",
                      stderr = directory ^ "/unit.err", timeout = 60}
    in
      need (status = 0 andalso read (directory ^ "/unit.out") = "Runtime.link: no representations section, which the program has\n" ^ output,
            "a unit without its section: status " ^ Int.toString status ^ ": " ^ String.toString (read (directory ^ "/unit.out")) ^ firstLine (directory ^ "/unit.err"));
      say ("PASS " ^ vm ^ " refuses a unit\n")
    end
end
