(* A native executable's object (NATIVE_OBJECT), written by
   BinfmtElf.encodeRelocatable; its description of the program is
   runtime/vm.h's LinkedProgram, word for word. *)
structure NativeObject :> NATIVE_OBJECT =
struct
  structure E = BinfmtElf

  val symbol = "rune_program"

  (* the description's nine words, then the bytecode and the table, each
     at a multiple of 16 *)
  val descSize = 72
  (* the JIT's region, the size runtime/register/jit/compile.c wants, on
     its own pages *)
  val regionSize = 64 * 1024 * 1024
  val page = 4096
  fun align16 k = (k + 15) div 16 * 16

  val R_X86_64_PC32 = 2
  val R_X86_64_PC64 = 24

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

  fun object {image : NativeImage.image, slotBase : int, slotRefs : (int * int) list, program : Word8Vector.vector} =
    let
      val code = #code image
      val ncode = Word8Vector.length code
      val () = if slotBase < 0 orelse slotBase > ncode then raise Fail "native object: the slots outside the code" else ()
      val () = List.app (fn (site, slot) =>
                           (* the slot's offset with the addend added, which takes the
                              field's distance to the instruction's end off *)
                           if site < 0 orelse site + 4 > slotBase orelse slot < slotBase - 16 orelse slot > ncode
                           then raise Fail "native object: a slot's reference outside the code" else ()) slotRefs
      (* the table: the image's file without its code, which the executable
         holds in .text and .bss; its header still says the code's size *)
      val file = NativeImage.encode image
      val table = Word8VectorSlice.vector (Word8VectorSlice.slice (file, 0, SOME (Word8Vector.length file - ncode)))
      val text = Word8VectorSlice.vector (Word8VectorSlice.slice (code, 0, SOME slotBase))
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
      val zero = IntInf.fromInt 0
      fun section (name, shType, flags, align, contents) : E.rel_section =
        {name = name, shType = shType, flags = flags, addrAlign = IntInf.fromInt align, entSize = zero, contents = contents}
      val textIx = 0
      val rodataIx = 1
      val bssIx = 2
      val regionIx = 3
    in
      E.encodeRelocatable
        {target = BinfmtArch.linuxX86_64,
         sections = [section (".text", E.shtProgbits, IntInf.orb (E.shfAlloc, E.shfExecInstr), 16, E.Bytes text),
                     section (".rodata", E.shtProgbits, E.shfAlloc, 16, E.Bytes (ByteBuf.toVector b)),
                     section (".bss", E.shtNobits, IntInf.orb (E.shfAlloc, E.shfWrite), 8,
                              E.NoBits (IntInf.fromInt (ncode - slotBase))),
                     section (".bss.rune.jit", E.shtNobits, IntInf.orb (E.shfAlloc, E.shfWrite), page,
                              E.NoBits (IntInf.fromInt regionSize)),
                     section (".note.gnu.property", E.shtNote, E.shfAlloc, 8, E.Bytes property)],
         symbols = [{name = symbol, bind = E.StbGlobal, symType = E.SttObject, visibility = E.StvDefault,
                     place = E.InSection rodataIx, value = zero, size = IntInf.fromInt descSize}],
         relocations =
           [(textIx, List.map (fn (site, slot) => {offset = IntInf.fromInt site, rawType = R_X86_64_PC32,
                                                   target = E.ToSection bssIx, addend = IntInf.fromInt (slot - slotBase)})
                              slotRefs),
            (rodataIx, [{offset = IntInf.fromInt 16, rawType = R_X86_64_PC64, target = E.ToSection textIx, addend = zero},
                        {offset = IntInf.fromInt 24, rawType = R_X86_64_PC64, target = E.ToSection bssIx, addend = zero},
                        {offset = IntInf.fromInt 32, rawType = R_X86_64_PC64, target = E.ToSection regionIx, addend = zero}])]}
    end
end
