(* From one neutral BinfmtObj.object_spec, emit valid relocatable objects for
   Linux ELF64 (x86-64 & AArch64), Windows COFF (x86-64), macOS Mach-O 64
   (x86-64 & ARM64 + Universal Fat Binary), and a GNU ar archive. *)
structure CrossPlatformObjects =
struct
  fun main () =
    let
      val code = Word8Vector.fromList [0wxC3, 0wx90, 0wx90, 0wx90]
      fun mk tgt = BinfmtObj.buildObject {
        target = tgt,
        sections = [{name = ".text", kind = BinfmtObj.Code, align = 16, data = code}],
        symbols = [{name = "noop", sectionName = SOME ".text", offset = IntInf.fromInt 0, size = IntInf.fromInt 4, isGlobal = true, isFunction = true}],
        relocations = []
      }
      val elfX = mk BinfmtArch.linuxX86_64
      val elfA = mk BinfmtArch.linuxAArch64
      val coff = mk BinfmtArch.windowsX86_64
      val macX = mk BinfmtArch.macosX86_64
      val macA = mk BinfmtArch.macosArm64
      val fat = BinfmtMacho.encodeFat [macX, macA]
      val ar = BinfmtAr.encode {variant = BinfmtAr.GnuSysV, members = [("noop.o", elfX)]}
      val slices = BinfmtMacho.parseFat BinfmtLimits.strict fat
    in
      if length slices <> 2 orelse not (BinfmtElf.isElf elfA) orelse not (BinfmtPe.isCoff coff) then
        raise Fail "cross_platform_objects: verification failed"
      else
        print ("binfmt/cross_platform_objects: elfX=" ^ Int.toString (Word8Vector.length elfX)
               ^ "B coff=" ^ Int.toString (Word8Vector.length coff)
               ^ "B fat=" ^ Int.toString (Word8Vector.length fat)
               ^ "B ar=" ^ Int.toString (Word8Vector.length ar) ^ "B\n")
    end
end

val () = CrossPlatformObjects.main ()
