(* A linker of x86-64 ELF objects into a dynamically linked, non-PIE
   executable (`ET_EXEC` at 0x400000): the native back end's linker
   (docs/plans/performance/ir-and-optimization.md, M12, D32 B, from E14's
   prototype), on `BinfmtElf` and `BinfmtAr`. It reads relocatable objects,
   `ar` archives (a member is pulled for each strong symbol still undefined,
   until none is), shared objects and GNU ld scripts; makes GOT slots, PLT
   stubs (`jmp *slot(%rip)`, bound at load: no lazy binding), `COPY`
   relocations for the data a program reaches PC-relatively in a shared
   object, symbol versions and local-exec TLS; and lays the sections out in
   four segments (R, RX, R, RW), with the inputs' symbols (`.symtab`) and,
   where asked, their debug sections after them. It does not make PIE, RELRO
   or `.eh_frame_hdr`, merge `SHF_MERGE` sections, or relax GOT loads.

   It is pure: the caller reads the inputs and writes the result. It builds
   with MLton and Poly/ML and assumes no more than a 31-bit int (R40, R41):
   addresses, values and addends are `IntInf.int`.

   Area: Compiler and languages

   See also: `BINFMT_ELF`, `BINFMT_AR` *)
signature ELF_LINK =
sig
  (* An input the linker cannot use, a symbol left undefined or defined
     twice, a relocation it does not apply or that does not reach. *)
  exception Error of string

  (* What one link made, counted.

     The objects linked and of them the archive members, the shared objects
     needed, the relocations applied, the PLT stubs, GOT slots, copies and
     dynamic relocations made, the size of the file and of `.text`, the
     symbols of `.symtab`, the size of the debug sections, and the count of
     each relocation type. *)
  type stats = {objects : int, members : int, sharedObjects : int, relocations : int, pltEntries : int,
                gotSlots : int, copies : int, dynamicRelocations : int, outputBytes : int,
                textBytes : int, symbols : int, debugBytes : int, relocationTypes : (string * int) list}

  (* `link {inputs, libDirs, interp, entry, debug, read, exists}` links the inputs in order and returns the executable's bytes.

     An input is a path or
     `-lNAME` (the file libNAME.so, else libNAME.a, in the first of `libDirs` that
     has one); `read` gives a path's bytes and `exists` tells whether it can
     be read. `interp` is the dynamic loader's path and `entry` the symbol
     the program starts at. With `debug`, the executable has the inputs'
     debug sections (`.debug_*`), each those of its name in the inputs'
     order, relocated; an object that has them compressed goes without. *)
  val link : {inputs : string list, libDirs : string list, interp : string, entry : string, debug : bool,
              read : string -> Word8Vector.vector, exists : string -> bool} -> Word8Vector.vector * stats
end
