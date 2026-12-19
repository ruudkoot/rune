(* Pure-SML static linking: link an object referencing an external symbol with
   a static .a archive defining it, patching PC-relative relocations into a
   runnable ELF64 executable. *)
structure MiniLinkerAndRelocator =
struct
  fun main () =
    let
      val startCode = Word8Vector.fromList [0wxE8, 0w0, 0w0, 0w0, 0w0, 0wx89, 0wxC7, 0wxB8, 0wx3C, 0w0, 0w0, 0w0, 0wx0F, 0wx05]
      val helperCode = Word8Vector.fromList [0wx31, 0wxC0, 0wxC3]
      val o1 = BinfmtObj.buildObject {
        target = BinfmtArch.linuxX86_64,
        sections = [{name = ".text", kind = BinfmtObj.Code, align = 16, data = startCode}],
        symbols = [{name = "_start", sectionName = SOME ".text", offset = IntInf.fromInt 0, size = IntInf.fromInt 14, isGlobal = true, isFunction = true}],
        relocations = [{sectionName = ".text", offset = IntInf.fromInt 1, symName = "get_zero", kind = BinfmtArch.PcRel32, addend = IntInf.fromInt ~4}]
      }
      val o2 = BinfmtObj.buildObject {
        target = BinfmtArch.linuxX86_64,
        sections = [{name = ".text", kind = BinfmtObj.Code, align = 16, data = helperCode}],
        symbols = [{name = "get_zero", sectionName = SOME ".text", offset = IntInf.fromInt 0, size = IntInf.fromInt 3, isGlobal = true, isFunction = true}],
        relocations = []
      }
      val lib = BinfmtAr.encode {variant = BinfmtAr.GnuSysV, members = [("zero.o", o2)]}
      val exe = BinfmtObj.linkElf64 {target = BinfmtArch.linuxX86_64, baseAddr = IntInf.fromInt 0x400000, entrySymbol = "_start", objects = [o1], archives = [lib]}
      val bin = BinfmtObj.parse BinfmtLimits.strict exe
    in
      if #kind bin <> BinfmtObj.Executable orelse not (Option.isSome (BinfmtObj.findSymbol ("get_zero", bin))) then
        raise Fail "mini_linker_and_relocator: verification failed"
      else
        print ("binfmt/mini_linker_and_relocator: linkedElf64=" ^ Int.toString (Word8Vector.length exe) ^ "B symbols=2\n")
    end
end

val () = MiniLinkerAndRelocator.main ()
