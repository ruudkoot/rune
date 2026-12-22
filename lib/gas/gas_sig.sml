(* An assembler for the subset of GNU as's x86-64 AT&T syntax that runeopt
   wrote, Rune's translator of the stack bytecode before `rune --native`, to
   ELF64 relocatable objects: the test oracle of the native back
   end (docs/plans/performance/ir-and-optimization.md, M12, from E14's
   prototype). It reads labels, the instructions of `X64`, expressions of
   numbers and symbols with `+` and `-`, and the directives `.include` `.set`
   `.text` `.data` `.bss` `.section` `.globl` `.weak` `.type` `.size`
   `.p2align` `.balign` `.incbin` `.long` `.quad` `.short` `.byte` `.ascii`
   `.asciz` `.string` `.zero`. It relaxes jumps and pads code as GNU as does,
   so the sections it writes are GNU as's byte for byte; `.file`, `.loc` and
   `.cfi_*` are read and dropped, so the object has no debug information.

   Area: Compiler and languages

   See also: `X64_BUFFER`, `BINFMT_ELF` *)
signature GAS =
sig
  (* A line that is not in the subset, with the file and line. *)
  exception Error of string

  (* What one assembly did, counted.

     Lines read, instructions, jumps made short and long and the relaxation
     passes of all sections, relocations written, and the size of `.text`. *)
  type stats = {lines : int, instructions : int, shortBranches : int, longBranches : int, relaxPasses : int,
                relocations : int, textBytes : int}

  (* `assemble {path, includes}` reads the file and returns the bytes of an ELF64 relocatable object for x86-64.

     The files it `.include`s or `.incbin`s are looked for beside the file
     that names them and then in `includes`. Raises `Error` on a line it
     cannot assemble. *)
  val assemble : {path : string, includes : string list} -> Word8Vector.vector * stats

  (* `instructions {path, includes}` is every instruction of the file in order, for measuring the encoder on real code.

     They are as `assemble` encodes them, but with each jump to a label in
     its near form. *)
  val instructions : {path : string, includes : string list} -> X64.instr list
end
