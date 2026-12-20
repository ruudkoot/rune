(* Encode and decode DWARF v4 .debug_line, .debug_info, and .eh_frame CFI
   unwind tables, performing debugger PC -> (file, line, col) and CFA/register
   unwind lookups. *)
structure DwarfDebuggerLookup =
struct
  fun main () =
    let
      val lineB = BinfmtDwarf.encodeLineProgramV4 {
        order = Binary.LittleEndian, addressSize = 8,
        directories = ["lib/app"], files = [("eval.sml", 1)],
        rows = [
          {address = IntInf.fromInt 0x401000, fileIndex = 1, line = 42, column = 5, isStmt = true},
          {address = IntInf.fromInt 0x401010, fileIndex = 1, line = 45, column = 9, isStmt = true}
        ],
        endAddress = IntInf.fromInt 0x401020
      }
      val progs = BinfmtDwarf.decodeLineProgram {order = Binary.LittleEndian, addressSize = 8} lineB
      val hit = Option.valOf (BinfmtDwarf.lookupAddress (progs, IntInf.fromInt 0x401014))
      val ehB = BinfmtDwarf.encodeEhFrameX64 {
        sectionVaddr = IntInf.fromInt 0x402000,
        fdes = [{pcBegin = IntInf.fromInt 0x401000, pcRange = IntInf.fromInt 32,
                 ops = [BinfmtDwarf.CfaAdvanceLoc 4, BinfmtDwarf.CfaDefCfaOffset 24, BinfmtDwarf.CfaOffset (6, ~16)]}]
      }
      val {cies, fdes} = BinfmtDwarf.decodeEhFrame {order = Binary.LittleEndian, addressSize = 8, sectionVaddr = IntInf.fromInt 0x402000} ehB
      val uw = BinfmtDwarf.evaluateUnwind (hd cies, hd fdes, IntInf.fromInt 0x401014)
    in
      if #file hit <> "lib/app/eval.sml" orelse #line hit <> 45 orelse #cfaOffset uw <> 24 then
        raise Fail "dwarf_debugger_lookup: verification failed"
      else
        print ("binfmt/dwarf_debugger_lookup: pc=0x401014 -> " ^ #file hit ^ ":" ^ Int.toString (#line hit) ^ ":" ^ Int.toString (#column hit)
               ^ " cfa=reg" ^ Int.toString (#cfaReg uw) ^ "+" ^ Int.toString (#cfaOffset uw) ^ "\n")
    end
end

val () = DwarfDebuggerLookup.main ()
