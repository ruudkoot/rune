(* Inspect an ELF64 executable and static archive via BinfmtObj, BinfmtPretty,
   and structured JSON output. *)
structure InspectSelfBinary =
struct
  fun main () =
    let
      val code = Word8Vector.fromList [0wx31, 0wxC0, 0wxC3]
      val exeBytes = BinfmtElf.encodeExecutable {
        target = BinfmtArch.linuxX86_64, baseAddr = IntInf.fromInt 0x400000, entryOffset = IntInf.fromInt 0,
        code = code, rodata = Byte.stringToBytes "Rune\000", data = Word8Vector.fromList [],
        symbols = [{name = "_start", bind = BinfmtElf.StbGlobal, symType = BinfmtElf.SttFunc, visibility = BinfmtElf.StvDefault, sectionName = SOME ".text", value = IntInf.fromInt 0x401000, size = IntInf.fromInt 3}],
        extraSections = []
      }
      val bin = BinfmtObj.parse BinfmtLimits.strict exeBytes
      val pretty = BinfmtPretty.toPretty 80 bin
      val js = Json.encode (BinfmtPretty.toJson bin)
    in
      if #kind bin <> BinfmtObj.Executable orelse not (String.isSubstring "_start" pretty) orelse String.size js < 40 then
        raise Fail "inspect_self_binary: verification failed"
      else
        print ("binfmt/inspect_self_binary: sections=" ^ Int.toString (length (#sections bin)) ^ " json=" ^ Int.toString (String.size js) ^ "B\n")
    end
end

val () = InspectSelfBinary.main ()
