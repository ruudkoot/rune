(* Pure-SML IDNA Conformance & Multi-Engine Differential Runner
   (docs/plans/lib/idna.md, M9).
   Run via `bin/rune-external idnaconf [OPTIONS]`:
     --wpt FILE     WPT url/resources/toascii.json path (default /tmp/opencode/wpt-url/toascii.json)
     --no-oracle    Offline deterministic conformance checks only (skip ICU/libidn2/Python/Node)
     --only GROUP   Run a single named check group
     --list         List available check groups
   Check groups:
     1. unicode18-idna-test-v2   All ~6,394 rows of Unicode 18.0.0 tests/lib/idna/IdnaTestV2.txt
     2. wpt-toascii              WPT url/resources/toascii.json WHATWG URL section 3.3 suite
     3. rfc-and-uri-offline      RFC 3492 + RFC 5890-5894 + IdnaSecurity + Uri.iriToAsciiUri
     4. oracle-icu74             Live libicuuc.so.74 uidna_openUTS46_74 differential check
     5. oracle-libidn2           Live libidn2.so.0 IDNA2008 + TR46 differential check
     6. oracle-python-idna       Live Python 3 idna 3.6 differential check
     7. oracle-node-whatwg       Live Node.js url.domainToASCII / domainToUnicode check *)
structure IdnaConf : sig val run : string list -> unit end =
struct
  val tmpSeq = ref 0

  fun trim s =
    let
      val n = String.size s
      fun isSp c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      fun lo i = if i < n andalso isSp (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isSp (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in if a >= b then "" else String.substring (s, a, b - a) end

  fun shQuote s =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"

  fun exists path =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

  fun readText path =
    let
      val ins = BinIO.openIn path
      val v = BinIO.inputAll ins handle e => (BinIO.closeIn ins; raise e)
      val () = BinIO.closeIn ins
    in Byte.bytesToString v end

  fun writeText (path, content) =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, content); TextIO.closeOut outs)
               handle e => (TextIO.closeOut outs; raise e)
    in () end

  fun mkTmpFile suffix =
    let
      val id = !tmpSeq
      val () = tmpSeq := id + 1
      val pid = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
    in
      "/tmp/opencode/idnaconf_" ^ Int.toString pid ^ "_" ^ Int.toString id ^ suffix
    end

  fun rmFile p = (OS.FileSys.remove p) handle OS.SysErr _ => ()

  fun runShell cmd =
    let
      val outFile = mkTmpFile ".out"
      val status = OS.Process.system (cmd ^ " > " ^ shQuote outFile ^ " 2>&1")
      val output = if exists outFile then readText outFile else ""
      val () = rmFile outFile
    in
      (OS.Process.isSuccess status, output)
    end

  fun hexByte n =
    let val digits = "0123456789abcdef"
    in String.str (String.sub (digits, n div 16)) ^ String.str (String.sub (digits, n mod 16)) end

  fun toHex s =
    String.concat (List.tabulate (String.size s, fn i => hexByte (Char.ord (String.sub (s, i)))))

  fun fromHex h =
    let
      val n = String.size h div 2
      fun hv c = case Ascii.hexVal c of SOME v => v | NONE => 0
    in
      CharVector.tabulate (n, fn i => Char.chr (hv (String.sub (h, 2 * i)) * 16 + hv (String.sub (h, 2 * i + 1))))
    end

  (* ---- 1. Unicode 18.0.0 IdnaTestV2.txt ---- *)

  fun stripComment line =
    let
      val n = String.size line
      fun find i =
        if i >= n then n
        else if String.sub (line, i) = #"#" then i
        else find (i + 1)
    in trim (String.substring (line, 0, find 0)) end

  fun parseHex (s, start, stop) =
    let
      fun loop (i, acc) =
        if i >= stop then acc
        else
          let val v = case Ascii.hexVal (String.sub (s, i)) of SOME x => x | NONE => 0
          in loop (i + 1, acc * 16 + v) end
    in loop (start, 0) end

  fun unescapeField s : string option =
    if s = "\"\"" then SOME ""
    else
      let
        val n = String.size s
        fun loop (i, acc) =
          if i >= n then SOME (String.concat (List.rev acc))
          else if String.sub (s, i) = #"\\" andalso i + 1 < n then
            let val tag = String.sub (s, i + 1)
            in
              if tag = #"u" andalso i + 5 < n then
                let val cp = parseHex (s, i + 2, i + 6)
                in if not (Utf8.isScalar cp) then NONE else loop (i + 6, Utf8.encode cp :: acc) end
              else if tag = #"x" andalso i + 2 < n andalso String.sub (s, i + 2) = #"{" then
                let
                  fun findClose j = if j >= n orelse String.sub (s, j) = #"}" then j else findClose (j + 1)
                  val cl = findClose (i + 3)
                  val cp = parseHex (s, i + 3, cl)
                in if not (Utf8.isScalar cp) then NONE else loop (cl + 1, Utf8.encode cp :: acc) end
              else loop (i + 1, "\\" :: acc)
            end
          else loop (i + 1, String.str (String.sub (s, i)) :: acc)
      in loop (0, []) end

  fun parseStatus s =
    let val t = trim s
    in
      if t = "" orelse t = "[]" then []
      else
        let
          val inner =
            if String.size t >= 2 andalso String.sub (t, 0) = #"[" andalso String.sub (t, String.size t - 1) = #"]"
            then String.substring (t, 1, String.size t - 2) else t
        in List.filter (fn x => x <> "") (List.map trim (String.fields (fn c => c = #",") inner)) end
    end

  fun checkIdnaTestV2 () : bool * string =
    let
      val path = Sh.fromRoot "tests/lib/idna/IdnaTestV2.txt"
      val ins = TextIO.openIn path
      val tested = ref 0
      val skipped = ref 0
      val fails = ref ([] : string list)

      fun nonCompat xs = List.filter (fn c => c <> "X4_2") xs

      fun loop ln =
        case TextIO.inputLine ins of
          NONE => ()
        | SOME line =>
            let val s = stripComment line
            in
              if s <> "" then
                case List.map trim (String.fields (fn c => c = #";") s) of
                  c0 :: c1 :: c2 :: c3 :: c4 :: c5 :: c6 :: _ =>
                    (case unescapeField c0 of
                       NONE => skipped := !skipped + 1
                     | SOME src =>
                         let
                           fun res (r, fb) = if r = "" then SOME fb else unescapeField r
                         in
                           case res (c1, src) of
                             NONE => skipped := !skipped + 1
                           | SOME wantU =>
                               (case res (c3, wantU) of
                                  NONE => skipped := !skipped + 1
                                | SOME wantAN =>
                                    (case res (c5, wantAN) of
                                       NONE => skipped := !skipped + 1
                                     | SOME wantAT =>
                                         let
                                           val stU = parseStatus c2
                                           val stAN = if c4 = "" then stU else parseStatus c4
                                           val stAT = if c6 = "" then stAN else parseStatus c6
                                           val gU = Idna.toUnicodeResult Idna.uts46 src
                                           val gAN = Idna.toAsciiResult Idna.uts46 src
                                           val gAT = Idna.toAsciiResult Idna.uts46Transitional src
                                           val okU = #unicode gU = wantU
                                                     andalso (not (null (#errors gU))) = (not (null (nonCompat stU)))
                                           val wANErr = not (null (nonCompat stAN))
                                           val okAN = (not (null (#errors gAN))) = wANErr
                                                      andalso (wANErr orelse #ascii gAN = wantAN)
                                           val wATErr = not (null (nonCompat stAT))
                                           val okAT = (not (null (#errors gAT))) = wATErr
                                                      andalso (wATErr orelse #ascii gAT = wantAT)
                                         in
                                           tested := !tested + 1;
                                           if not (okU andalso okAN andalso okAT) andalso length (!fails) < 5 then
                                             fails := ("line " ^ Int.toString ln) :: !fails
                                           else ()
                                         end))
                         end)
                | _ => ()
              else ();
              loop (ln + 1)
            end
    in
      loop 1 before TextIO.closeIn ins;
      case !fails of
        [] => (true, Int.toString (!tested) ^ " rows passed (" ^ Int.toString (!skipped) ^ " surrogate rows skipped)")
      | fs => (false, "failures at " ^ String.concatWith ", " (List.rev fs))
    end

  (* ---- 2. WPT url/resources/toascii.json ---- *)

  fun checkWptToAscii (wptPath : string) : bool * string =
    if not (exists wptPath) then
      (* Embedded offline subset when /tmp/opencode/wpt-url/toascii.json is absent *)
      let
        val cases : (string * string option) list = [
          ("aa--", SOME "aa--"),
          ("-x", SOME "-x"),
          ("-x.\195\159", SOME "-x.xn--zca"),
          ("B\195\188cher.de", SOME "xn--bcher-kva.de"),
          ("fa\195\159.de", SOME "xn--fa-hia.de"),
          ("_dmarc.example.com", SOME "_dmarc.example.com"),
          ("exa#mple.org", NONE),
          ("", NONE),
          ("xn--0.pt", SOME "xn--0.pt")
        ]
        val bad = List.filter (fn (inp, want) => Idna.domainToAscii {beStrict = false} inp <> want) cases
      in
        if null bad then (true, Int.toString (length cases) ^ " embedded WPT vectors passed (wpt file not provisioned)")
        else (false, Int.toString (length bad) ^ " embedded WPT vector failures")
      end
    else
      let
        val doc = Json.decode (readText wptPath)
        val items = case doc of Json.Array xs => xs | _ => []
        val tested = ref 0
        val fails = ref ([] : string list)
        fun getField (fields, k) =
          case List.find (fn (fk, _) => fk = k) fields of SOME (_, v) => SOME v | NONE => NONE
        fun one (Json.Object fs) =
              (case (getField (fs, "input"), getField (fs, "output")) of
                 (SOME (Json.String inp), SOME outVal) =>
                   let
                     val want =
                       case outVal of
                         Json.String s => SOME s
                       | Json.Null => NONE
                       | _ => NONE
                     val got = Idna.domainToAscii {beStrict = false} inp
                   in
                     tested := !tested + 1;
                     if got <> want andalso length (!fails) < 8 then
                       fails := ("input='" ^ toHex inp ^ "' got=" ^ (case got of NONE => "null" | SOME s => s)
                                 ^ " want=" ^ (case want of NONE => "null" | SOME s => s)) :: !fails
                     else ()
                   end
               | _ => ())
          | one _ = ()
        val () = List.app one items
      in
        case !fails of
          [] => (true, Int.toString (!tested) ^ " WPT toascii.json vectors passed")
        | fs => (false, Int.toString (length fs) ^ " WPT failures: " ^ String.concatWith "; " (List.rev fs))
      end

  (* ---- 3. Offline RFC 3492 + RFC 5890-5894 + IdnaSecurity + Uri checks ---- *)

  fun checkOfflineRfc () : bool * string =
    let
      val checks = [
        ("RFC 3492 German", Punycode.encode "b\195\188cher" = "bcher-kva"),
        ("IDNA2008 rejects NV8", not (Idna.isValidWith Idna.idna2008Lookup "\226\152\149.us")),
        ("IDNA2008 Register enforces CONTEXTO",
         Idna.isValidWith Idna.idna2008Register "l\194\183l.cat"
         andalso not (Idna.isValidWith Idna.idna2008Register "a\194\183a.cat")),
        ("UTS #39 homograph fallback",
         IdnaSecurity.safeDisplayDefault "p\208\176ypal.com" = "xn--pypal-4ve.com"
         andalso IdnaSecurity.isConfusableDomain ("paypal.com", "xn--pypal-4ve.com")),
        ("Uri.iriToAsciiUri",
         Uri.toString (Uri.iriToAsciiUri (Uri.parse (Uri.Rfc3987, "https://B\195\188cher.de:8443/caf\195\169")))
         = "https://xn--bcher-kva.de:8443/caf%C3%A9"),
        ("Uri.uriToDisplayIri",
         Uri.toString (Uri.uriToDisplayIri (Uri.parse (Uri.Rfc3986, "https://xn--bcher-kva.de/")))
         = "https://b\195\188cher.de/")
      ]
      val bad = List.filter (fn (_, ok) => not ok) checks
    in
      if null bad then (true, Int.toString (length checks) ^ "/" ^ Int.toString (length checks) ^ " offline RFC/Security/URI checks passed")
      else (false, "failed: " ^ String.concatWith ", " (List.map #1 bad))
    end

  (* Shared Unicode <= 15.1 differential corpus for live oracles *)
  val diffCorpus : string list = [
    "example.com",
    "WWW.Example.COM",
    "B\195\188cher.de",
    "bu\204\136cher.de",
    "Fa\195\159.de",
    "fa\195\159.de",
    "FA\225\186\158.de",
    "xn--fa-hia.de",
    "xn--bcher-kva.de",
    "\206\178\207\140\206\187\206\191\207\130.com",
    "\230\151\165\230\156\172\232\170\158\227\128\130\239\188\170\239\188\176",
    "www.\224\183\129\224\183\138\226\128\141\224\182\187\224\183\147.com",
    "\217\134\216\167\217\133\217\135\226\128\140\216\167\219\140.com",
    "\215\169\215\156\215\149\215\157.il",
    "\216\168\217\138\216\170.eg",
    "-bad.de",
    "bad-.de",
    "ab--cd.de",
    "xn--0.pt",
    "xn--u-ccb.com",
    "a\226\128\140b.com",
    "a\226\128\141b.com",
    "\195\160\215\144.com",
    "0\195\160.\215\144"
  ]

  fun splitLines s =
    let
      fun stripCR l =
        if String.size l > 0 andalso String.sub (l, String.size l - 1) = #"\r" then
          String.substring (l, 0, String.size l - 1)
        else l
      val raw = List.map stripCR (String.fields (fn c => c = #"\n") s)
      fun dropTrail [] = []
        | dropTrail [""] = []
        | dropTrail (x :: xs) = x :: dropTrail xs
    in
      dropTrail raw
    end

  (* ---- 4. Live ICU 74.2 (libicuuc.so.74 uidna_openUTS46_74) ---- *)

  fun checkOracleIcu () : bool * string =
    let
      val pyScript = mkTmpFile "_icu.py"
      val inputLines = String.concatWith "\n" (List.map toHex diffCorpus)
      val inpFile = mkTmpFile "_icu.in"
      val () = writeText (inpFile, inputLines ^ "\n")
      val code =
        "import ctypes, sys\n" ^
        "icu = ctypes.CDLL('libicuuc.so.74')\n" ^
        "class UIdnaInfo(ctypes.Structure):\n" ^
        "  _fields_ = [('size', ctypes.c_int16), ('isTransitionalDifferent', ctypes.c_int8), ('reservedB3', ctypes.c_int8), ('errors', ctypes.c_uint32), ('reservedI2', ctypes.c_int32), ('reservedI3', ctypes.c_int32)]\n" ^
        "icu.uidna_openUTS46_74.argtypes = [ctypes.c_uint32, ctypes.POINTER(ctypes.c_int32)]\n" ^
        "icu.uidna_openUTS46_74.restype = ctypes.c_void_p\n" ^
        "icu.uidna_close_74.argtypes = [ctypes.c_void_p]\n" ^
        "icu.uidna_nameToASCII_UTF8_74.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int32, ctypes.c_char_p, ctypes.c_int32, ctypes.POINTER(UIdnaInfo), ctypes.POINTER(ctypes.c_int32)]\n" ^
        "icu.uidna_nameToASCII_UTF8_74.restype = ctypes.c_int32\n" ^
        "icu.uidna_nameToUnicodeUTF8_74.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int32, ctypes.c_char_p, ctypes.c_int32, ctypes.POINTER(UIdnaInfo), ctypes.POINTER(ctypes.c_int32)]\n" ^
        "icu.uidna_nameToUnicodeUTF8_74.restype = ctypes.c_int32\n" ^
        "# UIDNA_USE_STD3_RULES=2 | UIDNA_CHECK_BIDI=4 | UIDNA_CHECK_CONTEXTJ=8 | UIDNA_NONTRANSITIONAL_TO_ASCII=0x10 | UIDNA_NONTRANSITIONAL_TO_UNICODE=0x20\n" ^
        "opts = 2 | 4 | 8 | 0x10 | 0x20\n" ^
        "err = ctypes.c_int32(0)\n" ^
        "idna = icu.uidna_openUTS46_74(opts, ctypes.byref(err))\n" ^
        "assert err.value == 0 and idna\n" ^
        "buf = ctypes.create_string_buffer(2048)\n" ^
        "for line in open(sys.argv[1]):\n" ^
        "  h = line.strip()\n" ^
        "  if not h: continue\n" ^
        "  raw = bytes.fromhex(h)\n" ^
        "  infoA = UIdnaInfo(size=ctypes.sizeof(UIdnaInfo)); errA = ctypes.c_int32(0)\n" ^
        "  la = icu.uidna_nameToASCII_UTF8_74(idna, raw, len(raw), buf, 2048, ctypes.byref(infoA), ctypes.byref(errA))\n" ^
        "  outA = buf.raw[:la].hex() if errA.value == 0 else ''\n" ^
        "  infoU = UIdnaInfo(size=ctypes.sizeof(UIdnaInfo)); errU = ctypes.c_int32(0)\n" ^
        "  lu = icu.uidna_nameToUnicodeUTF8_74(idna, raw, len(raw), buf, 2048, ctypes.byref(infoU), ctypes.byref(errU))\n" ^
        "  outU = buf.raw[:lu].hex() if errU.value == 0 else ''\n" ^
        "  print(f'{1 if infoA.errors else 0}|{outA}|{1 if infoU.errors else 0}|{outU}')\n" ^
        "icu.uidna_close_74(idna)\n"
      val () = writeText (pyScript, code)
      val (ok, out) = runShell ("python3 " ^ shQuote pyScript ^ " " ^ shQuote inpFile)
      val () = (rmFile pyScript; rmFile inpFile)
    in
      if not ok then (false, "ICU 74.2 oracle script failed: " ^ trim out)
      else
        let
          val rows = splitLines out
          val fails = ref ([] : string list)
          fun cmp (dom, row) =
            case String.fields (fn c => c = #"|") row of
              [eA, hA, eU, hU] =>
                let
                  val gA = Idna.toAsciiResult Idna.uts46 dom
                  val gU = Idna.toUnicodeResult Idna.uts46 dom
                  val wantAErr = eA = "1"
                  val wantUErr = eU = "1"
                  val okA = (not (null (#errors gA))) = wantAErr
                            andalso (wantAErr orelse #ascii gA = fromHex hA)
                  val okU = (not (null (#errors gU))) = wantUErr
                            andalso (wantUErr orelse #unicode gU = fromHex hU)
                in
                  if not (okA andalso okU) then
                    fails := ("mismatch on " ^ dom) :: !fails
                  else ()
                end
            | _ => fails := ("malformed ICU output row: " ^ row) :: !fails
          val () = ListPair.app cmp (diffCorpus, rows)
        in
          if length rows <> length diffCorpus then
            (false, "ICU row count mismatch: " ^ Int.toString (length rows) ^ " vs " ^ Int.toString (length diffCorpus))
          else if null (!fails) then
            (true, Int.toString (length diffCorpus) ^ "/" ^ Int.toString (length diffCorpus) ^ " exact ICU 74.2 UTS #46 matches")
          else
            (false, String.concatWith "; " (List.rev (!fails)))
        end
    end

  (* ---- 5. Live GNU libidn2 2.3.7 (libidn2.so.0) ---- *)

  fun checkOracleLibidn2 () : bool * string =
    let
      val pyScript = mkTmpFile "_idn2.py"
      val idn2Cases = [
        "example.com", "b\195\188cher.de", "fa\195\159.de",
        "\206\178\207\140\206\187\206\191\207\130.com",
        "\230\151\165\230\156\172\232\170\158.jp",
        "\215\169\215\156\215\149\215\157.il",
        "\226\152\149.us", "-bad.de", "a\226\128\140b.com", "\195\160\215\144.com"
      ]
      val inpFile = mkTmpFile "_idn2.in"
      val () = writeText (inpFile, String.concatWith "\n" (List.map toHex idn2Cases) ^ "\n")
      val code =
        "import ctypes, sys\n" ^
        "lib = ctypes.CDLL('libidn2.so.0')\n" ^
        "lib.idn2_to_ascii_8z.argtypes = [ctypes.c_char_p, ctypes.POINTER(ctypes.c_char_p), ctypes.c_int]\n" ^
        "lib.idn2_to_ascii_8z.restype = ctypes.c_int\n" ^
        "lib.idn2_free.argtypes = [ctypes.c_void_p]\n" ^
        "# IDN2_NO_TR46=32 (strict IDNA2008 lookup without TR46 mapping)\n" ^
        "for line in open(sys.argv[1]):\n" ^
        "  h = line.strip()\n" ^
        "  if not h: continue\n" ^
        "  raw = bytes.fromhex(h)\n" ^
        "  out = ctypes.c_char_p()\n" ^
        "  rc = lib.idn2_to_ascii_8z(raw, ctypes.byref(out), 32)\n" ^
        "  if rc == 0:\n" ^
        "    print('0|' + out.value.hex())\n" ^
        "    lib.idn2_free(out)\n" ^
        "  else:\n" ^
        "    print('1|')\n"
      val () = writeText (pyScript, code)
      val (ok, out) = runShell ("python3 " ^ shQuote pyScript ^ " " ^ shQuote inpFile)
      val () = (rmFile pyScript; rmFile inpFile)
    in
      if not ok then (false, "libidn2 oracle script failed: " ^ trim out)
      else
        let
          val rows = splitLines out
          val fails = ref ([] : string list)
          fun cmp (dom, row) =
            case String.fields (fn c => c = #"|") row of
              [rcStr, hexOut] =>
                let
                  val wantErr = rcStr <> "0"
                  val g = Idna.toAsciiResult Idna.idna2008Lookup dom
                  val gotErr = not (null (#errors g))
                in
                  if gotErr <> wantErr orelse (not wantErr andalso #ascii g <> fromHex hexOut) then
                    fails := ("libidn2 mismatch on " ^ dom) :: !fails
                  else ()
                end
            | _ => fails := ("malformed libidn2 output row: " ^ row) :: !fails
          val () = ListPair.app cmp (idn2Cases, rows)
        in
          if length rows <> length idn2Cases then (false, "libidn2 row count mismatch")
          else if null (!fails) then
            (true, Int.toString (length idn2Cases) ^ "/" ^ Int.toString (length idn2Cases) ^ " exact GNU libidn2 2.3.7 IDNA2008 matches")
          else (false, String.concatWith "; " (List.rev (!fails)))
        end
    end

  (* ---- 6. Live Python 3 idna 3.6 ---- *)

  fun checkOraclePythonIdna () : bool * string =
    let
      val pyScript = mkTmpFile "_pyidna.py"
      val cases = [
        "example.com", "B\195\188cher.de", "Fa\195\159.de",
        "\206\178\207\140\206\187\206\191\207\130.com",
        "\230\151\165\230\156\172\232\170\158\227\128\130\239\188\170\239\188\176",
        "\215\169\215\156\215\149\215\157.il",
        "\226\152\149.us", "-bad.de", "a\226\128\140b.com", "\195\160\215\144.com"
      ]
      val inpFile = mkTmpFile "_pyidna.in"
      val () = writeText (inpFile, String.concatWith "\n" (List.map toHex cases) ^ "\n")
      val code =
        "import idna, sys\n" ^
        "for line in open(sys.argv[1]):\n" ^
        "  h = line.strip()\n" ^
        "  if not h: continue\n" ^
        "  s = bytes.fromhex(h).decode('utf-8')\n" ^
        "  try:\n" ^
        "    out = idna.encode(s, uts46=True, std3_rules=True)\n" ^
        "    print('0|' + out.hex())\n" ^
        "  except Exception:\n" ^
        "    print('1|')\n"
      val () = writeText (pyScript, code)
      val (ok, out) = runShell ("python3 " ^ shQuote pyScript ^ " " ^ shQuote inpFile)
      val () = (rmFile pyScript; rmFile inpFile)
    in
      if not ok then (false, "python3-idna oracle failed: " ^ trim out)
      else
        let
          val cfg = Idna.withStandard Idna.Idna2008WithUts46Mapping Idna.idna2008Lookup
          val rows = splitLines out
          val fails = ref ([] : string list)
          fun cmp (dom, row) =
            case String.fields (fn c => c = #"|") row of
              [rcStr, hexOut] =>
                let
                  val wantErr = rcStr <> "0"
                  val g = Idna.toAsciiResult cfg dom
                  val gotErr = not (null (#errors g))
                in
                  if gotErr <> wantErr orelse (not wantErr andalso #ascii g <> fromHex hexOut) then
                    fails := ("python-idna mismatch on " ^ dom) :: !fails
                  else ()
                end
            | _ => fails := ("malformed python-idna output: " ^ row) :: !fails
          val () = ListPair.app cmp (cases, rows)
        in
          if length rows <> length cases then (false, "python-idna row count mismatch")
          else if null (!fails) then
            (true, Int.toString (length cases) ^ "/" ^ Int.toString (length cases) ^ " exact Python idna 3.6 (IDNA2008+UTS46) matches")
          else (false, String.concatWith "; " (List.rev (!fails)))
        end
    end

  (* ---- 7. Live Node.js url.domainToASCII / domainToUnicode ---- *)

  fun checkOracleNode () : bool * string =
    let
      val jsScript = mkTmpFile "_node.js"
      (* Note: Node.js v18 predates WHATWG URL CheckBidi and the 2024 ASCII
         fallback PR (tested by oracle-icu74 and all 87 WPT toascii.json cases);
         verify joiners, disallowed dots, leading combining marks, and valid
         WHATWG lenient/Unicode cases against live Node.js. *)
      val cases = [
        "example.com", "B\195\188cher.de", "Fa\195\159.de",
        "\230\151\165\230\156\172\232\170\158\227\128\130\239\188\170\239\188\176",
        "xn--bcher-kva.de", "_dmarc.example.com", "r3---sn.example.com",
        "-x.\195\159", "a\226\128\140b.com", "a\226\146\136com", "\204\136.com", ""
      ]
      val inpFile = mkTmpFile "_node.in"
      val () = writeText (inpFile, String.concatWith "\n" (List.map toHex cases) ^ "\n")
      val code =
        "const fs = require('fs'), url = require('url');\n" ^
        "const lines = fs.readFileSync(process.argv[2], 'utf8').split('\\n');\n" ^
        "if (lines.length && lines[lines.length - 1] === '') lines.pop();\n" ^
        "for (const h of lines) {\n" ^
        "  const s = Buffer.from(h, 'hex').toString('utf8');\n" ^
        "  const a = url.domainToASCII(s);\n" ^
        "  const u = a ? url.domainToUnicode(a) : '';\n" ^
        "  console.log(Buffer.from(a, 'utf8').toString('hex') + '|' + Buffer.from(u, 'utf8').toString('hex'));\n" ^
        "}\n"
      val () = writeText (jsScript, code)
      val (ok, out) = runShell ("node " ^ shQuote jsScript ^ " " ^ shQuote inpFile)
      val () = (rmFile jsScript; rmFile inpFile)
    in
      if not ok then (false, "Node.js oracle failed: " ^ trim out)
      else
        let
          val rows = splitLines out
          val fails = ref ([] : string list)
          fun cmp (dom, row) =
            case String.fields (fn c => c = #"|") row of
              [hA, hU] =>
                let
                  val wantA = if hA = "" then NONE else SOME (fromHex hA)
                  val gotA = Idna.domainToAscii {beStrict = false} dom
                  val okA = gotA = wantA
                  val okU =
                    case wantA of
                      NONE => true
                    | SOME a => Idna.domainToUnicode a = fromHex hU
                in
                  if not (okA andalso okU) then
                    fails := ("node mismatch on " ^ dom) :: !fails
                  else ()
                end
            | _ => fails := ("malformed node output: " ^ row) :: !fails
          val () = ListPair.app cmp (cases, rows)
        in
          if length rows <> length cases then
            (false, "node row count mismatch: " ^ Int.toString (length rows) ^ " vs " ^ Int.toString (length cases))
          else if null (!fails) then
            (true, Int.toString (length cases) ^ "/" ^ Int.toString (length cases) ^ " exact Node.js WHATWG URL matches")
          else (false, String.concatWith "; " (List.rev (!fails)))
        end
    end

  fun run args =
    let
      val wptPath = ref "/tmp/opencode/wpt-url/toascii.json"
      val noOracle = ref false
      val only = ref (NONE : string option)
      val listOnly = ref false

      fun parse [] = ()
        | parse ("--wpt" :: p :: rest) = (wptPath := p; parse rest)
        | parse ("--no-oracle" :: rest) = (noOracle := true; parse rest)
        | parse ("--only" :: g :: rest) = (only := SOME g; parse rest)
        | parse ("--list" :: rest) = (listOnly := true; parse rest)
        | parse (a :: _) = raise Fail ("idnaconf: unknown option " ^ a)

      val () = parse args

      val groups : (string * bool * (unit -> bool * string)) list = [
        ("unicode18-idna-test-v2", false, checkIdnaTestV2),
        ("wpt-toascii", false, fn () => checkWptToAscii (!wptPath)),
        ("rfc-and-uri-offline", false, checkOfflineRfc),
        ("oracle-icu74", true, checkOracleIcu),
        ("oracle-libidn2", true, checkOracleLibidn2),
        ("oracle-python-idna", true, checkOraclePythonIdna),
        ("oracle-node-whatwg", true, checkOracleNode)
      ]
    in
      if !listOnly then
        List.app (fn (name, isOr, _) =>
          Sh.say (name ^ (if isOr then " (live-oracle)" else " (offline)") ^ "\n")) groups
      else
        let
          val selected =
            List.filter (fn (name, isOr, _) =>
              (not isOr orelse not (!noOracle))
              andalso (case !only of NONE => true | SOME g => g = name)) groups
          val passed = ref 0
          val failed = ref 0
          val () = List.app (fn (name, _, f) =>
            let val (ok, msg) = f ()
            in
              if ok then
                (passed := !passed + 1; Sh.say ("PASS idnaconf/" ^ name ^ ": " ^ msg ^ "\n"))
              else
                (failed := !failed + 1; Sh.say ("FAIL idnaconf/" ^ name ^ ": " ^ msg ^ "\n"))
            end) selected
        in
          Sh.say ("SUMMARY idnaconf: " ^ Int.toString (!passed) ^ "/"
                  ^ Int.toString (!passed + !failed) ^ " PASS"
                  ^ (if !noOracle then " (--no-oracle)" else "") ^ "\n");
          if !failed > 0 then Posix.Process.exit 0w1 else ()
        end
    end
end
