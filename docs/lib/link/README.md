# Link

Linkers of relocatable objects and `ar` archives into an executable, those of
Rune's native back end
(docs/plans/performance/ir-and-optimization.md, D32 C, M12, M16, M20, M21): of
ELF into a dynamically linked, position-independent one for Linux on x86-64 or
AArch64 ([`ElfLink`](str/ElfLink.md)), and of COFF into a PE32+ console program for Windows on
x86-64 ([`PeLink`](str/PeLink.md)). They are built on `lib/binfmt`'s codecs and build with Rune,
MLton and Poly/ML, assuming no more than a 31-bit `int`. What they share is how
an archive is searched.

\#\# For Linux

[`ElfLink.link`](sig/ELF_LINK.md#val-link) takes its inputs in order, pulls archive members for the
symbols still undefined, each from the first archive that has it, and takes what is left from a table of imports, which
says of each symbol whether it is a function and which version of which shared
library it is; it reads no shared object, linker script or start file of a C
compiler's. The runtime it links a program with is built for it (`make native-runtime`): `build/librunevm.a`, compiled `-fPIC -fno-plt` with an entry
point of its own, and the table `build/native-link.txt`, which
[`ElfLink.table`](sig/ELF_LINK.md#val-table) reads. What those objects reach through the global offset
table and is their own, they are made to reach directly (the relaxations of
`GOTPCRELX`); a call that another compiler's object makes of a shared
library's function without the table gets a stub.

The machine is the one the objects are for. What the linker knows of each is a
record beside its code: what a relocation type asks for, the pages its segments
begin on (64 KB on AArch64), its stub. AArch64's fields are filled by
`A64.relocate` (`lib/aarch64`), and nothing of its global offset table is taken
away. An AArch64 call reaches 128 MB either way: a program past that is
refused, since the linker makes no veneers.

An input that is a file is read under `lib/binfmt`'s own limits, 256 MiB of
it; an object that the caller has just made (`made`), up to 1 GiB, there being
nothing to guard against in it. An executable is less than 2 GiB in memory,
which its distances of 32 bits reach, and refused where it is not; so is one
for Windows, whose image may be no larger.

The executable is what the distributions' compilers make by default: its
imports bound when it is loaded, all that the loader writes read-only after
that (full RELRO), no segment both writable and executable, the features of
CET that every input keeps to, the search table of the frame descriptions
(`.eh_frame_hdr`), the last of those that begin at one place where there are
several, and a build-id, which is the same for the same inputs. After
its segments come the inputs' symbols (`.symtab`) and, where asked, their
debug sections, joined by name and relocated (M17). The library is pure: the
caller reads the inputs and writes the file.

It does not merge `SHF_MERGE` sections or link statically, and an object that reaches a shared library's data directly
(compiled without `-fPIC`) is refused: there are no `COPY` relocations.

\#\# For Windows

[`PeLink.link`](sig/PE_LINK.md#val-link) does the same with objects and archives as mingw-w64's compiler
makes them, and a table that names the DLL of each function the runtime
imports and the DLL's name for it (`make native-runtime-windows`:
`build/x86_64-windows/librunevm.a` and `native-link.txt`); it reads no import
library, linker script or start file. It does what such objects leave to a
linker: sections ordered by what follows a `$` in their names, one COMDAT
section kept of each name, weak externals, the lists of constructors and
destructors, the thread-local storage directory and the names a linker
defines.

The program may be loaded anywhere, with a base relocation for each address it
holds; no section of it is writable and executable; its import slots are
read-only once it is loaded; its unwind entries (`.pdata`) are sorted as
Windows searches them; and it has COFF's symbols and, where asked, the debug
sections. There is no time, checksum, resource or export in it, and the same
inputs give the same bytes. A DLL's data reached without its slot
(`__imp_NAME`) is refused.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Compiler and languages

| Signature |  |
| --- | --- |
| [`ELF_LINK`](sig/ELF_LINK.md) | A linker of ELF objects for x86-64 or AArch64, all for one, into a dynamically linked executable, the native back end's (docs/plans/performance/ir-and-optimization.md, M12, M16, M21, D32 C, from E14's prototype), on `BinfmtElf` and `BinfmtAr`. It reads relocatable objects and `ar` archives (a member is pulled for each strong symbol still undefined, until none is, from the first archive that has it) and a table of what they import: no shared object, linker script or start file. The objects are position-independent and reach what is imported through the global offset table (`gcc -fPIC -fno-plt`), which the linker takes away again where the thing turns out to be the objects' own (the x86-64 psABI's relaxation of `GOTPCRELX`). |
| [`PE_LINK`](sig/PE_LINK.md) | A linker of x86-64 COFF objects into a PE32+ console executable for Windows, the native back end's (docs/plans/performance/ir-and-optimization.md, M20, D32), on `BinfmtPe` and `BinfmtAr`: [`ELF_LINK`](sig/ELF_LINK.md)'s twin. It reads the objects and `ar` archives of mingw-w64's compiler (a member is pulled for each strong symbol still undefined, until none is) and a table of what they import from Windows' DLLs: no import library, linker script or start file. |

---

<sub>Generated by runedoc; do not edit.</sub>
