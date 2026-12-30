(* Concrete-syntax-driven delimiter and token utilities for lib/sgml.

   Compiled from `SgmlDecl.syntax` so arbitrary ISO 8879 delimiter sets,
   function characters, reserved-name redefinitions, NAMECASE folding, and
   SHORTREF delimiter strings work cleanly alongside fast paths for Reference
   Concrete Syntax and WebSGML. *)
structure SgmlLexer =
struct
  (* ISO 8879:1986 Table 9 -- Reference Short Reference Delimiters (32 strings). *)
  val refShortrefDelims : string list = [
    "\t", "\r", "\n", "\n ", "\n\r", "\n \r", " \r", "  ",
    "\"", "#", "%", "'", "(", ")", "*", "+", ",", "-", "--",
    ":", ";", "=", "@", "[", "]", "^", "_", "{", "|", "}", "~"
  ]

  type compiled_syntax = {
    raw : SgmlDecl.syntax,
    stago : string,
    etago : string,
    tagc : string,
    mdo : string,
    mdc : string,
    pio : string,
    pic : string,
    ero : string,
    pero : string,
    cro : string,
    hcro : string option,
    refc : string,
    com : string,
    dso : string,
    dsc : string,
    msc : string,
    lit : string,
    lita : string,
    net : string,
    nestc : string option,
    vi : string,
    rni : string,
    grpo : string,
    grpc : string,
    seq : string,
    orDelim : string,
    andDelim : string,
    opt : string,
    rep : string,
    plus : string,
    minus : string,
    dtgo : string,
    dtgc : string,
    re : int,
    rs : int,
    space : int,
    sepchars : int list,
    shortrefs : string list,
    reservedToCanon : string StringMap.map
  }

  fun getD (syn, role, fallback) =
    case SgmlDecl.delimOf (syn, role) of
      SOME s => s
    | NONE => fallback

  fun compileSyntax (syn : SgmlDecl.syntax) : compiled_syntax =
    let
      val f = #functions syn
      val seps =
        List.foldl (fn ((_, cls, code), acc) =>
          case cls of SgmlDecl.SepChar => code :: acc | _ => acc) [] (#extras f)
      val dl = #delims syn
      val rawSr =
        if #shortrefNone dl then #shortrefAdd dl
        else refShortrefDelims @ #shortrefAdd dl
      (* Sort longest-first for greedy shortref matching. *)
      val sortedSr =
        ListSort.sort (fn (a, b) => Int.compare (String.size b, String.size a)) rawSr
      val resMap =
        List.foldl (fn ((canon, custom), m) =>
          StringMap.insert (m, Ascii.toUpper custom, Ascii.toUpper canon))
          StringMap.empty (#reservedNames syn)
    in
      {
        raw = syn,
        stago = getD (syn, SgmlDecl.STAGO, "<"),
        etago = getD (syn, SgmlDecl.ETAGO, "</"),
        tagc = getD (syn, SgmlDecl.TAGC, ">"),
        mdo = getD (syn, SgmlDecl.MDO, "<!"),
        mdc = getD (syn, SgmlDecl.MDC, ">"),
        pio = getD (syn, SgmlDecl.PIO, "<?"),
        pic = getD (syn, SgmlDecl.PIC, ">"),
        ero = getD (syn, SgmlDecl.ERO, "&"),
        pero = getD (syn, SgmlDecl.PERO, "%"),
        cro = getD (syn, SgmlDecl.CRO, "&#"),
        hcro = SgmlDecl.delimOf (syn, SgmlDecl.HCRO),
        refc = getD (syn, SgmlDecl.REFC, ";"),
        com = getD (syn, SgmlDecl.COM, "--"),
        dso = getD (syn, SgmlDecl.DSO, "["),
        dsc = getD (syn, SgmlDecl.DSC, "]"),
        msc = getD (syn, SgmlDecl.MSC, "]]"),
        lit = getD (syn, SgmlDecl.LIT, "\""),
        lita = getD (syn, SgmlDecl.LITA, "'"),
        net = getD (syn, SgmlDecl.NET, "/"),
        nestc = SgmlDecl.delimOf (syn, SgmlDecl.NESTC),
        vi = getD (syn, SgmlDecl.VI, "="),
        rni = getD (syn, SgmlDecl.RNI, "#"),
        grpo = getD (syn, SgmlDecl.GRPO, "("),
        grpc = getD (syn, SgmlDecl.GRPC, ")"),
        seq = getD (syn, SgmlDecl.SEQ, ","),
        orDelim = getD (syn, SgmlDecl.OR, "|"),
        andDelim = getD (syn, SgmlDecl.AND, "&"),
        opt = getD (syn, SgmlDecl.OPT, "?"),
        rep = getD (syn, SgmlDecl.REP, "*"),
        plus = getD (syn, SgmlDecl.PLUS, "+"),
        minus = getD (syn, SgmlDecl.MINUS, "-"),
        dtgo = getD (syn, SgmlDecl.DTGO, "["),
        dtgc = getD (syn, SgmlDecl.DTGC, "]"),
        re = #re f,
        rs = #rs f,
        space = #space f,
        sepchars = seps,
        shortrefs = sortedSr,
        reservedToCanon = resMap
      }
    end

  fun matchAt (s : string, i : int, pat : string) : bool =
    let
      val pn = String.size pat
      val sn = String.size s
      fun loop k =
        if k >= pn then true
        else if String.sub (s, i + k) = String.sub (pat, k) then loop (k + 1)
        else false
    in
      pn > 0 andalso i + pn <= sn andalso loop 0
    end

  fun inInts (x : int, xs : int list) : bool =
    case xs of
      [] => false
    | y :: rest => x = y orelse inInts (x, rest)

  fun isSChar (cs : compiled_syntax, cp : int) : bool =
    cp = #space cs orelse cp = #re cs orelse cp = #rs cs
    orelse inInts (cp, #sepchars cs)

  fun canonReserved (cs : compiled_syntax, word : string) : string =
    let val u = Ascii.toUpper word
    in
      case StringMap.find (#reservedToCanon cs, u) of
        SOME c => c
      | NONE => u
    end

  fun foldGeneral (cs : compiled_syntax, name : string) : string =
    SgmlDecl.foldGeneralName (#raw cs) name

  fun foldEntity (cs : compiled_syntax, name : string) : string =
    SgmlDecl.foldEntityName (#raw cs) name

  fun isNameStart (cs : compiled_syntax, cp : int) : bool =
    SgmlDecl.isNameStart (#raw cs, cp)

  fun isNameChar (cs : compiled_syntax, cp : int) : bool =
    SgmlDecl.isNameChar (#raw cs, cp)

  fun isDigitCp cp = cp >= 48 andalso cp <= 57

  (* Parse a character reference after CRO (`&#`) or HCRO (`&#x`):
     returns `(codePointOrFunc, nextIndex)` where negative codes denote
     function names `~1 = RE`, `~2 = RS`, `~3 = SPACE`, `~4 = TAB`. *)
  fun parseCharRef (cs : compiled_syntax, s : string, i : int, isHex : bool)
      : (int * int) option =
    let
      val n = String.size s
      val refc = #refc cs
      fun skipRefc j =
        if matchAt (s, j, refc) then j + String.size refc
        else if j < n andalso (String.sub (s, j) = #"\n" orelse String.sub (s, j) = #"\r") then
          (* ISO 8879 Clause 9.4.5: RE terminates a reference and is consumed! *)
          if String.sub (s, j) = #"\r" andalso j + 1 < n andalso String.sub (s, j + 1) = #"\n" then j + 2
          else j + 1
        else j
    in
      if isHex then
        let
          fun loop (j, acc, count) =
            if j < n then
              case Ascii.hexVal (String.sub (s, j)) of
                SOME d =>
                  let val next = if acc > 0x10FFFF then 0x110000 else acc * 16 + d
                  in loop (j + 1, next, count + 1)
                  end
              | NONE => (acc, j, count)
            else (acc, j, count)
          val (v, j, cnt) = loop (i, 0, 0)
        in
          if cnt = 0 then NONE else SOME (v, skipRefc j)
        end
      else if i < n andalso Ascii.isDigit (String.sub (s, i)) then
        let
          fun loop (j, acc) =
            if j < n andalso Ascii.isDigit (String.sub (s, j)) then
              let
                val d = Char.ord (String.sub (s, j)) - 48
                val next = if acc > 0x10FFFF then 0x110000 else acc * 10 + d
              in loop (j + 1, next)
              end
            else (acc, j)
          val (v, j) = loop (i, 0)
        in SOME (v, skipRefc j)
        end
      else if i < n andalso Ascii.isAlpha (String.sub (s, i)) then
        (* Named character reference: &#RE; &#RS; &#SPACE; &#TAB; *)
        let
          fun loop j =
            if j < n andalso Ascii.isAlphaNum (String.sub (s, j)) then loop (j + 1) else j
          val j = loop i
          val nm = Ascii.toUpper (String.substring (s, i, j - i))
          val j' = skipRefc j
        in
          if nm = "RE" then SOME (#re cs, j')
          else if nm = "RS" then SOME (#rs cs, j')
          else if nm = "SPACE" then SOME (#space cs, j')
          else
            let
              fun findExtra [] = NONE
                | findExtra ((en, _, code) :: rest) =
                    if Ascii.eqIgnoreCase (en, nm) then SOME (code, j')
                    else findExtra rest
            in findExtra (#extras (#functions (#raw cs)))
            end
        end
      else NONE
    end

  (* Read an SGML Name starting at byte `i`. *)
  fun scanName (cs : compiled_syntax, s : string, i : int) : (string * int) option =
    let
      val n = String.size s
    in
      if i >= n then NONE
      else
        let val (cp0, w0) = Utf8.next (s, i)
        in
          if not (isNameStart (cs, cp0)) then NONE
          else
            let
              fun loop j =
                if j >= n then j
                else
                  let val (cp, w) = Utf8.next (s, j)
                  in if isNameChar (cs, cp) then loop (j + w) else j
                  end
              val j = loop (i + w0)
            in SOME (String.substring (s, i, j - i), j)
            end
        end
    end

  (* Read an SGML Name Token (starts with any NameChar) starting at byte `i`. *)
  fun scanNmToken (cs : compiled_syntax, s : string, i : int) : (string * int) option =
    let
      val n = String.size s
      fun loop j =
        if j >= n then j
        else
          let val (cp, w) = Utf8.next (s, j)
          in if isNameChar (cs, cp) then loop (j + w) else j
          end
      val j = loop i
    in
      if j = i then NONE else SOME (String.substring (s, i, j - i), j)
    end
end
