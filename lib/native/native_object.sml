(* A native executable's object (NATIVE_OBJECT), written by
   BinfmtElf.encodeRelocatable or BinfmtPe.encodeObject, its debug sections by BinfmtDwarf; its
   description of the program is runtime/vm.h's LinkedProgram, word for
   word. *)
structure NativeObject :> NATIVE_OBJECT =
struct
  structure E = BinfmtElf
  structure P = BinfmtPe
  structure D = BinfmtDwarf
  structure NL = NativeLayout

  val symbol = "rune_program"

  (* the description's nine words, then the bytecode and the table, each
     at a multiple of 16 *)
  val descSize = 72
  (* the JIT's region, the size runtime/register/jit/compile.c wants, on
     its own pages *)
  val regionSize = 64 * 1024 * 1024
  fun align16 k = let val r = k mod 16 in if r = 0 then k else k + (16 - r) end

  (* What the code keeps to (.note.gnu.property, the psABI's
     GNU_PROPERTY_X86_FEATURE_1_AND): the shadow stack (2), since its calls
     and returns are paired -- of helpers and of its own two stubs; SML's
     are jumps, whose return words lie in the VM's stack -- and not tracked
     indirect branches (1), since a landing does not begin with endbr64. *)
  val property =
    let val b = ByteBuf.new 32
    in
      List.app (fn w => ByteBuf.pushU32LE (b, w)) [0w4, 0w16, 0w5];
      ByteBuf.pushString (b, "GNU\000");
      List.app (fn w => ByteBuf.pushU32LE (b, w)) [0wxC0000002, 0w4, 0w2, 0w0];
      ByteBuf.toVector b
    end

  datatype stack = Entered of (int * int) list | Called of {makesBase : bool}
  type piece = {name : string, start : int, entry : int, size : int, tables : int, stack : stack}
  type line = {at : int, file : int, line : int, column : int}
  type bytecode = {size : int, functions : {name : string, start : int, size : int} list, files : string list, lines : line list}
  type source = {unit : string, directory : string, files : string list, lines : line list, bytecode : bytecode}

  (* How a debugger finds the caller. The code of a function runs in the
     frame of the stub that C entered it by, which keeps C's registers below
     the return address, so that the frame of its C caller begins so many
     bytes above the stack's pointer; the frames of the SML functions are the
     VM's, in its value stack, and not told of here but below (walkOf), for
     debuggers alone (docs/native.md, Debug information). A stub the code
     calls has the call's return address, and its caller is the function. The
     JIT's region holds code of the same kind, tier 2's and the runtime's
     stubs, and has one entry that says so of all of it, though it is not so
     within the stubs that enter and leave it and where the return
     barrier's has registers on the stack (runtime/register/jit/compile.c,
     jit_region_init), whose places the runtime alone knows.

     By DWARF's numbers of the registers: the return address's column and the
     stack's pointer; the registers' rules where the code has moved that
     pointer by nothing since the stub entered it, the CFA so many bytes above
     it (entry), and those of code that is called; and four bytes that trap.
     And for the frames of the SML functions: the VM's register and that of the
     frame's base, and those that the code uses and C keeps, in which a caller
     has nothing of its own; what a frame's return word has beside the
     landing's address (JIT_RET_BIAS); how many addresses a pc of the
     bytecode has, as many as the machine's instructions are aligned to, which
     lldb asks of a pc; whether the CFA of a frame is twice its base; and the
     operations that push how far above the function's own base the register
     is, by the instructions at the pc. *)
  type frames = {returnAddress : int, stack : int, entry : int, entered : D.cfi_op list, called : D.cfi_op list, trap : Word8Vector.vector,
                 vm : int, base : int, lost : int list, bias : int, spread : int, twice : bool, above : D.dw_op list}
  (* How far above its own a function's base's register is: by a frame and a
     header, a callee's base, from the add before a call's jump to the sub at
     its landing (select.sml, callK and closureCall), which is where a
     function that waits for one it called goes on, and 0 elsewhere. So it is
     read from the code at the pc: the sub there, or before a jump the add.

     x86-64: sub $k, %r14 is 49 83 ee and the byte, or 49 81 ee and four; add
     49 83 c6, 49 81 c6; the jumps begin with e9, eb or ff. *)
  val above_x86_64 =
    let
      fun at k = [D.OpRegister (16, k), D.OpDerefSize 4]
      (* whether the low three bytes of what is on the top are these, over it *)
      fun begins code = [D.OpDup, D.OpConst 0xffffff, D.OpAnd, D.OpConst code, D.OpEq]
      fun byte code = [D.OpDup, D.OpConst code, D.OpEq, D.OpSwap]
      val small = [D.OpConst 24, D.OpShr]
      val none = [D.OpDrop, D.OpConst 0]
    in
      at 0 @ begins 0xee8349
      @ [D.OpChoose (small,
          begins 0xee8149
          @ [D.OpChoose (D.OpDrop :: at 3,
              [D.OpConst 255, D.OpAnd] @ byte 0xe9 @ byte 0xeb @ [D.OpConst 0xff, D.OpEq, D.OpPlus, D.OpPlus,
               D.OpChoose (at ~4 @ begins 0xc68349
                           @ [D.OpChoose (small, D.OpDrop :: at ~7 @ begins 0xc68149 @ [D.OpChoose (D.OpDrop :: at ~4, none)])],
                           [D.OpConst 0])])])]
    end
  (* AArch64: subs x22, x22, #k, of 12 bits or of 12 moved up by 12, else
     movz x16, #k and subs x22, x22, x16; adds likewise, before b or before
     ldr x17 and br x17. Of the instructions with an immediate those that
     leave the flags do as well: the mask is without the bit that tells. *)
  val above_aarch64 =
    let
      fun at k = [D.OpRegister (32, 4 * k), D.OpDerefSize 4]
      fun word (hi, lo) = [D.OpConst hi, D.OpConst 16, D.OpShl, D.OpConst lo, D.OpPlus]
      fun masked (mask, value) = [D.OpDup] @ word mask @ [D.OpAnd] @ word value @ [D.OpEq]
      fun is value = [D.OpDup] @ word value @ [D.OpEq]
      (* the immediate of the instruction on the top *)
      val immediate = [D.OpDup, D.OpConst 10, D.OpShr, D.OpConst 0xfff, D.OpAnd, D.OpSwap, D.OpConst 22, D.OpShr, D.OpConst 1, D.OpAnd,
                       D.OpConst 12, D.OpMul, D.OpShl]
      val inRegister = [D.OpDrop, D.OpRegister (16, 0)]
      val none = [D.OpDrop, D.OpConst 0]
      val mask = (0xdf80, 0x03ff)
      fun added els = masked (mask, (0x9100, 0x02d6)) @ [D.OpChoose (immediate, is (0xab10, 0x02d6) @ [D.OpChoose (inRegister, els)])]
    in
      at 0 @ masked (mask, (0xd100, 0x02d6))
      @ [D.OpChoose (immediate,
          is (0xeb10, 0x02d6)
          @ [D.OpChoose (inRegister,
              masked ((0xffe0, 0x001f), (0xd280, 0x0010)) @ at 1 @ is (0xeb10, 0x02d6) @ [D.OpSwap, D.OpDrop, D.OpAnd]
              @ [D.OpChoose ([D.OpConst 5, D.OpShr, D.OpConst 0xffff, D.OpAnd],
                  is (0xd61f, 0x0220)
                  @ [D.OpChoose (D.OpDrop :: at ~2 @ added none, D.OpDrop :: at ~1 @ added none)])])])]
    end

  (* x86-64's (rbx 3, rbp 6, rsp 7, r12 to r15 their own, the return address
     16): the stub (asm_x64.c, as_stub_enter) pushes rbp, rbx and r12 to r15
     below the return address, on Windows rdi (5) and rsi (4) as well, then
     takes some bytes more. *)
  fun x64Frames (pushed, more) : frames =
    {returnAddress = 16, stack = 7, entry = 8 * (List.length pushed + 1) + more,
     entered = D.CfaOffset (16, ~8) :: ListPair.map (fn (r, k) => D.CfaOffset (r, ~8 * (k + 2))) (pushed, List.tabulate (List.length pushed, fn k => k)),
     called = [D.CfaDefCfa (7, 8), D.CfaOffset (16, ~8)], trap = Word8Vector.fromList [0wxCC, 0wxCC, 0wxCC, 0wxCC],
     vm = 13, base = 14, lost = [3, 12], bias = 0, spread = 1, twice = false, above = above_x86_64}
  (* AArch64's (x0 to x30 their own, sp 31, v0 64): the
     stub (asm_a64.c, as_stub_enter) saves x29 and x30, x19 to x28 and v8
     and v9 in 112 bytes, and v10 to v15 in 48 below them; a stub the code
     calls has its return address in x30, as every function has at its
     beginning. *)
  val a64Frames : frames =
    {returnAddress = 30, stack = 31, entry = 160,
     entered = D.CfaOffset (29, ~112) :: D.CfaOffset (30, ~104)
               :: List.tabulate (10, fn k => D.CfaOffset (19 + k, ~96 + 8 * k))
               @ [D.CfaOffset (72, ~16), D.CfaOffset (73, ~8)]
               @ List.tabulate (6, fn k => D.CfaOffset (74 + k, ~160 + 8 * k)),
     called = [D.CfaDefCfa (31, 0)], trap = Word8Vector.fromList [0wx00, 0wx00, 0wx20, 0wxD4],   (* brk #0 *)
     vm = 19, base = 22, lost = [20, 24, 25, 26, 27, 28], bias = 1, spread = 4, twice = true, above = above_aarch64}

  (* What an ELF object says of its machine: its target; the relocations of an
     address, of 32 bits of an offset, and of a distance in 64 bits and in
     32; the pages the JIT's region has its own of, which on AArch64 may have
     64 KB; the type of .eh_frame's section and the note of what the
     code keeps to; and whether its symbols tell code from data. *)
  type elf = {target : BinfmtArch.target, address : int, offset : int, distance64 : int, distance32 : int,
              page : int, unwind : Word32.word, note : Word8Vector.vector option, mapping : bool}
  val x86_64 : elf =
    {target = BinfmtArch.linuxX86_64, address = 1, offset = 10, distance64 = 24, distance32 = 2,   (* R_X86_64_64, _32, _PC64, _PC32 *)
     page = 4096, unwind = E.shtX86_64Unwind, note = SOME property, mapping = false}
  val aarch64 : elf =
    {target = BinfmtArch.linuxAArch64, address = 257, offset = 258, distance64 = 260, distance32 = 261,   (* R_AARCH64_ABS64, _ABS32, _PREL64, _PREL32 *)
     page = 65536, unwind = E.shtProgbits, note = NONE, mapping = true}

  (* The functions' symbols: a piece's is where every call of it passes,
     where .debug_info has it begin, since a debugger takes a symbol of the
     name at another address for a second function; what comes before it,
     which only the VM's protocol runs, has one of its own. *)
  fun functionsOf (pieces : piece list) =
    List.concat (List.map (fn {name, start, entry, size, ...} =>
                             (if entry = 0 then [] else [{name = name ^ ".entry", value = start, size = entry}])
                             @ [{name = name, value = start + entry, size = size - entry}]) pieces)
  (* the tables after the pieces' code: a symbol of data for those of each,
     which objdump and debuggers then do not take for instructions *)
  fun tablesOf (pieces : piece list) =
    List.mapPartial (fn {name, start, size, tables, ...} =>
                       if tables = 0 then NONE else SOME {name = name ^ ".tables", value = start + size, size = tables}) pieces
  (* and where data and code begin, by the names that AArch64's ABI gives such places *)
  fun mappingOf (pieces : piece list) =
    let
      fun go (_, []) = []
        | go (afterData, {start, size, tables, ...} :: rest) =
            (if afterData then [("$x", start)] else []) @ (if tables > 0 then [("$d", start + size)] else []) @ go (tables > 0, rest)
    in if List.exists (fn p => #tables p > 0) pieces then go (true, pieces) else [] end

  (* How a debugger walks the frames of the SML functions (runtime/register/
     isa_regs.c, read_header, whose walk this is), in the words of DWARF's
     expressions. They are .debug_frame's, and stand in .eh_frame for lldb,
     which looks there first where a thread has stopped; but what unwinds at
     run time, and perf, whose samples have nothing of the value stack, take
     what .eh_frame_hdr's table leads to, where lib/link has the last of the
     entries of one place: the C frames' rules, below.

     The running function's frame begins at its base, b, in the base's
     register; below it is its header, whose first word down, w, says where
     it returns to. That is a landing in its caller's native code, or in the
     JIT's; or, where the word is the return barrier's, what the VM keeps of
     it; or the return stub of the runtime, whose caller is the
     interpreter's frame or none: then the third word of the header says
     which function that is and at which pc. The caller's own base is so far
     below b as its frame and a header are long: the instruction it returns
     to says it (above), or of an interpreted one the function's record.

     A caller that is interpreted has no code to return to: its address is
     its pc's in a run of .bss as long as the bytecode, or four times that
     (spread), which nothing reads or writes, where the second unit of
     .debug_info has its name and its lines. (Not in the bytecode itself: a
     debugger's breakpoint at a line would be an instruction of the machine's
     in it.) And the outermost frame's is in a piece of the text that nothing
     runs, whose rule is that of the stub that C entered the code by.

     The CFA of a frame, by which debuggers know it from another and that
     its caller is further out, is the base's negative, since the value
     stack grows up: above every address of the machine stack, C's frames
     further in having the addresses they have. lldb wants AArch64's to be a
     multiple of 16, so there it is twice that. *)
  fun walkOf ({vm, base, returnAddress, stack, lost, bias, spread, twice, above, ...} : frames, enteredAt, bytecodeAt) =
    let
      val negative = if twice then [D.OpConst 1, D.OpShl, D.OpNeg] else [D.OpNeg]
      (* the base, from the CFA *)
      val back = if twice then [D.OpNeg, D.OpConst 1, D.OpShr] else [D.OpNeg]
      fun field k = [D.OpRegister (vm, k), D.OpDeref]
      (* the place so many bytes into what the k-th word of the program's
         description tells the distance of, by its lower half (vm.h,
         LINKED_AT). (All 64 bits are read: what an old lldb, 9, reads of 32
         bits it goes on to compute in 32.) *)
      fun linked (k, bytes) =
        field NL.VM_SHARED @ [D.OpPlusConst NL.SHARED_LINKED, D.OpDeref]
        @ [D.OpPlusConst (8 * k), D.OpDup, D.OpDeref, D.OpConst 32, D.OpShl, D.OpConst 32, D.OpShra, D.OpPlus, D.OpPlusConst bytes]
      fun cfa ops = D.CfaDefCfaExpression (D.expression (ops @ negative))
      (* the word k words below the base on the top, in its place *)
      fun below k = [D.OpConst (NL.VALUE_SIZE * k), D.OpMinus, D.OpDeref]
      (* the info word's kind and function (regvm.h, reg_info) *)
      val kind = [D.OpConst 1, D.OpShr, D.OpConst 3, D.OpAnd]
      val explicit = 1 val bottom = 2
      val callee = D.expression
        (back @ [D.OpDup] @ below 1
         @ [D.OpDup] @ field NL.VM_BARRIER_STUB @ [D.OpEq, D.OpChoose (D.OpDrop :: field NL.VM_BARRIER_WORD, [])]
         @ [D.OpDup] @ field NL.VM_RET_WORD
         @ [D.OpEq,
            D.OpChoose
              ([D.OpDrop] @ below 3 @ [D.OpDup] @ kind
               @ [D.OpConst bottom, D.OpEq,
                  D.OpChoose (D.OpDrop :: linked (2, enteredAt), [D.OpConst 33, D.OpShr, D.OpConst spread, D.OpMul] @ linked (3, bytecodeAt) @ [D.OpPlus])],
               [D.OpSwap, D.OpDrop] @ (if bias = 0 then [] else [D.OpConst bias, D.OpMinus]))])
      (* what holds of every SML function's frame: where it returns to, its
         base, which is its caller's register until that takes it back, and
         the machine stack's pointer, which SML's calls do not move *)
      val common = [D.CfaValExpression (returnAddress, callee), D.CfaValExpression (base, D.expression back)] @ List.map D.CfaUndefined lost
      fun pointer depth = D.CfaValExpression (stack, D.expression [D.OpRegister (stack, depth)])
      val interpreted =
        [D.OpRegister (base, ~ (NL.VALUE_SIZE * 3)), D.OpDeref, D.OpDup] @ kind
        @ [D.OpConst explicit, D.OpEq,
           D.OpChoose
             ([D.OpDrop, D.OpRegister (base, ~ (NL.VALUE_SIZE * 4)), D.OpDeref, D.OpConst 1, D.OpShr, D.OpConst NL.VALUE_SIZE, D.OpMul]
              @ field NL.VM_STACK @ [D.OpPlus],
              [D.OpConst 3, D.OpShr, D.OpConst 0x3fffffff, D.OpAnd, D.OpConst NL.FUNCTION_SIZE, D.OpMul]
              @ field NL.VM_FUNCS @ [D.OpPlus, D.OpPlusConst NL.FUNCTION_NLOCALS, D.OpDerefSize 4, D.OpPlusConst NL.REG_HEADER,
                                     D.OpConst NL.VALUE_SIZE, D.OpMul, D.OpRegister (base, 0), D.OpSwap, D.OpMinus])]
    in
      {native = cfa ([D.OpRegister (base, 0)] @ above @ [D.OpMinus]) :: pointer 0 :: common, pointer = pointer,
       interpreted = cfa interpreted :: pointer 0 :: common,
       (* a stub that makes the base again from what the VM keeps of it *)
       makesBase = D.CfaValExpression (base, D.expression (field NL.VM_FP @ [D.OpConst NL.VALUE_SIZE, D.OpMul] @ field NL.VM_STACK @ [D.OpPlus]))}
    end

  datatype format = Elf of elf | Coff
  type target = format * frames
  val linuxX86_64 = (Elf x86_64, x64Frames ([6, 3, 12, 13, 14, 15], 8))
  val linuxAArch64 = (Elf aarch64, a64Frames)
  val windowsX86_64 = (Coff, x64Frames ([6, 3, 12, 13, 14, 15, 5, 4], 232))

  (* The entries of the pieces, by their starts: of a function the rule 0, of
     a stub 1, and 2 of one that makes the base again. Functions that follow
     each other and leave the machine stack's pointer where it is have one
     entry. One that moves it, which moved says, has its own, from where every
     call passes, where .debug_info has it begin, to where the next one's
     does: lldb counts the places of an entry's rules from the function's
     beginning, not the entry's. So what a function does before that place is
     in the entry of the one before, whose last rule is the same, or in one
     of its own where that is none or a stub. *)
  fun framesOf (moved : int -> D.cfi_op, pieces : piece list) =
    let
      (* from where which rule holds, and where it changes *)
      fun parts (_, [], acc) = List.rev acc
        | parts (afterFunction, ({start, entry, size, stack, ...} : piece) :: rest, acc) =
            case stack of
              Called {makesBase} => parts (false, rest, (start, if makesBase then 2 else 1, []) :: acc)
            | Entered [] => parts (true, rest, (if afterFunction then start + entry else start, 0, []) :: acc)
            | Entered depths =>
                let
                  val acc = if afterFunction orelse entry = 0 then acc else (start, 0, []) :: acc
                  val ds = List.map (fn (at, depth) => (start + at, depth)) depths
                           @ (if #2 (List.last depths) = 0 then [] else [(start + size, 0)])
                in parts (true, rest, (start + entry, 0, ds) :: acc) end
      fun joined ([], acc) = List.rev acc
        | joined ((a as (_, 0, [])) :: (_, 0, []) :: rest, acc) = joined (a :: rest, acc)
        | joined (a :: rest, acc) = joined (rest, a :: acc)
      fun frames ([], _, acc) = List.rev acc
        | frames ((from, rule, depths) :: rest, stop, acc) =
            let
              val item =
                {rule = rule, start = from, size = (case rest of (next, _, _) :: _ => next | [] => stop) - from,
                 ops = List.rev (#2 (List.foldl (fn ((at, depth), (last, ops)) => (at, moved depth :: D.CfaAdvanceLoc (at - last) :: ops))
                                                (from, []) depths))}
            in frames (rest, stop, item :: acc) end
    in
      case pieces of
        [] => []
      | _ => frames (joined (parts (false, pieces, []), []), let val {start, size, ...} = List.last pieces in start + size end, [])
    end

  (* The piece of the text after the code that the outermost of the SML
     frames has for its caller in .debug_frame: filler that nothing runs,
     whose name for a debugger says what is there. Its symbol is the one
     name of a function whose frame gdb lets lie further in than the one it
     called (get_prev_frame_always, for GCC's -fsplit-stack), as the C stack
     does whose addresses are below the value stack's. *)
  val entered = {name = "rune_native_entered", symbol = "__morestack", size = 16}

  (* a debugger's name for the bytecode that the runtime adds to a program's
     at its end as it loads a unit (the unit's, and the <apply K R> that it
     needs, isa_regs.c), and more bytes than that has *)
  val added = {name = "rune_apply", size = 1048576}
  (* where the functions' code ends, which the stubs come after *)
  fun functionsEnd (pieces : piece list, slotBase) =
    List.foldl (fn ({stack = Called _, start, ...}, n) => Int.min (n, start) | (_, n) => n) slotBase pieces

  type slot_reference = {site : int, slot : int, relocation : int}

  (* The frame the code runs in on Windows, for its unwinder: what the enter
     stub did (as_stub_enter): eight registers pushed, room made, and in it
     xmm6 to xmm15 kept from 64 bytes up. *)
  val windowsFrame =
    List.map P.Push [5, 3, 12, 13, 14, 15, 7, 6] @ [P.Allocate 232]
    @ List.tabulate (10, fn i => P.SaveXmm (6 + i, 64 + 16 * i))

  (* what the two formats hold alike: the code without its slots, the
     read-only bytes -- the description, the bytecode and the table -- and
     where there is a source its debug sections with the places they leave
     to the linker: the lines', the abbreviations' and the unit's, and of the
     bytecode of the functions that have no other code the same three, whose
     places are in .bss from bytecodeAt on, bytecodeSize bytes *)
  type parts = {text : Word8Vector.vector, rodata : Word8Vector.vector, slots : int, enteredAt : int, bytecodeAt : int, bytecodeSize : int,
                debug : ((string * D.object_section) list), bytecodeDebug : ((string * D.object_section) list)}

  fun partsOf ({image : NativeImage.image, slotBase : int, slotRefs : slot_reference list, program : Word8Vector.vector,
                pieces : piece list, source : source option}, {trap, spread, ...} : frames) : parts =
    let
      val code = #code image
      val ncode = Word8Vector.length code
      val () = if slotBase < 0 orelse slotBase > ncode then raise Fail "native object: the slots outside the code" else ()
      val () = List.app (fn {site, slot, ...} =>
                           (* the slot's offset with the addend added, which takes the
                              field's distance to the instruction's end off *)
                           if site < 0 orelse site > slotBase - 4 orelse slot < slotBase - 16 orelse slot > ncode
                           then raise Fail "native object: a slot's reference outside the code" else ()) slotRefs
      val () = List.app (fn {start, entry, size, tables, ...} : piece =>
                           if start < 0 orelse entry < 0 orelse size < entry orelse tables < 0
                              orelse start > slotBase orelse size > slotBase - start orelse tables > slotBase - start - size
                           then raise Fail "native object: a function outside the code" else ()) pieces
      (* the table: the image's file without its code, which the executable
         holds in .text and .bss; its header still says the code's size *)
      val file = NativeImage.encode image
      val table = Word8VectorSlice.vector (Word8VectorSlice.slice (file, 0, SOME (Word8Vector.length file - ncode)))
      val rbcAt = align16 descSize
      val tableAt = align16 (rbcAt + Word8Vector.length program)
      val b = ByteBuf.new (tableAt + Word8Vector.length table)
      fun word k = ByteBuf.pushU64LE (b, IntInf.fromInt k)
      (* the bytecode's place and the table's, from their words; the
         code's and the slots', relocated *)
      val () = (word rbcAt; word (tableAt - 8); word 0; word 0; word 0;
                word (Word8Vector.length program); word (Word8Vector.length table); word slotBase; word regionSize)
      val () = ByteBuf.padAlign (b, 16)
      val () = ByteBuf.pushBytes (b, program)
      val () = ByteBuf.padAlign (b, 16)
      val () = ByteBuf.pushBytes (b, table)
      (* the text: the code up to its slots, and for a debugger's walk of
         the frames the piece after it *)
      val enteredAt = align16 slotBase
      val text =
        let val b = ByteBuf.new (enteredAt + #size entered)
        in
          ByteBuf.pushBytes (b, Word8VectorSlice.vector (Word8VectorSlice.slice (code, 0, SOME slotBase)));
          if isSome source then
            while ByteBuf.length b < enteredAt + #size entered do
              if ByteBuf.length b mod 4 = 0 then ByteBuf.pushBytes (b, trap) else ByteBuf.pushByte (b, 0w0)
          else ();
          ByteBuf.toVector b
        end
      val order = Binary.LittleEndian
      (* a unit of size bytes, whose lines are of the first linesTo: what is
         after them is the runtime's, of no line, which gdb takes for the
         line of the code before it if a row says so *)
      fun unitOf ({unit, directory, ...} : source, size, functions, files, lines, begins, linesTo) =
        let
          val ls = D.objectLines {order = order, addressSize = 8, directories = [], files = List.map (fn f => (f, 0)) files,
                                  rows = lines, begins = begins, size = linesTo}
          val {debugInfo, debugAbbrev} =
            D.objectUnit {order = order, addressSize = 8, producer = "Rune", name = unit, compDir = directory, size = size, functions = functions}
        in [(".debug_line", ls), (".debug_abbrev", {bytes = debugAbbrev, places = []}), (".debug_info", debugInfo)] end
      val debug =
        case source of
          NONE => []
        | SOME (s as {files, lines, ...}) =>
            unitOf (s, Word8Vector.length text,
                    List.map (fn {name, start, entry, size, ...} : piece => {name = name, start = start + entry, size = size - entry}) pieces
                    @ [{name = #name entered, start = enteredAt, size = #size entered}],
                    files, lines, List.map (fn p => #start p + #entry p) pieces, functionsEnd (pieces, slotBase))
      val slots = ncode - slotBase
      val (bytecodeSize, bytecodeDebug) =
        case source of
          SOME (s as {bytecode = {size, functions, files, lines}, ...}) =>
            (spread * (size + #size added),
             unitOf (s, spread * (size + #size added),
                     List.map (fn {name, start, size} => {name = name, start = spread * start, size = spread * size})
                              (functions @ [{name = #name added, start = size, size = #size added}]),
                     files, List.map (fn {at, file, line, column} => {at = spread * at, file = file, line = line, column = column}) lines, [], spread * size))
        | NONE => (0, [])
    in
      {text = text, rodata = ByteBuf.toVector b, slots = slots, enteredAt = enteredAt,
       bytecodeAt = align16 slots, bytecodeSize = bytecodeSize, debug = debug, bytecodeDebug = bytecodeDebug}
    end
  (* the name of the JIT's region for a debugger, which has none of the functions' in it *)
  val regionName = "rune_jit"
  fun unitName (SOME ({unit, ...} : source)) = unit
    | unitName NONE = "rune"
  (* how much of .bss an object takes: its slots, and the addresses of the bytecode *)
  fun zeroes ({slots, bytecodeAt, bytecodeSize, ...} : parts) = if bytecodeSize = 0 then slots else bytecodeAt + bytecodeSize
  (* the symbols that debuggers want beside the pieces': of the piece after the text, and of the JIT's region *)
  fun moreSymbols ({enteredAt, ...} : parts, source, textIx, regionIx) =
    if isSome source then
      [{name = #symbol entered, section = textIx, value = enteredAt, size = #size entered},
       {name = regionName, section = regionIx, value = 0, size = regionSize}]
    else []

  (* the rules that walk the frames of the SML functions, of the code and of
     the JIT's region, whose code is of the same kind; the entries of the
     code by them; and those of the region, one *)
  fun walked (frames as {called, ...} : frames, {enteredAt, bytecodeAt, ...} : parts, pieces) =
    let
      val walk = walkOf (frames, enteredAt + #size entered div 2, bytecodeAt)
      (* the CFA in the words of an expression, by which lldb knows the rules
         of a stub from those it has itself for a function just called, which
         it would take in their place, without the base's *)
      fun written (D.CfaDefCfa (r, k)) = D.CfaDefCfaExpression (D.expression [D.OpRegister (r, k)])
        | written rule = rule
    in (walk, [#native walk, called, #makesBase walk :: List.map written called], framesOf (#pointer walk, pieces)) end
  val region = [{rule = 0, start = 0, size = regionSize, ops = [] : D.cfi_op list}]
  fun entryRules ({stack, entry, entered, ...} : frames) = D.CfaDefCfa (stack, entry) :: entered

  (* the entries of the piece after the text, by the rule numbered so, and of the addresses of the bytecode *)
  fun afterText (rule, {enteredAt, ...} : parts) = [{rule = rule, start = enteredAt, size = #size entered, ops = [] : D.cfi_op list}]
  fun ofBytecode ({bytecodeSize, ...} : parts) = [{rule = 0, start = 0, size = bytecodeSize, ops = [] : D.cfi_op list}]

  (* .eh_frame: of the code and of the region, each with the walk's entries
     first, where there is a .debug_frame, then the C frames'; and then of
     the places that only the walk comes to, so that it goes on to C where the
     debug sections are stripped. Each with where its places are: the section,
     and from where in it. *)
  fun unwindFrames (frames as {returnAddress, entry, called, ...} : frames, parts as {bytecodeAt, ...} : parts, pieces, source, {textIx, bssIx, regionIx}) =
    let
      val (walk, walkRules, walkFrames) = walked (frames, parts, pieces)
      val rules = [entryRules frames, called, called]
      fun section (rules, functions) = D.objectFrames {returnAddress = returnAddress, rules = rules, functions = functions}
      fun numbered {rule, start, size, ops} = {rule = rule + List.length walkRules, start = start, size = size, ops = ops}
      val functions = framesOf (fn depth => D.CfaDefCfaOffset (entry + depth), pieces)
    in
      if isSome source then
        [(section (walkRules @ rules, walkFrames @ List.map numbered (functions @ afterText (0, parts))), textIx, 0),
         (section (walkRules @ rules, region @ List.map numbered region), regionIx, 0),
         (section ([#interpreted walk], ofBytecode parts), bssIx, bytecodeAt)]
      else [(section (rules, functions), textIx, 0), (section (rules, region), regionIx, 0)]
    end

  (* The debug sections in their order, from the object's section debugIx on,
     each with where its places are: the section its code's addresses are in
     and from where in it, its own, and the first of the three of its unit --
     the lines, the abbreviations and the unit. .debug_frame is of the text,
     of the bytecode, which the interpreter runs, and of the region. *)
  fun debugOf (frames as {returnAddress, ...} : frames, parts as {debug, bytecodeDebug, bytecodeAt, ...} : parts,
               pieces, source, {textIx, bssIx, regionIx, debugIx}) =
    let
      val (walk, walkRules, walkFrames) = walked (frames, parts, pieces)
      fun frame (rules, functions) = (".debug_frame", D.objectDebugFrames {returnAddress = returnAddress, rules = rules, functions = functions})
      val bytecodeIx = debugIx + List.length debug
      val sections =
        List.map (fn s => (s, textIx, 0, debugIx)) debug
        @ List.map (fn s => (s, bssIx, bytecodeAt, bytecodeIx)) bytecodeDebug
        @ (if isSome source then
             [(frame (walkRules @ [entryRules frames], walkFrames @ afterText (3, parts)), textIx, 0, debugIx),
              (frame ([#interpreted walk], ofBytecode parts), bssIx, bytecodeAt, bytecodeIx),
              (frame ([#native walk], region), regionIx, 0, debugIx)]
           else [])
    in
      ListPair.map (fn (ownIx, ((name, {bytes, places}), codeIx, codeAt, unitIx)) =>
                      {name = name, bytes = bytes, places = places, at = {codeIx = codeIx, codeAt = codeAt, ownIx = ownIx, unitIx = unitIx}})
                   (List.tabulate (List.length sections, fn k => debugIx + k), sections)
    end

  fun elfObject ({target, address, offset, distance64, distance32, page, unwind, note, mapping} : elf, machine,
                 parts as {text, rodata, ...} : parts, slotRefs : slot_reference list, slotBase, pieces : piece list, source) =
    let
      val zero = IntInf.fromInt 0
      fun section (name, shType, flags, align, contents) : E.rel_section =
        {name = name, shType = shType, flags = flags, addrAlign = IntInf.fromInt align, entSize = zero, contents = contents}
      val textIx = 0
      val rodataIx = 1
      val bssIx = 2
      val regionIx = 3
      val framesIx = 4
      val unwindSections = unwindFrames (machine, parts, pieces, source, {textIx = textIx, bssIx = bssIx, regionIx = regionIx})
      val debugIx = framesIx + List.length unwindSections
      (* the places a section leaves to the linker: an address of the code by
         the relocation given, or an offset of 32 bits in a debug section *)
      fun placed (addressType, {codeIx, codeAt, ownIx, unitIx}, places) =
        List.map (fn (at, p) =>
                    let
                      val (section, k, rawType) = case p of
                                                    D.InCode k => (codeIx, codeAt + k, addressType)
                                                  | D.InLines => (unitIx, 0, offset)
                                                  | D.InAbbrevs => (unitIx + 1, 0, offset)
                                                  | D.InFrames k => (ownIx, k, offset)
                    in {offset = IntInf.fromInt at, rawType = rawType, target = E.ToSection section, addend = IntInf.fromInt k} end) places
      val debugSections = debugOf (machine, parts, pieces, source, {textIx = textIx, bssIx = bssIx, regionIx = regionIx, debugIx = debugIx})
      fun symbolOf (name, bind, symType, place, value, size) : E.rel_symbol =
        {name = name, bind = bind, symType = symType, visibility = E.StvDefault, place = place, value = IntInf.fromInt value,
         size = IntInf.fromInt size}
    in
      E.encodeRelocatable
        {target = target,
         sections = [section (".text", E.shtProgbits, IntInf.orb (E.shfAlloc, E.shfExecInstr), 16, E.Bytes text),
                     section (".rodata", E.shtProgbits, E.shfAlloc, 16, E.Bytes rodata),
                     section (".bss", E.shtNobits, IntInf.orb (E.shfAlloc, E.shfWrite), 8,
                              E.NoBits (IntInf.fromInt (zeroes parts))),
                     section (".bss.rune.jit", E.shtNobits, IntInf.orb (E.shfAlloc, E.shfWrite), page,
                              E.NoBits (IntInf.fromInt regionSize))]
                    @ List.map (fn ({bytes, ...}, _, _) => section (".eh_frame", unwind, E.shfAlloc, 8, E.Bytes bytes)) unwindSections
                    @ List.map (fn {name, bytes, ...} => section (name, E.shtProgbits, zero, 1, E.Bytes bytes)) debugSections
                    @ (case note of SOME n => [section (".note.gnu.property", E.shtNote, E.shfAlloc, 8, E.Bytes n)] | NONE => []),
         symbols = symbolOf (symbol, E.StbGlobal, E.SttObject, E.InSection rodataIx, 0, descSize)
                   (* the file the local symbols after it are of, then theirs *)
                   :: symbolOf (unitName source, E.StbLocal, E.SttFile, E.Absolute, 0, 0)
                   :: List.map (fn {name, value, size} => symbolOf (name, E.StbLocal, E.SttFunc, E.InSection textIx, value, size))
                               (functionsOf pieces)
                   @ List.map (fn {name, value, size} => symbolOf (name, E.StbLocal, E.SttObject, E.InSection textIx, value, size))
                              (tablesOf pieces)
                   @ (if mapping then List.map (fn (name, value) => symbolOf (name, E.StbLocal, E.SttNotype, E.InSection textIx, value, 0))
                                               (mappingOf pieces)
                      else [])
                   @ List.map (fn {name, section, value, size} => symbolOf (name, E.StbLocal, E.SttFunc, E.InSection section, value, size))
                              (moreSymbols (parts, source, textIx, regionIx)),
         relocations =
           [(textIx, List.map (fn {site, slot, relocation} => {offset = IntInf.fromInt site, rawType = relocation,
                                                   target = E.ToSection bssIx, addend = IntInf.fromInt (slot - slotBase)})
                              slotRefs),
            (rodataIx, [{offset = IntInf.fromInt 16, rawType = distance64, target = E.ToSection textIx, addend = zero},
                        {offset = IntInf.fromInt 24, rawType = distance64, target = E.ToSection bssIx, addend = zero},
                        {offset = IntInf.fromInt 32, rawType = distance64, target = E.ToSection regionIx, addend = zero}])]
           @ ListPair.map (fn (ownIx, ({places, ...}, codeIx, codeAt)) =>
                             (ownIx, placed (distance32, {codeIx = codeIx, codeAt = codeAt, ownIx = ownIx, unitIx = debugIx}, places)))
                          (List.tabulate (List.length unwindSections, fn k => framesIx + k), unwindSections)
           @ List.map (fn {at, places, ...} => (#ownIx at, placed (address, at, places))) debugSections}
    end

  (* the relocations of COFF: an address of 64 bits, a distance from the
     image's base, one from the field's end, and a place in a section *)
  val ADDR64 = 1 val ADDR32NB = 3 val REL32 = 4 val SECREL = 11

  fun coffObject (machine, parts as {text, rodata, ...} : parts, slotBase, slotRefs, pieces : piece list, source) =
    let
      fun section (name, characteristics, align, contents) : P.object_section =
        {name = name, characteristics = characteristics, align = align, contents = contents}
      val readOnly = Word32.orb (P.scnCntInitializedData, P.scnMemRead)
      val zeros = Word32.orb (P.scnCntUninitializedData, Word32.orb (P.scnMemRead, P.scnMemWrite))
      val textIx = 0 val rdataIx = 1 val bssIx = 2 val regionIx = 3 val xdataIx = 4 val pdataIx = 5 val debugIx = 6
      fun reloc (offset, rawType, section, addend) : P.object_reloc =
        {offset = offset, rawType = rawType, target = P.ToSection section, addend = IntInf.fromInt addend}
      (* a distance from its own field, which COFF counts from the field's end *)
      fun relative (offset, section, addend) = reloc (offset, REL32, section, addend + 4)
      fun placed ({codeIx, codeAt, ownIx, unitIx}, places) =
        List.map (fn (at, p) =>
                    case p of
                      D.InCode k => reloc (at, ADDR64, codeIx, codeAt + k)
                    | D.InLines => reloc (at, SECREL, unitIx, 0)
                    | D.InAbbrevs => reloc (at, SECREL, unitIx + 1, 0)
                    | D.InFrames k => reloc (at, SECREL, ownIx, k)) places
      val debugSections = debugOf (machine, parts, pieces, source, {textIx = textIx, bssIx = bssIx, regionIx = regionIx, debugIx = debugIx})
      (* one frame for all of it *)
      val () = List.app (fn {name, stack = Entered (_ :: _), ...} : piece =>
                              raise Fail ("native object: " ^ name ^ " moves the stack's pointer, which Windows' unwind entry has no word for")
                           | _ => ()) pieces
      val unwinds = [(textIx, functionsEnd (pieces, slotBase)), (regionIx, regionSize)]
      val pdata = Word8Vector.tabulate (12 * List.length unwinds, fn _ => 0w0)
    in
      P.encodeObject
        {arch = BinfmtArch.X86_64, file = unitName source,
         sections = [section (".text", Word32.orb (P.scnCntCode, Word32.orb (P.scnMemExecute, P.scnMemRead)), 16, P.Bytes text),
                     section (".rdata", readOnly, 16, P.Bytes rodata),
                     section (".bss", zeros, 8, P.NoBits (zeroes parts)),
                     section (".jit", zeros, 4096, P.NoBits regionSize),
                     section (".xdata", readOnly, 4, P.Bytes (P.encodeUnwindInfo windowsFrame)),
                     section (".pdata", readOnly, 4, P.Bytes pdata)]
                    @ List.map (fn {name, bytes, ...} => section (name, Word32.orb (readOnly, P.scnMemDiscardable), 1, P.Bytes bytes)) debugSections,
         symbols = {name = symbol, place = P.InSection rdataIx, value = 0, function = false, external = true}
                   :: List.map (fn {name, value, ...} => {name = name, place = P.InSection textIx, value = value, function = true, external = false})
                               (functionsOf pieces)
                   @ List.map (fn {name, value, ...} => {name = name, place = P.InSection textIx, value = value, function = false, external = false})
                              (tablesOf pieces)
                   @ List.map (fn {name, section, value, ...} => {name = name, place = P.InSection section, value = value, function = true, external = false})
                              (moreSymbols (parts, source, textIx, regionIx)),
         relocations =
           [(textIx, List.map (fn {site, slot, ...} : slot_reference => relative (site, bssIx, slot - slotBase)) slotRefs),
            (rdataIx, [relative (16, textIx, 0), relative (24, bssIx, 0), relative (32, regionIx, 0)]),
            (pdataIx, List.concat (ListPair.map (fn (k, (section, size)) =>
                                                   [reloc (12 * k, ADDR32NB, section, 0), reloc (12 * k + 4, ADDR32NB, section, size),
                                                    reloc (12 * k + 8, ADDR32NB, xdataIx, 0)])
                                                (List.tabulate (List.length unwinds, fn k => k), unwinds)))]
           @ List.map (fn {at, places, ...} => (#ownIx at, placed (at, places))) debugSections}
    end

  fun object {target = (format, machine : frames), image, slotBase, slotRefs, program, pieces, source} =
    let
      val parts = partsOf ({image = image, slotBase = slotBase, slotRefs = slotRefs, program = program, pieces = pieces, source = source}, machine)
    in
      case format of
        Elf elf => elfObject (elf, machine, parts, slotRefs, slotBase, pieces, source)
      | Coff => coffObject (machine, parts, slotBase, slotRefs, pieces, source)
    end
end
