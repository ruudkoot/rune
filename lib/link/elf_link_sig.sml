(* A linker of ELF objects for x86-64 or AArch64, all for one, into a
   dynamically linked executable, the
   native back end's (docs/plans/performance/ir-and-optimization.md, M12,
   M16, M21, D32 C, from E14's prototype), on `BinfmtElf` and `BinfmtAr`. It reads
   relocatable objects and `ar` archives (a member is pulled for each strong
   symbol still undefined, until none is, from the first archive that has it) and a table of what they import:
   no shared object, linker script or start file. The objects are
   position-independent and reach what is imported through the global offset
   table (`gcc -fPIC -fno-plt`), which the linker takes away again where the
   thing turns out to be the objects' own (the x86-64 psABI's relaxation of
   `GOTPCRELX`).

   What it makes is a position-independent executable, bound when it is
   loaded and read-only after that but for `.data` and `.bss` (full RELRO),
   with symbol versions, local-exec TLS, the search table of its frame
   descriptions (`.eh_frame_hdr`), the control-flow properties that all of
   its objects keep to (`.note.gnu.property`) and a build-id, a hash of the
   inputs and of the file's headers; and after its segments the inputs'
   symbols (`.symtab`) and, where asked, their debug sections. It does not
   make a static executable or merge `SHF_MERGE` sections.

   It is pure: the caller reads the inputs and writes the result, and the
   same inputs give the same bytes. It builds with MLton and Poly/ML and
   assumes no more than a 31-bit int (R40, R41): addresses, values and
   addends are `IntInf.int`.

   Area: Compiler and languages

   See also: `BINFMT_ELF`, `BINFMT_AR` *)
signature ELF_LINK =
sig
  (* An input the linker cannot use, a symbol left undefined or defined
     twice, a relocation it does not apply or that does not reach.

     An executable of 2 GiB in memory or more is one whose distances do not. *)
  exception Error of string

  (* An object or an archive: its name, for messages, and its bytes.

     `digest` is one of the bytes where the caller has it, by which the
     build-id then knows the input. `made` says that the bytes are an object
     the caller has itself just made: a file is read under the limits of
     `BinfmtLimits.defaults`, 256 MiB, such an object up to 1 GiB. *)
  type input = {name : string, bytes : Word8Vector.vector, digest : string option, made : bool}

  (* A symbol the executable takes from a shared library, and whether it is a function.

     `version` is the library (its soname) and the version it is bound to,
     where the library has versions. *)
  type import = {name : string, function : bool, version : (string * string) option}

  (* What a runtime built for this linker needs beside its archive.

     The dynamic loader's path, the sonames of the shared libraries in the
     order the loader is to look in, what is taken from them, and the
     archive's digest: `build/native-link.txt`, whose lines
     scripts/native-link.sh describes. *)
  type table = {interp : string, needed : string list, imports : import list, digest : string option}

  (* `table text` reads a table from its text.

     Raises: `Error` if a line is not one of a table, or no loader is named.

     Example: `#needed (ElfLink.table "interp /ld.so\nneeded libc.so.6\nfunc exit libc.so.6 GLIBC_2.2.5\n") = ["libc.so.6"]` *)
  val table : string -> table

  (* What one link made, counted.

     The objects linked and of them the archive members; the relocations
     applied and of them those relaxed; the imports used, the PLT stubs and
     GOT slots made; the relocations left to the loader and of them the
     relative ones; the frame descriptions; the size of the file and of
     `.text`; the symbols of `.symtab` and the size of the debug sections;
     and the count of each relocation type. *)
  type stats = {objects : int, members : int, relocations : int, relaxed : int, imports : int, pltEntries : int,
                gotSlots : int, dynamicRelocations : int, relativeRelocations : int, frames : int, outputBytes : int,
                textBytes : int, symbols : int, debugBytes : int, relocationTypes : (string * int) list}

  (* `link {inputs, table, entry, debug}` links the inputs in order, with what the table says they import, and returns the executable's bytes.

     It starts at the symbol `entry`. With `debug`, it has the inputs' debug
     sections (`.debug_*`), each those of its name in the inputs' order,
     relocated; an object that has them compressed goes without. *)
  val link : {inputs : input list, table : table, entry : string, debug : bool} -> Word8Vector.vector * stats
end
