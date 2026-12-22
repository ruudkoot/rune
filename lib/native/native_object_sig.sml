(* A native executable's object (docs/plans/performance/
   ir-and-optimization.md, M15, M20, R42): the code of an image (NATIVE_IMAGE),
   its table and the program's bytecode, as a relocatable object of x86-64,
   ELF for Linux and COFF for Windows, that lib/link links against the
   register VM built for executables (`build/librunevm.a`; `rune --native -o PROG`,
   runtime/register/README.md, Native executables).

   The object holds `.text`, the image's code but its slots; `.bss`, the
   slots of the helpers and the real constants, which the loader fills at
   start-up (runtime/register/jit/aot.c); `.bss.rune.jit`, the JIT's
   region, which is so within a jump's reach of the code; and `.rodata`,
   the program's bytecode, the image's table without its code, and the
   symbol `symbol`, which the runtime's main reads (`LinkedProgram`,
   runtime/vm.h). Its `.note.gnu.property` says that the code keeps to the
   shadow stack. In COFF the JIT's region is the section `.jit` and the
   read-only bytes `.rdata`, and there is no such note.

   For debuggers and profilers (M17, D33 A) it has a local symbol for each
   function of the code; `.eh_frame`, which says how a debugger gets from
   any place in the code, or in the JIT's, to the C that entered it; and,
   where asked, DWARF 4: `.debug_line`, the source line and column of the
   code, and `.debug_info` with `.debug_abbrev`, one compilation unit that
   names the functions. For Windows `.pdata` and `.xdata` stand in
   `.eh_frame`'s place: one `RUNTIME_FUNCTION` for all of the functions'
   code and one for the JIT's region, each running in the frame that the
   stub it is entered by made, since no code of either moves the stack's
   pointer. A stub the functions call has none, which says that its caller is
   where the stack's pointer points. *)
signature NATIVE_OBJECT =
sig
  (* The system an object is for: Linux (ELF) or Windows (COFF). *)
  datatype system = Linux | Windows

  (* `symbol` is the name of the object's description of its program.

     Nine 64-bit words, of the first five the lower half what counts (COFF relocates no more): where the bytecode, the table, the code, the slots
     and the JIT's region are, each as its distance from the word that
     holds it, so that nothing of it is relocated where the executable is
     loaded; then the bytecode's size, the table's, the offset in the
     image's code of its first slot and the region's size.

     Example: `NativeObject.symbol = "rune_program"` *)
  val symbol : string

  (* What the machine stack holds where a piece of the code runs.

     The code of a program's function runs in the frame of the C that
     entered it (`Entered`), below which it puts and takes off bytes of its
     own: from each offset in the function, by offset, how many are there
     (none at its start). A stub that the functions call (`Called`) has its
     return address there alone. *)
  datatype stack = Entered of (int * int) list | Called

  (* A piece of the code: its name, where it starts in the code, its size and its stack.

     The name is its symbol and a debugger's name for it, one: perf takes a
     function whose two names differ for one inlined in the other. `entry` is how far from its start every call of it passes: a function
     that the VM's protocol enters at its start takes its arguments there
     and goes on where native code enters it. A debugger is told of the
     function from there on, so that a breakpoint on its name or its line
     is reached however it is called; the symbol is of the whole. *)
  type piece = {name : string, start : int, entry : int, size : int, stack : stack}

  (* What the debug sections say of the source.

     The compilation unit's name and the directory its files' names are
     relative to; the files; and the lines: from the offset `at` in the
     code, by offset, what `file` (counted from 1), `line` and `column` it
     is of, line 0 where it is of none. *)
  type source = {unit : string, directory : string, files : string list,
                 lines : {at : int, file : int, line : int, column : int} list}

  (* `object {system, image, slotBase, slotRefs, program, pieces, source}` is the object for `system` of the image `image`, made of the bytecode `program`.

     Its code's slots begin at `slotBase`, the offset in the image's
     code of the first; each reference to one is `(site, slot)`, the
     offset of a 32-bit field that holds the distance from itself (as
     `R_X86_64_PC32` does), and the offset in the image's code of what it
     names, its addend added (the back end's layout). The image's hash and
     size of its program are not checked where it is linked with it.
     `pieces` is the code's functions and stubs, by their starts, and the
     debug sections are there where there is a `source`.

     Raises `Fail` where a slot's reference, `slotBase` or a piece is
     outside the code, and for Windows where a function's code moves the
     stack's pointer (`Entered` of a list that is not empty). *)
  val object : {system : system, image : NativeImage.image, slotBase : int, slotRefs : (int * int) list, program : Word8Vector.vector,
                pieces : piece list, source : source option}
               -> Word8Vector.vector
end
