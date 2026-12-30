(* libraries: test/unit unicode *)
(* Idna: exhaustive conformance run against all ~6,396 rows of official
   Unicode 18.0.0 UTS #46 IdnaTestV2.txt (toUnicode, toAsciiN, toAsciiT,
   and status checks), plus flag-combination tests. *)
structure IdnaUts46Suite =
struct
  val check = Expect.that

  fun trim s =
    let
      val n = String.size s
      fun isSp c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      fun lo i = if i < n andalso isSp (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isSp (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if a >= b then "" else String.substring (s, a, b - a)
    end

  fun stripComment line =
    let
      val n = String.size line
      fun find i =
        if i >= n then n
        else if String.sub (line, i) = #"#" then i
        else find (i + 1)
    in
      trim (String.substring (line, 0, find 0))
    end

  fun splitSemi s =
    List.map trim (String.fields (fn c => c = #";") s)

  fun hexVal c =
    case Ascii.hexVal c of SOME v => v | NONE => ~1

  fun parseHex (s, start, stop) =
    let
      fun loop (i, acc) =
        if i >= stop then acc
        else loop (i + 1, acc * 16 + hexVal (String.sub (s, i)))
    in
      loop (start, 0)
    end

  (* Unescape \uXXXX and \x{XXXX}; returns NONE if any surrogate appears. *)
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
                in
                  if not (Utf8.isScalar cp) then NONE
                  else loop (i + 6, Utf8.encode cp :: acc)
                end
              else if tag = #"x" andalso i + 2 < n andalso String.sub (s, i + 2) = #"{" then
                let
                  fun findClose j =
                    if j >= n then n
                    else if String.sub (s, j) = #"}" then j
                    else findClose (j + 1)
                  val cl = findClose (i + 3)
                  val cp = parseHex (s, i + 3, cl)
                in
                  if not (Utf8.isScalar cp) then NONE
                  else loop (cl + 1, Utf8.encode cp :: acc)
                end
              else
                loop (i + 1, "\\" :: acc)
            end
          else
            loop (i + 1, String.str (String.sub (s, i)) :: acc)
      in
        loop (0, [])
      end

  fun parseStatus s : string list =
    let val t = trim s
    in
      if t = "" orelse t = "[]" then []
      else
        let
          val inner =
            if String.size t >= 2 andalso String.sub (t, 0) = #"["
               andalso String.sub (t, String.size t - 1) = #"]"
            then String.substring (t, 1, String.size t - 2)
            else t
        in
          List.filter (fn x => x <> "") (List.map trim (String.fields (fn c => c = #",") inner))
        end
    end

  (* Filter out legacy compatibility error X4_2 from toUnicodeStatus per
     IdnaTestV2.txt header ("Compatibility errors"). *)
  fun nonCompatErrors codes =
    List.filter (fn c => c <> "X4_2") codes

  fun runIdnaTestV2 () =
    let
      val path = "tests/lib/idna/IdnaTestV2.txt"
      val stream = TextIO.openIn path
      val tested = ref 0
      val skippedSurrogates = ref 0
      val failures = ref ([] : string list)
      val maxShow = 20

      fun addFail msg =
        if length (!failures) < maxShow then failures := msg :: !failures else ()

      fun checkRow (lineNo, cols) =
        case cols of
          c0 :: c1 :: c2 :: c3 :: c4 :: c5 :: c6 :: _ =>
            (case unescapeField c0 of
               NONE => skippedSurrogates := !skippedSurrogates + 1
             | SOME source =>
                 let
                   fun resolve (raw, fallback) =
                     if raw = "" then SOME fallback
                     else unescapeField raw
                 in
                   case (resolve (c1, source),
                         Option.map (fn u => (u, resolve (c3, u))) (resolve (c1, source))) of
                     (SOME wantU, SOME (_, SOME wantAN)) =>
                       (case resolve (c5, wantAN) of
                          NONE => skippedSurrogates := !skippedSurrogates + 1
                        | SOME wantAT =>
                            let
                              val stU = parseStatus c2
                              val stAN = if c4 = "" then stU else parseStatus c4
                              val stAT = if c6 = "" then stAN else parseStatus c6

                              val gotU = Idna.toUnicodeResult Idna.uts46 source
                              val gotAN = Idna.toAsciiResult Idna.uts46 source
                              val gotAT = Idna.toAsciiResult Idna.uts46Transitional source

                              val wantUHasErr = not (null (nonCompatErrors stU))
                              val gotUHasErr = not (null (#errors gotU))
                              val wantANHasErr = not (null (nonCompatErrors stAN))
                              val gotANHasErr = not (null (#errors gotAN))
                              val wantATHasErr = not (null (nonCompatErrors stAT))
                              val gotATHasErr = not (null (#errors gotAT))

                              val () = tested := !tested + 1
                              val ln = Int.toString lineNo

                              (* UTS #46 section 8.2: ToUnicode output must match,
                                 and error presence must match (after removing X4_2). *)
                              val () =
                                if #unicode gotU <> wantU then
                                  addFail ("line " ^ ln ^ " toUnicode mismatch: got='" ^ #unicode gotU ^ "' want='" ^ wantU ^ "'")
                                else if gotUHasErr <> wantUHasErr then
                                  addFail ("line " ^ ln ^ " toUnicode error mismatch: got=["
                                           ^ String.concatWith "," (List.map (Idna.errorCodeTag o #code) (#errors gotU))
                                           ^ "] want=[" ^ String.concatWith "," stU ^ "]")
                                else ()

                              (* ToASCII Nontransitional: error presence must match,
                                 and output string must match whenever no error. *)
                              val () =
                                if gotANHasErr <> wantANHasErr then
                                  addFail ("line " ^ ln ^ " toAsciiN error mismatch: got=["
                                           ^ String.concatWith "," (List.map (Idna.errorCodeTag o #code) (#errors gotAN))
                                           ^ "] want=[" ^ String.concatWith "," stAN ^ "]")
                                else if not wantANHasErr andalso #ascii gotAN <> wantAN then
                                  addFail ("line " ^ ln ^ " toAsciiN mismatch: got='" ^ #ascii gotAN ^ "' want='" ^ wantAN ^ "'")
                                else ()

                              (* ToASCII Transitional: error presence must match,
                                 and output string must match whenever no error. *)
                              val () =
                                if gotATHasErr <> wantATHasErr then
                                  addFail ("line " ^ ln ^ " toAsciiT error mismatch: got=["
                                           ^ String.concatWith "," (List.map (Idna.errorCodeTag o #code) (#errors gotAT))
                                           ^ "] want=[" ^ String.concatWith "," stAT ^ "]")
                                else if not wantATHasErr andalso #ascii gotAT <> wantAT then
                                  addFail ("line " ^ ln ^ " toAsciiT mismatch: got='" ^ #ascii gotAT ^ "' want='" ^ wantAT ^ "'")
                                else ()
                            in
                              ()
                            end)
                   | _ => skippedSurrogates := !skippedSurrogates + 1
                 end)
        | _ => ()

      fun loop lineNo =
        case TextIO.inputLine stream of
          NONE => ()
        | SOME line =>
            let val s = stripComment line
            in
              if s <> "" then checkRow (lineNo, splitSemi s) else ();
              loop (lineNo + 1)
            end
    in
      loop 1 before TextIO.closeIn stream;
      check ("IdnaTestV2.txt tested >= 6300 rows (actual " ^ Int.toString (!tested)
             ^ ", skipped surrogates " ^ Int.toString (!skippedSurrogates) ^ ")",
             !tested >= 6300 andalso !skippedSurrogates <= 4);
      case List.rev (!failures) of
        [] => check ("IdnaTestV2.txt 100% conformance (0 failures)", true)
      | fs => check ("IdnaTestV2.txt failures:\n  " ^ String.concatWith "\n  " fs, false)
    end

  fun flagAndOptionChecks () =
    let
      (* IgnoreInvalidPunycode=true suppresses P4 on xn--0.pt *)
      val cfgIgnore = Idna.withIgnoreInvalidPunycode true Idna.uts46
      val rIgnore = Idna.toAsciiResult cfgIgnore "xn--0.pt"
      val rStrict = Idna.toAsciiResult Idna.uts46 "xn--0.pt"

      (* CheckHyphens=false still rejects V4 ("xn--" decoded to "xn--...") *)
      val cfgNoHyph = Idna.withCheckHyphens false Idna.uts46
      val rHyphen = Idna.toAsciiResult cfgNoHyph "r3---sn-test.example"
      val rV4 = Idna.toAsciiResult cfgNoHyph "xn--xn--a--gua.pt"
      (* UTS #46 Rev 33+/36: V4 is unconditional, emitted alongside V2 even when CheckHyphens=true *)
      val rV2V4a = Idna.toUnicodeResult Idna.uts46 "xn--xn---epa"
      val rV2V4b = Idna.toUnicodeResult Idna.uts46 "xn--xn--a--gua.pt"

      (* UseSTD3ASCIIRules=false allows underscores like _dmarc.example.com *)
      val cfgNoStd3 = Idna.withUseStd3AsciiRules false Idna.uts46
      val rDmarc = Idna.toAsciiResult cfgNoStd3 "_dmarc.example.com"
      val rDmarcStrict = Idna.toAsciiResult Idna.uts46 "_dmarc.example.com"

      (* allowTrailingDot permits FQDN root dot while still rejecting empty interior labels *)
      val rRoot = Idna.toAsciiResult Idna.dns "B\195\188cher.de."
      val rBareDot = Idna.toAsciiResult Idna.dns "."
      val rDoubleDot = Idna.toAsciiResult Idna.dns "a..b"
      (* 253-octet and 254-octet boundary with trailing dot *)
      val lbl63 = CharVector.tabulate (63, fn _ => #"a")
      val lbl61 = CharVector.tabulate (61, fn _ => #"a")
      val lbl62 = CharVector.tabulate (62, fn _ => #"a")
      val dom253 = lbl63 ^ "." ^ lbl63 ^ "." ^ lbl63 ^ "." ^ lbl61
      val dom254 = lbl63 ^ "." ^ lbl63 ^ "." ^ lbl63 ^ "." ^ lbl62
      val r253DotDns = Idna.toAsciiResult Idna.dns (dom253 ^ ".")
      val r254DotDns = Idna.toAsciiResult Idna.dns (dom254 ^ ".")
      (* U+FDFA 18x expansion stress test (100 copies -> 1800 code points) *)
      val fdfaBomb = String.concat (List.tabulate (100, fn _ => "\239\183\186"))
      val rFdfa = Idna.toAsciiResult Idna.uts46 fdfaBomb
    in
      check ("IgnoreInvalidPunycode suppresses P4",
             null (#errors rIgnore) andalso #ascii rIgnore = "xn--0.pt"
             andalso not (null (#errors rStrict)));
      check ("CheckHyphens=false allows interior double-hyphens",
             null (#errors rHyphen) andalso #ascii rHyphen = "r3---sn-test.example");
      check ("CheckHyphens=false still catches V4 (xn-- after decode)",
             List.exists (fn e => #code e = Idna.AcePrefixDisallowed) (#errors rV4));
      check ("CheckHyphens=true emits BOTH V2 and V4 on decoded xn-- labels",
             List.exists (fn e => #code e = Idna.HyphenIn3And4) (#errors rV2V4a)
             andalso List.exists (fn e => #code e = Idna.AcePrefixDisallowed) (#errors rV2V4a)
             andalso List.exists (fn e => #code e = Idna.HyphenIn3And4) (#errors rV2V4b)
             andalso List.exists (fn e => #code e = Idna.AcePrefixDisallowed) (#errors rV2V4b));
      check ("UseSTD3ASCIIRules=false allows _dmarc, strict rejects with U1",
             null (#errors rDmarc) andalso #ascii rDmarc = "_dmarc.example.com"
             andalso List.exists (fn e => #code e = Idna.DisallowedAsciiStd3) (#errors rDmarcStrict));
      check ("dns preset allows single trailing dot, rejects bare dot and double dot",
             null (#errors rRoot) andalso #ascii rRoot = "xn--bcher-kva.de."
             andalso not (null (#errors rBareDot))
             andalso not (null (#errors rDoubleDot)));
      check ("253 octets + trailing dot valid under dns; 254 octets + trailing dot gives A4_1",
             null (#errors r253DotDns)
             andalso List.exists (fn e => #code e = Idna.DomainTooLong) (#errors r254DotDns));
      check ("U+FDFA expansion bomb finishes cleanly with length/STD3 errors",
             not (null (#errors rFdfa)));
      check ("equalDomain and compareDomain",
             Idna.equalDomain ("B\195\188cher.de", "xn--bcher-kva.DE")
             andalso not (Idna.equalDomain ("-bad.de", "-bad.de"))
             andalso Idna.compareDomain ("a.example", "b.example") = LESS);
      check ("splitLabels maps ideographic/fullwidth/halfwidth dots and handles empty/trailing",
             Idna.splitLabels "a\227\128\130b\239\188\142c\239\189\161d" = ["a", "b", "c", "d"]
             andalso Idna.splitLabels "" = [""]
             andalso Idna.splitLabels "a." = ["a", ""]
             andalso Idna.splitLabels "a..b" = ["a", "", "b"]);
      check ("formatError includes tag",
             String.isPrefix "[B4]" (Idna.formatError {
               code = Idna.BidiMixedDigits, labelIndex = 1, codePoint = NONE, message = "mixed"
             }))
    end

  val tests =
    Test.describe "idna/uts46"
      [Test.it "IdnaTestV2-unicode-18.0.0" runIdnaTestV2,
       Test.it "flags-and-options" flagAndOptionChecks]
end

structure IdnaUts46Main = Main (struct val name = "idna/uts46" val tests = IdnaUts46Suite.tests end)
val () = IdnaUts46Main.main ()
