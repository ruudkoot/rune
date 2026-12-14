(* libraries: test/unit unicode uri *)
(* Idna: deterministic -O2 --count microbenchmark workload (docs/plans/lib/idna.md, M9). *)
structure IdnaBench =
struct
  val check = Expect.that

  val asciiDomains = [
    "www.example.com",
    "api.v2.service-mesh.internal.example.org",
    "static-cdn-01.assets.example.net",
    "a.b.c.d.e.f.example.io"
  ]

  val mixedCaseAscii = [
    "WWW.Example.COM",
    "API.Service.Example.ORG"
  ]

  val idnDomains = [
    "B\195\188cher.de",
    "Fa\195\159.de",
    "\206\178\207\140\206\187\206\191\207\130.com",
    "\230\151\165\230\156\172\232\170\158.\239\188\170\239\188\176",
    "www.\224\183\129\224\183\138\226\128\141\224\182\187\224\183\147.com",
    "xn--bcher-kva.de",
    "xn--wgv71a119e.jp"
  ]

  fun runBench () =
    let
      fun rep 0 f acc = acc
        | rep k f acc = rep (k - 1) f (f acc)

      val nAscii = rep 500 (fn acc =>
        List.foldl (fn (d, s) => s + String.size (Idna.toAscii d)) acc asciiDomains) 0
      val nMixed = rep 300 (fn acc =>
        List.foldl (fn (d, s) => s + String.size (Idna.toAscii d)) acc mixedCaseAscii) 0
      val nIdn = rep 150 (fn acc =>
        List.foldl (fn (d, s) =>
          let val a = Idna.toAscii d val u = Idna.toUnicode a
          in s + String.size a + String.size u end) acc idnDomains) 0
      val nSec = rep 100 (fn acc =>
        acc + String.size (IdnaSecurity.safeDisplayDefault "xn--bcher-kva.de")
            + String.size (IdnaSecurity.safeDisplayDefault "p\208\176ypal.com")) 0
      val nUri = rep 100 (fn acc =>
        let
          val u = Uri.parse (Uri.Rfc3987, "https://B\195\188cher.de:8443/caf\195\169?q=1")
          val a = Uri.iriToAsciiUri u
          val d = Uri.uriToDisplayIri a
        in
          acc + String.size (Uri.toString a) + String.size (Uri.toString d)
        end) 0
    in
      check ("ascii fast-path checksum > 0", nAscii > 0);
      check ("mixed-case ascii checksum > 0", nMixed > 0);
      check ("idn roundtrip checksum > 0", nIdn > 0);
      check ("idna security checksum > 0", nSec > 0);
      check ("uri idna bridge checksum > 0", nUri > 0)
    end

  val tests =
    Test.describe "idna/bench"
      [Test.it "deterministic-workload" runBench]
end

structure IdnaBenchMain = Main (struct val name = "idna/bench" val tests = IdnaBench.tests end)
val () = IdnaBenchMain.main ()
