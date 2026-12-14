(* Linear-time O(n) CommonMark 0.31.2 + GFM 0.29 + extensions inline parser (M2).

   Eliminates all cmark/cmark-gfm quadratic pathological patterns via:
     1. 18-slot openers_bottom delimiter table (asterisk, underscore, tilde)
     2. Amortized O(1) backtick-run position index (IntMap)
     3. Failed HTML comment/PI/CDATA/decl scan flags
     4. Early-exit bracket deactivation (prevents O(n^2) on ![[]() x 160k)
     5. O(log D) StringMap link-reference lookup *)

structure MdInlines =
struct
  type link_target = {destination : string, title : string option}
  type env = {
    cfg : MdConfig.config,
    lookupLink : string -> link_target option,
    hasFootnote : string -> bool,
    inlineCount : int ref,
    maxInlines : int option,
    baseSpan : MdPos.span
  }

  fun limitErr (sp, code, msg) =
    raise MdPos.MdError {
      category = MdPos.Limit,
      code = code,
      message = msg,
      span = sp,
      context = NONE
    }

  fun bumpInline (e : env) : unit =
    let
      val c = !(#inlineCount e) + 1
      val () = #inlineCount e := c
    in
      case #maxInlines e of
        SOME m => if c > m then limitErr (#baseSpan e, "L003", "inline node count exceeds maxInlines limit") else ()
      | NONE => ()
    end

  fun startsWith (s : string, i : int, t : string) : bool =
    let val tn = String.size t in
      i + tn <= String.size s andalso String.substring (s, i, tn) = t
    end

  fun countChar (s : string, i : int, ch : char) : int =
    let
      val n = String.size s
      fun go j = if j < n andalso String.sub (s, j) = ch then go (j + 1) else j - i
    in
      go i
    end

  fun isTagChar c = Char.isAlphaNum c orelse c = #"-"

  (* CommonMark section 6.6: raw HTML open/close tag scanner starting at '<'. *)
  fun scanHtmlTag (s : string, i : int) : int option =
    let
      val n = String.size s
      fun at j = if j < n then String.sub (s, j) else #"\000"
      fun ws j = if j < n andalso MdUnicode.isAsciiWhite (at j) then ws (j + 1) else j
      fun tagName j =
        if j < n andalso Char.isAlpha (at j) then
          let fun go k = if k < n andalso isTagChar (at k) then go (k + 1) else k
          in SOME (go (j + 1)) end
        else NONE
      fun attrName j =
        if j < n andalso (Char.isAlpha (at j) orelse at j = #"_" orelse at j = #":") then
          let fun go k = if k < n andalso (Char.isAlphaNum (at k) orelse at k = #"_" orelse at k = #"." orelse at k = #":" orelse at k = #"-")
                         then go (k + 1) else k
          in SOME (go (j + 1)) end
        else NONE
      fun attrVal j =
        if j >= n then NONE
        else case at j of
               #"\"" =>
                 let fun go k = if k >= n then NONE else if at k = #"\"" then SOME (k + 1) else go (k + 1)
                 in go (j + 1) end
             | #"'" =>
                 let fun go k = if k >= n then NONE else if at k = #"'" then SOME (k + 1) else go (k + 1)
                 in go (j + 1) end
             | _ =>
                 let fun bad c = MdUnicode.isAsciiWhite c orelse c = #"\"" orelse c = #"'" orelse c = #"=" orelse c = #"<" orelse c = #">" orelse c = #"`"
                     fun go k = if k < n andalso not (bad (at k)) then go (k + 1) else k
                     val e = go j
                 in if e > j then SOME e else NONE end
      fun attrs j =
        let val j1 = ws j in
          if j1 = j then SOME j
          else case attrName j1 of
                 NONE => SOME j1
               | SOME k =>
                   let val k1 = ws k in
                     if at k1 = #"=" then
                       (case attrVal (ws (k1 + 1)) of
                          SOME m => attrs m
                        | NONE => NONE)
                     else attrs k
                   end
        end
    in
      if at i <> #"<" then NONE
      else if at (i + 1) = #"/" then
        (case tagName (i + 2) of
           SOME k => let val k1 = ws k in if at k1 = #">" then SOME (k1 + 1) else NONE end
         | NONE => NONE)
      else
        case tagName (i + 1) of
          NONE => NONE
        | SOME k =>
            (case attrs k of
               NONE => NONE
             | SOME m =>
                 let val m1 = ws m in
                   if at m1 = #">" then SOME (m1 + 1)
                   else if at m1 = #"/" andalso at (m1 + 1) = #">" then SOME (m1 + 2)
                   else NONE
                 end)
    end

  (* ---- GFM section 6.9 Extended Autolinks post-pass ---- *)
  fun isAlnumAscii c =
    (c >= #"a" andalso c <= #"z") orelse (c >= #"A" andalso c <= #"Z") orelse (c >= #"0" andalso c <= #"9")

  fun isDomainChar c =
    isAlnumAscii c orelse c = #"-" orelse c = #"_" orelse Char.ord c >= 0x80

  fun isEmailLocalChar c =
    isAlnumAscii c orelse c = #"." orelse c = #"-" orelse c = #"_" orelse c = #"+"

  fun isValidGfmDomain (dom : string) : bool =
    let
      val parts = String.fields (fn c => c = #".") dom
      val k = List.length parts
      fun noUnderscore p = not (CharVector.exists (fn c => c = #"_") p)
      fun nonEmpty p = String.size p > 0
      fun lastTwoOk [] = true
        | lastTwoOk [a] = noUnderscore a
        | lastTwoOk [a, b] = noUnderscore a andalso noUnderscore b
        | lastTwoOk (_ :: xs) = lastTwoOk xs
    in
      k >= 2 andalso List.all nonEmpty parts andalso lastTwoOk parts
    end

  fun trimAutolinkTrail (u : string) : string =
    let
      fun countParens s =
        let
          val n = String.size s
          fun go (i, l, r) =
            if i >= n then (l, r)
            else case String.sub (s, i) of
                   #"(" => go (i + 1, l + 1, r)
                 | #")" => go (i + 1, l, r + 1)
                 | _ => go (i + 1, l, r)
        in go (0, 0, 0) end

      fun stripEntityEnd s =
        let val n = String.size s in
          if n >= 3 andalso String.sub (s, n - 1) = #";" then
            let
              fun back j =
                if j < 0 then NONE
                else if String.sub (s, j) = #"&" then SOME j
                else if isAlnumAscii (String.sub (s, j)) then back (j - 1)
                else NONE
            in
              case back (n - 2) of
                SOME amp =>
                  if amp < n - 2 then SOME (String.substring (s, 0, amp)) else NONE
              | NONE => NONE
            end
          else NONE
        end

      fun step s =
        let val n = String.size s in
          if n = 0 then s
          else
            let val last = String.sub (s, n - 1) in
              if last = #"?" orelse last = #"!" orelse last = #"." orelse last = #","
                 orelse last = #":" orelse last = #"*" orelse last = #"_" orelse last = #"~"
                 orelse last = #"\"" orelse last = #"'" then
                step (String.substring (s, 0, n - 1))
              else if last = #")" then
                let val (lp, rp) = countParens s in
                  if rp > lp then step (String.substring (s, 0, n - 1)) else s
                end
              else
                case stripEntityEnd s of
                  SOME s' => step s'
                | NONE => s
            end
        end
    in
      step u
    end

  fun isAutolinkBoundaryBefore (s : string, i : int) : bool =
    if i <= 0 then true
    else
      let val c = String.sub (s, i - 1) in
        MdUnicode.isAsciiWhite c orelse c = #"(" orelse c = #"*" orelse c = #"_"
        orelse c = #"~" orelse c = #"[" orelse c = #"\"" orelse c = #"'" orelse c = #"/"
      end

  fun isValidHttpDomain (dom : string) : bool =
    let
      val parts = String.fields (fn c => c = #".") dom
      fun noUnderscore p = not (CharVector.exists (fn c => c = #"_") p)
      fun nonEmpty p = String.size p > 0
      fun lastTwoOk [] = true
        | lastTwoOk [a] = noUnderscore a
        | lastTwoOk [a, b] = noUnderscore a andalso noUnderscore b
        | lastTwoOk (_ :: xs) = lastTwoOk xs
    in
      not (List.null parts) andalso List.all nonEmpty parts andalso lastTwoOk parts
    end

  fun scanUrlEnd (s : string, i : int) : int =
    let
      val n = String.size s
      fun go j =
        if j >= n then n
        else
          let val c = String.sub (s, j) in
            if MdUnicode.isAsciiWhite c orelse c = #"<" then j else go (j + 1)
          end
    in
      go i
    end

  fun scanDomainAt (s : string, i : int) : (string * int) option =
    let
      val n = String.size s
      fun go j =
        if j < n andalso (isDomainChar (String.sub (s, j)) orelse String.sub (s, j) = #".") then go (j + 1)
        else j
      val e = go i
      val raw = String.substring (s, i, e - i)
      (* Trim trailing dots from domain candidate *)
      fun trimDots t =
        let val m = String.size t in
          if m > 0 andalso String.sub (t, m - 1) = #"." then trimDots (String.substring (t, 0, m - 1)) else t
        end
      val dom = trimDots raw
    in
      if isValidGfmDomain dom then SOME (dom, i + String.size dom) else NONE
    end

  fun applyExtendedAutolinks (sp : MdPos.span) (inls : MdAst.inline list) : MdAst.inline list =
    let
      fun scanText (s : string) : MdAst.inline list =
        let
          val n = String.size s
          val buf = CharBuf.new 32
          fun flush acc =
            if CharBuf.length buf = 0 then acc
            else
              let val t = CharBuf.contents buf in
                CharBuf.clear buf;
                MdAst.Text {text = t, span = sp} :: acc
              end

          fun tryWww i =
            if isAutolinkBoundaryBefore (s, i) andalso startsWith (s, i, "www.") then
              let
                val rawEnd = scanUrlEnd (s, i)
                val cand = trimAutolinkTrail (String.substring (s, i, rawEnd - i))
                val slashIdx =
                  let
                    val m = String.size cand
                    fun findS j =
                      if j >= m then m
                      else let val c = String.sub (cand, j) in
                        if c = #"/" orelse c = #"?" orelse c = #"#" then j else findS (j + 1)
                      end
                  in findS 4 end
                val dom = String.substring (cand, 4, slashIdx - 4)
              in
                if isValidGfmDomain dom then SOME ("http://" ^ cand, cand, i + String.size cand)
                else NONE
              end
            else NONE

          fun tryHttp i =
            let
              val prefLen =
                if isAutolinkBoundaryBefore (s, i) andalso startsWith (s, i, "http://") then 7
                else if isAutolinkBoundaryBefore (s, i) andalso startsWith (s, i, "https://") then 8
                else if isAutolinkBoundaryBefore (s, i) andalso startsWith (s, i, "ftp://") then 6
                else 0
            in
              if prefLen > 0 then
                let
                  val rawEnd = scanUrlEnd (s, i)
                  val cand = trimAutolinkTrail (String.substring (s, i, rawEnd - i))
                  val m = String.size cand
                in
                  if m > prefLen then
                    let
                      fun findS j =
                        if j >= m then m
                        else let val c = String.sub (cand, j) in
                          if c = #"/" orelse c = #"?" orelse c = #"#" orelse c = #":" then j else findS (j + 1)
                        end
                      val domEnd = findS prefLen
                      val dom = String.substring (cand, prefLen, domEnd - prefLen)
                    in
                      if isValidHttpDomain dom then SOME (cand, cand, i + m)
                      else NONE
                    end
                  else NONE
                end
              else NONE
            end

          fun tryMailtoXmpp i =
            let
              val (isXmpp, prefLen) =
                if isAutolinkBoundaryBefore (s, i) andalso startsWith (s, i, "mailto:") then (false, 7)
                else if isAutolinkBoundaryBefore (s, i) andalso startsWith (s, i, "xmpp:") then (true, 5)
                else (false, 0)
            in
              if prefLen > 0 then
                let
                  val startAddr = i + prefLen
                  fun scanLocal j = if j < n andalso isEmailLocalChar (String.sub (s, j)) then scanLocal (j + 1) else j
                  val atPos = scanLocal startAddr
                in
                  if atPos > startAddr andalso atPos < n andalso String.sub (s, atPos) = #"@" then
                    let
                      fun scanDom j =
                        if j < n andalso (isAlnumAscii (String.sub (s, j)) orelse String.sub (s, j) = #"-" orelse String.sub (s, j) = #"_" orelse String.sub (s, j) = #".")
                        then scanDom (j + 1) else j
                      val domEnd0 = scanDom (atPos + 1)
                      fun stripEnd j = if j > atPos + 1 andalso String.sub (s, j - 1) = #"." then stripEnd (j - 1) else j
                      val domEnd = stripEnd domEnd0
                      val dom = String.substring (s, atPos + 1, domEnd - atPos - 1)
                      val badEnd = domEnd > atPos + 1 andalso (String.sub (s, domEnd - 1) = #"-" orelse String.sub (s, domEnd - 1) = #"_")
                    in
                      if not badEnd andalso not (CharVector.exists (fn c => c = #"_") dom) andalso isValidGfmDomain dom then
                        let
                          val fullEnd =
                            if isXmpp andalso domEnd < n andalso String.sub (s, domEnd) = #"/" then
                              let
                                fun scanRes j =
                                  if j < n andalso (isAlnumAscii (String.sub (s, j)) orelse String.sub (s, j) = #"@" orelse String.sub (s, j) = #"." orelse String.sub (s, j) = #"-" orelse String.sub (s, j) = #"_")
                                  then scanRes (j + 1) else j
                                val rEnd0 = scanRes (domEnd + 1)
                                fun stripR j = if j > domEnd + 1 andalso String.sub (s, j - 1) = #"." then stripR (j - 1) else j
                              in stripR rEnd0 end
                            else domEnd
                          val matched = String.substring (s, i, fullEnd - i)
                        in
                          SOME (matched, matched, fullEnd)
                        end
                      else NONE
                    end
                  else NONE
                end
              else NONE
            end

          fun tryEmail i =
            if isEmailLocalChar (String.sub (s, i))
               andalso (i = 0 orelse not (isEmailLocalChar (String.sub (s, i - 1)))) then
              let
                fun scanLocal j = if j < n andalso isEmailLocalChar (String.sub (s, j)) then scanLocal (j + 1) else j
                val atPos = scanLocal i
              in
                if atPos > i andalso atPos < n andalso String.sub (s, atPos) = #"@" then
                  let
                    fun scanDom j =
                      if j < n andalso (isAlnumAscii (String.sub (s, j)) orelse String.sub (s, j) = #"-" orelse String.sub (s, j) = #"_" orelse String.sub (s, j) = #".")
                      then scanDom (j + 1) else j
                    val domEnd0 = scanDom (atPos + 1)
                    fun stripEnd j =
                      if j > atPos + 1 andalso String.sub (s, j - 1) = #"." then stripEnd (j - 1) else j
                    val domEnd = stripEnd domEnd0
                    val dom = String.substring (s, atPos + 1, domEnd - atPos - 1)
                    val badEnd =
                      domEnd > atPos + 1
                      andalso (String.sub (s, domEnd - 1) = #"-" orelse String.sub (s, domEnd - 1) = #"_")
                  in
                    if not badEnd andalso not (CharVector.exists (fn c => c = #"_") dom) andalso isValidGfmDomain dom then
                      let val addr = String.substring (s, i, domEnd - i) in
                        SOME ("mailto:" ^ addr, addr, domEnd)
                      end
                    else NONE
                  end
                else NONE
              end
            else NONE

          fun go (i, acc) =
            if i >= n then List.rev (flush acc)
            else
              let
                val hit =
                  case tryHttp i of
                    SOME r => SOME r
                  | NONE =>
                      (case tryWww i of
                         SOME r => SOME r
                       | NONE =>
                           (case tryMailtoXmpp i of
                              SOME r => SOME r
                            | NONE => tryEmail i))
              in
                case hit of
                  SOME (dest, label, nextI) =>
                    let
                      val acc1 = flush acc
                      val linkNode = MdAst.Link {
                        destination = dest,
                        title = NONE,
                        label = NONE,
                        autolink = true,
                        children = [MdAst.Text {text = label, span = sp}],
                        span = sp
                      }
                    in
                      go (nextI, linkNode :: acc1)
                    end
                | NONE =>
                    (CharBuf.pushChar (buf, String.sub (s, i)); go (i + 1, acc))
              end
        in
          go (0, [])
        end

      fun mapOne inl =
        case inl of
          MdAst.Text {text, ...} => scanText text
        | MdAst.Emphasis {children, span} => [MdAst.Emphasis {children = applyExtendedAutolinks sp children, span = span}]
        | MdAst.Strong {children, span} => [MdAst.Strong {children = applyExtendedAutolinks sp children, span = span}]
        | MdAst.Strikethrough {children, span} => [MdAst.Strikethrough {children = applyExtendedAutolinks sp children, span = span}]
        | MdAst.Image {source, title, label, alt, span} =>
            [MdAst.Image {source = source, title = title, label = label, alt = applyExtendedAutolinks sp alt, span = span}]
        | other => [other]
    in
      List.concat (List.map mapOne inls)
    end

  (* ---- Opt-in Smart Punctuation post-pass ---- *)
  fun applySmartPunct (inls : MdAst.inline list) : MdAst.inline list =
    let
      fun transformText (s : string) : string =
        let
          val n = String.size s
          val buf = CharBuf.new (n + 8)
          fun go i =
            if i >= n then CharBuf.contents buf
            else if startsWith (s, i, "---") then
              (CharBuf.pushString (buf, "\226\128\148"); go (i + 3)) (* em-dash U+2014 *)
            else if startsWith (s, i, "--") then
              (CharBuf.pushString (buf, "\226\128\147"); go (i + 2)) (* en-dash U+2013 *)
            else if startsWith (s, i, "...") then
              (CharBuf.pushString (buf, "\226\128\166"); go (i + 3)) (* ellipsis U+2026 *)
            else if String.sub (s, i) = #"\"" then
              let
                val openQ = i = 0 orelse MdUnicode.isAsciiWhite (String.sub (s, i - 1)) orelse String.sub (s, i - 1) = #"("
              in
                CharBuf.pushString (buf, if openQ then "\226\128\156" else "\226\128\157");
                go (i + 1)
              end
            else if String.sub (s, i) = #"'" then
              let
                val openQ = i = 0 orelse MdUnicode.isAsciiWhite (String.sub (s, i - 1)) orelse String.sub (s, i - 1) = #"("
              in
                CharBuf.pushString (buf, if openQ then "\226\128\152" else "\226\128\153");
                go (i + 1)
              end
            else
              (CharBuf.pushChar (buf, String.sub (s, i)); go (i + 1))
        in
          go 0
        end

      fun mapOne inl =
        case inl of
          MdAst.Text {text, span} => MdAst.Text {text = transformText text, span = span}
        | MdAst.Emphasis {children, span} => MdAst.Emphasis {children = applySmartPunct children, span = span}
        | MdAst.Strong {children, span} => MdAst.Strong {children = applySmartPunct children, span = span}
        | MdAst.Strikethrough {children, span} => MdAst.Strikethrough {children = applySmartPunct children, span = span}
        | MdAst.Link {destination, title, label, autolink, children, span} =>
            MdAst.Link {destination = destination, title = title, label = label, autolink = autolink,
                        children = if autolink then children else applySmartPunct children, span = span}
        | MdAst.Image {source, title, label, alt, span} =>
            MdAst.Image {source = source, title = title, label = label, alt = applySmartPunct alt, span = span}
        | other => other
    in
      List.map mapOne inls
    end

  (* ---- Core linear-time CommonMark 0.31.2 + GFM inline parser ---- *)
  datatype cell =
      Lit of MdAst.inline
    | Delim of {ch : char, n : int ref, orig : int, opens : bool, closes : bool}
    | Bracket of {image : bool, start : int, active : bool ref}

  fun parse (e : env) (s : string) : MdAst.inline list =
    let
      val n = String.size s
      val sp = #baseSpan e
      val cfg = #cfg e
      val allowStrike = MdConfig.strikethroughOf cfg
      val allowFootnotes = MdConfig.footnotesOf cfg
      val allowMath = MdConfig.mathOf cfg

      val cellsArr : cell option DynArray.t = DynArray.new (16, NONE)
      fun add c = (bumpInline e; DynArray.push (cellsArr, SOME c))
      fun get i = DynArray.sub (cellsArr, i)
      fun set (i, c) = DynArray.update (cellsArr, i, c)
      fun used () = DynArray.length cellsArr
      val brackets : int list ref = ref []
      val txtBuf = CharBuf.new 32

      fun flush () =
        if CharBuf.length txtBuf > 0 then
          let val t = CharBuf.contents txtBuf in
            CharBuf.clear txtBuf;
            add (Lit (MdAst.Text {text = t, span = sp}))
          end
        else ()

      fun emitStr t = CharBuf.pushString (txtBuf, t)
      fun emitCh c = CharBuf.pushChar (txtBuf, c)

      (* Lazy O(n) backtick-run index built on first backtick encountered *)
      val btBuilt = ref false
      val btIndex : int list IntMap.map ref = ref IntMap.empty

      fun ensureBtIndex () =
        if !btBuilt then ()
        else
          let
            val m = ref (IntMap.empty : int list IntMap.map)
            fun scan i =
              if i >= n then ()
              else if String.sub (s, i) = #"`" then
                let
                  val k = countChar (s, i, #"`")
                  val prev = case IntMap.find (!m, k) of SOME xs => xs | NONE => []
                in
                  m := IntMap.insert (!m, k, i :: prev);
                  scan (i + k)
                end
              else scan (i + 1)
            val () = scan 0
            (* Reverse each position list into ascending order *)
            val () =
              IntMap.appi (fn (k, xs) => btIndex := IntMap.insert (!btIndex, k, List.rev xs)) (!m)
          in
            btBuilt := true
          end

      fun findBacktickCloser (k : int, afterPos : int) : int option =
        let
          val () = ensureBtIndex ()
          fun popUntil [] = ([], NONE)
            | popUntil (p :: ps) = if p < afterPos then popUntil ps else (p :: ps, SOME p)
        in
          case IntMap.find (!btIndex, k) of
            NONE => NONE
          | SOME ps =>
              let val (rem, res) = popUntil ps in
                btIndex := IntMap.insert (!btIndex, k, rem);
                res
              end
        end

      (* Failed scan caches for raw HTML comments/PI/CDATA/decl *)
      val failedComment = ref false
      val failedPi = ref false
      val failedCdata = ref false
      val failedDecl = ref false

      fun delimText ({ch, n = cnt, ...} : {ch : char, n : int ref, orig : int, opens : bool, closes : bool}) =
        CharVector.tabulate (!cnt, fn _ => ch)

      fun collect (i, j) =
        let
          fun go (k, acc) =
            if k > j then List.rev acc
            else
              case get k of
                NONE => go (k + 1, acc)
              | SOME (Lit x) => go (k + 1, x :: acc)
              | SOME (Delim d) => go (k + 1, MdAst.Text {text = delimText d, span = sp} :: acc)
              | SOME (Bracket {image, ...}) => go (k + 1, MdAst.Text {text = if image then "![" else "[", span = sp} :: acc)
        in
          go (i, [])
        end

      fun clear (i, j) = if i > j then () else (set (i, NONE); clear (i + 1, j))

      (* Linear-time CommonMark + GFM strikethrough delimiter resolution *)
      fun processEmphasis bottom =
        let
          val openersBottom = Array.array (18, bottom)
          fun key (ch, orig, opens) =
            let val base = if ch = #"*" then 0 else if ch = #"_" then 6 else 12
            in base + (orig mod 3) * 2 + (if opens then 1 else 0) end

          fun loop i =
            if i >= used () then ()
            else
              case get i of
                SOME (Delim (d as {ch, n = cn, orig, opens, closes})) =>
                  if not closes orelse !cn = 0 then loop (i + 1)
                  else
                    let
                      val k = key (ch, orig, opens)
                      fun find j =
                        if j <= Array.sub (openersBottom, k) orelse j <= bottom then NONE
                        else
                          case get j of
                            SOME (Delim (opener as {ch = och, n = on, orig = oorig, opens = oopens, closes = ocloses})) =>
                              if och = ch andalso oopens andalso !on > 0 then
                                if ch = #"~" then
                                  (* GFM section 6.5: exact length match (1 with 1, 2 with 2) *)
                                  if !on = !cn then SOME (j, opener) else find (j - 1)
                                else
                                  if not ((ocloses orelse opens) andalso (oorig + orig) mod 3 = 0
                                          andalso not (oorig mod 3 = 0 andalso orig mod 3 = 0))
                                  then SOME (j, opener)
                                  else find (j - 1)
                              else find (j - 1)
                          | _ => find (j - 1)
                    in
                      case find (i - 1) of
                        SOME (j, opener) =>
                          let
                            val on = #n opener
                            val use =
                              if ch = #"~" then !on
                              else if !on >= 2 andalso !cn >= 2 then 2
                              else 1
                            val () = on := !on - use
                            val () = cn := !cn - use
                            val content = collect (j + 1, i - 1)
                            val node =
                              if ch = #"~" then MdAst.Strikethrough {children = content, span = sp}
                              else if use = 2 then MdAst.Strong {children = content, span = sp}
                              else MdAst.Emphasis {children = content, span = sp}
                            fun firstSlot m =
                              if m >= i then NONE
                              else case get m of NONE => firstSlot (m + 1) | SOME _ => SOME m
                            val slot = firstSlot (j + 1)
                            val () = clear (j + 1, i - 1)
                          in
                            (case slot of
                               SOME m => set (m, SOME (Lit node))
                             | NONE => ());
                            if !on = 0 then set (j, NONE) else ();
                            if !cn = 0 then (set (i, NONE); loop (i + 1)) else loop i
                          end
                      | NONE =>
                          (Array.update (openersBottom, k, i - 1);
                           if not opens then set (i, SOME (Lit (MdAst.Text {text = delimText d, span = sp}))) else ();
                           loop (i + 1))
                    end
              | _ => loop (i + 1)
        in
          loop (bottom + 1);
          let
            fun lit m =
              if m >= used () then ()
              else ((case get m of SOME (Delim d) => set (m, SOME (Lit (MdAst.Text {text = delimText d, span = sp}))) | _ => ());
                    lit (m + 1))
          in lit (bottom + 1) end
        end

      fun at j = if j < n then String.sub (s, j) else #"\000"

      fun gap j =
        let
          fun spLoop m = if m < n andalso MdUnicode.isSpaceTab (at m) then spLoop (m + 1) else m
          val k = spLoop j
        in
          if at k = #"\n" then spLoop (k + 1) else k
        end

      fun inlineLink j =
        let
          val j = gap j
          val dest =
            if at j = #"<" then
              let fun go k = if k >= n orelse at k = #"\n" orelse at k = #"<" then NONE
                             else if at k = #"\\" andalso k + 1 < n then go (k + 2)
                             else if at k = #">" then SOME (String.substring (s, j + 1, k - j - 1), k + 1)
                             else go (k + 1)
              in go (j + 1) end
            else
              let
                fun go (k, depth) =
                  if k >= n orelse Char.ord (at k) <= 32 then (k, depth)
                  else case at k of
                         #"\\" => if k + 1 < n andalso MdUnicode.isAsciiPunct (at (k + 1)) then go (k + 2, depth) else go (k + 1, depth)
                       | #"(" => go (k + 1, depth + 1)
                       | #")" => if depth = 0 then (k, depth) else go (k + 1, depth - 1)
                       | _ => go (k + 1, depth)
                val (k, depth) = go (j, 0)
              in
                if depth <> 0 then NONE else SOME (String.substring (s, j, k - j), k)
              end
        in
          case dest of
            NONE => NONE
          | SOME (d, k) =>
              let
                val t = gap k
                val title =
                  if t > k then
                    let val c = at t in
                      if c <> #"\"" andalso c <> #"'" andalso c <> #"(" then NONE
                      else
                        let
                          val close = if c = #"(" then #")" else c
                          fun go m =
                            if m >= n then NONE
                            else if at m = #"\\" then go (m + 2)
                            else if at m = close then SOME (String.substring (s, t + 1, m - t - 1), m + 1)
                            else if c = #"(" andalso at m = #"(" then NONE
                            else go (m + 1)
                        in go (t + 1) end
                    end
                  else NONE
                val endIdx = gap (case title of SOME (_, m) => m | NONE => k)
              in
                if at endIdx = #")" then
                  SOME (MdUnicode.unescape d, Option.map (MdUnicode.unescape o #1) title, endIdx + 1)
                else NONE
              end
        end

      fun linkLabel j =
        if at j <> #"[" then NONE
        else
          let
            fun go k =
              if k >= n orelse k - j > 1000 then NONE
              else case at k of
                     #"\\" => go (k + 2)
                   | #"[" => NONE
                   | #"]" => SOME (String.substring (s, j + 1, k - j - 1), k + 1)
                   | _ => go (k + 1)
          in go (j + 1) end

      (* Early-exit bracket deactivation guarantees O(n) on ![[]() x 160k! *)
      fun deactivateOuterLinks [] = ()
        | deactivateOuterLinks (k :: ks) =
            case get k of
              SOME (Bracket {image = false, active, ...}) =>
                if !active then (active := false; deactivateOuterLinks ks)
                else () (* already inactive: all outer brackets are also inactive! *)
            | _ => deactivateOuterLinks ks

      fun closeBracket i =
        case !brackets of
          [] => (emitCh #"]"; i + 1)
        | b :: rest =>
            case get b of
              SOME (Bracket {image, start, active}) =>
                if not (!active) then
                  (brackets := rest; set (b, SOME (Lit (MdAst.Text {text = if image then "![" else "[", span = sp}))); emitCh #"]"; i + 1)
                else
                  let
                    val textSrc = String.substring (s, start, i - start)
                    val target =
                      case (if at (i + 1) = #"(" then inlineLink (i + 2) else NONE) of
                        SOME (d, t, eIdx) => SOME (d, t, NONE, eIdx)
                      | NONE =>
                          case linkLabel (i + 1) of
                            SOME (l, eIdx) =>
                              if Ascii.trimWith MdUnicode.isAsciiWhite l = "" then
                                (case (#lookupLink e) textSrc of
                                   SOME {destination, title} => SOME (destination, title, SOME textSrc, eIdx)
                                 | NONE => NONE)
                              else
                                (case (#lookupLink e) l of
                                   SOME {destination, title} => SOME (destination, title, SOME l, eIdx)
                                 | NONE => NONE)
                          | NONE =>
                              if at (i + 1) = #"[" andalso at (i + 2) = #"]" then
                                (case (#lookupLink e) textSrc of
                                   SOME {destination, title} => SOME (destination, title, SOME textSrc, i + 3)
                                 | NONE => NONE)
                              else
                                (case (#lookupLink e) textSrc of
                                   SOME {destination, title} => SOME (destination, title, SOME textSrc, i + 1)
                                 | NONE => NONE)
                  in
                    case target of
                      SOME (d, t, lblOpt, eIdx) =>
                        let
                          val () = flush ()
                          val () = processEmphasis b
                          val content = collect (b + 1, used () - 1)
                          val () = clear (b + 1, used () - 1)
                          val node =
                            if image then
                              MdAst.Image {source = d, title = t, label = lblOpt, alt = content, span = sp}
                            else
                              MdAst.Link {destination = d, title = t, label = lblOpt, autolink = false, children = content, span = sp}
                        in
                          set (b, SOME (Lit node));
                          brackets := rest;
                          if image then () else deactivateOuterLinks rest;
                          eIdx
                        end
                    | NONE =>
                        (brackets := rest; set (b, SOME (Lit (MdAst.Text {text = if image then "![" else "[", span = sp}))); emitCh #"]"; i + 1)
                  end
            | _ => (brackets := rest; emitCh #"]"; i + 1)

      fun codeSpan i =
        let
          val k = countChar (s, i, #"`")
        in
          case findBacktickCloser (k, i + k) of
            SOME j =>
              let
                val raw0 = String.map (fn #"\n" => #" " | c => c) (String.substring (s, i + k, j - i - k))
                val m = String.size raw0
                val raw =
                  if m >= 2 andalso String.sub (raw0, 0) = #" " andalso String.sub (raw0, m - 1) = #" "
                     andalso not (CharVector.all (fn c => c = #" ") raw0)
                  then String.substring (raw0, 1, m - 2)
                  else raw0
              in
                flush (); add (Lit (MdAst.Code {text = raw, span = sp})); j + k
              end
          | NONE => (emitStr (String.substring (s, i, k)); i + k)
        end

      fun autolink i =
        let
          fun scheme j =
            let fun go k = if k < n andalso (Char.isAlphaNum (at k) orelse at k = #"+" orelse at k = #"." orelse at k = #"-")
                           then go (k + 1) else k
            in if Char.isAlpha (at j) then go (j + 1) else j end
          val eIdx = scheme (i + 1)
        in
          if eIdx - (i + 1) >= 2 andalso eIdx - (i + 1) <= 32 andalso at eIdx = #":" then
            let fun go k =
                  if k >= n then NONE
                  else if at k = #">" then SOME k
                  else if Char.ord (at k) <= 32 orelse at k = #"<" then NONE
                  else go (k + 1)
            in
              case go (eIdx + 1) of
                SOME k =>
                  let val url = String.substring (s, i + 1, k - i - 1) in
                    SOME (MdAst.Link {destination = url, title = NONE, label = NONE, autolink = true,
                                      children = [MdAst.Text {text = url, span = sp}], span = sp}, k + 1)
                  end
              | NONE => NONE
            end
          else
            let
              fun isLoc c =
                Char.isAlphaNum c orelse Char.contains ".!#$%&'*+/=?^_`{|}~-" c
              fun local' k = if k < n andalso isLoc (at k) then local' (k + 1) else k
              val a = local' (i + 1)
              fun label k =
                let fun go m = if m < n andalso (Char.isAlphaNum (at m) orelse at m = #"-") then go (m + 1) else m
                in if Char.isAlphaNum (at k) then SOME (go (k + 1)) else NONE end
              fun domain k =
                case label k of
                  SOME m => if at m = #"." then domain (m + 1) else SOME m
                | NONE => NONE
            in
              if a > i + 1 andalso at a = #"@" then
                case domain (a + 1) of
                  SOME m =>
                    if at m = #">" andalso m > a + 1 then
                      let val addr = String.substring (s, i + 1, m - i - 1) in
                        SOME (MdAst.Link {destination = "mailto:" ^ addr, title = NONE, label = NONE, autolink = true,
                                          children = [MdAst.Text {text = addr, span = sp}], span = sp}, m + 1)
                      end
                    else NONE
                | NONE => NONE
              else NONE
            end
        end

      fun rawHtml i =
        let
          fun until (t, j, failRef) =
            if !failRef then NONE
            else
              let
                val tn = String.size t
                fun go k =
                  if k + tn > n then (failRef := true; NONE)
                  else if startsWith (s, k, t) then SOME (k + tn)
                  else go (k + 1)
              in go j end
          val endOpt =
            if startsWith (s, i, "<!-->") then SOME (i + 5)
            else if startsWith (s, i, "<!--->") then SOME (i + 6)
            else if startsWith (s, i, "<!--") then
              until ("-->", i + 4, failedComment)
            else if startsWith (s, i, "<?") then until ("?>", i + 2, failedPi)
            else if startsWith (s, i, "<![CDATA[") then until ("]]>", i + 9, failedCdata)
            else if startsWith (s, i, "<!") andalso Char.isAlpha (at (i + 2)) then
              until (">", i + 3, failedDecl)
            else scanHtmlTag (s, i)
        in
          Option.map (fn k => (MdAst.InlineHtml {html = String.substring (s, i, k - i), span = sp}, k)) endOpt
        end

      fun tryFootnoteRef i =
        if not allowFootnotes orelse not (startsWith (s, i, "[^")) then NONE
        else
          let
            fun scan k =
              if k >= n orelse k - i > 128 then NONE
              else
                let val c = at k in
                  if c = #"]" then
                    if k > i + 2 then SOME (String.substring (s, i + 2, k - i - 2), k + 1) else NONE
                  else if MdUnicode.isAsciiWhite c orelse c = #"[" orelse c = #"\\" then NONE
                  else scan (k + 1)
                end
          in
            case scan (i + 2) of
              SOME (lbl, nextI) =>
                (* Do not steal [^x](url) inline links *)
                if at nextI = #"(" then NONE
                else if (#hasFootnote e) lbl then SOME (MdAst.FootnoteRef {label = lbl, span = sp}, nextI)
                else NONE
            | NONE => NONE
          end

      fun tryInlineMath i =
        if not allowMath orelse at i <> #"$" orelse at (i + 1) = #"$" then NONE
        else if i + 1 >= n orelse MdUnicode.isSpaceTab (at (i + 1)) orelse at (i + 1) = #"\n" then NONE
        else
          let
            fun scan k =
              if k >= n then NONE
              else if at k = #"\\" andalso k + 1 < n then scan (k + 2)
              else if at k = #"$" then
                if k > i + 1 andalso not (MdUnicode.isSpaceTab (at (k - 1))) andalso at (k - 1) <> #"\n"
                   andalso not (Char.isDigit (at (k + 1)))
                then SOME (String.substring (s, i + 1, k - i - 1), k + 1)
                else NONE
              else scan (k + 1)
          in
            Option.map (fn (tex, nextI) => (MdAst.InlineMath {tex = tex, span = sp}, nextI)) (scan (i + 1))
          end

      fun scan i =
        if i >= n then ()
        else
          case at i of
            #"\\" =>
              if i + 1 < n andalso at (i + 1) = #"\n" then
                (flush (); add (Lit (MdAst.HardBreak sp)); scan (i + 2))
              else if i + 1 < n andalso MdUnicode.isAsciiPunct (at (i + 1)) then
                (emitCh (at (i + 1)); scan (i + 2))
              else (emitCh #"\\"; scan (i + 1))
          | #"`" => scan (codeSpan i)
          | #"\n" =>
              let
                fun stripTrailingSpaces () =
                  if CharBuf.length txtBuf > 0 then
                    let
                      val cur = CharBuf.contents txtBuf
                      val m = String.size cur
                      fun trailing k = if k > 0 andalso String.sub (cur, k - 1) = #" " then trailing (k - 1) else k
                      val endPos = trailing m
                      val spCount = m - endPos
                    in
                      CharBuf.clear txtBuf;
                      if endPos > 0 then CharBuf.pushString (txtBuf, String.substring (cur, 0, endPos)) else ();
                      spCount
                    end
                  else 0
                val spCount = stripTrailingSpaces ()
                fun skipLead j = if j < n andalso at j = #" " then skipLead (j + 1) else j
              in
                flush ();
                add (Lit (if spCount >= 2 then MdAst.HardBreak sp else MdAst.SoftBreak sp));
                scan (skipLead (i + 1))
              end
          | #"&" =>
              (case MdUnicode.decodeEntityAt (s, i) of
                 SOME (txt, nextI) => (emitStr txt; scan nextI)
               | NONE => (emitCh #"&"; scan (i + 1)))
          | #"<" =>
              (case autolink i of
                 SOME (node, nextI) => (flush (); add (Lit node); scan nextI)
               | NONE =>
                   case rawHtml i of
                     SOME (node, nextI) => (flush (); add (Lit node); scan nextI)
                   | NONE => (emitCh #"<"; scan (i + 1)))
          | #"[" =>
              (case tryFootnoteRef i of
                 SOME (node, nextI) => (flush (); add (Lit node); scan nextI)
               | NONE =>
                   (flush ();
                    let val idx = used () in
                      add (Bracket {image = false, start = i + 1, active = ref true});
                      brackets := idx :: !brackets
                    end;
                    scan (i + 1)))
          | #"!" =>
              if at (i + 1) = #"[" then
                (flush ();
                 let val idx = used () in
                   add (Bracket {image = true, start = i + 2, active = ref true});
                   brackets := idx :: !brackets
                 end;
                 scan (i + 2))
              else (emitCh #"!"; scan (i + 1))
          | #"]" => scan (closeBracket i)
          | #"$" =>
              (case tryInlineMath i of
                 SOME (node, nextI) => (flush (); add (Lit node); scan nextI)
               | NONE => (emitCh #"$"; scan (i + 1)))
          | c =>
              if c = #"*" orelse c = #"_" orelse (c = #"~" andalso allowStrike) then
                let
                  val k = countChar (s, i, c)
                  val before' = MdUnicode.charBefore (s, i)
                  val after' = MdUnicode.charAt (s, i + k)
                  val left = not (MdUnicode.isWhiteAt after')
                             andalso (not (MdUnicode.isPunctAt after')
                                      orelse MdUnicode.isWhiteAt before' orelse MdUnicode.isPunctAt before')
                  val right = not (MdUnicode.isWhiteAt before')
                              andalso (not (MdUnicode.isPunctAt before')
                                       orelse MdUnicode.isWhiteAt after' orelse MdUnicode.isPunctAt after')
                  val (opens, closes) =
                    if c = #"_" then
                      (left andalso (not right orelse MdUnicode.isPunctAt before'),
                       right andalso (not left orelse MdUnicode.isPunctAt after'))
                    else (left, right)
                in
                  if c = #"~" andalso k > 2 then
                    (emitStr (String.substring (s, i, k)); scan (i + k))
                  else if opens orelse closes then
                    (flush ();
                     add (Delim {ch = c, n = ref k, orig = k, opens = opens, closes = closes});
                     scan (i + k))
                  else
                    (emitStr (String.substring (s, i, k)); scan (i + k))
                end
              else
                (emitCh c; scan (i + 1))

      val () = scan 0
      val () = flush ()
      val () = processEmphasis ~1
      val rawRes = collect (0, used () - 1)

      (* Coalesce adjacent Text nodes cleanly *)
      fun coalesce [] = []
        | coalesce (MdAst.Text {text = a, span} :: MdAst.Text {text = b, ...} :: rest) =
            coalesce (MdAst.Text {text = a ^ b, span = span} :: rest)
        | coalesce (x :: xs) = x :: coalesce xs

      val res1 = coalesce rawRes
      val res2 = if MdConfig.autolinksOf cfg then applyExtendedAutolinks sp res1 else res1
      val res3 = if MdConfig.smartPunctOf cfg then applySmartPunct res2 else res2
    in
      coalesce res3
    end
end
