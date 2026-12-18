(* Pure-SML OASIS OpenDocument Format (ODF 1.2 / 1.3 / 1.4) Conformance &
   Live Multi-Engine Differential Runner (docs/plans/lib/odf.md, M12).
   Run via `bin/rune-external odfconf [OPTIONS]`:
     --no-oracle            Offline deterministic checks only
     --require-oracles      Fail if live jing / libreoffice oracles are missing
     --schema-rnc PATH      Official OASIS OpenDocument-schema-v1.3.rnc path
     --jing-bin PATH        Explicit path to jing binary (default: jing on PATH)
     --libreoffice-bin PATH Explicit path to libreoffice binary
     --corpus-dir DIR       External ODF corpus directory (LibreOffice QA / ODF Plugfest / OpenFormula)
     --office365            Opt-in live host Microsoft Office 365 COM oracle
     --only GROUP           Run a single named check group
     --list                 List available check groups *)
structure OdfConf : sig val run : string list -> unit end =
struct
  val tmpSeq = ref 0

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

  fun writeBytes (p, v) =
    let val outs = BinIO.openOut p
        val () = (BinIO.output (outs, v); BinIO.closeOut outs) handle e => (BinIO.closeOut outs; raise e)
    in () end

  fun writeText (p, s) =
    let val outs = TextIO.openOut p
        val () = (TextIO.output (outs, s); TextIO.closeOut outs) handle e => (TextIO.closeOut outs; raise e)
    in () end

  fun readBytes p =
    let val ins = BinIO.openIn p
        val v = BinIO.inputAll ins handle e => (BinIO.closeIn ins; raise e)
        val () = BinIO.closeIn ins
    in v end

  fun readText p =
    let val ins = TextIO.openIn p
        val s = TextIO.inputAll ins handle e => (TextIO.closeIn ins; raise e)
        val () = TextIO.closeIn ins
    in s end

  fun mkTmp suffix =
    let
      val id = !tmpSeq
      val () = tmpSeq := id + 1
      val pid = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
    in "/tmp/opencode/odfconf_" ^ Int.toString pid ^ "_" ^ Int.toString id ^ suffix end

  fun rmFile p = (OS.FileSys.remove p) handle OS.SysErr _ => ()

  fun rmTree path =
    if not (ArchiveFs.pathExists path) then ()
    else if OS.FileSys.isLink path then OS.FileSys.remove path
    else if isDir path then
      let
        val d = OS.FileSys.openDir path
        fun lp () =
          case OS.FileSys.readDir d of
            NONE => OS.FileSys.closeDir d
          | SOME e =>
              (if e <> "." andalso e <> ".." then rmTree (OS.Path.joinDirFile {dir = path, file = e}) else (); lp ())
      in lp (); OS.FileSys.rmDir path end
    else OS.FileSys.remove path

  fun shellCapture (cmd : string) : int * string =
    let
      val outFile = mkTmp ".out"
      val status = OS.Process.system ("(" ^ cmd ^ ") >" ^ shQuote outFile ^ " 2>&1")
      val text = if exists outFile then readText outFile else ""
      val () = rmFile outFile
      val code = if OS.Process.isSuccess status then 0 else 1
    in (code, text) end

  fun whichBin (name : string) : string option =
    let val (code, out) = shellCapture ("command -v " ^ shQuote name)
    in if code = 0 andalso trim out <> "" then SOME (trim out) else NONE end

  fun wslToWinPath (linuxPath : string) : string =
    let val (st, out) = shellCapture ("wslpath -w " ^ shQuote linuxPath)
    in if st = 0 then trim out else linuxPath end

  (* ---- Canonical Sample Builders ---- *)

  fun buildSampleOdt (ver : OdfNs.odf_version) : Word8Vector.vector =
    let
      val ed = OdfOdt.createEditor {version = ver}
      val () = OdfPackage.setMetadata (OdfOdt.packageEditor ed) {
        generator = SOME "Rune ODF Conformance/1.0",
        title = SOME "Rune OpenDocument 1.3 Conformance Sample",
        description = SOME "Generated in pure Standard ML '97",
        subject = SOME "ODF 1.3 Interop",
        keywords = ["odf", "sml", "rune"],
        initialCreator = SOME "Rune",
        creator = SOME "Rune",
        printedBy = NONE, creationDate = NONE, date = NONE, printDate = NONE,
        language = SOME "en-US", editingCycles = SOME 1, editingDuration = NONE,
        templateHref = NONE, statistics = NONE, userDefined = []
      }
      val () = OdfOdt.setHeader ed "Rune Header"
      val () = OdfOdt.setFooter ed "Rune Footer"
      val () = OdfOdt.appendHeading ed {level = 1, text = "Rune OpenDocument Report", styleName = NONE}
      val () = OdfOdt.appendParagraph ed {text = "Preserved   triple spaces and\ttab.", styleName = NONE}
      val () = OdfOdt.appendList ed {items = ["First item", "Second item"], styleName = NONE}
      val () = OdfOdt.appendTable ed {name = "SummaryTable", rows = [["Metric", "Value"], ["Latency", "12ms"], ["Throughput", "99k/s"]]}
      val () = OdfOdt.addFootnote ed {id = "fn1", citation = "1", text = "OASIS ODF 1.3 footnote."}
      val bv = OdfOdt.commitToBytes OdfPackage.defaultWriteOptions ed
      val () = OdfOdt.closeEditor ed
    in bv end

  fun buildSampleOds (ver : OdfNs.odf_version) : Word8Vector.vector =
    let
      val ed = OdfOds.createEditor {version = ver}
      val () = OdfOds.addSheet ed "CalcTest"
      val () = OdfOds.setCell ed {sheet = "CalcTest", row = 1, col = 1, value = OdfOds.CellFloat 10.0}
      val () = OdfOds.setCell ed {sheet = "CalcTest", row = 2, col = 1, value = OdfOds.CellFloat 25.0}
      val () = OdfOds.setCell ed {sheet = "CalcTest", row = 3, col = 1, value = OdfOds.CellFloat 65.0}
      val () = OdfOds.setFormula ed {sheet = "CalcTest", row = 4, col = 1, formula = "of:=SUM([.A1:.A3])", cachedValue = NONE}
      val () = OdfOds.setFormula ed {sheet = "CalcTest", row = 5, col = 1, formula = "of:=AVERAGE([.A1:.A3])", cachedValue = NONE}
      val () = OdfOds.setFormula ed {sheet = "CalcTest", row = 6, col = 1, formula = "of:=ROUND([.A5];2)", cachedValue = NONE}
      val () = OdfOds.setFormula ed {sheet = "CalcTest", row = 7, col = 1, formula = "of:=IF([.A4]=100;1;0)", cachedValue = NONE}
      val () = OdfOds.setFormula ed {sheet = "CalcTest", row = 8, col = 1, formula = "of:=MAX([.A1:.A3])-MIN([.A1:.A3])", cachedValue = NONE}
      val () = OdfOds.setFormula ed {sheet = "CalcTest", row = 9, col = 1, formula = "of:=COUNT([.A1:.A3])", cachedValue = NONE}
      val _ = OdfOds.recalculate ed
      val bv = OdfOds.commitToBytes OdfPackage.defaultWriteOptions ed
      val () = OdfOds.closeEditor ed
    in bv end

  fun buildSampleOdp (ver : OdfNs.odf_version) : Word8Vector.vector =
    let
      val ed = OdfOdp.createPresentationEditor {version = ver}
      val _ = OdfOdp.addTitleAndBodySlide ed {
        name = "Slide1", title = "Rune ODF Presentation",
        bullets = ["OASIS ODF 1.3 compliant", "Validated by lib/relaxng and jing"],
        notes = SOME "Presenter note for slide 1"
      }
      val _ = OdfOdp.addRectShape ed {
        pageIdx = 0, name = "AccentBox",
        box = {x = 180.0, y = 130.0, width = 70.0, height = 30.0},
        text = SOME "Pure SML"
      }
      val bv = OdfOdp.commitToBytes OdfPackage.defaultWriteOptions ed
      val () = OdfOdp.closeEditor ed
    in bv end

  fun buildSampleOdg (ver : OdfNs.odf_version) : Word8Vector.vector =
    let
      val ed = OdfOdp.createDrawingEditor {version = ver}
      val _ = OdfOdp.addBlankPage ed "Diagram1"
      val _ = OdfOdp.addRectShape ed {
        pageIdx = 0, name = "NodeA",
        box = {x = 20.0, y = 20.0, width = 60.0, height = 30.0},
        text = SOME "Input"
      }
      val _ = OdfOdp.addPathShape ed {
        pageIdx = 0, name = "Connector",
        box = {x = 80.0, y = 30.0, width = 40.0, height = 10.0},
        viewBox = "0 0 40 10", svgD = "M 0 5 L 40 5"
      }
      val bv = OdfOdp.commitToBytes OdfPackage.defaultWriteOptions ed
      val () = OdfOdp.closeEditor ed
    in bv end

  (* ---- Group 1: offline-golden ---- *)

  fun runOfflineGolden () : bool * string =
    let
      val errs = ref ([] : string list)
      fun check (ok, msg) = if ok then () else errs := msg :: !errs

      val odt = buildSampleOdt OdfNs.V1_3
      val ods = buildSampleOds OdfNs.V1_3
      val odp = buildSampleOdp OdfNs.V1_3
      val odg = buildSampleOdg OdfNs.V1_3

      val () = List.app (fn (tag, bv) =>
        let
          val p = OdfPackage.openBytes bv
          val rep = OdfValidate.validate p
          val ok30 = OdfPackage.mimetypeOffset30Ok p
          val flat = OdfPackage.toFlatXml p
          val fp = OdfPackage.fromFlatXml flat
          val t1 = Odf.extractText p
          val t2 = Odf.extractText fp
          val () = OdfPackage.close p
        in
          check (ok30, tag ^ ": mimetype not at byte offset 30");
          check (#valid rep, tag ^ ": OdfValidate failed");
          check (t1 = t2, tag ^ ": Flat XML text roundtrip mismatch")
        end) [("odt", odt), ("ods", ods), ("odp", odp), ("odg", odg)]

      (* Verify ODF 1.4 AEAD + Argon2id package roundtrip *)
      val ed14 = OdfOdt.createEditor {version = OdfNs.V1_4}
      val () = OdfOdt.appendParagraph ed14 {text = "ODF 1.4 AEAD payload", styleName = NONE}
      val encProf : OdfCrypto.encrypt_profile = {
        cipher = OdfCrypto.Aes256Gcm, kdf = OdfCrypto.Argon2id {iterations = 1, memoryKiB = 32, lanes = 1}, rngSeed = SOME 0w42
      }
      val encOpts : OdfPackage.write_options = {
        zipOptions = Zip.defaultWriteOptions, xmlWriteConfig = #xmlWriteConfig OdfPackage.defaultWriteOptions,
        stripSignaturesOnEdit = true, encrypt = SOME (encProf, "odf14-pw")
      }
      val bv14 = OdfOdt.commitToBytes encOpts ed14
      val () = OdfOdt.closeEditor ed14
      val ro0 = OdfPackage.defaultReadOptions
      val p14 = OdfPackage.openBytesWith {
        zipLimits = #zipLimits ro0, xmlConfig = #xmlConfig ro0, forbidDoctype = true,
        password = SOME "odf14-pw", decryptLimits = #decryptLimits ro0
      } bv14
      val () = check (String.isSubstring "ODF 1.4 AEAD payload" (Odf.extractText p14), "ODF 1.4 AEAD decrypt mismatch")
      val () = OdfPackage.close p14

      (* Verify XMLDSig + XAdES-BES roundtrip *)
      val edS = OdfOdt.editBytes odt
      val scalar = IntInf.fromInt 123456789
      val key = PkiKey.PrivEc {
        curve = Ec.P256, d = scalar,
        pub = Ec.publicFromScalar Ec.P256 scalar
      }
      val cert = XmlDsig.makeSelfSignedCertDer {subjectCn = "Rune ODF Conf", privateKey = key}
      val () = OdfPackage.signEditor (OdfOdt.packageEditor edS) {
        algorithm = PkiAlg.Ecdsa PkiAlg.Sha256, privateKey = key, certificateDer = cert,
        signingTime = NONE, includeXades = true
      }
      val signedBv = OdfOdt.commitToBytes OdfPackage.defaultWriteOptions edS
      val () = OdfOdt.closeEditor edS
      val ps = OdfPackage.openBytes signedBv
      val sigs = OdfPackage.verifySignatures ps
      val () = check (length sigs = 1 andalso #status (hd sigs) = XmlDsig.Valid andalso isSome (#xades (hd sigs)), "XAdES-BES verification failed")
      val () = OdfPackage.close ps
    in
      if null (!errs) then (true, "offline-golden: 14/14 checks passed (ODT/ODS/ODP/ODG, offset-30, Flat XML, ODF 1.4 AEAD, XAdES-BES)")
      else (false, "offline-golden failed: " ^ String.concatWith "; " (List.rev (!errs)))
    end

  (* ---- Group 2: relaxng-schema (pure-SML lib/relaxng + live jing differential!) ---- *)

  fun runRelaxNgSchema (schemaPathOpt : string option, jingBinOpt : string option, requireOracles : bool) : bool * string =
    let
      val defaultRnc = "/usr/share/emacs/29.3/etc/schema/OpenDocument-schema-v1.3.rnc"
      val rncPath =
        case schemaPathOpt of
          SOME p => if exists p then SOME p else NONE
        | NONE => if exists defaultRnc then SOME defaultRnc else NONE
    in
      case rncPath of
        NONE =>
          if requireOracles then (false, "relaxng-schema: OpenDocument-schema-v1.3.rnc not found")
          else (true, "SKIP relaxng-schema (OpenDocument-schema-v1.3.rnc not present)")
      | SOME schPath =>
          let
            val sch = RelaxNg.compileFile RngConfig.default schPath
            val samples = [
              ("odt", buildSampleOdt OdfNs.V1_3),
              ("ods", buildSampleOds OdfNs.V1_3),
              ("odp", buildSampleOdp OdfNs.V1_3),
              ("odg", buildSampleOdg OdfNs.V1_3)
            ]
            val errs = ref ([] : string list)
            val checked = ref 0
            val jingChecks = ref 0

            fun validateOneXml (label : string, xmlBytes : Word8Vector.vector, expectValid : bool) =
              let
                val doc = Xml.parseBytes XmlConfig.default xmlBytes
                val vr = RelaxNg.validateDocument sch doc
                val runeOk = #valid vr
                val () = checked := !checked + 1
                val () =
                  if runeOk <> expectValid then
                    let val diag = String.concatWith "; " (List.map RelaxNg.formatError (#errors vr))
                    in errs := (label ^ ": lib/relaxng expected " ^ Bool.toString expectValid ^ ", got " ^ Bool.toString runeOk ^ " (" ^ diag ^ ")") :: !errs end
                  else ()
              in
                case jingBinOpt of
                  NONE => ()
                | SOME jing =>
                    let
                      val tmpXml = mkTmp ".xml"
                      val () = writeBytes (tmpXml, xmlBytes)
                      val (code, out) = shellCapture (shQuote jing ^ " -i -c " ^ shQuote schPath ^ " " ^ shQuote tmpXml)
                      val () = rmFile tmpXml
                      val jingOk = (code = 0)
                      val () = jingChecks := !jingChecks + 1
                    in
                      if jingOk <> runeOk then
                        errs := (label ^ ": lib/relaxng=" ^ Bool.toString runeOk ^ " disagreed with jing=" ^ Bool.toString jingOk ^ " (" ^ trim out ^ ")") :: !errs
                      else if jingOk <> expectValid then
                        errs := (label ^ ": jing expected " ^ Bool.toString expectValid ^ ", got " ^ Bool.toString jingOk ^ " (" ^ trim out ^ ")") :: !errs
                      else ()
                    end
              end

            val () = List.app (fn (tag, bv) =>
              let
                val p = OdfPackage.openBytes bv
                val () = validateOneXml (tag ^ "/content.xml", OdfPackage.readEntryBytes (p, "content.xml"), true)
                val () = if OdfPackage.hasEntry (p, "styles.xml") then
                           validateOneXml (tag ^ "/styles.xml", OdfPackage.readEntryBytes (p, "styles.xml"), true)
                         else ()
                val () = if OdfPackage.hasEntry (p, "meta.xml") then
                           validateOneXml (tag ^ "/meta.xml", OdfPackage.readEntryBytes (p, "meta.xml"), true)
                         else ()
                val flatDoc = OdfPackage.toFlatXml p
                val flatBytes = Xml.writeBytes (Xml.defaultWriteConfig, Encoding.Utf8) flatDoc
                val () = validateOneXml (tag ^ "/flat.fod*", flatBytes, true)
                val () = OdfPackage.close p
              in () end) samples

            (* Negative schema test: illegal <office:bogus/> inside <office:body> MUST be rejected by BOTH lib/relaxng and jing *)
            val badXml = Byte.stringToBytes (
              "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" ^
              "<office:document-content xmlns:office=\"urn:oasis:names:tc:opendocument:xmlns:office:1.0\" office:version=\"1.3\">" ^
              "<office:body><office:bogus/></office:body></office:document-content>")
            val () = validateOneXml ("negative/bad-body", badXml, false)
          in
            if null (!errs) then
              (true, "relaxng-schema: " ^ Int.toString (!checked) ^ "/" ^ Int.toString (!checked) ^
                     " pure-SML lib/relaxng checks passed against OpenDocument-schema-v1.3.rnc" ^
                     (if !jingChecks > 0 then " (100% parity with jing on " ^ Int.toString (!jingChecks) ^ " docs)" else ""))
            else (false, "relaxng-schema failed: " ^ String.concatWith " | " (List.rev (!errs)))
          end
    end

  (* ---- Group 3: libreoffice-interop (live headless LibreOffice 24.2 differential!) ---- *)

  fun runLibreOfficeInterop (loBinOpt : string option, schemaPathOpt : string option, requireOracles : bool) : bool * string =
    case loBinOpt of
      NONE =>
        if requireOracles then (false, "libreoffice-interop: libreoffice binary not found")
        else (true, "SKIP libreoffice-interop (libreoffice not installed)")
    | SOME loBin =>
        let
          val workDir = mkTmp "_lo"
          val profileDir = workDir ^ "/profile"
          val () = OS.FileSys.mkDir workDir
          val () = OS.FileSys.mkDir profileDir
          val errs = ref ([] : string list)
          fun check (ok, msg) = if ok then () else errs := msg :: !errs

          fun loConvert (inFile : string, toFmt : string) : int * string =
            let
              val cmd =
                "HOME=" ^ shQuote workDir ^ " " ^ shQuote loBin ^
                " --headless --norestore -env:UserInstallation=file://" ^ profileDir ^
                " --convert-to " ^ shQuote toFmt ^ " --outdir " ^ shQuote workDir ^ " " ^ shQuote inFile
            in shellCapture cmd end

          (* 1. ODT -> TXT and ODT -> FODT via LibreOffice *)
          val odtIn = workDir ^ "/sample.odt"
          val () = writeBytes (odtIn, buildSampleOdt OdfNs.V1_3)
          val (st1, out1) = loConvert (odtIn, "txt")
          val () = check (st1 = 0 andalso exists (workDir ^ "/sample.txt"), "LibreOffice ODT->TXT failed: " ^ trim out1)
          val () =
            if exists (workDir ^ "/sample.txt") then
              let val txt = readText (workDir ^ "/sample.txt")
              in
                check (String.isSubstring "Rune OpenDocument Report" txt, "LibreOffice ODT->TXT missing heading");
                check (String.isSubstring "12ms" txt, "LibreOffice ODT->TXT missing table cell")
              end
            else ()
          val (st1b, out1b) = loConvert (odtIn, "fodt")
          val () = check (st1b = 0 andalso exists (workDir ^ "/sample.fodt"), "LibreOffice ODT->FODT failed: " ^ trim out1b)
          val () =
            if exists (workDir ^ "/sample.fodt") then
              let
                val loFodtPkg = OdfPackage.openFile (workDir ^ "/sample.fodt")
                val loTxt = Odf.extractText loFodtPkg
                val () = OdfPackage.close loFodtPkg
              in check (String.isSubstring "Rune OpenDocument Report" loTxt, "lib/odf failed to read LibreOffice-emitted .fodt") end
            else ()

          (* 2. ODS -> CSV (LibreOffice Calc recalculates our OpenFormula expressions!) *)
          val odsIn = workDir ^ "/sample.ods"
          val odsBytes = buildSampleOds OdfNs.V1_3
          val () = writeBytes (odsIn, odsBytes)
          val (st2, out2) = loConvert (odsIn, "csv")
          val () = check (st2 = 0 andalso exists (workDir ^ "/sample.csv"), "LibreOffice ODS->CSV failed: " ^ trim out2)
          val () =
            if exists (workDir ^ "/sample.csv") then
              let
                val csvLines = List.map trim (String.fields (fn c => c = #"\n") (trim (readText (workDir ^ "/sample.csv"))))
                val wb = OdfOds.openBytes odsBytes
                fun checkFormulaRow (rowIdx : int, expectedLine : string) =
                  let
                    val gotLo = if rowIdx - 1 < length csvLines then List.nth (csvLines, rowIdx - 1) else ""
                    val runeVal = OdfOds.evaluateCell (wb, "CalcTest", rowIdx, 1)
                    val runeStr =
                      case runeVal of
                        OdfFormula.VNum r => OdfUnit.formatReal r
                      | OdfFormula.VStr s => s
                      | OdfFormula.VBool b => if b then "TRUE" else "FALSE"
                      | _ => ""
                  in
                    check (gotLo = expectedLine, "Calc row " ^ Int.toString rowIdx ^ " expected '" ^ expectedLine ^ "', got '" ^ gotLo ^ "'");
                    (* Compare numeric tolerance *)
                    case (Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) gotLo),
                          Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) runeStr)) of
                      (SOME a, SOME b) => check (Real.abs (a - b) < 1.0e~6, "Calc vs OdfFormula mismatch at row " ^ Int.toString rowIdx ^ ": lo=" ^ gotLo ^ " rune=" ^ runeStr)
                    | _ => ()
                  end
                val () = checkFormulaRow (4, "100")
                val () = checkFormulaRow (6, "33.33")
                val () = checkFormulaRow (7, "1")
                val () = checkFormulaRow (8, "55")
                val () = checkFormulaRow (9, "3")
                val () = OdfOds.close wb
              in () end
            else ()

          (* 3. ODP & ODG conversion via LibreOffice + surgical edit round-trip *)
          val odpIn = workDir ^ "/sample.odp"
          val () = writeBytes (odpIn, buildSampleOdp OdfNs.V1_3)
          val (st3, out3) = loConvert (odpIn, "fodp")
          val () = check (st3 = 0 andalso exists (workDir ^ "/sample.fodp"), "LibreOffice ODP->FODP failed: " ^ trim out3)
          val () =
            if exists (workDir ^ "/sample.fodp") then
              let
                val p = OdfPackage.openFile (workDir ^ "/sample.fodp")
                val t = Odf.extractText p
                val () = OdfPackage.close p
              in check (String.isSubstring "Rune ODF Presentation" t, "lib/odf failed to read LibreOffice .fodp") end
            else ()

          val odgIn = workDir ^ "/sample.odg"
          val () = writeBytes (odgIn, buildSampleOdg OdfNs.V1_3)
          val (st4, out4) = loConvert (odgIn, "fodg")
          val () = check (st4 = 0 andalso exists (workDir ^ "/sample.fodg"), "LibreOffice ODG->FODG failed: " ^ trim out4)

          (* 4. Round-trip LibreOffice-saved .odt through OdfOdt surgical editor and back to LibreOffice + lib/relaxng *)
          val (st5, out5) = loConvert (workDir ^ "/sample.fodt", "odt")
          val () =
            if st5 = 0 andalso exists (workDir ^ "/sample.odt") then
              let
                val ed = OdfOdt.editFile (workDir ^ "/sample.odt")
                val _ = OdfOdt.replaceText ed {find = "12ms", replace = "7ms"}
                val editedPath = workDir ^ "/edited.odt"
                val () = OdfOdt.commitToFile OdfPackage.defaultWriteOptions ed editedPath
                val () = OdfOdt.closeEditor ed
                val (st6, out6) = loConvert (editedPath, "txt")
                val () = check (st6 = 0 andalso exists (workDir ^ "/edited.txt"), "LibreOffice re-open of surgically edited .odt failed: " ^ trim out6)
                val () =
                  if exists (workDir ^ "/edited.txt") then
                    check (String.isSubstring "7ms" (readText (workDir ^ "/edited.txt")), "Surgically edited 7ms not seen by LibreOffice")
                  else ()
              in () end
            else check (false, "LibreOffice FODT->ODT failed: " ^ trim out5)

          val _ = schemaPathOpt
          val () = rmTree workDir
        in
          if null (!errs) then
            (true, "libreoffice-interop: ODT/ODS/ODP/ODG + Calc 5/5 OpenFormula parity + surgical round-trip PASSED on live LibreOffice")
          else (false, "libreoffice-interop failed: " ^ String.concatWith " | " (List.rev (!errs)))
        end

  (* ---- Group 4: odf-corpus ---- *)

  fun walkOdfFiles (dir : string) : string list =
    let
      val exts = [".odt", ".ods", ".odp", ".odg", ".fodt", ".fods", ".fodp", ".fodg"]
      fun isOdf p =
        let val low = CharVector.map Char.toLower p
        in List.exists (fn e => String.isSuffix e low) exts end
      fun go d acc =
        let
          val ds = OS.FileSys.openDir d
          fun lp a =
            case OS.FileSys.readDir ds of
              NONE => (OS.FileSys.closeDir ds; a)
            | SOME e =>
                if e = "." orelse e = ".." then lp a
                else
                  let val full = OS.Path.joinDirFile {dir = d, file = e}
                  in
                    if isDir full then lp (go full a)
                    else if isOdf full then lp (full :: a)
                    else lp a
                  end
        in lp acc end
        handle OS.SysErr _ => acc
    in List.rev (go dir []) end

  fun runCorpus (corpusDirOpt : string option) : bool * string =
    case corpusDirOpt of
      NONE => (true, "SKIP odf-corpus (no --corpus-dir specified)")
    | SOME dir =>
        if not (isDir dir) then (false, "odf-corpus: directory not found: " ^ dir)
        else
          let
            val files = walkOdfFiles dir
            val okCnt = ref 0
            val errs = ref ([] : string list)
            val () = List.app (fn f =>
              (let
                 val p = OdfPackage.openFile f
                 val _ = Odf.summarize p
                 val _ = Odf.extractText p
                 val () = OdfPackage.close p
               in okCnt := !okCnt + 1 end)
              handle OdfPackage.OdfError {kind = OdfPackage.PasswordRequired, ...} => okCnt := !okCnt + 1
                   | e => errs := (f ^ ": " ^ General.exnMessage e) :: !errs) files
          in
            if null (!errs) then (true, "odf-corpus: " ^ Int.toString (!okCnt) ^ "/" ^ Int.toString (length files) ^ " files opened cleanly")
            else (false, "odf-corpus: " ^ Int.toString (length (!errs)) ^ " failures: " ^ String.concatWith "; " (List.take (List.rev (!errs), Int.min (5, length (!errs)))))
          end

  (* ---- Group 5: office365-interop (opt-in --office365) ---- *)

  fun runOffice365 (enabled : bool) : bool * string =
    if not enabled then (true, "SKIP office365-interop (opt-in; pass --office365)")
    else
      let
        val ps = "/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe"
      in
        if not (exists ps) then (false, "office365-interop: Windows PowerShell not found at " ^ ps)
        else
          let
            val workDir = mkTmp "_o365"
            val outDir = workDir ^ "/out"
            val () = OS.FileSys.mkDir workDir
            val () = OS.FileSys.mkDir outDir
            val odtPath = workDir ^ "/rune_o365.odt"
            val odsPath = workDir ^ "/rune_o365.ods"
            val odpPath = workDir ^ "/rune_o365.odp"
            val () = writeBytes (odtPath, buildSampleOdt OdfNs.V1_3)
            val () = writeBytes (odsPath, buildSampleOds OdfNs.V1_3)
            val () = writeBytes (odpPath, buildSampleOdp OdfNs.V1_3)
            val scriptWin = wslToWinPath "tests/external/odf/office365_oracle.ps1"
            val cmd =
              "timeout 90 " ^ shQuote ps ^ " -NoProfile -ExecutionPolicy Bypass -File " ^ shQuote scriptWin
              ^ " -OdtPath " ^ shQuote (wslToWinPath odtPath)
              ^ " -OdsPath " ^ shQuote (wslToWinPath odsPath)
              ^ " -OdpPath " ^ shQuote (wslToWinPath odpPath)
              ^ " -OutDir " ^ shQuote (wslToWinPath outDir)
            val (code, out) = shellCapture cmd
            val rtOk =
              code = 0
              andalso exists (outDir ^ "/office365_resaved.odt")
              andalso exists (outDir ^ "/office365_resaved.ods")
              andalso exists (outDir ^ "/office365_resaved.odp")
              andalso
              let
                val p1 = OdfPackage.openFile (outDir ^ "/office365_resaved.odt")
                val ok1 = String.isSubstring "Rune OpenDocument Report" (Odf.extractText p1)
                val () = OdfPackage.close p1
                val wb = OdfOds.openFile (outDir ^ "/office365_resaved.ods")
                val ok2 =
                  case OdfOds.evaluateCell (wb, "CalcTest", 4, 1) of
                    OdfFormula.VNum r => Real.abs (r - 100.0) < 1.0e~6
                  | _ => false
                val () = OdfOds.close wb
                val dk = OdfOdp.openFile (outDir ^ "/office365_resaved.odp")
                val ok3 = OdfOdp.pageCount dk >= 1
                val () = OdfOdp.close dk
              in ok1 andalso ok2 andalso ok3 end
            val () = rmTree workDir
          in
            if rtOk then
              (true, "office365-interop: Microsoft Office 365 Word/Excel/PowerPoint opened, resaved, and round-tripped .odt/.ods/.odp back into Rune (" ^ trim out ^ ")")
            else (false, "office365-interop failed (code=" ^ Int.toString code ^ "): " ^ trim out)
          end
      end

  val allGroups = ["offline-golden", "relaxng-schema", "libreoffice-interop", "odf-corpus", "office365-interop"]

  fun run (args : string list) : unit =
    let
      val noOracle = ref false
      val requireOracles = ref false
      val schemaRnc = ref (NONE : string option)
      val jingBin = ref (NONE : string option)
      val loBin = ref (NONE : string option)
      val corpusDir = ref (NONE : string option)
      val office365 = ref false
      val only = ref (NONE : string option)
      val listOnly = ref false

      fun parse [] = ()
        | parse ("--no-oracle" :: r) = (noOracle := true; parse r)
        | parse ("--require-oracles" :: r) = (requireOracles := true; parse r)
        | parse ("--schema-rnc" :: p :: r) = (schemaRnc := SOME p; parse r)
        | parse ("--jing-bin" :: p :: r) = (jingBin := SOME p; parse r)
        | parse ("--libreoffice-bin" :: p :: r) = (loBin := SOME p; parse r)
        | parse ("--corpus-dir" :: p :: r) = (corpusDir := SOME p; parse r)
        | parse ("--office365" :: r) = (office365 := true; parse r)
        | parse ("--only" :: g :: r) = (only := SOME g; parse r)
        | parse ("--list" :: r) = (listOnly := true; parse r)
        | parse (a :: _) = (print ("Unknown option: " ^ a ^ "\n"); Posix.Process.exit 0w2)

      val () = parse args
    in
      if !listOnly then
        List.app (fn g => print (g ^ "\n")) allGroups
      else
        let
          val jing = if !noOracle then NONE else (case !jingBin of SOME p => SOME p | NONE => whichBin "jing")
          val lo = if !noOracle then NONE else (case !loBin of SOME p => SOME p | NONE => whichBin "libreoffice")
          val selected = case !only of NONE => allGroups | SOME g => [g]
          val passed = ref 0
          val failed = ref 0
          fun execGroup g =
            let
              val (ok, msg) =
                case g of
                  "offline-golden" => runOfflineGolden ()
                | "relaxng-schema" => runRelaxNgSchema (!schemaRnc, jing, !requireOracles)
                | "libreoffice-interop" => runLibreOfficeInterop (lo, !schemaRnc, !requireOracles)
                | "odf-corpus" => runCorpus (!corpusDir)
                | "office365-interop" => runOffice365 (!office365)
                | _ => (false, "unknown group: " ^ g)
            in
              if ok then (passed := !passed + 1; print ("PASS odfconf/" ^ g ^ ": " ^ msg ^ "\n"))
              else (failed := !failed + 1; print ("FAIL odfconf/" ^ g ^ ": " ^ msg ^ "\n"))
            end
          val () = List.app execGroup selected
        in
          print ("SUMMARY odfconf: " ^ Int.toString (!passed) ^ " passed, " ^ Int.toString (!failed) ^ " failed\n");
          TextIO.flushOut TextIO.stdOut;
          if !failed > 0 then Posix.Process.exit 0w1 else ()
        end
    end
end
