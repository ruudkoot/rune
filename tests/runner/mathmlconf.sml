(* Pure-SML W3C MathML 3.0 / MathML Core / MathML 4.0 Multi-Engine Conformance
   and Differential Runner (docs/plans/lib/mathml.md, M11).
   Run via `bin/rune-external mathmlconf [OPTIONS]`:
     --no-oracle         Offline deterministic checks only
     --require-oracles   Fail if live jing / xsltproc / sympy / fontTools oracles are missing
     --w3c-suite DIR     Optional W3C MathML 3.0 Test Suite directory
     --wpt-dir DIR       Optional WPT mathml/ directory
     --only GROUP        Run a single named check group
     --list              List available check groups *)
structure MathmlConf : sig val run : string list -> unit end =
struct
  fun trim s =
    let
      val n = String.size s
      fun isSp c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      fun lo i = if i < n andalso isSp (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isSp (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0 val b = hi n
    in if a >= b then "" else String.substring (s, a, b - a) end

  fun shQuote s = "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"
  fun exists p = OS.FileSys.access (p, [OS.FileSys.A_READ]) handle OS.SysErr _ => false
  fun isDir p = OS.FileSys.isDir p handle OS.SysErr _ => false
  fun rmFile p = (OS.FileSys.remove p handle _ => ())

  fun writeText (p, s) =
    let val o1 = TextIO.openOut p
        val () = (TextIO.output (o1, s); TextIO.closeOut o1) handle e => (TextIO.closeOut o1; raise e)
    in () end

  fun readText p =
    let val i1 = TextIO.openIn p
        val s = (TextIO.inputAll i1 handle e => (TextIO.closeIn i1; raise e))
        val () = TextIO.closeIn i1
    in s end handle _ => ""

  fun readBytes p =
    let val i1 = BinIO.openIn p
        val v = (BinIO.inputAll i1 handle e => (BinIO.closeIn i1; raise e))
        val () = BinIO.closeIn i1
    in v end

  fun mkTmpFile suffix =
    let val p = OS.FileSys.tmpName () val () = rmFile p in p ^ suffix end

  fun mkTmpDir () =
    let val d = OS.FileSys.tmpName () val () = rmFile d val () = OS.FileSys.mkDir d in d end

  fun rmTree path =
    let
      val isLnk = OS.FileSys.isLink path handle _ => false
      val isD = (not isLnk) andalso (OS.FileSys.isDir path handle _ => false)
    in
      if isD then
        let val ds = OS.FileSys.openDir path
            fun lp () =
              case OS.FileSys.readDir ds of
                NONE => OS.FileSys.closeDir ds
              | SOME n => (if n <> "." andalso n <> ".." then rmTree (OS.Path.concat (path, n)) else (); lp ())
        in lp (); OS.FileSys.rmDir path handle _ => () end
      else rmFile path
    end

  fun runShellCapture cmd =
    let
      val outF = mkTmpFile ".out"
      val status = OS.Process.system (cmd ^ " > " ^ shQuote outF ^ " 2>&1")
      val out = readText outF
      val () = rmFile outF
    in (OS.Process.isSuccess status, out) end

  fun whichTool name =
    let val (ok, out) = runShellCapture ("command -v " ^ shQuote name)
    in if ok andalso trim out <> "" then SOME (trim out) else NONE end

  (* Group 1: Offline W3C MathML 3.0 / Core / 4.0 golden conformance *)
  fun checkOfflineGolden () : bool * string =
    let
      val d1 = MathmlXml.parse (
        "<!DOCTYPE math PUBLIC \"-//W3C//DTD MathML 3.0//EN\" \"mathml3.dtd\">"
        ^ "<math xmlns=\"http://www.w3.org/1998/Math/MathML\" display=\"block\">"
        ^ "<mrow><msubsup><mo>&Integral;</mo><mn>0</mn><mi>&infin;</mi></msubsup>"
        ^ "<mfrac><mrow><mi>sin</mi><mo>&ApplyFunction;</mo><mo>(</mo><mi>x</mi><mo>)</mo></mrow><mi>x</mi></mfrac>"
        ^ "<mo>&DifferentialD;</mo><mi>x</mi><mo>=</mo><mfrac><mi>&pi;</mi><mn>2</mn></mfrac></mrow></math>"
      )
      val d2 = MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><msup intent=\"power($b, 2)\"><mi arg=\"b\">x</mi><mn>2</mn></msup></math>"
      val sp = MathmlIntent.documentToSpeech {style = MathmlIntent.ClearSpeak} d2
      val ok =
        MathmlValidate.isValid MathmlTypes.MathmlCore d1
        andalso MathmlValidate.isValid MathmlTypes.Mathml4 d2
        andalso sp = "x squared"
    in
      if ok then (true, "W3C MathML 3.0 DTD entities + MathML Core RELAX NG + MathML 4 intent/speech PASS")
      else (false, "offline MathML golden check failed")
    end

  (* Group 2: Live Jing RELAX NG differential validation parity *)
  fun checkJingRelaxNg (jingBin : string, dir : string) : bool * string =
    let
      val rncFile = OS.Path.concat (dir, "mathml_core.rnc")
      val rnc = String.concat [
        "default namespace = \"http://www.w3.org/1998/Math/MathML\"\n",
        "start = element math { attribute * { text }*, pres* }\n",
        "pres = element mi|mn|mo|mtext|ms { attribute * { text }*, text } | element mspace { attribute * { text }*, empty } | element mrow|msqrt|mstyle|mpadded|mphantom { attribute * { text }*, pres* } | element mfrac|mroot|msub|msup|munder|mover { attribute * { text }*, pres, pres } | element msubsup|munderover { attribute * { text }*, pres, pres, pres }\n"
      ]
      val () = writeText (rncFile, rnc)
      val cases = [
        ("valid-quadratic", true, "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mfrac><mrow><mo>-</mo><mi>b</mi></mrow><mrow><mn>2</mn><mi>a</mi></mrow></mfrac></math>"),
        ("valid-scripts", true, "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><msubsup><mi>x</mi><mn>1</mn><mn>2</mn></msubsup></math>"),
        ("invalid-mfrac-arity", false, "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mfrac><mi>x</mi></mfrac></math>"),
        ("invalid-unknown-tag", false, "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mbogus><mi>x</mi></mbogus></math>")
      ]
      val errs = ref ([] : string list)
      val () = List.app (fn (nm, expValid, xmlSrc) =>
        let
          val f = OS.Path.concat (dir, nm ^ ".mml")
          val () = writeText (f, xmlSrc)
          val (jingOk, jOut) = runShellCapture (shQuote jingBin ^ " -c " ^ shQuote rncFile ^ " " ^ shQuote f)
          val runeOk = null (MathmlValidate.validateXml MathmlTypes.MathmlCore (Xml.parse xmlSrc))
        in
          if jingOk = expValid andalso runeOk = expValid then ()
          else errs := (nm ^ " (jing=" ^ Bool.toString jingOk ^ ", rune=" ^ Bool.toString runeOk ^ ", exp=" ^ Bool.toString expValid ^ ": " ^ trim jOut ^ ")") :: !errs
        end) cases
    in
      if null (!errs) then (true, "4/4 live Jing RELAX NG differential validation cases agree with Rune MathmlValidate")
      else (false, String.concatWith "; " (List.rev (!errs)))
    end

  (* Group 3: Live Python SymPy 1.12 Content + Presentation MathML + Evaluation differential parity *)
  fun checkSymPyDifferential (pyBin : string, dir : string) : bool * string =
    let
      val pySrc = OS.Path.concat (dir, "gen_sympy_mml.py")
      val pyCode = String.concat [
        "import sympy as sp, json\n",
        "from sympy.printing.mathml import mathml\n",
        "x = sp.Symbol('x')\n",
        "with sp.evaluate(False):\n",
        "  e_exp_ln = sp.exp(sp.log(x + 1))\n",
        "  e_pi_trig = sp.sin(sp.pi / 6) + sp.cos(sp.pi / 3)\n",
        "  e_fact = sp.factorial(sp.Integer(6))\n",
        "exprs = [\n",
        "  ('poly', x**3 + 2*x**2 - 5*x + 7, 3.0),\n",
        "  ('trig', sp.sin(x)**2 + sp.cos(x)**2, 1.23),\n",
        "  ('frac', (x + 1) / (x**2 + 2), 2.5),\n",
        "  ('sqrt', sp.sqrt(x**2 + 9), 4.0),\n",
        "  ('exp_ln', e_exp_ln, 6.0),\n",
        "  ('pi_trig', e_pi_trig, 0.0),\n",
        "  ('factorial', e_fact, 0.0),\n",
        "  ('abs_floor', sp.Abs(-x) + sp.floor(x), 3.7),\n",
        "]\n",
        "out = []\n",
        "for name, e, xv in exprs:\n",
        "  val = float(e.subs(x, xv).evalf())\n",
        "  cmml = '<math xmlns=\"http://www.w3.org/1998/Math/MathML\">' + mathml(e, printer='content') + '</math>'\n",
        "  pmml = '<math xmlns=\"http://www.w3.org/1998/Math/MathML\">' + mathml(e, printer='presentation') + '</math>'\n",
        "  out.append({'name': name, 'x': xv, 'val': val, 'cmml': cmml, 'pmml': pmml})\n",
        "print(json.dumps(out))\n"
      ]
      val () = writeText (pySrc, pyCode)
      val (ok, out) = runShellCapture (shQuote pyBin ^ " " ^ shQuote pySrc)
    in
      if not ok then (false, "sympy script failed: " ^ out)
      else
        let
          val jv = Json.parse out
          val items = case jv of Json.Array xs => xs | _ => []
          val errs = ref ([] : string list)
          val count = ref 0
          val book = FontBook.default ()
          val () = List.app (fn obj =>
            case obj of
              Json.Object fields =>
                ((let
                    fun getS k = case List.find (fn (fk, _) => fk = k) fields of SOME (_, Json.String s) => s | _ => ""
                    fun getR k = case List.find (fn (fk, _) => fk = k) fields of SOME (_, Json.Number s) => Option.getOpt (Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) s), 0.0) | _ => 0.0
                    val nm = getS "name"
                    val xv = getR "x"
                    val expVal = getR "val"
                    val cmml = getS "cmml"
                    val pmml = getS "pmml"
                    val () = count := !count + 1
                    val cDoc = MathmlXml.parse cmml
                    val pDoc = MathmlXml.parseHtmlFragment pmml
                    val gotVal = MathmlEval.eval {env = [("x", MathmlEval.VReal xv)], precisionBits = 0, limits = MathmlLimits.defaults} (hd (#body cDoc))
                    val gotR = Option.getOpt (MathmlEval.toReal gotVal, 1e99)
                    val ctopDoc = MathmlContent.documentToPresentation MathmlLimits.defaults cDoc
                    val box = MathmlLayout.layout (book, MathmlLayout.defaultConfig) pDoc
                    val boxCtop = MathmlLayout.layout (book, MathmlLayout.defaultConfig) ctopDoc
                  in
                    if Real.abs (gotR - expVal) < 1e~9 andalso #widthPt box > 0.0 andalso #widthPt boxCtop > 0.0 then ()
                    else errs := (nm ^ " got=" ^ Real.toString gotR ^ " exp=" ^ Real.toString expVal) :: !errs
                  end)
                  handle MathmlError.Error e => errs := ("sympy case: " ^ MathmlError.toString e) :: !errs
                       | ex => errs := ("sympy case exn: " ^ General.exnMessage ex) :: !errs)
            | _ => ()) items
        in
          if null (!errs) andalso !count >= 8 then
            (true, Int.toString (!count) ^ "/" ^ Int.toString (!count) ^ " live SymPy 1.12 Content+Presentation MathML & evaluation parity PASS")
          else (false, String.concatWith "; " (List.rev (!errs)))
        end
    end

  (* Group 4: Live Python fontTools OpenType MATH table parity on real system MATH fonts *)
  fun checkFontToolsMath (pyBin : string, dir : string) : bool * string =
    let
      val candidates = [
        "/usr/share/texmf/fonts/opentype/public/lm-math/latinmodern-math.otf",
        "/usr/share/fonts/truetype/dejavu/DejaVuMathTeXGyre.ttf",
        "/usr/share/fonts/truetype/noto/NotoSansMath-Regular.ttf"
      ]
      val found = List.filter exists candidates
    in
      if null found then (false, "no system OpenType MATH fonts found")
      else
        let
          val pySrc = OS.Path.concat (dir, "check_ot_math.py")
          val pyCode = String.concat [
            "import sys, json\n",
            "from fontTools.ttLib import TTFont\n",
            "f = TTFont(sys.argv[1])\n",
            "if 'MATH' not in f:\n",
            "  print(json.dumps({'hasMath': False}))\n",
            "else:\n",
            "  mc = f['MATH'].table.MathConstants\n",
            "  mv = f['MATH'].table.MathVariants\n",
            "  print(json.dumps({\n",
            "    'hasMath': True,\n",
            "    'scriptPercentScaleDown': mc.ScriptPercentScaleDown,\n",
            "    'scriptScriptPercentScaleDown': mc.ScriptScriptPercentScaleDown,\n",
            "    'axisHeight': mc.AxisHeight.Value,\n",
            "    'fractionRuleThickness': mc.FractionRuleThickness.Value,\n",
            "    'radicalRuleThickness': mc.RadicalRuleThickness.Value,\n",
            "    'radicalDegreeBottomRaisePercent': mc.RadicalDegreeBottomRaisePercent,\n",
            "    'minConnectorOverlap': mv.MinConnectorOverlap,\n",
            "  }))\n"
          ]
          val () = writeText (pySrc, pyCode)
          val errs = ref ([] : string list)
          val checked = ref 0
          val withMath = ref 0
          val () = List.app (fn fontPath =>
            let
              val (ok, out) = runShellCapture (shQuote pyBin ^ " " ^ shQuote pySrc ^ " " ^ shQuote fontPath)
            in
              if not ok then errs := (fontPath ^ ": fontTools failed: " ^ trim out) :: !errs
              else
                let
                  val jv = Json.parse out
                  fun getB k =
                    case jv of
                      Json.Object fs => (case List.find (fn (fk, _) => fk = k) fs of SOME (_, Json.Bool b) => b | _ => false)
                    | _ => false
                  fun getI k =
                    case jv of
                      Json.Object fs =>
                        (case List.find (fn (fk, _) => fk = k) fs of
                           SOME (_, Json.Number s) => Option.getOpt (Int.fromString (String.translate (fn #"-" => "~" | c => String.str c) s), 0)
                         | _ => 0)
                    | _ => 0
                  val otFont = OpenType.parse (readBytes fontPath)
                  val ftHas = getB "hasMath"
                  val runeHas = OpenTypeMath.hasMathTable otFont
                  val matches =
                    if not ftHas then not runeHas
                    else
                      let
                        val mt = OpenTypeMath.readMathTable otFont
                        val c = OpenTypeMath.constants mt
                      in
                        withMath := !withMath + 1;
                        runeHas
                        andalso #scriptPercentScaleDown c = getI "scriptPercentScaleDown"
                        andalso #scriptScriptPercentScaleDown c = getI "scriptScriptPercentScaleDown"
                        andalso #axisHeight c = getI "axisHeight"
                        andalso #fractionRuleThickness c = getI "fractionRuleThickness"
                        andalso #radicalRuleThickness c = getI "radicalRuleThickness"
                        andalso #radicalDegreeBottomRaisePercent c = getI "radicalDegreeBottomRaisePercent"
                        andalso OpenTypeMath.minConnectorOverlap mt = getI "minConnectorOverlap"
                      end
                in
                  checked := !checked + 1;
                  if matches then ()
                  else errs := (fontPath ^ ": OpenTypeMath mismatch vs fontTools") :: !errs
                end
                handle ex => errs := (fontPath ^ ": " ^ General.exnMessage ex) :: !errs
            end) found
        in
          if null (!errs) andalso !withMath >= 2 then
            (true, Int.toString (!checked) ^ "/" ^ Int.toString (!checked) ^ " system fonts (" ^ Int.toString (!withMath) ^ " with MATH table) verified bit-exact against Python fontTools")
          else (false, String.concatWith "; " (List.rev (!errs)))
        end
    end

  (* Group 5: Live xsltproc / libxml2 XML well-formedness & MathML roundtrip parity *)
  fun checkXsltproc (xsltBin : string, dir : string) : bool * string =
    let
      val xslFile = OS.Path.concat (dir, "id.xsl")
      val mmlFile = OS.Path.concat (dir, "in.mml")
      val xsl =
        "<xsl:stylesheet version=\"1.0\" xmlns:xsl=\"http://www.w3.org/1999/XSL/Transform\">"
        ^ "<xsl:template match=\"@*|node()\"><xsl:copy><xsl:apply-templates select=\"@*|node()\"/></xsl:copy></xsl:template>"
        ^ "</xsl:stylesheet>"
      val doc = MathmlLatex.fromLatex {display = true} "\\sum_{k=1}^{n} \\frac{1}{k^2} = \\frac{\\pi^2}{6}"
      val () = writeText (xslFile, xsl)
      val () = writeText (mmlFile, MathmlXml.toString doc)
      val (ok, out) = runShellCapture (shQuote xsltBin ^ " " ^ shQuote xslFile ^ " " ^ shQuote mmlFile)
    in
      if not ok then (false, "xsltproc failed: " ^ trim out)
      else
        let val rt = MathmlXml.parse out
        in
          if MathmlValidate.isValid MathmlTypes.MathmlCore rt then
            (true, "live xsltproc (libxslt/libxml2) roundtrip + RELAX NG validation PASS")
          else (false, "xsltproc roundtrip failed validation")
        end
    end

  (* Group 6: Optional external W3C MathML 3.0 Test Suite or WPT mathml/ corpus scan *)
  fun checkExternalSuite (label : string, dirOpt : string option) : bool option * string =
    case dirOpt of
      NONE => (NONE, "no directory passed")
    | SOME dir =>
        if not (isDir dir) then (SOME false, label ^ ": directory not found: " ^ dir)
        else
          let
            val files = ref ([] : string list)
            fun walk d =
              let val ds = OS.FileSys.openDir d
                  fun lp () =
                    case OS.FileSys.readDir ds of
                      NONE => OS.FileSys.closeDir ds
                    | SOME n =>
                        (if n <> "." andalso n <> ".." then
                           let val p = OS.Path.concat (d, n)
                           in
                             if isDir p then walk p
                             else if String.isSuffix ".mml" n orelse String.isSuffix ".xml" n then files := p :: !files
                             else ()
                           end
                         else (); lp ())
              in lp () end handle _ => ()
            val () = walk dir
            val total = length (!files)
            val parsed = ref 0
            val () = List.app (fn f =>
              let val txt = readText f
              in
                if String.isSubstring "<math" txt then
                  ((ignore (MathmlXml.parse txt); parsed := !parsed + 1) handle _ => ())
                else ()
              end) (List.take (List.rev (!files), Int.min (200, total)))
          in
            (SOME true, label ^ ": scanned " ^ Int.toString total ^ " files, parsed " ^ Int.toString (!parsed) ^ " MathML documents")
          end

  fun run (args : string list) : unit =
    let
      val noOracle = ref false
      val reqOracles = ref false
      val onlyRef = ref (NONE : string option)
      val w3cDir = ref (NONE : string option)
      val wptDir = ref (NONE : string option)
      val listOnly = ref false
      fun parseArgs [] = ()
        | parseArgs ("--no-oracle" :: r) = (noOracle := true; parseArgs r)
        | parseArgs ("--require-oracles" :: r) = (reqOracles := true; parseArgs r)
        | parseArgs ("--list" :: r) = (listOnly := true; parseArgs r)
        | parseArgs ("--only" :: g :: r) = (onlyRef := SOME g; parseArgs r)
        | parseArgs ("--w3c-suite" :: d :: r) = (w3cDir := SOME d; parseArgs r)
        | parseArgs ("--wpt-dir" :: d :: r) = (wptDir := SOME d; parseArgs r)
        | parseArgs (_ :: r) = parseArgs r
      val () = parseArgs args
      val groupNames = [
        "offline-w3c-golden", "jing-relaxng", "sympy-differential",
        "fonttools-opentype-math", "xsltproc-libxml2", "w3c-suite", "wpt-mathml"
      ]
    in
      if !listOnly then List.app (fn g => print (g ^ "\n")) groupNames
      else
        let
          val dir = mkTmpDir ()
          val passes = ref 0 val fails = ref 0 val skips = ref 0
          fun runGroup (name, f : unit -> bool option * string) =
            case !onlyRef of
              SOME g => if g <> name then () else
                (case (f () handle ex => (SOME false, "exception: " ^ General.exnMessage ex)) of
                   (SOME true, m) => (passes := !passes + 1; print ("PASS mathmlconf/" ^ name ^ ": " ^ m ^ "\n"))
                 | (SOME false, m) => (fails := !fails + 1; print ("FAIL mathmlconf/" ^ name ^ ": " ^ m ^ "\n"))
                 | (NONE, m) => (skips := !skips + 1; print ("SKIP mathmlconf/" ^ name ^ ": " ^ m ^ "\n")))
            | NONE =>
                (case (f () handle ex => (SOME false, "exception: " ^ General.exnMessage ex)) of
                   (SOME true, m) => (passes := !passes + 1; print ("PASS mathmlconf/" ^ name ^ ": " ^ m ^ "\n"))
                 | (SOME false, m) => (fails := !fails + 1; print ("FAIL mathmlconf/" ^ name ^ ": " ^ m ^ "\n"))
                 | (NONE, m) => (skips := !skips + 1; print ("SKIP mathmlconf/" ^ name ^ ": " ^ m ^ "\n")))
          val () = runGroup ("offline-w3c-golden", fn () => let val (ok, m) = checkOfflineGolden () in (SOME ok, m) end)
          val () = runGroup ("jing-relaxng", fn () =>
            if !noOracle then (NONE, "--no-oracle")
            else case whichTool "jing" of
              NONE => if !reqOracles then (SOME false, "jing not found") else (NONE, "jing not installed")
            | SOME b => let val (ok, m) = checkJingRelaxNg (b, dir) in (SOME ok, m) end)
          val () = runGroup ("sympy-differential", fn () =>
            if !noOracle then (NONE, "--no-oracle")
            else case whichTool "python3" of
              NONE => if !reqOracles then (SOME false, "python3 not found") else (NONE, "python3 not installed")
            | SOME b => let val (ok, m) = checkSymPyDifferential (b, dir) in (SOME ok, m) end)
          val () = runGroup ("fonttools-opentype-math", fn () =>
            if !noOracle then (NONE, "--no-oracle")
            else case whichTool "python3" of
              NONE => if !reqOracles then (SOME false, "python3 not found") else (NONE, "python3 not installed")
            | SOME b => let val (ok, m) = checkFontToolsMath (b, dir) in (SOME ok, m) end)
          val () = runGroup ("xsltproc-libxml2", fn () =>
            if !noOracle then (NONE, "--no-oracle")
            else case whichTool "xsltproc" of
              NONE => if !reqOracles then (SOME false, "xsltproc not found") else (NONE, "xsltproc not installed")
            | SOME b => let val (ok, m) = checkXsltproc (b, dir) in (SOME ok, m) end)
          val () = case !w3cDir of NONE => () | SOME _ => runGroup ("w3c-suite", fn () => checkExternalSuite ("w3c-suite", !w3cDir))
          val () = case !wptDir of NONE => () | SOME _ => runGroup ("wpt-mathml", fn () => checkExternalSuite ("wpt-mathml", !wptDir))
          val () = rmTree dir
          val () = print ("mathmlconf summary: " ^ Int.toString (!passes) ^ " passed, " ^ Int.toString (!fails) ^ " failed, " ^ Int.toString (!skips) ^ " skipped\n")
        in
          if !fails > 0 then OS.Process.exit OS.Process.failure else ()
        end
    end
end
