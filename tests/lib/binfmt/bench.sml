(* libraries: test/unit binfmt binfmt/obj *)
(* Deterministic micro-benchmark for lib/binfmt (docs/plans/lib/binfmt.md, M9). *)
structure BinfmtBench =
struct
  val check = Expect.that

  fun benchPipeline () =
    let
      val code = Word8Vector.tabulate (256, fn i => Word8.fromInt (i mod 256))
      val ok = ref true
      fun lp 0 = ()
        | lp k =
            let
              val e = BinfmtObj.buildObject {
                target = BinfmtArch.linuxX86_64,
                sections = [{name = ".text", kind = BinfmtObj.Code, align = 16, data = code}],
                symbols = [{name = "f", sectionName = SOME ".text", offset = IntInf.fromInt 0, size = IntInf.fromInt 256, isGlobal = true, isFunction = true}],
                relocations = []
              }
              val p = BinfmtObj.parse BinfmtLimits.strict e
            in
              if length (#sections p) < 2 then ok := false else ();
              lp (k - 1)
            end
      val () = lp 50
    in check ("50x ELF64 buildObject + strict parse pipeline", !ok) end

  val tests = Test.describe "binfmt/bench" [Test.it "binfmt-pipeline-50x" benchPipeline]
end

structure BinfmtBenchMain = Main (struct val name = "binfmt/bench" val tests = BinfmtBench.tests end)
val () = BinfmtBenchMain.main ()
