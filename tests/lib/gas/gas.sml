(* libraries: test/unit binary collections unicode digest x64 binfmt *)
(* Unit tests of Gas (docs/plans/performance/ir-and-optimization.md, M12): a
   small file assembled to the bytes and relocations GNU as 2.42 makes of it
   (objdump -dr, readelf -rW), and a line it refuses. The whole of runeopt's
   output was checked against GNU as outside the suite (sas, M12's report). *)
structure GasTests =
struct
  structure E = BinfmtElf
  fun I n = IntInf.fromInt n
  fun bytes l = Word8Vector.fromList (List.map Word8.fromInt l)
  fun hex v = String.concatWith " " (List.map (fn w => StringCvt.padLeft #"0" 2 (Word8.toString w))
                                               (Word8Vector.foldr op:: [] v))
  val eqBytes = Expect.equal (op =, hex)

  val source = String.concatWith "\n"
    ["\t.text", "\t.globl f", "\t.type f, @function", "f:", "\tmov %rdi, %rax", "\tjmp .L1", "\tnop", ".L1:",
     "\tcall g@PLT", "\tlea msg(%rip), %rsi", "\tmovl $100000, 8(%r12)", "\tret", "\t.section .rodata", "msg:",
     "\t.asciz \"hi\"", "\t.quad f", ""]

  (* the file's object, and the assembler's counts *)
  fun assemble text =
    let
      val path = OS.FileSys.tmpName ()
      val out = TextIO.openOut path
      val () = (TextIO.output (out, text); TextIO.closeOut out)
    in
      (Gas.assemble {path = path, includes = []} before OS.FileSys.remove path)
      handle e => (OS.FileSys.remove path handle OS.SysErr _ => (); raise e)
    end

  val (obj, stats) = assemble source
  val elf = E.parse BinfmtLimits.strict obj
  fun data name = case E.findSection (name, elf) of SOME s => #data s | NONE => bytes []

  fun testText () =
    eqBytes (".text as GNU as makes it: the jump short, the call and lea left to relocations",
             bytes [0x48, 0x89, 0xF8, 0xEB, 0x01, 0x90, 0xE8, 0, 0, 0, 0, 0x48, 0x8D, 0x35, 0, 0, 0, 0,
                    0x41, 0xC7, 0x44, 0x24, 0x08, 0xA0, 0x86, 0x01, 0x00, 0xC3],
             fn () => data ".text")

  fun testRodata () =
    eqBytes (".rodata: the string and a quad left to a relocation", bytes [0x68, 0x69, 0, 0, 0, 0, 0, 0, 0, 0, 0],
             fn () => data ".rodata")

  fun testRelocations () =
    let
      (* a section's symbol by its section's name, as readelf shows it *)
      fun nameOf (symIndex, symName) =
        if symName <> "" then symName
        else
          case List.find (fn s => #index s = symIndex) (#symbols elf) of
            SOME {shndx, ...} => (case List.find (fn s => #index s = shndx) (#sections elf) of
                                    SOME sec => #name sec | NONE => "?")
          | NONE => "?"
      fun shown {offset, rawType, symIndex, symName, addend, ...} : string =
        IntInf.toString offset ^ " " ^ E.relocTypeName (BinfmtArch.X86_64, rawType) ^ " " ^ nameOf (symIndex, symName)
        ^ " " ^ IntInf.toString addend
      val got = List.map shown (#relocations elf)
    in
      Expect.that ("relocations as readelf -rW shows GNU as's: " ^ String.concatWith "; " got,
                   got = ["7 R_X86_64_PLT32 g ~4", "14 R_X86_64_PC32 .rodata ~4", "3 R_X86_64_64 f 0"])
    end

  fun testStats () =
    Expect.that ("one short jump, no long one, seven instructions, three relocations",
                 #shortBranches stats = 1 andalso #longBranches stats = 0 andalso #instructions stats = 7
                 andalso #relocations stats = 3 andalso #textBytes stats = 28)

  fun testError () =
    Expect.that ("a line it cannot assemble", (ignore (assemble "\tfrobnicate %rax\n"); false) handle Gas.Error _ => true)

  val tests =
    Test.describe "gas/gas"
      [Test.it "text" testText, Test.it "rodata" testRodata, Test.it "relocations" testRelocations,
       Test.it "stats" testStats, Test.it "error" testError]
end

structure GasMain = Main (struct val name = "gas/gas" val tests = GasTests.tests end)
val () = GasMain.main ()
