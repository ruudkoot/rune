(* libraries: test/unit random *)
(* M9 differential oracle test: compares lib/xml against Python's standard
   xml.parsers.expat across 160 generated valid XML 1.0 + Namespaces 1.0
   documents and 40 mutated ill-formed documents (invoking python3 inline with
   -c; zero .py files created). *)
structure XmlDiffExpatTests =
struct
  val check = Expect.that

  fun hasPython3 () =
    OS.FileSys.access ("/usr/bin/python3", [OS.FileSys.A_EXEC])
    handle OS.SysErr _ => false

  fun writeFile (path, s) =
    let val outs = TextIO.openOut path
    in TextIO.output (outs, s); TextIO.closeOut outs end

  fun readFile path =
    let val ins = TextIO.openIn path
        val s = TextIO.inputAll ins
    in TextIO.closeIn ins; s end

  fun hexEncode s =
    let
      val hex = "0123456789abcdef"
      val n = size s
      fun loop (i, acc) =
        if i >= n then String.implode (List.rev acc)
        else
          let val b = Char.ord (String.sub (s, i))
          in loop (i + 1, String.sub (hex, b mod 16) :: String.sub (hex, b div 16) :: acc) end
    in loop (0, []) end

  fun qnameExp (q : XmlName.qname) =
    case #uri q of
      SOME u => u ^ "|" ^ #localName q
    | NONE => #localName q

  fun sortPairs xs =
    let
      fun ins (x as (k, _), []) = [x]
        | ins (x as (k, _), (y as (k2, _)) :: ys) =
            if String.<= (k, k2) then x :: y :: ys else y :: ins (x, ys)
    in List.foldl ins [] xs end

  (* Canonical trace string matching our inline Python expat driver *)
  fun traceRune (xml : string) : string =
    let
      val cfg = XmlConfig.withXmlId false (XmlConfig.withCoalesceText true XmlConfig.default)
      val doc = Xml.parseWith cfg xml
      val linesRev = ref ([] : string list)
      fun emit s = linesRev := s :: !linesRev
      fun walkNode n =
        case n of
          Xml.Text t => emit ("T:" ^ hexEncode t)
        | Xml.PI {target, data} => emit ("P:" ^ target ^ ":" ^ hexEncode data)
        | Xml.Comment _ => ()
        | Xml.UnexpandedEntity _ => ()
        | Xml.Element e => walkElem e
      and walkElem (e : Xml.element) =
        let
          val attrs =
            sortPairs (List.map (fn a => (qnameExp (#name a), #value a)) (#attributes e))
          val attrStr =
            String.concatWith "," (List.map (fn (k, v) => k ^ "=" ^ hexEncode v) attrs)
        in
          emit ("S:" ^ qnameExp (#name e) ^ ":" ^ attrStr);
          List.app walkNode (#children e);
          emit ("E:" ^ qnameExp (#name e))
        end
      val () = List.app (fn Xml.PrologPI {target, data} => emit ("P:" ^ target ^ ":" ^ hexEncode data) | _ => ()) (#prolog doc)
      val () = walkElem (#root doc)
      val () = List.app (fn Xml.PrologPI {target, data} => emit ("P:" ^ target ^ ":" ^ hexEncode data) | _ => ()) (#epilog doc)
    in
      "OK:" ^ String.concatWith ";" (List.rev (!linesRev))
    end
    handle XmlPos.XmlError _ => "ERR"

  val namesV = Vector.fromList ["a", "b", "item", "node", "x_1", "sec"]
  val attrsV = Vector.fromList ["k", "v", "id", "title", "href"]
  val urisV = Vector.fromList ["urn:alpha", "urn:beta", "http://example.org/ns"]
  val textAtomsV = Vector.fromList ["hi", " ", "\t", "\n", "a&amp;b", "x&lt;y", "]]&gt;", "&#65;", "caf\195\169", "<![CDATA[raw&<]]>"]

  fun pick (v, g) =
    let val (i, g') = Random.int (0, Vector.length v - 1) g
    in (Vector.sub (v, i), g') end

  fun genTextXml (g, maxAtoms) =
    let
      val (k, g) = Random.int (0, maxAtoms) g
      fun loop (0, g, acc) = (String.concat (List.rev acc), g)
        | loop (n, g, acc) =
            let val (a, g) = pick (textAtomsV, g)
            in loop (n - 1, g, a :: acc) end
    in loop (k, g, []) end

  fun genValidXml (g, depth, hasP) =
    let
      val (loc, g) = pick (namesV, g)
      val (useP, g) = Random.bool g
      val (declDef, g) = Random.bool g
      val (declP, g) = Random.bool g
      val (uDef, g) = pick (urisV, g)
      val (uP, g) = pick (urisV, g)
      val effHasP = hasP orelse declP
      val tag = if useP andalso effHasP then "p:" ^ loc else loc
      val nsStr =
        (if declDef then " xmlns=\"" ^ uDef ^ "\"" else "") ^
        (if declP then " xmlns:p=\"" ^ uP ^ "\"" else "")
      val (nAttrs, g) = Random.int (0, 3) g
      fun mkAttrs (0, g, seen, acc) = (String.concat (List.rev acc), g)
        | mkAttrs (k, g, seen, acc) =
            let
              val (an, g) = pick (attrsV, g)
              val (pref, g) = Random.bool g
              val full = if pref andalso effHasP then "p:" ^ an else an
              val (av, g) = pick (Vector.fromList ["1", "a&#x9;b", "x&quot;y", "caf\195\169", ""], g)
            in
              if List.exists (fn s => s = full) seen then mkAttrs (k - 1, g, seen, acc)
              else mkAttrs (k - 1, g, full :: seen, (" " ^ full ^ "=\"" ^ av ^ "\"") :: acc)
            end
      val (attrStr, g) = mkAttrs (nAttrs, g, [], [])
      val (nChild, g) = if depth <= 0 then (0, g) else Random.int (0, 3) g
      fun mkChildren (0, g, acc) = (String.concat (List.rev acc), g)
        | mkChildren (k, g, acc) =
            let val (kind, g) = Random.int (0, 3) g
            in
              if kind = 0 then
                let val (ch, g) = genValidXml (g, depth - 1, effHasP)
                in mkChildren (k - 1, g, ch :: acc) end
              else if kind = 1 then
                let val (t, g) = genTextXml (g, 4)
                in mkChildren (k - 1, g, t :: acc) end
              else if kind = 2 then
                mkChildren (k - 1, g, "<!-- ok -->" :: acc)
              else
                mkChildren (k - 1, g, "<?pi data?>" :: acc)
            end
      val (body, g) = mkChildren (nChild, g, [])
      val (emptyForm, g) = Random.bool g
      val out =
        if size body = 0 andalso emptyForm then "<" ^ tag ^ nsStr ^ attrStr ^ "/>"
        else "<" ^ tag ^ nsStr ^ attrStr ^ ">" ^ body ^ "</" ^ tag ^ ">"
    in
      (out, g)
    end

  val badDocs = [
    "",
    "   ",
    "<a>",
    "<a></b>",
    "<a/><b/>",
    "<a x=\"1\" x=\"2\"/>",
    "<a xmlns:p=\"urn:u\" xmlns:q=\"urn:u\" p:x=\"1\" q:x=\"2\"/>",
    "<a xmlns:p=\"urn:u\"><b xmlns:p=\"\"/></a>",
    "<a xmlns:xml=\"urn:bad\"/>",
    "<a xmlns:xmlns=\"http://www.w3.org/2000/xmlns/\"/>",
    "<a xmlns=\"http://www.w3.org/2000/xmlns/\"/>",
    "<p:a/>",
    "<a:b:c/>",
    "<a>]]></a>",
    "<!-- bad -- comment --><a/>",
    "<!-- bad ---><a/>",
    "<a><?xml nope?></a>",
    "<?a:b?><a/>",
    "<a x=\"<\"/>",
    "<a>&unknown;</a>",
    "<a>&#x0;</a>",
    "<a>&#x1;</a>",
    "<a>&#xD800;</a>",
    "<a>&#xFFFF;</a>",
    "<!DOCTYPE a [<!ENTITY % pe \"EMPTY\"><!ELEMENT a %pe;>]><a/>",
    "<!DOCTYPE a [<!ENTITY x \"&y;\"><!ENTITY y \"&x;\">]><a>&x;</a>",
    "<?xml version=\"1.0\" standalone=\"maybe\"?><a/>",
    "<?xml encoding=\"UTF-8\" version=\"1.0\"?><a/>",
    " <a/> <?xml version=\"1.0\"?>",
    "<1bad/>",
    "<a b=1/>",
    "<a b=\"unclosed/>",
    "<a><![CDATA[unclosed</a>",
    "<a>&amp</a>",
    "<a>&#;</a>",
    "<a>&#x;</a>",
    "<!DOCTYPE a><!DOCTYPE a><a/>",
    "<a/><!-- ok -->text",
    "text<a/>",
    "<a xmlns:=\"urn:u\"/>"
  ]

  val pyScript =
    "import sys, xml.parsers.expat\n" ^
    "inp, outp = sys.argv[1], sys.argv[2]\n" ^
    "docs = [bytes.fromhex(l) for l in open(inp).read().splitlines()]\n" ^
    "out = []\n" ^
    "for raw in docs:\n" ^
    "  evs, txt = [], []\n" ^
    "  def flush():\n" ^
    "    if txt:\n" ^
    "      s = \"\".join(txt)\n" ^
    "      txt.clear()\n" ^
    "      if s: evs.append(\"T:\" + s.encode(\"utf-8\").hex())\n" ^
    "  def se(name, attrs):\n" ^
    "    flush()\n" ^
    "    astr = \",\".join(k + \"=\" + v.encode(\"utf-8\").hex() for k, v in sorted(attrs.items()))\n" ^
    "    evs.append(\"S:\" + name + \":\" + astr)\n" ^
    "  def ee(name):\n" ^
    "    flush()\n" ^
    "    evs.append(\"E:\" + name)\n" ^
    "  def ch(data):\n" ^
    "    txt.append(data)\n" ^
    "  def pi(t, d):\n" ^
    "    flush()\n" ^
    "    evs.append(\"P:\" + t + \":\" + d.encode(\"utf-8\").hex())\n" ^
    "  try:\n" ^
    "    p = xml.parsers.expat.ParserCreate(namespace_separator=\"|\")\n" ^
    "    p.StartElementHandler = se\n" ^
    "    p.EndElementHandler = ee\n" ^
    "    p.CharacterDataHandler = ch\n" ^
    "    p.ProcessingInstructionHandler = pi\n" ^
    "    p.Parse(raw, True)\n" ^
    "    flush()\n" ^
    "    out.append(\"OK:\" + \";\".join(evs))\n" ^
    "  except Exception:\n" ^
    "    out.append(\"ERR\")\n" ^
    "open(outp, \"w\").write(chr(10).join(out) + chr(10))\n"

  fun testDifferentialExpat () =
    if not (hasPython3 ()) then check ("python3 absent (skipped)", true)
    else
      let
        fun genMany (0, _, acc) = List.rev acc
          | genMany (k, g, acc) =
              let val (s, g') = genValidXml (g, 3, false)
              in genMany (k - 1, g', s :: acc) end
        val validDocs = genMany (160, Random.fromSeed 0w20261206, [])
        val allDocs = validDocs @ badDocs
        val tmpBase = OS.FileSys.tmpName ()
        val inFile = tmpBase ^ ".in"
        val outFile = tmpBase ^ ".out"
        val () = writeFile (inFile, String.concatWith "\n" (List.map hexEncode allDocs) ^ "\n")
        val cmd = "/usr/bin/python3 -c '" ^ pyScript ^ "' " ^ inFile ^ " " ^ outFile
        val st = OS.Process.system cmd
        val expatLines =
          if OS.Process.isSuccess st then
            List.filter (fn s => size s > 0) (String.fields (fn c => c = #"\n") (readFile outFile))
          else []
        val () = (OS.FileSys.remove tmpBase handle _ => ())
        val () = (OS.FileSys.remove inFile handle _ => ())
        val () = (OS.FileSys.remove outFile handle _ => ())
        val () = check ("python3 expat oracle ran cleanly", OS.Process.isSuccess st andalso List.length expatLines = List.length allDocs)
        fun compareAll (idx, [], _) = true
          | compareAll (idx, _, []) = false
          | compareAll (idx, d :: ds, eRes :: es) =
              let val rRes = traceRune d
              in
                if rRes = eRes then compareAll (idx + 1, ds, es)
                else (Expect.fail ("expat mismatch at doc #" ^ Int.toString idx ^ ": " ^ d ^
                                   "\n  expat: " ^ eRes ^ "\n  rune:  " ^ rRes); false)
              end
      in
        check ("100% agreement with Python expat on 200 docs (160 valid + 40 ill-formed)",
          compareAll (0, allDocs, expatLines))
      end

  val tests =
    Test.describe "xml/diff_expat"
      [Test.it "differential-vs-expat" testDifferentialExpat]
end

structure XmlDiffExpatTestsMain = Main (struct val name = "xml/diff_expat" val tests = XmlDiffExpatTests.tests end)
val () = XmlDiffExpatTestsMain.main ()
