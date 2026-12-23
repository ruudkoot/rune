(* A linker of x86-64 COFF objects into a PE32+ console executable for
   Windows, the native back end's (docs/plans/performance/ir-and-optimization.md,
   M20, D32), on `BinfmtPe` and `BinfmtAr`: `ELF_LINK`'s twin. It reads the objects
   and `ar` archives of mingw-w64's compiler (a member is pulled for each
   strong symbol still undefined, until none is) and a table of what they
   import from Windows' DLLs: no import library, linker script or start file.

   Of what such objects ask for it does: sections joined by their names
   before a `$` and in the order of what follows it (`.CRT$XCA`,
   `.tls$ZZZ`), one COMDAT section kept of each name (`.rdata$.refptr.X`),
   weak externals with their default, the lists of constructors and
   destructors (`.ctors`, `.dtors`) between the words the C start code
   looks for, the thread-local storage directory where the C runtime
   defines `_tls_used`, and the names a linker defines (`__image_base__`,
   `__CTOR_LIST__` and the others). A function of a DLL is reached through
   its slot, `__imp_NAME`, or by a stub that jumps through it, `NAME`; a
   DLL's data by its slot alone (mingw's pseudo-relocations are not made).

   What it makes may be moved: a base relocation for each 64-bit address
   (`DYNAMIC_BASE`, `HIGH_ENTROPY_VA`), no section writable and executable
   (`NX_COMPAT`), its import table read-only once loaded, the unwind
   entries of its functions (`.pdata`) sorted as Windows searches them; and
   its symbols, and where asked its debug sections, as mingw's linker
   writes them. It has no resources, exports, checksum or time.

   It is pure: the caller reads the inputs and writes the result, and the
   same inputs give the same bytes. It builds with MLton and Poly/ML and
   assumes no more than a 31-bit int (R40, R41): an address in the image is
   an int from its base on, and the base, which is past 2^32, an `IntInf.int`.

   Area: Compiler and languages

   See also: `BINFMT_PE`, `BINFMT_AR`, `ELF_LINK` *)
signature PE_LINK =
sig
  (* An input the linker cannot use, a symbol left undefined or defined
     twice, a relocation it does not apply or that does not reach.

     An executable of 2 GiB in memory or more is one whose distances do not. *)
  exception Error of string

  (* An object or an archive: its name, for messages, and its bytes.

     `made` says that the bytes are an object the caller has itself just
     made: a file is read under the limits of `BinfmtLimits.defaults`,
     256 MiB, such an object up to 1 GiB. *)
  type input = {name : string, bytes : Word8Vector.vector, made : bool}

  (* What the executable takes from a DLL: the name the objects have for it, whether it is a function, the DLL and the DLL's own name for it.

     The two names differ where the C library's import library renames one
     (strdup is msvcrt.dll's _strdup). Data has its slot alone,
     `__imp_NAME`. *)
  type import = {name : string, function : bool, dll : string, export : string}

  (* What a runtime built for this linker needs beside its archive: the symbol the executable begins at and what is taken from the DLLs.

     It is `native-link.txt`, whose lines scripts/native-link-windows.sh describes. *)
  type table = {entry : string, imports : import list}

  (* `table text` reads a table from its text.

     Raises: `Error` if a line is not one of a table, or no entry is named.

     Example: `#imports (PeLink.table "entry main\nimport strdup msvcrt.dll _strdup\nimport exit msvcrt.dll\n") = [{name = "strdup", function = true, dll = "msvcrt.dll", export = "_strdup"}, {name = "exit", function = true, dll = "msvcrt.dll", export = "exit"}]` *)
  val table : string -> table

  (* What one link made, counted.

     The objects linked and of them the archive members; the relocations
     applied; the imports used, of how many DLLs, and the stubs made; the
     COMDAT sections left out; the words the loader moves; the unwind
     entries; the size of the file and of `.text`; the symbols and the size
     of the debug sections; and the count of each relocation type. *)
  type stats = {objects : int, members : int, relocations : int, imports : int, dlls : int, stubs : int, dropped : int,
                baseRelocations : int, unwindEntries : int, outputBytes : int, textBytes : int, symbols : int, debugBytes : int,
                relocationTypes : (string * int) list}

  (* `link {inputs, table, debug}` links the inputs in order, with what the table says they import, and returns the executable's bytes.

     Inputs that are archives are searched after every object is read, in
     order, until no member is pulled. `debug` keeps the inputs' debug
     sections (`.debug_*`, DWARF), each joined in order.

     Raises: `Error` if they do not link. *)
  val link : {inputs : input list, table : table, debug : bool} -> Word8Vector.vector * stats
end
