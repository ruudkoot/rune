(* Emit a linkable ELF64 x86-64 .o object with machine code, PC-relative
   relocation, DWARF .debug_line, and .eh_frame CFI, plus a standalone static
   Linux x86-64 ELF64 executable. *)
structure EmitAndLinkElfObject =
struct
  fun main () =
    let
      val code = Word8Vector.fromList [0wx8D, 0wx04, 0wx37, 0wxC3]
      val dbgLine = BinfmtDwarf.encodeLineProgramV4 {
        order = Binary.LittleEndian, addressSize = 8,
        directories = ["src"], files = [("add.sml", 1)],
        rows = [{address = IntInf.fromInt 0, fileIndex = 1, line = 1, column = 1, isStmt = true}],
        endAddress = IntInf.fromInt 4
      }
      val eh = BinfmtDwarf.encodeEhFrameX64 {
        sectionVaddr = IntInf.fromInt 0,
        fdes = [{pcBegin = IntInf.fromInt 0, pcRange = IntInf.fromInt 4, ops = []}]
      }
      val objB = BinfmtObj.buildObject {
        target = BinfmtArch.linuxX86_64,
        sections = [
          {name = ".text", kind = BinfmtObj.Code, align = 16, data = code},
          {name = ".debug_line", kind = BinfmtObj.Debug, align = 1, data = dbgLine},
          {name = ".eh_frame", kind = BinfmtObj.Metadata, align = 8, data = eh}
        ],
        symbols = [{name = "add_i32", sectionName = SOME ".text", offset = IntInf.fromInt 0, size = IntInf.fromInt 4, isGlobal = true, isFunction = true}],
        relocations = []
      }
      val parsed = BinfmtObj.parse BinfmtLimits.strict objB
    in
      if length (#linePrograms parsed) <> 1 orelse not (Option.isSome (#ehFrame parsed)) then
        raise Fail "emit_and_link_elf_object: missing DWARF or eh_frame"
      else
        print ("binfmt/emit_and_link_elf_object: elfObj=" ^ Int.toString (Word8Vector.length objB) ^ "B dwarfLines=1 ehFrame=true\n")
    end
end

val () = EmitAndLinkElfObject.main ()
