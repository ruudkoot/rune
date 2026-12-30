(* ISO/IEC 19757-2 Annex C Compact Syntax (.rnc) parser, Wadler-Lindig pretty
   printer, and bidirectional .rng <-> .rnc converter (docs/plans/lib/relaxng.md, M5).

   Implements: RNG_COMPACT *)
structure RngCompact :> RNG_COMPACT =
struct
  structure A = RngAst
  structure P = Pretty

  datatype role = Keyword | Ident | Literal | Operator | Annotation | Comment

  fun mkSpan (line : int, col : int) : XmlPos.span option =
    let val pos : XmlPos.pos = {byteOffset = 0, bitOffset = 0, line = line, column = col}
    in SOME {source = NONE, startPos = pos, endPos = pos} end

  fun fail (code : string, msg : string, line : int, col : int) : 'a =
    raise A.SchemaError {code = code, message = msg, span = mkSpan (line, col)}

  fun failSp (code : string, msg : string, sp : XmlPos.span option) : 'a =
    raise A.SchemaError {code = code, message = msg, span = sp}

  (* ---- Stage 0: Annex C section 1 line normalization & \x+{H+} escape decoding ---- *)

  val maxInputBytes : int = 64 * 1024 * 1024
  val maxNestingDepth : int = 512

  (* Pre-pass: normalize CR/CRLF -> LF, validate UTF-8 & XML 1.0 chars, and
     decode Annex C section 1 \x+{H+} escapes while recording whether each output
     byte originated from a \x{H+} escape. *)
  fun decodeStage0 (raw : string) : string * bool vector =
    let
      val n = size raw
      val () =
        if n > maxInputBytes then
          fail ("RNG-LIMIT-SIZE", "Compact Syntax input exceeds maximum size (" ^ Int.toString maxInputBytes ^ " bytes)", 1, 1)
        else ()
      val buf = CharBuf.new 256
      val escFlags = DynArray.new (256, false)
      fun pushRawChar c = (CharBuf.pushChar (buf, c); DynArray.push (escFlags, false))
      fun pushEscStr s =
        let
          val m = size s
          fun go k = if k >= m then () else (CharBuf.pushChar (buf, String.sub (s, k)); DynArray.push (escFlags, true); go (k + 1))
        in go 0 end
      fun loop (i : int, line : int, col : int) : unit =
        if i >= n then ()
        else
          let val c = String.sub (raw, i)
          in
            if c = #"\r" then
              let val nextI = if i + 1 < n andalso String.sub (raw, i + 1) = #"\n" then i + 2 else i + 1
              in pushRawChar #"\n"; loop (nextI, line + 1, 1) end
            else if c = #"\n" then
              (pushRawChar #"\n"; loop (i + 1, line + 1, 1))
            else if c = #"\\" andalso i + 1 < n andalso String.sub (raw, i + 1) = #"x" then
              let
                fun skipX j =
                  if j < n andalso String.sub (raw, j) = #"x" then skipX (j + 1) else j
                val afterX = skipX (i + 1)
                val numX = afterX - (i + 1)
              in
                if afterX < n andalso String.sub (raw, afterX) = #"{" then
                  if numX = 1 then
                    let
                      fun readHex (j, acc, digits) =
                        if j >= n then
                          fail ("RNG-RNC-ESC", "Unterminated \\x{...} escape sequence", line, col)
                        else
                          let val ch = String.sub (raw, j)
                          in
                            if ch = #"}" then
                              if digits = 0 then
                                fail ("RNG-RNC-ESC", "Empty \\x{} escape sequence", line, col)
                              else (j + 1, acc)
                            else
                              case Ascii.hexVal ch of
                                SOME d =>
                                  if acc > 0x10FFFF then
                                    fail ("RNG-RNC-ESC", "Unicode escape code point out of range", line, col)
                                  else readHex (j + 1, acc * 16 + d, digits + 1)
                              | NONE =>
                                  fail ("RNG-RNC-ESC", "Invalid hex digit in \\x{...} escape", line, col)
                          end
                      val (afterEsc, cp) = readHex (afterX + 1, 0, 0)
                    in
                      if not (Utf8.isScalar cp andalso XmlName.isChar (XmlName.V1_0, cp)) then
                        fail ("RNG-RNC-ESC", "Escaped code point is not a valid XML 1.0 Char", line, col)
                      else
                        (pushEscStr (Utf8.encode cp);
                         loop (afterEsc, line, col + (afterEsc - i)))
                    end
                  else
                    (* Annex C section 1: \xx...{H+} with k >= 2 'x's reduces to k-1 'x's as literal unescaped text *)
                    let
                      fun scanHex (j, digits) =
                        if j >= n then NONE
                        else
                          let val ch = String.sub (raw, j)
                          in
                            if ch = #"}" then
                              if digits > 0 then SOME (j + 1) else NONE
                            else
                              case Ascii.hexVal ch of
                                SOME _ => scanHex (j + 1, digits + 1)
                              | NONE => NONE
                          end
                    in
                      case scanHex (afterX + 1, 0) of
                        SOME afterEsc =>
                          let
                            fun pushX 0 = ()
                              | pushX k = (pushRawChar #"x"; pushX (k - 1))
                            fun pushSlice k =
                              if k >= afterEsc then ()
                              else (pushRawChar (String.sub (raw, k)); pushSlice (k + 1))
                          in
                            pushRawChar #"\\";
                            pushX (numX - 1);
                            pushSlice afterX;
                            loop (afterEsc, line, col + (afterEsc - i))
                          end
                      | NONE =>
                          (pushRawChar c; loop (i + 1, line, col + 1))
                    end
                else
                  (pushRawChar c; loop (i + 1, line, col + 1))
              end
            else if Char.ord c >= 0x80 then
              (case Utf8.decode (raw, i) of
                 SOME (cp, w) =>
                   if not (XmlName.isChar (XmlName.V1_0, cp)) then
                     fail ("RNG-RNC-CHAR", "Invalid XML 1.0 character in Compact Syntax", line, col)
                   else
                     let
                       fun pushBytes k =
                         if k >= w then ()
                         else (pushRawChar (String.sub (raw, i + k)); pushBytes (k + 1))
                     in
                       pushBytes 0;
                       loop (i + w, line, col + 1)
                     end
               | NONE =>
                   fail ("RNG-RNC-UTF8", "Invalid UTF-8 byte sequence in Compact Syntax", line, col))
            else if c <> #"\t" andalso Char.ord c < 0x20 then
              fail ("RNG-RNC-CHAR", "Illegal control character in Compact Syntax", line, col)
            else
              (pushRawChar c; loop (i + 1, line, col + 1))
          end
      val () = loop (0, 1, 1)
    in
      (CharBuf.toString buf, DynArray.toVector escFlags)
    end

  (* ---- Lexer ---- *)

  datatype tok_kind =
      TIdent of string           (* unquoted NCName (may be keyword) *)
    | TQIdent of string          (* \NCName quoted identifier (never keyword) *)
    | TCName of string * string  (* prefix:local *)
    | TNsName of string          (* prefix:* *)
    | TLiteral of string         (* string literal (already ~-unjoined single segment) *)
    | TDocComment of string      (* coalesced ## documentation block *)
    | TLBrace | TRBrace
    | TLParen | TRParen
    | TLBrack | TRBrack
    | TComma | TAmp | TBar
    | TQuest | TStar | TPlus | TMinus
    | TEq | TBarEq | TAmpEq
    | TFollow                    (* >> *)
    | TTilde                     (* ~ *)
    | TEof

  type tok = {kind : tok_kind, line : int, col : int}

  val keywords : string list = [
    "attribute", "default", "datatypes", "div", "element", "empty",
    "external", "grammar", "include", "inherit", "list", "mixed",
    "namespace", "notAllowed", "parent", "start", "string", "text", "token"
  ]

  fun isKeyword (s : string) : bool =
    List.exists (fn k => k = s) keywords

  fun decodeUtf8At (s : string, i : int) : int * int =
    let val (cp, w) = Utf8.next (s, i)
    in (cp, i + w)
    end

  fun isNCNameStartCp (cp : int) : bool =
    cp <> 0x3A andalso XmlName.isNameStartChar cp

  fun isNCNameCharCp (cp : int) : bool =
    cp <> 0x3A andalso XmlName.isNameChar cp

  fun lex (src : string, escaped : bool vector) : tok list =
    let
      val n = size src
      fun isEsc idx = idx < Vector.length escaped andalso Vector.sub (escaped, idx)
      fun readNCName (i : int, col : int) : string * int * int =
        let
          fun loop (j, c) =
            if j >= n then (String.substring (src, i, j - i), j, c)
            else
              let val (cp, j') = decodeUtf8At (src, j)
              in
                if isNCNameCharCp cp then loop (j', c + 1)
                else (String.substring (src, i, j - i), j, c)
              end
        in
          loop (i, col)
        end

      fun readStringLit (i : int, line : int, col : int, q : char) : tok * int * int * int =
        let
          val isTriple =
            not (isEsc i) andalso i + 2 < n
            andalso String.sub (src, i + 1) = q andalso not (isEsc (i + 1))
            andalso String.sub (src, i + 2) = q andalso not (isEsc (i + 2))
        in
          if isTriple then
            let
              val buf = CharBuf.new 64
              fun pushQ 0 = ()
                | pushQ m = (CharBuf.pushChar (buf, q); pushQ (m - 1))
              fun loop (j, l, c) =
                if j >= n then
                  fail ("RNG-RNC-LEX", "Unterminated triple-quoted string literal", line, col)
                else
                  let val ch = String.sub (src, j)
                  in
                    if ch = q andalso not (isEsc j) then
                      let
                        fun countRun k =
                          if k < n andalso String.sub (src, k) = q andalso not (isEsc k) then
                            countRun (k + 1)
                          else k - j
                        val run = countRun j
                      in
                        if run < 3 then
                          (pushQ run; loop (j + run, l, c + run))
                        else if run <= 5 then
                          (pushQ (run - 3);
                           ({kind = TLiteral (CharBuf.toString buf), line = line, col = col}, j + run, l, c + run))
                        else
                          fail ("RNG-RNC-LEX", "Triple-quoted string literal cannot contain three consecutive unescaped quotes", l, c)
                      end
                    else if ch = #"\n" then
                      (CharBuf.pushChar (buf, #"\n"); loop (j + 1, l + 1, 1))
                    else
                      (CharBuf.pushChar (buf, ch); loop (j + 1, l, c + 1))
                  end
            in
              loop (i + 3, line, col + 3)
            end
          else
            let
              val buf = CharBuf.new 32
              fun loop (j, c) =
                if j >= n then
                  fail ("RNG-RNC-LEX", "Unterminated string literal", line, col)
                else
                  let val ch = String.sub (src, j)
                  in
                    if ch = q andalso not (isEsc j) then
                      ({kind = TLiteral (CharBuf.toString buf), line = line, col = col}, j + 1, line, c + 1)
                    else if ch = #"\n" andalso not (isEsc j) then
                      fail ("RNG-RNC-LEX", "Newline inside single-quoted string literal", line, c)
                    else
                      (CharBuf.pushChar (buf, ch); loop (j + 1, c + 1))
                  end
            in
              loop (i + 1, col + 1)
            end
        end

      fun readDocCommentBlock (i : int, line : int, col : int) : tok * int * int * int =
        let
          val linesRev = ref ([] : string list)
          fun readLine (j : int) : string * int * bool =
            let
              (* Skip all leading '#' after initial '##' *)
              fun skipHash k = if k < n andalso String.sub (src, k) = #"#" then skipHash (k + 1) else k
              val k0 = skipHash (j + 2)
              (* Optional single space after ## *)
              val k1 = if k0 < n andalso String.sub (src, k0) = #" " then k0 + 1 else k0
              fun toEol k = if k < n andalso String.sub (src, k) <> #"\n" then toEol (k + 1) else k
              val kEnd = toEol k1
              val text = String.substring (src, k1, kEnd - k1)
            in
              if kEnd < n andalso String.sub (src, kEnd) = #"\n" then (text, kEnd + 1, true)
              else (text, kEnd, false)
            end
          fun loop (j : int, l : int) : int * int * int =
            let
              val (txt, j', hadNl) = readLine j
              val () = linesRev := txt :: !linesRev
              val l' = if hadNl then l + 1 else l
              (* Check if next line (after spaces/tabs) also starts with ## *)
              fun skipHoriz k =
                if k < n andalso (String.sub (src, k) = #" " orelse String.sub (src, k) = #"\t") then
                  skipHoriz (k + 1)
                else k
              val kNext = skipHoriz j'
            in
              if hadNl andalso kNext + 1 < n andalso String.sub (src, kNext) = #"#"
                 andalso String.sub (src, kNext + 1) = #"#" then
                loop (kNext, l')
              else
                (j', l', if hadNl then 1 else col + (j' - i))
            end
          val (jEnd, lEnd, cEnd) = loop (i, line)
          val text = String.concatWith "\n" (List.rev (!linesRev))
        in
          ({kind = TDocComment text, line = line, col = col}, jEnd, lEnd, cEnd)
        end

      fun scan (i : int, line : int, col : int, acc : tok list) : tok list =
        if i >= n then List.rev ({kind = TEof, line = line, col = col} :: acc)
        else
          let val ch = String.sub (src, i)
          in
            if ch = #" " orelse ch = #"\t" then scan (i + 1, line, col + 1, acc)
            else if ch = #"\n" then scan (i + 1, line + 1, 1, acc)
            else if ch = #"#" then
              if i + 1 < n andalso String.sub (src, i + 1) = #"#" then
                let val (t, i', l', c') = readDocCommentBlock (i, line, col)
                in scan (i', l', c', t :: acc) end
              else
                let
                  fun toEol k = if k < n andalso String.sub (src, k) <> #"\n" then toEol (k + 1) else k
                  val k = toEol (i + 1)
                in
                  if k < n then scan (k + 1, line + 1, 1, acc)
                  else scan (k, line, col + (k - i), acc)
                end
            else if ch = #"\"" orelse ch = #"'" then
              let val (t, i', l', c') = readStringLit (i, line, col, ch)
              in scan (i', l', c', t :: acc) end
            else if ch = #"\\" then
              if i + 1 < n then
                let val (cp, _) = decodeUtf8At (src, i + 1)
                in
                  if isNCNameStartCp cp then
                    let val (id, j', c') = readNCName (i + 1, col + 1)
                    in scan (j', line, c', {kind = TQIdent id, line = line, col = col} :: acc) end
                  else
                    fail ("RNG-RNC-LEX", "Expected NCName after '\\'", line, col)
                end
              else
                fail ("RNG-RNC-LEX", "Dangling '\\' at end of Compact Syntax schema", line, col)
            else if ch = #"{" then scan (i + 1, line, col + 1, {kind = TLBrace, line = line, col = col} :: acc)
            else if ch = #"}" then scan (i + 1, line, col + 1, {kind = TRBrace, line = line, col = col} :: acc)
            else if ch = #"(" then scan (i + 1, line, col + 1, {kind = TLParen, line = line, col = col} :: acc)
            else if ch = #")" then scan (i + 1, line, col + 1, {kind = TRParen, line = line, col = col} :: acc)
            else if ch = #"[" then scan (i + 1, line, col + 1, {kind = TLBrack, line = line, col = col} :: acc)
            else if ch = #"]" then scan (i + 1, line, col + 1, {kind = TRBrack, line = line, col = col} :: acc)
            else if ch = #"," then scan (i + 1, line, col + 1, {kind = TComma, line = line, col = col} :: acc)
            else if ch = #"?" then scan (i + 1, line, col + 1, {kind = TQuest, line = line, col = col} :: acc)
            else if ch = #"*" then scan (i + 1, line, col + 1, {kind = TStar, line = line, col = col} :: acc)
            else if ch = #"+" then scan (i + 1, line, col + 1, {kind = TPlus, line = line, col = col} :: acc)
            else if ch = #"-" then scan (i + 1, line, col + 1, {kind = TMinus, line = line, col = col} :: acc)
            else if ch = #"~" then scan (i + 1, line, col + 1, {kind = TTilde, line = line, col = col} :: acc)
            else if ch = #"=" then scan (i + 1, line, col + 1, {kind = TEq, line = line, col = col} :: acc)
            else if ch = #"|" then
              if i + 1 < n andalso String.sub (src, i + 1) = #"=" then
                scan (i + 2, line, col + 2, {kind = TBarEq, line = line, col = col} :: acc)
              else
                scan (i + 1, line, col + 1, {kind = TBar, line = line, col = col} :: acc)
            else if ch = #"&" then
              if i + 1 < n andalso String.sub (src, i + 1) = #"=" then
                scan (i + 2, line, col + 2, {kind = TAmpEq, line = line, col = col} :: acc)
              else
                scan (i + 1, line, col + 1, {kind = TAmp, line = line, col = col} :: acc)
            else if ch = #">" andalso i + 1 < n andalso String.sub (src, i + 1) = #">" then
              scan (i + 2, line, col + 2, {kind = TFollow, line = line, col = col} :: acc)
            else
              let val (cp, _) = decodeUtf8At (src, i)
              in
                if isNCNameStartCp cp then
                  let val (id, j', c') = readNCName (i, col)
                  in
                    if j' < n andalso String.sub (src, j') = #":" then
                      if j' + 1 < n andalso String.sub (src, j' + 1) = #"*" then
                        scan (j' + 2, line, c' + 2, {kind = TNsName id, line = line, col = col} :: acc)
                      else if j' + 1 < n then
                        let val (cp2, _) = decodeUtf8At (src, j' + 1)
                        in
                          if isNCNameStartCp cp2 then
                            let val (loc, j'', c'') = readNCName (j' + 1, c' + 1)
                            in scan (j'', line, c'', {kind = TCName (id, loc), line = line, col = col} :: acc) end
                          else
                            fail ("RNG-RNC-LEX", "Invalid local name after ':' in '" ^ id ^ ":'", line, c')
                        end
                      else
                        fail ("RNG-RNC-LEX", "Unexpected ':' at end of input", line, c')
                    else
                      scan (j', line, c', {kind = TIdent id, line = line, col = col} :: acc)
                  end
                else
                  fail ("RNG-RNC-LEX", "Unexpected character '" ^ Char.toString ch ^ "' in Compact Syntax", line, col)
              end
          end
    in
      scan (0, 1, 1, [])
    end

  (* ---- Parser State & Environment ---- *)

  datatype ns_val = NsUri of string | NsInherit

  type env = {
    defaultNs : ns_val option,           (* NONE means implicit "" *)
    nsDecls : (string * ns_val) list,    (* reverse order; latest wins *)
    dtDecls : (string * string) list,
    baseUri : string option
  }

  fun initEnv (baseUri : string option) : env = {
    defaultNs = NONE,
    nsDecls = [("xml", NsUri XmlName.xmlNamespace)],
    dtDecls = [("xsd", XsdDatatypes.datatypesUri)],
    baseUri = baseUri
  }

  fun lookupNs (e : env, pref : string) : ns_val option =
    case List.find (fn (p, _) => p = pref) (#nsDecls e) of
      SOME (_, v) => SOME v
    | NONE => NONE

  fun lookupDt (e : env, pref : string) : string option =
    case List.find (fn (p, _) => p = pref) (#dtDecls e) of
      SOME (_, u) => SOME u
    | NONE => NONE

  fun inScopeNsOf (e : env) : (string option * string) list =
    let
      val def =
        case #defaultNs e of
          SOME (NsUri u) => if u = "" then [] else [(NONE, u)]
        | _ => []
      val pref =
        List.mapPartial (fn (p, NsUri u) => SOME (SOME p, u) | (_, NsInherit) => NONE)
          (List.rev (#nsDecls e))
    in
      def @ pref
    end

  fun defaultNsOpt (e : env) : string option =
    case #defaultNs e of
      NONE => SOME ""
    | SOME (NsUri u) => SOME u
    | SOME NsInherit => NONE

  fun metaWith (e : env, nsOpt : string option, dtOpt : string option, ann : A.annotations, line : int, col : int) : A.meta =
    {
      ns = nsOpt,
      datatypeLibrary = dtOpt,
      baseUri = #baseUri e,
      ann = ann,
      span = mkSpan (line, col)
    }

  (* Mutable token stream cursor with nesting depth guard *)
  type cursor = {toks : tok list ref, depth : int ref}

  fun peek (cur : cursor) : tok =
    case ! (#toks cur) of
      t :: _ => t
    | [] => {kind = TEof, line = 1, col = 1}

  fun peek2 (cur : cursor) : tok =
    case ! (#toks cur) of
      _ :: t :: _ => t
    | _ => {kind = TEof, line = 1, col = 1}

  fun bump (cur : cursor) : tok =
    case ! (#toks cur) of
      t :: rest => (#toks cur := rest; t)
    | [] => {kind = TEof, line = 1, col = 1}

  fun withDepth (cur : cursor, f : unit -> 'a) : 'a =
    let
      val d = ! (#depth cur) + 1
    in
      if d > maxNestingDepth then
        let val t = peek cur
        in fail ("RNG-LIMIT-DEPTH", "Compact Syntax nesting depth exceeds maximum (" ^ Int.toString maxNestingDepth ^ ")", #line t, #col t) end
      else
        let
          val () = #depth cur := d
          val res = f ()
            handle ex => (#depth cur := d - 1; raise ex)
          val () = #depth cur := d - 1
        in
          res
        end
    end

  fun expect (cur : cursor, want : tok_kind, desc : string) : tok =
    let val t = peek cur
    in
      if #kind t = want then bump cur
      else fail ("RNG-RNC-SYN", "Expected " ^ desc, #line t, #col t)
    end

  fun isKw (t : tok, kw : string) : bool =
    case #kind t of
      TIdent s => s = kw
    | _ => false

  fun parseLiteral (cur : cursor) : string =
    let
      val t = peek cur
      val s0 =
        case #kind t of
          TLiteral s => (ignore (bump cur); s)
        | _ => fail ("RNG-RNC-SYN", "Expected string literal", #line t, #col t)
      fun loop acc =
        case #kind (peek cur) of
          TTilde =>
            let
              val _ = bump cur
              val t2 = peek cur
            in
              case #kind t2 of
                TLiteral s2 => (ignore (bump cur); loop (s2 :: acc))
              | _ => fail ("RNG-RNC-SYN", "Expected string literal after '~'", #line t2, #col t2)
            end
        | _ => String.concat (List.rev acc)
    in
      loop [s0]
    end

  fun parseIdent (cur : cursor) : string * tok =
    let val t = peek cur
    in
      case #kind t of
        TQIdent s => (ignore (bump cur); (s, t))
      | TIdent s =>
          if isKeyword s then
            fail ("RNG-RNC-SYN", "Keyword '" ^ s ^ "' cannot be used as identifier without '\\'", #line t, #col t)
          else (ignore (bump cur); (s, t))
      | _ => fail ("RNG-RNC-SYN", "Expected identifier", #line t, #col t)
    end

  fun parseIdentOrKw (cur : cursor) : string * tok =
    let val t = peek cur
    in
      case #kind t of
        TQIdent s => (ignore (bump cur); (s, t))
      | TIdent s => (ignore (bump cur); (s, t))
      | _ => fail ("RNG-RNC-SYN", "Expected identifier or keyword", #line t, #col t)
    end

  (* ---- Declarations Preamble ---- *)

  fun parseDecls (cur : cursor, baseUri : string option) : env =
    let
      val defNsRef = ref (NONE : ns_val option)
      val defDeclared = ref false
      val nsMapRef = ref (StringMap.insert (StringMap.empty, "xml", NsUri XmlName.xmlNamespace))
      val nsDeclsRev = ref ([("xml", NsUri XmlName.xmlNamespace)])
      val dtMapRef = ref (StringMap.insert (StringMap.empty, "xsd", XsdDatatypes.datatypesUri))
      val dtDeclsRev = ref ([("xsd", XsdDatatypes.datatypesUri)])
      val explicitNsSet = ref StringSet.empty
      val explicitDtSet = ref StringSet.empty

      fun parseNsVal () : ns_val =
        let val t = peek cur
        in
          if isKw (t, "inherit") then (ignore (bump cur); NsInherit)
          else NsUri (parseLiteral cur)
        end

      fun bindNs (pref : string, v : ns_val, line : int, col : int) =
        let
          val () =
            if pref = "xmlns" then
              fail ("RNG-RNC-DECL", "Cannot declare namespace prefix 'xmlns'", line, col)
            else if pref = "xml" then
              (case v of
                 NsUri u =>
                   if u = XmlName.xmlNamespace then ()
                   else fail ("RNG-RNC-DECL", "Prefix 'xml' must be bound to XML namespace", line, col)
               | NsInherit => fail ("RNG-RNC-DECL", "Prefix 'xml' cannot be bound to 'inherit'", line, col))
            else
              (case v of
                 NsUri u =>
                   if u = XmlName.xmlNamespace then
                     fail ("RNG-RNC-DECL", "Only prefix 'xml' may be bound to XML namespace", line, col)
                   else if u = XmlName.xmlnsNamespace orelse u = "http://www.w3.org/2000/xmlns" then
                     fail ("RNG-RNC-DECL", "Cannot bind prefix to xmlns namespace", line, col)
                   else ()
               | NsInherit => ())
          val () =
            if StringSet.member (!explicitNsSet, pref) then
              fail ("RNG-RNC-DECL", "Duplicate namespace declaration for prefix '" ^ pref ^ "'", line, col)
            else explicitNsSet := StringSet.add (!explicitNsSet, pref)
          val () = nsMapRef := StringMap.insert (!nsMapRef, pref, v)
          val () = nsDeclsRev := (pref, v) :: !nsDeclsRev
        in
          ()
        end

      fun loop () =
        let val t = peek cur
        in
          if isKw (t, "default") then
            let
              val _ = bump cur
              val tNs = peek cur
              val () =
                if isKw (tNs, "namespace") then ignore (bump cur)
                else fail ("RNG-RNC-DECL", "Expected 'namespace' after 'default'", #line tNs, #col tNs)
              val () =
                if !defDeclared then
                  fail ("RNG-RNC-DECL", "Duplicate 'default namespace' declaration", #line t, #col t)
                else defDeclared := true
              val prefOpt =
                case #kind (peek cur) of
                  TEq => (ignore (bump cur); NONE)
                | _ =>
                    let
                      val (p, tp) = parseIdentOrKw cur
                      val _ = expect (cur, TEq, "'='")
                    in
                      SOME (p, #line tp, #col tp)
                    end
              val v = parseNsVal ()
              val () = defNsRef := SOME v
              val () =
                case prefOpt of
                  NONE => ()
                | SOME (p, pl, pc) => bindNs (p, v, pl, pc)
            in
              loop ()
            end
          else if isKw (t, "namespace") then
            let
              val _ = bump cur
              val (p, tp) = parseIdentOrKw cur
              val _ = expect (cur, TEq, "'='")
              val v = parseNsVal ()
              val () = bindNs (p, v, #line tp, #col tp)
            in
              loop ()
            end
          else if isKw (t, "datatypes") then
            let
              val _ = bump cur
              val (p, tp) = parseIdentOrKw cur
              val _ = expect (cur, TEq, "'='")
              val u = parseLiteral cur
              val () =
                if StringSet.member (!explicitDtSet, p) then
                  fail ("RNG-RNC-DECL", "Duplicate datatypes declaration for '" ^ p ^ "'", #line tp, #col tp)
                else explicitDtSet := StringSet.add (!explicitDtSet, p)
              val () = dtMapRef := StringMap.insert (!dtMapRef, p, u)
              val () = dtDeclsRev := (p, u) :: !dtDeclsRev
            in
              loop ()
            end
          else ()
        end

      val () = loop ()
    in
      {
        defaultNs = !defNsRef,
        nsDecls = !nsDeclsRev,
        dtDecls = !dtDeclsRev,
        baseUri = baseUri
      }
    end

  (* ---- Annotations (`##`, `[...]`, `>>`) ---- *)

  fun annAttrKey (q : XmlName.qname) : string =
    Option.getOpt (#uri q, "") ^ "\000" ^ #localName q

  fun resolveAnnQName (e : env, isAttr : bool, topLevel : bool, cur : cursor) : XmlName.qname =
    let val t = peek cur
    in
      case #kind t of
        TCName (p, loc) =>
          (ignore (bump cur);
           case lookupNs (e, p) of
             SOME (NsUri u) =>
               if topLevel andalso u = A.rngNamespace then
                 fail ("RNG-RNC-ANN", "Top-level annotation must not use RELAX NG namespace", #line t, #col t)
               else if u = "" then
                 fail ("RNG-RNC-ANN", "Annotation prefix '" ^ p ^ "' bound to empty namespace", #line t, #col t)
               else {uri = SOME u, localName = loc, prefix = SOME p}
           | SOME NsInherit =>
               fail ("RNG-RNC-ANN", "Annotation prefix '" ^ p ^ "' cannot use 'inherit'", #line t, #col t)
           | NONE =>
               fail ("RNG-RNC-ANN", "Undeclared namespace prefix '" ^ p ^ "' in annotation", #line t, #col t))
      | TIdent s =>
          if isAttr andalso topLevel then
            fail ("RNG-RNC-ANN", "Annotation attribute '" ^ s ^ "' must have a namespace prefix", #line t, #col t)
          else (ignore (bump cur); {uri = NONE, localName = s, prefix = NONE})
      | TQIdent s =>
          if isAttr andalso topLevel then
            fail ("RNG-RNC-ANN", "Annotation attribute '" ^ s ^ "' must have a namespace prefix", #line t, #col t)
          else (ignore (bump cur); {uri = NONE, localName = s, prefix = NONE})
      | _ => fail ("RNG-RNC-ANN", "Expected annotation name", #line t, #col t)
    end

  fun parseAnnotationElement (e : env, topLevel : bool, cur : cursor) : A.annotation_node =
    withDepth (cur, fn () =>
      let
        val q = resolveAnnQName (e, false, topLevel, cur)
        val _ = expect (cur, TLBrack, "'['")
        val (attrs, children) = parseAnnElementContent (e, cur)
        val _ = expect (cur, TRBrack, "']'")
      in
        A.AnnElement {name = q, attrs = attrs, children = children}
      end)

  and parseAnnElementContent (e : env, cur : cursor) : A.annotation_attr list * A.annotation_node list =
    let
      val attrsRev = ref ([] : A.annotation_attr list)
      val seenAttrs = ref StringSet.empty
      val elemsRev = ref ([] : A.annotation_node list)
      fun loop () =
        let val t = peek cur
        in
          case #kind t of
            TRBrack => ()
          | TLiteral _ =>
              let val s = parseLiteral cur
              in elemsRev := A.AnnText s :: !elemsRev; loop () end
          | _ =>
              if #kind (peek2 cur) = TEq then
                let
                  val q = resolveAnnQName (e, true, false, cur)
                  val ak = annAttrKey q
                  val () =
                    if StringSet.member (!seenAttrs, ak) then
                      fail ("RNG-RNC-ANN", "Duplicate annotation attribute '" ^ #localName q ^ "'", #line t, #col t)
                    else seenAttrs := StringSet.add (!seenAttrs, ak)
                  val _ = bump cur (* = *)
                  val v = parseLiteral cur
                in
                  attrsRev := {name = q, value = v} :: !attrsRev;
                  loop ()
                end
              else
                let val child = parseAnnotationElement (e, false, cur)
                in elemsRev := child :: !elemsRev; loop () end
        end
      val () = loop ()
    in
      (List.rev (!attrsRev), List.rev (!elemsRev))
    end

  fun parseLeadAnnotations (e : env, cur : cursor) : A.annotations =
    let
      val docsRev = ref ([] : string list)
      val attrsRev = ref ([] : A.annotation_attr list)
      val seenAttrs = ref StringSet.empty
      val elemsRev = ref ([] : A.annotation_node list)
      fun collectDocs () =
        case #kind (peek cur) of
          TDocComment txt => (ignore (bump cur); docsRev := txt :: !docsRev; collectDocs ())
        | _ => ()
      val () = collectDocs ()
      val () =
        case #kind (peek cur) of
          TLBrack =>
            let
              val _ = bump cur
              fun loop () =
                let val t = peek cur
                in
                  case #kind t of
                    TRBrack => ignore (bump cur)
                  | _ =>
                      if #kind (peek2 cur) = TEq then
                        let
                          val q = resolveAnnQName (e, true, true, cur)
                          val ak = annAttrKey q
                          val () =
                            if StringSet.member (!seenAttrs, ak) then
                              fail ("RNG-RNC-ANN", "Duplicate annotation attribute '" ^ #localName q ^ "'", #line t, #col t)
                            else seenAttrs := StringSet.add (!seenAttrs, ak)
                          val _ = bump cur (* = *)
                          val v = parseLiteral cur
                        in
                          attrsRev := {name = q, value = v} :: !attrsRev;
                          loop ()
                        end
                      else
                        let val el = parseAnnotationElement (e, true, cur)
                        in elemsRev := el :: !elemsRev; loop () end
                end
            in
              loop ()
            end
        | _ => ()
    in
      {
        docComments = List.rev (!docsRev),
        attrs = List.rev (!attrsRev),
        elems = List.rev (!elemsRev),
        followElems = []
      }
    end

  fun parseFollowAnnotations (e : env, cur : cursor) : A.annotation_node list =
    let
      fun loop acc =
        case #kind (peek cur) of
          TFollow =>
            let
              val _ = bump cur
              val el = parseAnnotationElement (e, true, cur)
            in
              loop (el :: acc)
            end
        | _ => List.rev acc
    in
      loop []
    end

  fun attachFollowToMeta (m : A.meta, flw : A.annotation_node list) : A.meta =
    if null flw then m
    else
      let val a = #ann m
      in
        {
          ns = #ns m,
          datatypeLibrary = #datatypeLibrary m,
          baseUri = #baseUri m,
          ann = {
            docComments = #docComments a,
            attrs = #attrs a,
            elems = #elems a,
            followElems = #followElems a @ flw
          },
          span = #span m
        }
      end

  fun mergeAnn (a1 : A.annotations, a2 : A.annotations) : A.annotations =
    {
      docComments = #docComments a1 @ #docComments a2,
      attrs = #attrs a1 @ #attrs a2,
      elems = #elems a1 @ #elems a2,
      followElems = #followElems a1 @ #followElems a2
    }

  (* ---- Name Class Parser ---- *)

  fun resolveNsPrefix (e : env, pref : string, line : int, col : int) : string option =
    case lookupNs (e, pref) of
      SOME (NsUri u) => SOME u
    | SOME NsInherit => NONE
    | NONE => fail ("RNG-RNC-NS", "Undeclared namespace prefix '" ^ pref ^ "'", line, col)

  fun parseNameClass (e : env, isAttr : bool, cur : cursor) : A.name_class =
    let
      val first = parseInnerNameClass (e, isAttr, cur)
      fun loop acc =
        case #kind (peek cur) of
          TBar =>
            let
              val _ = bump cur
              val next = parseInnerNameClass (e, isAttr, cur)
            in
              loop (next :: acc)
            end
        | _ =>
            (case List.rev acc of
               [single] => single
             | many => A.NcChoice (many, A.emptyMeta))
    in
      loop [first]
    end

  and parseInnerNameClass (e : env, isAttr : bool, cur : cursor) : A.name_class =
    withDepth (cur, fn () =>
      let
        val ann = parseLeadAnnotations (e, cur)
        val t = peek cur
        val nc =
          case #kind t of
            TLParen =>
              let
                val _ = bump cur
                val inner = parseNameClass (e, isAttr, cur)
                val _ = expect (cur, TRParen, "')'")
              in
                inner
              end
          | TStar =>
              let
                val _ = bump cur
                val exc =
                  case #kind (peek cur) of
                    TMinus => (ignore (bump cur); SOME (parseExceptNameClass (e, isAttr, cur)))
                  | _ => NONE
                val m = metaWith (e, NONE, NONE, ann, #line t, #col t)
              in
                A.NcAnyName {except = exc, meta = m}
              end
          | TNsName pref =>
              let
                val _ = bump cur
                val nsOpt = resolveNsPrefix (e, pref, #line t, #col t)
                val exc =
                  case #kind (peek cur) of
                    TMinus => (ignore (bump cur); SOME (parseExceptNameClass (e, isAttr, cur)))
                  | _ => NONE
                val m = metaWith (e, nsOpt, NONE, ann, #line t, #col t)
              in
                A.NcNsName {except = exc, meta = m}
              end
          | TCName (pref, loc) =>
              let
                val _ = bump cur
                val nsOpt = resolveNsPrefix (e, pref, #line t, #col t)
                val m = metaWith (e, nsOpt, NONE, ann, #line t, #col t)
              in
                A.NcName {qnameRaw = loc, inScopeNs = inScopeNsOf e, fromAttrShorthand = false, meta = m}
              end
          | _ =>
              let
                val (loc, tok) = parseIdentOrKw cur
                val nsOpt = if isAttr then SOME "" else defaultNsOpt e
                val m = metaWith (e, nsOpt, NONE, ann, #line tok, #col tok)
              in
                A.NcName {qnameRaw = loc, inScopeNs = inScopeNsOf e, fromAttrShorthand = false, meta = m}
              end
        val flw = parseFollowAnnotations (e, cur)
      in
        if null flw then nc
        else
          case nc of
            A.NcName r => A.NcName {qnameRaw = #qnameRaw r, inScopeNs = #inScopeNs r,
                                    fromAttrShorthand = #fromAttrShorthand r,
                                    meta = attachFollowToMeta (#meta r, flw)}
          | A.NcAnyName r => A.NcAnyName {except = #except r, meta = attachFollowToMeta (#meta r, flw)}
          | A.NcNsName r => A.NcNsName {except = #except r, meta = attachFollowToMeta (#meta r, flw)}
          | A.NcChoice (ncs, m) => A.NcChoice (ncs, attachFollowToMeta (m, flw))
      end)

  and parseExceptNameClass (e : env, isAttr : bool, cur : cursor) : A.name_class =
    parseInnerNameClass (e, isAttr, cur)

  (* ---- Pattern & Grammar Parser ---- *)

  fun attachFollowToPat (p : A.pattern, flw : A.annotation_node list) : A.pattern =
    if null flw then p
    else
      case p of
        A.PElement r => A.PElement {nameClass = #nameClass r, body = #body r, meta = attachFollowToMeta (#meta r, flw)}
      | A.PAttribute r => A.PAttribute {nameClass = #nameClass r, body = #body r, meta = attachFollowToMeta (#meta r, flw)}
      | A.PGroup (ps, m) => A.PGroup (ps, attachFollowToMeta (m, flw))
      | A.PInterleave (ps, m) => A.PInterleave (ps, attachFollowToMeta (m, flw))
      | A.PChoice (ps, m) => A.PChoice (ps, attachFollowToMeta (m, flw))
      | A.POptional (ps, m) => A.POptional (ps, attachFollowToMeta (m, flw))
      | A.PZeroOrMore (ps, m) => A.PZeroOrMore (ps, attachFollowToMeta (m, flw))
      | A.POneOrMore (ps, m) => A.POneOrMore (ps, attachFollowToMeta (m, flw))
      | A.PList (ps, m) => A.PList (ps, attachFollowToMeta (m, flw))
      | A.PMixed (ps, m) => A.PMixed (ps, attachFollowToMeta (m, flw))
      | A.PRef r => A.PRef {name = #name r, meta = attachFollowToMeta (#meta r, flw)}
      | A.PParentRef r => A.PParentRef {name = #name r, meta = attachFollowToMeta (#meta r, flw)}
      | A.PEmpty m => A.PEmpty (attachFollowToMeta (m, flw))
      | A.PText m => A.PText (attachFollowToMeta (m, flw))
      | A.PNotAllowed m => A.PNotAllowed (attachFollowToMeta (m, flw))
      | A.PValue r => A.PValue {typeName = #typeName r, value = #value r, inScopeNs = #inScopeNs r,
                                meta = attachFollowToMeta (#meta r, flw)}
      | A.PData r => A.PData {typeName = #typeName r, params = #params r, except = #except r,
                              inScopeNs = #inScopeNs r, meta = attachFollowToMeta (#meta r, flw)}
      | A.PExternalRef r => A.PExternalRef {href = #href r, meta = attachFollowToMeta (#meta r, flw)}
      | A.PGrammar r => A.PGrammar {components = #components r, meta = attachFollowToMeta (#meta r, flw)}

  fun parseInheritOpt (e : env, cur : cursor) : string option =
    if isKw (peek cur, "inherit") then
      let
        val _ = bump cur
        val _ = expect (cur, TEq, "'='")
        val (pref, tp) = parseIdentOrKw cur
      in
        resolveNsPrefix (e, pref, #line tp, #col tp)
      end
    else defaultNsOpt e

  fun parseDatatypeName (e : env, cur : cursor) : (string * string) * tok =
    let val t = peek cur
    in
      case #kind t of
        TCName (pref, loc) =>
          (ignore (bump cur);
           case lookupDt (e, pref) of
             SOME u => ((u, loc), t)
           | NONE => fail ("RNG-RNC-DT", "Undeclared datatype library prefix '" ^ pref ^ "'", #line t, #col t))
      | TIdent "string" => (ignore (bump cur); (("", "string"), t))
      | TIdent "token" => (ignore (bump cur); (("", "token"), t))
      | _ => fail ("RNG-RNC-DT", "Expected datatype name", #line t, #col t)
    end

  fun parseParams (e : env, cur : cursor) : (string * string * A.meta) list =
    let
      val _ = expect (cur, TLBrace, "'{'")
      fun loop acc =
        case #kind (peek cur) of
          TRBrace => (ignore (bump cur); List.rev acc)
        | _ =>
            let
              val ann = parseLeadAnnotations (e, cur)
              val (pname, pt) = parseIdentOrKw cur
              val _ = expect (cur, TEq, "'='")
              val pval = parseLiteral cur
              val pm = metaWith (e, NONE, NONE, ann, #line pt, #col pt)
            in
              loop ((pname, pval, pm) :: acc)
            end
    in
      loop []
    end

  fun parsePattern (e : env, cur : cursor) : A.pattern =
    let
      val first = parseParticle (e, cur)
      fun checkNoMixedOp (expectedOp : tok_kind) =
        let val t = peek cur
        in
          case #kind t of
            TComma => if expectedOp <> TComma then fail ("RNG-RNC-SYN", "Cannot mix ',' with other operators without parentheses", #line t, #col t) else ()
          | TAmp => if expectedOp <> TAmp then fail ("RNG-RNC-SYN", "Cannot mix '&' with other operators without parentheses", #line t, #col t) else ()
          | TBar => if expectedOp <> TBar then fail ("RNG-RNC-SYN", "Cannot mix '|' with other operators without parentheses", #line t, #col t) else ()
          | _ => ()
        end
      fun collectSame (opKind : tok_kind, ctor : A.pattern list * A.meta -> A.pattern) : A.pattern =
        let
          val t0 = peek cur
          fun loop acc =
            if #kind (peek cur) = opKind then
              let
                val _ = bump cur
                val next = parseParticle (e, cur)
              in
                loop (next :: acc)
              end
            else
              let
                val () = checkNoMixedOp opKind
                val m = metaWith (e, NONE, NONE, A.emptyAnnotations, #line t0, #col t0)
              in
                ctor (List.rev acc, m)
              end
        in
          loop [first]
        end
    in
      case #kind (peek cur) of
        TComma => collectSame (TComma, A.PGroup)
      | TAmp => collectSame (TAmp, A.PInterleave)
      | TBar => collectSame (TBar, A.PChoice)
      | _ => first
    end

  and parseParticle (e : env, cur : cursor) : A.pattern =
    let
      val p0 = parsePrimary (e, cur)
      val t = peek cur
      val p1 =
        case #kind t of
          TQuest => (ignore (bump cur); A.POptional ([p0], metaWith (e, NONE, NONE, A.emptyAnnotations, #line t, #col t)))
        | TStar => (ignore (bump cur); A.PZeroOrMore ([p0], metaWith (e, NONE, NONE, A.emptyAnnotations, #line t, #col t)))
        | TPlus => (ignore (bump cur); A.POneOrMore ([p0], metaWith (e, NONE, NONE, A.emptyAnnotations, #line t, #col t)))
        | _ => p0
      (* Annex C forbids chaining postfix quantifiers without parens: e.g. a?? *)
      val tNext = peek cur
      val () =
        case #kind tNext of
          TQuest => fail ("RNG-RNC-SYN", "Repeated postfix quantifier requires parentheses", #line tNext, #col tNext)
        | TStar => fail ("RNG-RNC-SYN", "Repeated postfix quantifier requires parentheses", #line tNext, #col tNext)
        | TPlus => fail ("RNG-RNC-SYN", "Repeated postfix quantifier requires parentheses", #line tNext, #col tNext)
        | _ => ()
      val flw = parseFollowAnnotations (e, cur)
    in
      attachFollowToPat (p1, flw)
    end

  and parsePrimary (e : env, cur : cursor) : A.pattern =
    withDepth (cur, fn () =>
      let
        val ann = parseLeadAnnotations (e, cur)
        val t = peek cur
      in
        case #kind t of
          TLParen =>
            let
              val _ = bump cur
              val p = parsePattern (e, cur)
              val _ = expect (cur, TRParen, "')'")
            in
              if null (#docComments ann) andalso null (#attrs ann) andalso null (#elems ann) then p
              else
                (* Attach leading annotations to parenthesized pattern *)
                let val m0 = A.patternMeta p
                    val m' = {ns = #ns m0, datatypeLibrary = #datatypeLibrary m0, baseUri = #baseUri m0,
                              ann = mergeAnn (ann, #ann m0), span = #span m0}
                in A.PGroup ([p], m') end
            end
        | TLiteral _ =>
            let
              val v = parseLiteral cur
              val m = metaWith (e, NONE, SOME "", ann, #line t, #col t)
            in
              A.PValue {typeName = SOME "token", value = v, inScopeNs = inScopeNsOf e, meta = m}
            end
        | TCName _ =>
            let
              val ((dtUri, tyName), dtTok) = parseDatatypeName (e, cur)
              val m = metaWith (e, NONE, SOME dtUri, ann, #line dtTok, #col dtTok)
            in
              case #kind (peek cur) of
                TLiteral _ =>
                  let val v = parseLiteral cur
                  in A.PValue {typeName = SOME tyName, value = v, inScopeNs = inScopeNsOf e, meta = m} end
              | _ =>
                  let
                    val params =
                      case #kind (peek cur) of
                        TLBrace => parseParams (e, cur)
                      | _ => []
                    val exc =
                      case #kind (peek cur) of
                        TMinus => (ignore (bump cur); SOME (parsePrimary (e, cur)))
                      | _ => NONE
                  in
                    A.PData {typeName = tyName, params = params, except = exc, inScopeNs = inScopeNsOf e, meta = m}
                  end
            end
        | TQIdent id =>
            (ignore (bump cur);
             A.PRef {name = id, meta = metaWith (e, NONE, NONE, ann, #line t, #col t)})
        | TIdent kw =>
            if kw = "element" then
              let
                val _ = bump cur
                val nc = parseNameClass (e, false, cur)
                val _ = expect (cur, TLBrace, "'{'")
                val body = parsePattern (e, cur)
                val _ = expect (cur, TRBrace, "'}'")
                val m = metaWith (e, NONE, NONE, ann, #line t, #col t)
              in
                A.PElement {nameClass = nc, body = [body], meta = m}
              end
            else if kw = "attribute" then
              let
                val _ = bump cur
                val nc = parseNameClass (e, true, cur)
                val _ = expect (cur, TLBrace, "'{'")
                val body = parsePattern (e, cur)
                val _ = expect (cur, TRBrace, "'}'")
                val m = metaWith (e, NONE, NONE, ann, #line t, #col t)
              in
                A.PAttribute {nameClass = nc, body = SOME body, meta = m}
              end
            else if kw = "list" then
              let
                val _ = bump cur
                val _ = expect (cur, TLBrace, "'{'")
                val body = parsePattern (e, cur)
                val _ = expect (cur, TRBrace, "'}'")
              in
                A.PList ([body], metaWith (e, NONE, NONE, ann, #line t, #col t))
              end
            else if kw = "mixed" then
              let
                val _ = bump cur
                val _ = expect (cur, TLBrace, "'{'")
                val body = parsePattern (e, cur)
                val _ = expect (cur, TRBrace, "'}'")
              in
                A.PMixed ([body], metaWith (e, NONE, NONE, ann, #line t, #col t))
              end
            else if kw = "empty" then
              (ignore (bump cur); A.PEmpty (metaWith (e, NONE, NONE, ann, #line t, #col t)))
            else if kw = "text" then
              (ignore (bump cur); A.PText (metaWith (e, NONE, NONE, ann, #line t, #col t)))
            else if kw = "notAllowed" then
              (ignore (bump cur); A.PNotAllowed (metaWith (e, NONE, NONE, ann, #line t, #col t)))
            else if kw = "string" orelse kw = "token" then
              let
                val _ = bump cur
                val m = metaWith (e, NONE, SOME "", ann, #line t, #col t)
              in
                case #kind (peek cur) of
                  TLiteral _ =>
                    let val v = parseLiteral cur
                    in A.PValue {typeName = SOME kw, value = v, inScopeNs = inScopeNsOf e, meta = m} end
                | _ =>
                    let
                      val params =
                        case #kind (peek cur) of
                          TLBrace => parseParams (e, cur)
                        | _ => []
                      val exc =
                        case #kind (peek cur) of
                          TMinus => (ignore (bump cur); SOME (parsePrimary (e, cur)))
                        | _ => NONE
                    in
                      A.PData {typeName = kw, params = params, except = exc, inScopeNs = inScopeNsOf e, meta = m}
                    end
              end
            else if kw = "parent" then
              let
                val _ = bump cur
                val (id, _) = parseIdent cur
              in
                A.PParentRef {name = id, meta = metaWith (e, NONE, NONE, ann, #line t, #col t)}
              end
            else if kw = "external" then
              let
                val _ = bump cur
                val href = parseLiteral cur
                val nsOpt = parseInheritOpt (e, cur)
              in
                A.PExternalRef {href = href, meta = metaWith (e, nsOpt, NONE, ann, #line t, #col t)}
              end
            else if kw = "grammar" then
              let
                val _ = bump cur
                val _ = expect (cur, TLBrace, "'{'")
                val comps = parseGrammarContents (e, false, cur)
                val _ = expect (cur, TRBrace, "'}'")
              in
                A.PGrammar {components = comps, meta = metaWith (e, defaultNsOpt e, NONE, ann, #line t, #col t)}
              end
            else if isKeyword kw then
              fail ("RNG-RNC-SYN", "Unexpected keyword '" ^ kw ^ "' where pattern expected", #line t, #col t)
            else
              (ignore (bump cur);
               A.PRef {name = kw, meta = metaWith (e, NONE, NONE, ann, #line t, #col t)})
        | _ => fail ("RNG-RNC-SYN", "Unexpected token where pattern expected", #line t, #col t)
      end)

  and parseAssignOp (cur : cursor) : A.combine option =
    let val t = peek cur
    in
      case #kind t of
        TEq => (ignore (bump cur); NONE)
      | TBarEq => (ignore (bump cur); SOME A.CombineChoice)
      | TAmpEq => (ignore (bump cur); SOME A.CombineInterleave)
      | _ => fail ("RNG-RNC-SYN", "Expected '=', '|=', or '&='", #line t, #col t)
    end

  and parseGrammarContents (e : env, inInclude : bool, cur : cursor) : A.grammar_content list =
    withDepth (cur, fn () =>
      let
        fun loop acc =
          case #kind (peek cur) of
            TRBrace => List.rev acc
          | TEof => List.rev acc
          | _ =>
              let
                val ann = parseLeadAnnotations (e, cur)
                val t = peek cur
              in
                if isKw (t, "start") then
                  let
                    val _ = bump cur
                    val comb = parseAssignOp cur
                    val body = parsePattern (e, cur)
                    val m = metaWith (e, NONE, NONE, ann, #line t, #col t)
                  in
                    loop (A.GStart {combine = comb, body = body, meta = m} :: acc)
                  end
                else if isKw (t, "div") then
                  let
                    val _ = bump cur
                    val _ = expect (cur, TLBrace, "'{'")
                    val comps = parseGrammarContents (e, inInclude, cur)
                    val _ = expect (cur, TRBrace, "'}'")
                    val m = metaWith (e, NONE, NONE, ann, #line t, #col t)
                  in
                    loop (A.GDiv {components = comps, meta = m} :: acc)
                  end
                else if isKw (t, "include") then
                  if inInclude then
                    fail ("RNG-RNC-SYN", "'include' cannot appear inside an 'include' override block", #line t, #col t)
                  else
                    let
                      val _ = bump cur
                      val href = parseLiteral cur
                      val nsOpt = parseInheritOpt (e, cur)
                      val overrides =
                        case #kind (peek cur) of
                          TLBrace =>
                            let
                              val _ = bump cur
                              val cs = parseGrammarContents (e, true, cur)
                              val _ = expect (cur, TRBrace, "'}'")
                            in cs end
                        | _ => []
                      val m = metaWith (e, nsOpt, NONE, ann, #line t, #col t)
                    in
                      loop (A.GInclude {href = href, overrides = overrides, meta = m} :: acc)
                    end
                else if #kind (peek2 cur) = TLBrack then
                  (* Standalone annotationElement directly inside grammar / div / include *)
                  (ignore (parseAnnotationElement (e, true, cur)); loop acc)
                else
                  let
                    val (id, idTok) = parseIdent cur
                    val comb = parseAssignOp cur
                    val body = parsePattern (e, cur)
                    val m = metaWith (e, NONE, NONE, ann, #line idTok, #col idTok)
                  in
                    loop (A.GDefine {name = id, combine = comb, body = [body], meta = m} :: acc)
                  end
              end
      in
        loop []
      end)

  (* Look ahead past leading annotations to decide whether top-level body is
     grammarContent* (start / div / include / ident (= | |= | &=)) or a single pattern. *)
  fun looksLikeTopGrammar (toks : tok list) : bool =
    let
      fun skipAnn (t :: rest) =
            (case #kind t of
               TDocComment _ => skipAnn rest
             | TLBrack =>
                 let
                   fun skipBrack (0, ts) = ts
                     | skipBrack (_, []) = []
                     | skipBrack (d, x :: xs) =
                         case #kind x of
                           TLBrack => skipBrack (d + 1, xs)
                         | TRBrack => skipBrack (d - 1, xs)
                         | _ => skipBrack (d, xs)
                 in
                   skipAnn (skipBrack (1, rest))
                 end
             | _ => t :: rest)
        | skipAnn [] = []
    in
      case skipAnn toks of
        t1 :: rest =>
          if isKw (t1, "start") orelse isKw (t1, "div") orelse isKw (t1, "include") then true
          else
            (case (#kind t1, rest) of
               (TIdent s, t2 :: _) =>
                 not (isKeyword s) andalso (#kind t2 = TEq orelse #kind t2 = TBarEq orelse #kind t2 = TAmpEq)
             | (TQIdent _, t2 :: _) =>
                 #kind t2 = TEq orelse #kind t2 = TBarEq orelse #kind t2 = TAmpEq
             | _ => false)
      | [] => false
    end

  fun parseString {baseUri : string option} (raw : string) : A.schema_doc =
    let
      val (decoded, escFlags) = decodeStage0 raw
      val toks = lex (decoded, escFlags)
      val cur : cursor = {toks = ref toks, depth = ref 0}
      val e = parseDecls (cur, baseUri)
      val pat =
        if looksLikeTopGrammar (! (#toks cur)) then
          let
            val comps = parseGrammarContents (e, false, cur)
            val m = metaWith (e, defaultNsOpt e, NONE, A.emptyAnnotations, 1, 1)
          in
            A.PGrammar {components = comps, meta = m}
          end
        else
          let
            val p = parsePattern (e, cur)
            (* Annex C forbids following annotations (>> ...) directly on the top-level pattern! *)
            val () =
              if not (null (#followElems (#ann (A.patternMeta p)))) then
                failSp ("RNG-RNC-ANN", "Top-level pattern cannot have following annotations", #span (A.patternMeta p))
              else ()
          in
            p
          end
      val tEnd = peek cur
      val () =
        case #kind tEnd of
          TEof => ()
        | _ => fail ("RNG-RNC-SYN", "Unexpected trailing token at end of Compact Syntax schema", #line tEnd, #col tEnd)
      val nsList =
        List.mapPartial (fn (p, NsUri u) =>
          if p = "xml" then NONE else SOME (p, u)
        | _ => NONE) (List.rev (#nsDecls e))
      val dtList =
        List.filter (fn (p, u) => not (p = "xsd" andalso u = XsdDatatypes.datatypesUri)) (List.rev (#dtDecls e))
    in
      {
        defaultNs = defaultNsOpt e,
        namespaces = nsList,
        datatypes = dtList,
        baseUri = baseUri,
        pattern = pat
      }
    end

  fun parseFile (path : string) : A.schema_doc =
    let
      val fszOpt = (SOME (OS.FileSys.fileSize path)) handle OS.SysErr _ => NONE
      val () =
        case fszOpt of
          SOME sz =>
            if Position.> (sz, Position.fromInt maxInputBytes) then
              failSp ("RNG-LIMIT-SIZE", "Compact Syntax file exceeds maximum size (" ^ Int.toString maxInputBytes ^ " bytes)", NONE)
            else ()
        | NONE => ()
      val bv = FileIo.readBytes path
        handle IO.Io {name, ...} => failSp ("RNG-IO", "Cannot open Compact Syntax file '" ^ name ^ "'", NONE)
             | OS.SysErr (msg, _) => failSp ("RNG-IO", "Cannot open Compact Syntax file '" ^ path ^ "': " ^ msg, NONE)
      val s = Byte.bytesToString bv
      val absPath = (OS.FileSys.fullPath path) handle OS.SysErr _ => path
    in
      parseString {baseUri = SOME ("file://" ^ absPath)} s
    end

  (* ---- Pretty Printer: RngAst.schema_doc -> role Pretty.doc ---- *)

  val spDoc : role P.doc = P.text " "
  fun kwDoc (s : string) : role P.doc = P.annotate (Keyword, P.text s)
  fun idDoc (s : string) : role P.doc =
    P.annotate (Ident, P.text (if isKeyword s then "\\" ^ s else s))
  fun opDoc (s : string) : role P.doc = P.annotate (Operator, P.text s)
  fun litDoc (s : string) : role P.doc =
    let
      val n = size s
      fun isEscLikeAt i =
        i + 2 < n andalso String.sub (s, i) = #"\\" andalso String.sub (s, i + 1) = #"x"
        andalso
          let
            fun skipX j = if j < n andalso String.sub (s, j) = #"x" then skipX (j + 1) else j
            val afterX = skipX (i + 1)
          in afterX < n andalso String.sub (s, afterX) = #"{" end
      fun scanEscLike i =
        if i >= n then false
        else if isEscLikeAt i then true
        else scanEscLike (i + 1)
      val hasDq = CharVector.exists (fn c => c = #"\"") s
      val hasSq = CharVector.exists (fn c => c = #"'") s
      val hasNl = CharVector.exists (fn c => c = #"\n" orelse c = #"\r") s
      val hasEsc = scanEscLike 0
      fun escapeCtrl (str : string) : string =
        let
          val buf = CharBuf.new (size str + 8)
          val m = size str
          fun loop i =
            if i >= m then CharBuf.toString buf
            else
              let val c = String.sub (str, i)
                  val code = Char.ord c
              in
                if c = #"\"" then (CharBuf.pushString (buf, "\\x{22}"); loop (i + 1))
                else if c = #"\n" then (CharBuf.pushString (buf, "\\x{a}"); loop (i + 1))
                else if c = #"\r" then (CharBuf.pushString (buf, "\\x{d}"); loop (i + 1))
                else if code < 0x20 andalso c <> #"\t" then
                  (CharBuf.pushString (buf, "\\x{" ^ Int.fmt StringCvt.HEX code ^ "}"); loop (i + 1))
                else if isEscLikeAt i then
                  (CharBuf.pushString (buf, "\\x{5c}"); loop (i + 1))
                else (CharBuf.pushChar (buf, c); loop (i + 1))
              end
        in
          loop 0
        end
      val rendered =
        if not hasEsc andalso not hasDq andalso not hasNl then "\"" ^ s ^ "\""
        else if not hasEsc andalso not hasSq andalso not hasNl then "'" ^ s ^ "'"
        else "\"" ^ escapeCtrl s ^ "\""
    in
      P.annotate (Literal, P.text rendered)
    end

  fun concatDocs (ds : role P.doc list) : role P.doc = P.concat ds

  fun sepDocs (sep : role P.doc, ds : role P.doc list) : role P.doc =
    case ds of
      [] => P.empty
    | [d] => d
    | d :: rest =>
        List.foldl (fn (x, acc) => P.concat [acc, sep, x]) d rest

  type emit_env = {
    defaultNs : string option,
    uriToPrefix : string StringMap.map,
    dtUriToPrefix : string StringMap.map
  }

  fun buildEmitEnv (doc : A.schema_doc) : emit_env * role P.doc list =
    let
      val uriMap = ref (StringMap.insert (StringMap.empty, XmlName.xmlNamespace, "xml"))
      val dtMap = ref (StringMap.insert (StringMap.empty, XsdDatatypes.datatypesUri, "xsd"))
      val declsRev = ref ([] : role P.doc list)
      val nextNsIdx = ref 1
      val nextDtIdx = ref 1
      val usedPrefs = ref (StringSet.add (StringSet.empty, "xml"))
      val usedDts = ref (StringSet.add (StringSet.empty, "xsd"))

      fun registerNsAny (p : string, u : string) =
        case StringMap.find (!uriMap, u) of
          SOME _ => ()
        | NONE =>
            let
              fun pick cand =
                if StringSet.member (!usedPrefs, cand) orelse cand = "xmlns" orelse not (XmlName.isNCName cand) then
                  let val n = !nextNsIdx in nextNsIdx := n + 1; pick ("ns" ^ Int.toString n) end
                else cand
              val pref = pick p
            in
              usedPrefs := StringSet.add (!usedPrefs, pref);
              uriMap := StringMap.insert (!uriMap, u, pref);
              declsRev := concatDocs [kwDoc "namespace", spDoc, idDoc pref, spDoc, opDoc "=", spDoc, litDoc u] :: !declsRev
            end

      fun registerNs (p, u) =
        if u = "" orelse u = A.rngNamespace then ()
        else registerNsAny (p, u)

      fun registerDt (p, u) =
        if u = "" then ()
        else
          case StringMap.find (!dtMap, u) of
            SOME _ => ()
          | NONE =>
              let
                fun pick cand =
                  if StringSet.member (!usedDts, cand) orelse not (XmlName.isNCName cand) then
                    let val n = !nextDtIdx in nextDtIdx := n + 1; pick ("dt" ^ Int.toString n) end
                  else cand
                val pref = pick p
              in
                usedDts := StringSet.add (!usedDts, pref);
                dtMap := StringMap.insert (!dtMap, u, pref);
                declsRev := concatDocs [kwDoc "datatypes", spDoc, idDoc pref, spDoc, opDoc "=", spDoc, litDoc u] :: !declsRev
              end

      val defNs = Option.getOpt (#defaultNs doc, "")
      val () =
        case #defaultNs doc of
          SOME u =>
            if u <> "" then
              declsRev := concatDocs [kwDoc "default", spDoc, kwDoc "namespace", spDoc, opDoc "=", spDoc, litDoc u] :: !declsRev
            else ()
        | NONE => ()
      val () = List.app registerNs (#namespaces doc)
      val () = List.app registerDt (#datatypes doc)

      (* Scan AST for any additional namespaces / datatype libraries / annotation namespaces *)
      fun scanQ (q : XmlName.qname) =
        case #uri q of
          SOME u => registerNs (Option.getOpt (#prefix q, "ns"), u)
        | NONE => ()
      fun scanAnn (ann : A.annotations) =
        (List.app (fn a => scanQ (#name a)) (#attrs ann);
         List.app scanAnnNode (#elems ann);
         List.app scanAnnNode (#followElems ann))
      and scanAnnNode (A.AnnText _) = ()
        | scanAnnNode (A.AnnElement {name, attrs, children}) =
            (scanQ name; List.app (fn a => scanQ (#name a)) attrs; List.app scanAnnNode children)
      fun scanMeta (m : A.meta) =
        (case #datatypeLibrary m of SOME u => if u <> "" then registerDt ("dt", u) else () | NONE => ();
         scanAnn (#ann m))
      fun scanNc (curNs : string, isAttr : bool, nc : A.name_class) =
        let
          fun effNs (m : A.meta) = case #ns m of SOME u => u | NONE => curNs
        in
          case nc of
            A.NcName {qnameRaw, inScopeNs, fromAttrShorthand, meta} =>
              let
                val () = scanMeta meta
                val (nsUri, prefHint) =
                  case XmlName.splitQName qnameRaw of
                    SOME (SOME p, _) =>
                      (case List.find (fn (SOME p', _) => p' = p | _ => false) inScopeNs of
                         SOME (_, u) => (u, p)
                       | NONE => ("", "local"))
                  | SOME (NONE, _) =>
                      if fromAttrShorthand andalso not (isSome (#ns meta)) then ("", "local")
                      else (effNs meta, if effNs meta = "" then "local" else "ns")
                  | NONE => ("", "local")
              in
                if isAttr then
                  if nsUri <> "" then registerNsAny (prefHint, nsUri) else ()
                else
                  if nsUri <> defNs then registerNsAny (prefHint, nsUri) else ()
              end
          | A.NcAnyName {except, meta} =>
              (scanMeta meta; Option.app (fn ex => scanNc (effNs meta, isAttr, ex)) except)
          | A.NcNsName {except, meta} =>
              let
                val nsUri = effNs meta
                val hint = if nsUri = "" then "local" else "ns"
              in
                scanMeta meta;
                registerNsAny (hint, nsUri);
                Option.app (fn ex => scanNc (nsUri, isAttr, ex)) except
              end
          | A.NcChoice (ncs, meta) =>
              let val nsUri = effNs meta
              in scanMeta meta; List.app (fn c => scanNc (nsUri, isAttr, c)) ncs end
        end
      fun scanPat (curNs : string, p : A.pattern) =
        let
          val m = A.patternMeta p
          val ns' = Option.getOpt (#ns m, curNs)
          val () = scanMeta m
        in
          case p of
            A.PElement {nameClass, body, ...} =>
              (scanNc (ns', false, nameClass); List.app (fn c => scanPat (ns', c)) body)
          | A.PAttribute {nameClass, body, ...} =>
              (scanNc (ns', true, nameClass); Option.app (fn c => scanPat (ns', c)) body)
          | A.PGroup (ps, _) => List.app (fn c => scanPat (ns', c)) ps
          | A.PInterleave (ps, _) => List.app (fn c => scanPat (ns', c)) ps
          | A.PChoice (ps, _) => List.app (fn c => scanPat (ns', c)) ps
          | A.POptional (ps, _) => List.app (fn c => scanPat (ns', c)) ps
          | A.PZeroOrMore (ps, _) => List.app (fn c => scanPat (ns', c)) ps
          | A.POneOrMore (ps, _) => List.app (fn c => scanPat (ns', c)) ps
          | A.PList (ps, _) => List.app (fn c => scanPat (ns', c)) ps
          | A.PMixed (ps, _) => List.app (fn c => scanPat (ns', c)) ps
          | A.PData {except, ...} => Option.app (fn c => scanPat (ns', c)) except
          | A.PExternalRef {meta, ...} =>
              (case #ns meta of
                 SOME u => if u <> defNs then registerNsAny (if u = "" then "local" else "ns", u) else ()
               | NONE => ())
          | A.PGrammar {components, ...} => List.app (fn c => scanGram (ns', c)) components
          | _ => ()
        end
      and scanGram (curNs : string, g : A.grammar_content) =
        case g of
          A.GStart {body, meta, ...} =>
            let val ns' = Option.getOpt (#ns meta, curNs)
            in scanMeta meta; scanPat (ns', body) end
        | A.GDefine {body, meta, ...} =>
            let val ns' = Option.getOpt (#ns meta, curNs)
            in scanMeta meta; List.app (fn c => scanPat (ns', c)) body end
        | A.GDiv {components, meta} =>
            let val ns' = Option.getOpt (#ns meta, curNs)
            in scanMeta meta; List.app (fn c => scanGram (ns', c)) components end
        | A.GInclude {overrides, meta, ...} =>
            let val ns' = Option.getOpt (#ns meta, curNs)
            in
              scanMeta meta;
              (case #ns meta of
                 SOME u => if u <> defNs then registerNsAny (if u = "" then "local" else "ns", u) else ()
               | NONE => ());
              List.app (fn c => scanGram (ns', c)) overrides
            end
      val () = scanPat (defNs, #pattern doc)
    in
      ({defaultNs = #defaultNs doc, uriToPrefix = !uriMap, dtUriToPrefix = !dtMap}, List.rev (!declsRev))
    end

  fun docCommentDocs (docs : string list) : role P.doc list =
    List.concat (List.map (fn txt =>
      let val ls = String.fields (fn c => c = #"\n") txt
      in List.map (fn l => P.annotate (Comment, P.text ("## " ^ l))) ls end) docs)

  fun emitAnnQ (ee : emit_env, q : XmlName.qname) : role P.doc =
    case #uri q of
      NONE => P.annotate (Annotation, P.text (#localName q))
    | SOME u =>
        (case StringMap.find (#uriToPrefix ee, u) of
           SOME p => P.annotate (Annotation, P.text (p ^ ":" ^ #localName q))
         | NONE => P.annotate (Annotation, P.text (#localName q)))

  fun emitAnnNode (ee : emit_env, n : A.annotation_node) : role P.doc =
    case n of
      A.AnnText s => litDoc s
    | A.AnnElement {name, attrs, children} =>
        let
          val aDocs = List.map (fn a =>
            concatDocs [emitAnnQ (ee, #name a), spDoc, opDoc "=", spDoc, litDoc (#value a)]) attrs
          val cDocs = List.map (fn c => emitAnnNode (ee, c)) children
        in
          concatDocs [emitAnnQ (ee, name), spDoc, opDoc "[", sepDocs (spDoc, aDocs @ cDocs), opDoc "]"]
        end

  fun emitLeadAnn (ee : emit_env, ann : A.annotations) : role P.doc =
    let
      val ds = docCommentDocs (#docComments ann)
      val aDocs = List.map (fn a =>
        concatDocs [emitAnnQ (ee, #name a), spDoc, opDoc "=", spDoc, litDoc (#value a)]) (#attrs ann)
      val eDocs = List.map (fn el => emitAnnNode (ee, el)) (#elems ann)
      val bracket =
        if null aDocs andalso null eDocs then []
        else [concatDocs [opDoc "[", sepDocs (spDoc, aDocs @ eDocs), opDoc "]"]]
      val all = ds @ bracket
    in
      if null all then P.empty
      else P.concat [sepDocs (P.hardline, all), P.hardline]
    end

  fun emitNameClass (ee : emit_env, curNs : string, isAttr : bool, nc : A.name_class) : role P.doc =
    let
      fun effectiveNs (m : A.meta) =
        case #ns m of SOME u => u | NONE => curNs
    in
      case nc of
        A.NcName {qnameRaw, inScopeNs, fromAttrShorthand, meta} =>
          let
            val (nsUri, loc) =
              case XmlName.splitQName qnameRaw of
                SOME (SOME p, l) =>
                  (case List.find (fn (SOME p', _) => p' = p | _ => false) inScopeNs of
                     SOME (_, u) => (u, l)
                   | NONE => ("", l))
              | SOME (NONE, l) =>
                  if fromAttrShorthand andalso not (isSome (#ns meta)) then ("", l)
                  else (effectiveNs meta, l)
              | NONE => ("", qnameRaw)
            val defNs = Option.getOpt (#defaultNs ee, "")
            val nameDoc =
              if isAttr then
                if nsUri = "" then idDoc loc
                else
                  (case StringMap.find (#uriToPrefix ee, nsUri) of
                     SOME p => P.annotate (Ident, P.text (p ^ ":" ^ loc))
                   | NONE => idDoc loc)
              else
                if nsUri = defNs then idDoc loc
                else
                  (case StringMap.find (#uriToPrefix ee, nsUri) of
                     SOME p => P.annotate (Ident, P.text (p ^ ":" ^ loc))
                   | NONE => idDoc loc)
          in
            P.concat [emitLeadAnn (ee, #ann meta), nameDoc]
          end
      | A.NcAnyName {except, meta} =>
          let
            val base = opDoc "*"
            val d =
              case except of
                NONE => base
              | SOME exc => concatDocs [base, spDoc, opDoc "-", spDoc, opDoc "(", emitNameClass (ee, effectiveNs meta, isAttr, exc), opDoc ")"]
          in
            P.concat [emitLeadAnn (ee, #ann meta), d]
          end
      | A.NcNsName {except, meta} =>
          let
            val nsUri = effectiveNs meta
            val base =
              case StringMap.find (#uriToPrefix ee, nsUri) of
                SOME p => P.annotate (Ident, P.text (p ^ ":*"))
              | NONE => opDoc "*"
            val d =
              case except of
                NONE => base
              | SOME exc => concatDocs [base, spDoc, opDoc "-", spDoc, opDoc "(", emitNameClass (ee, nsUri, isAttr, exc), opDoc ")"]
          in
            P.concat [emitLeadAnn (ee, #ann meta), d]
          end
      | A.NcChoice (ncs, meta) =>
          let val nsUri = effectiveNs meta
          in
            P.concat [emitLeadAnn (ee, #ann meta),
              sepDocs (concatDocs [spDoc, opDoc "|", spDoc], List.map (fn c => emitNameClass (ee, nsUri, isAttr, c)) ncs)]
          end
    end

  fun emitDatatypePrefix (ee : emit_env, dtUri : string, tyName : string) : role P.doc =
    if dtUri = "" then kwDoc tyName
    else
      case StringMap.find (#dtUriToPrefix ee, dtUri) of
        SOME p => P.annotate (Ident, P.text (p ^ ":" ^ tyName))
      | NONE => P.annotate (Ident, P.text tyName)

  fun emitPat (ee : emit_env, curNs : string, curDt : string, prec : int, p : A.pattern) : role P.doc =
    let
      val m = A.patternMeta p
      val ns' = Option.getOpt (#ns m, curNs)
      val dt' = Option.getOpt (#datatypeLibrary m, curDt)
      fun wrap (myPrec : int, d : role P.doc) : role P.doc =
        if myPrec < prec then concatDocs [opDoc "(", d, opDoc ")"] else d
      fun emitBodyList (ps : A.pattern list, innerPrec : int) : role P.doc =
        case ps of
          [] => kwDoc "empty"
        | [one] => emitPat (ee, ns', dt', innerPrec, one)
        | many =>
            wrap (1, sepDocs (concatDocs [opDoc ",", P.line], List.map (fn x => emitPat (ee, ns', dt', 2, x)) many))
      val lead = emitLeadAnn (ee, #ann m)
      val core =
        case p of
          A.PElement {nameClass, body, ...} =>
            P.group (concatDocs [
              kwDoc "element", spDoc, emitNameClass (ee, ns', false, nameClass), spDoc, opDoc "{",
              P.nest 2 (P.concat [P.line, emitBodyList (body, 0)]),
              P.line, opDoc "}"
            ])
        | A.PAttribute {nameClass, body, ...} =>
            let
              val bDoc = case body of NONE => kwDoc "text" | SOME b => emitPat (ee, ns', dt', 0, b)
            in
              P.group (concatDocs [
                kwDoc "attribute", spDoc, emitNameClass (ee, ns', true, nameClass), spDoc, opDoc "{",
                P.nest 2 (P.concat [P.line, bDoc]),
                P.line, opDoc "}"
              ])
            end
        | A.PGroup (ps, _) =>
            (case ps of
               [one] => emitPat (ee, ns', dt', prec, one)
             | _ => wrap (1, P.group (sepDocs (concatDocs [opDoc ",", P.line], List.map (fn x => emitPat (ee, ns', dt', 2, x)) ps))))
        | A.PInterleave (ps, _) =>
            (case ps of
               [one] => emitPat (ee, ns', dt', prec, one)
             | _ => wrap (1, P.group (sepDocs (concatDocs [spDoc, opDoc "&", P.line], List.map (fn x => emitPat (ee, ns', dt', 2, x)) ps))))
        | A.PChoice (ps, _) =>
            (case ps of
               [one] => emitPat (ee, ns', dt', prec, one)
             | _ => wrap (1, P.group (sepDocs (concatDocs [spDoc, opDoc "|", P.line], List.map (fn x => emitPat (ee, ns', dt', 2, x)) ps))))
        | A.POptional (ps, _) =>
            wrap (2, P.concat [emitBodyList (ps, 3), opDoc "?"])
        | A.PZeroOrMore (ps, _) =>
            wrap (2, P.concat [emitBodyList (ps, 3), opDoc "*"])
        | A.POneOrMore (ps, _) =>
            wrap (2, P.concat [emitBodyList (ps, 3), opDoc "+"])
        | A.PList (ps, _) =>
            P.group (concatDocs [kwDoc "list", spDoc, opDoc "{", P.nest 2 (P.concat [P.line, emitBodyList (ps, 0)]), P.line, opDoc "}"])
        | A.PMixed (ps, _) =>
            P.group (concatDocs [kwDoc "mixed", spDoc, opDoc "{", P.nest 2 (P.concat [P.line, emitBodyList (ps, 0)]), P.line, opDoc "}"])
        | A.PRef {name, ...} => idDoc name
        | A.PParentRef {name, ...} => concatDocs [kwDoc "parent", spDoc, idDoc name]
        | A.PEmpty _ => kwDoc "empty"
        | A.PText _ => kwDoc "text"
        | A.PNotAllowed _ => kwDoc "notAllowed"
        | A.PValue {typeName, value, ...} =>
            (case typeName of
               NONE => litDoc value
             | SOME ty =>
                 if dt' = "" andalso ty = "token" then litDoc value
                 else concatDocs [emitDatatypePrefix (ee, dt', ty), spDoc, litDoc value])
        | A.PData {typeName, params, except, ...} =>
            let
              val head = emitDatatypePrefix (ee, dt', typeName)
              val pDoc =
                if null params then P.empty
                else
                  let
                    val items = List.map (fn (pn, pv, _) =>
                      concatDocs [idDoc pn, spDoc, opDoc "=", spDoc, litDoc pv]) params
                  in
                    concatDocs [spDoc, opDoc "{", spDoc, sepDocs (spDoc, items), spDoc, opDoc "}"]
                  end
              val eDoc =
                case except of
                  NONE => P.empty
                | SOME ep => concatDocs [spDoc, opDoc "-", spDoc, emitPat (ee, ns', dt', 3, ep)]
            in
              concatDocs [head, pDoc, eDoc]
            end
        | A.PExternalRef {href, meta} =>
            let
              val defNs = Option.getOpt (#defaultNs ee, "")
              val inhDoc =
                case #ns meta of
                  SOME u =>
                    if u <> defNs then
                      (case StringMap.find (#uriToPrefix ee, u) of
                         SOME p => concatDocs [spDoc, kwDoc "inherit", spDoc, opDoc "=", spDoc, idDoc p]
                       | NONE => P.empty)
                    else P.empty
                | NONE => P.empty
            in
              concatDocs [kwDoc "external", spDoc, litDoc href, inhDoc]
            end
        | A.PGrammar {components, ...} =>
            P.group (concatDocs [
              kwDoc "grammar", spDoc, opDoc "{",
              P.nest 2 (P.concat [P.hardline, sepDocs (P.hardline, List.map (fn c => emitGram (ee, ns', dt', c)) components)]),
              P.hardline, opDoc "}"
            ])
      val flw =
        if null (#followElems (#ann m)) then P.empty
        else P.concat [spDoc, sepDocs (spDoc, List.map (fn el => concatDocs [opDoc ">>", spDoc, emitAnnNode (ee, el)]) (#followElems (#ann m)))]
    in
      concatDocs [lead, core, flw]
    end

  and emitCombineOp (NONE) = opDoc "="
    | emitCombineOp (SOME A.CombineChoice) = opDoc "|="
    | emitCombineOp (SOME A.CombineInterleave) = opDoc "&="

  and emitGram (ee : emit_env, curNs : string, curDt : string, g : A.grammar_content) : role P.doc =
    case g of
      A.GStart {combine, body, meta} =>
        let
          val ns' = Option.getOpt (#ns meta, curNs)
          val dt' = Option.getOpt (#datatypeLibrary meta, curDt)
        in
          P.concat [emitLeadAnn (ee, #ann meta),
            P.group (concatDocs [kwDoc "start", spDoc, emitCombineOp combine, P.nest 2 (P.concat [P.line, emitPat (ee, ns', dt', 0, body)])])]
        end
    | A.GDefine {name, combine, body, meta} =>
        let
          val ns' = Option.getOpt (#ns meta, curNs)
          val dt' = Option.getOpt (#datatypeLibrary meta, curDt)
          val rhs =
            case body of
              [one] => emitPat (ee, ns', dt', 0, one)
            | many => emitPat (ee, ns', dt', 0, A.PGroup (many, A.emptyMeta))
        in
          P.concat [emitLeadAnn (ee, #ann meta),
            P.group (concatDocs [idDoc name, spDoc, emitCombineOp combine, P.nest 2 (P.concat [P.line, rhs])])]
        end
    | A.GDiv {components, meta} =>
        let
          val ns' = Option.getOpt (#ns meta, curNs)
          val dt' = Option.getOpt (#datatypeLibrary meta, curDt)
        in
          P.concat [emitLeadAnn (ee, #ann meta),
            concatDocs [
              kwDoc "div", spDoc, opDoc "{",
              P.nest 2 (P.concat [P.hardline, sepDocs (P.hardline, List.map (fn c => emitGram (ee, ns', dt', c)) components)]),
              P.hardline, opDoc "}"
            ]]
        end
    | A.GInclude {href, overrides, meta} =>
        let
          val ns' = Option.getOpt (#ns meta, curNs)
          val dt' = Option.getOpt (#datatypeLibrary meta, curDt)
          val defNs = Option.getOpt (#defaultNs ee, "")
          val inhDoc =
            case #ns meta of
              SOME u =>
                if u <> defNs then
                  (case StringMap.find (#uriToPrefix ee, u) of
                     SOME p => concatDocs [spDoc, kwDoc "inherit", spDoc, opDoc "=", spDoc, idDoc p]
                   | NONE => P.empty)
                else P.empty
            | NONE => P.empty
          val ovDoc =
            if null overrides then P.empty
            else
              concatDocs [
                spDoc, opDoc "{",
                P.nest 2 (P.concat [P.hardline, sepDocs (P.hardline, List.map (fn c => emitGram (ee, ns', dt', c)) overrides)]),
                P.hardline, opDoc "}"
              ]
        in
          P.concat [emitLeadAnn (ee, #ann meta),
            concatDocs [kwDoc "include", spDoc, litDoc href, inhDoc, ovDoc]]
        end

  fun toDoc (doc : A.schema_doc) : role P.doc =
    let
      val (ee, declDocs) = buildEmitEnv doc
      val topNs = Option.getOpt (#defaultNs doc, "")
      val topDt = Option.getOpt (#datatypeLibrary (A.patternMeta (#pattern doc)), "")
      val bodyDoc =
        case #pattern doc of
          A.PGrammar {components, meta} =>
            if null (#docComments (#ann meta)) andalso null (#attrs (#ann meta)) andalso null (#elems (#ann meta)) then
              sepDocs (P.hardline, List.map (fn c => emitGram (ee, Option.getOpt (#ns meta, topNs), Option.getOpt (#datatypeLibrary meta, topDt), c)) components)
            else emitPat (ee, topNs, topDt, 0, #pattern doc)
        | p => emitPat (ee, topNs, topDt, 0, p)
    in
      if null declDocs then bodyDoc
      else concatDocs [sepDocs (P.hardline, declDocs), P.hardline, P.hardline, bodyDoc]
    end

  fun pretty (width : int) (doc : A.schema_doc) : string =
    P.render width (toDoc doc) ^ "\n"

  fun toString (doc : A.schema_doc) : string =
    pretty 80 doc

  fun xmlToCompact (doc : Xml.document) : string =
    toString (RngXml.parseDocument doc)

  fun compactToXml {baseUri : string option} (s : string) : Xml.document =
    RngXml.toXmlDocument (parseString {baseUri = baseUri} s)
end
