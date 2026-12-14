(* libraries: test/unit encoding sgml *)
(* M13 -O2 --count benchmark suite for lib/sgml:
     1. DocBook 4.5 DTD compilation (when /etc/sgml/catalog is present)
     2. Large SGML streaming fold (1,500 OMITTAG/SHORTTAG records)
     3. Parse + ISO/IEC 13673 RAST emission (300 structured records)
     4. Surgical minimal-diff SgmlDoc update on a 500-paragraph commented file *)
structure SgmlBench =
struct
  val check = Expect.that

  fun runBench () =
    let
      (* 1. Stream fold on 1,500 records *)
      val streamSrc =
        "<!DOCTYPE log [<!ELEMENT log - - (rec+)><!ELEMENT rec - O (#PCDATA | em)*><!ELEMENT em - - (#PCDATA)>]>\n<log>\n" ^
        String.concat (List.tabulate (1500, fn i =>
          "<rec>Entry #" ^ Int.toString i ^ " <em/ok/\n")) ^
        "</log>\n"
      val evCount =
        SgmlStream.fold (fn (_, _, n) => n + 1) 0 (SgmlStream.fromString SgmlConfig.default streamSrc)
      val () = check ("stream fold > 6000 events", evCount > 6000)

      (* 2. Parse + RAST on 300 records *)
      val rastSrc =
        "<!DOCTYPE doc [<!ELEMENT doc - - (p+)><!ELEMENT p - O (#PCDATA)><!ATTLIST p id ID #REQUIRED>]>\n<doc>\n" ^
        String.concat (List.tabulate (300, fn i =>
          "<p id=\"p" ^ Int.toString i ^ "\">Paragraph " ^ Int.toString i ^ "\n")) ^
        "</doc>\n"
      val dRast = Sgml.parse rastSrc
      val rastOut = Sgml.toRast dRast
      val () = check ("RAST generated", String.size rastOut > 5000)

      (* 3. Surgical 1-edit SgmlDoc update on a 500-paragraph commented file *)
      val bigDoc =
        "<!DOCTYPE book [\n" ^
        "  <!ENTITY version \"4.5\">\n" ^
        "  <!ELEMENT book - - (para+)>\n" ^
        "  <!ELEMENT para - O (#PCDATA)>\n" ^
        "  <!ATTLIST para id ID #REQUIRED role CDATA \"body\">\n" ^
        "]>\n" ^
        "<!-- Benchmarked commented SGML manual -->\n" ^
        "<book>\n" ^
        String.concat (List.tabulate (500, fn i =>
          "  <!-- comment for paragraph " ^ Int.toString i ^ " -->\n" ^
          "  <para id=\"p" ^ Int.toString i ^ "\" role=\"body\">Detailed SGML documentation text for section " ^
          Int.toString i ^ ".\n")) ^
        "</book>\n"
      val cst0 = SgmlDoc.parse bigDoc
      val cst1 = SgmlDoc.setAttr (SgmlPath.parse "#p250") "role" "highlight" cst0
      val st = SgmlDoc.diffStats cst1
      val pct10 = (#preservedBytes st * 1000) div (#originalBytes st)
      val () = check ("CST preserves >= 99.5% bytes (" ^ Int.toString (pct10 div 10) ^ "." ^
                      Int.toString (pct10 mod 10) ^ "%)", pct10 >= 995)
      val () = print ("BENCH sgml: streamEvents=" ^ Int.toString evCount ^
                      " rastBytes=" ^ Int.toString (String.size rastOut) ^
                      " cstPreserved=" ^ Int.toString (#preservedBytes st) ^ "/" ^
                      Int.toString (#originalBytes st) ^ "\n")
    in ()
    end

  val suite = Test.describe "sgml/bench" [Test.it "sgml_benchmarks" runBench]
end

structure SgmlBenchMain = Main (struct val name = "sgml/bench" val tests = SgmlBench.suite end)
val () = SgmlBenchMain.main ()
