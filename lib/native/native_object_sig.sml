(* A native executable's object (docs/plans/performance/
   ir-and-optimization.md, M15, R42): the code of an image (NATIVE_IMAGE),
   its table and the program's bytecode, as an ELF relocatable object of
   x86-64 that lib/link links against the register VM built for
   executables (`build/librunevm.a`; `rune --native -o PROG`,
   runtime/register/README.md, Native executables).

   The object holds `.text`, the image's code but its slots; `.bss`, the
   slots of the helpers and the real constants, which the loader fills at
   start-up (runtime/register/jit/aot.c); `.bss.rune.jit`, the JIT's
   region, which is so within a jump's reach of the code; and `.rodata`,
   the program's bytecode, the image's table without its code, and the
   symbol `symbol`, which the runtime's main reads (`LinkedProgram`,
   runtime/vm.h). Its `.note.gnu.property` says that the code keeps to the
   shadow stack. *)
signature NATIVE_OBJECT =
sig
  (* `symbol` is the name of the object's description of its program.

     Nine 64-bit words: where the bytecode, the table, the code, the slots
     and the JIT's region are, each as its distance from the word that
     holds it, so that nothing of it is relocated where the executable is
     loaded; then the bytecode's size, the table's, the offset in the
     image's code of its first slot and the region's size.

     Example: `NativeObject.symbol = "rune_program"` *)
  val symbol : string

  (* `object {image, slotBase, slotRefs, program}` is the object of the image `image`, made of the bytecode `program`.

     Its code's slots begin at `slotBase`, the offset in the image's
     code of the first; each reference to one is `(site, slot)`, the
     offset of a 32-bit field that holds the distance from itself (as
     `R_X86_64_PC32` does), and the offset in the image's code of what it
     names, its addend added (the back end's layout). The image's hash and
     size of its program are not checked where it is linked with it.

     Raises `Fail` where a slot's reference or `slotBase` is outside the
     code. *)
  val object : {image : NativeImage.image, slotBase : int, slotRefs : (int * int) list, program : Word8Vector.vector}
               -> Word8Vector.vector
end
