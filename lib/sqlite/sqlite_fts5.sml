(* file: lib/sqlite/sqlite_fts5.sml *)
(* SQLite FTS5 Full-Text Search virtual table module with binary-compatible
   shadow tables (`%_data`, `%_idx`, `%_content`, `%_docsize`, `%_config`),
   built-in tokenizers, query parser, BM25 ranking, `highlight`, and `snippet`.

   Implements: SQLITE_FTS5 *)
structure SqliteFts5 :> SQLITE_FTS5 =
struct
  type token =
    {text : string,
     startByte : int,
     endByte : int,
     colocated : bool}

  type tokenizer =
    {name : string,
     tokenize : string -> token list}

  (* ---- Code-point set helpers ---- *)

  fun cpSetFromString (s : string) : IntSet.set =
    Utf8.foldl (fn (cp, acc) => IntSet.add (acc, cp)) IntSet.empty s

  fun isCombiningDiacritic1 (cp : int) : bool =
    (cp >= 0x0300 andalso cp <= 0x036F)
    orelse (cp >= 0x1AB0 andalso cp <= 0x1AFF)
    orelse (cp >= 0x1DC0 andalso cp <= 0x1DFF)
    orelse (cp >= 0x20D0 andalso cp <= 0x20FF)
    orelse (cp >= 0xFE20 andalso cp <= 0xFE2F)

  fun foldUnicode61Cp (removeDiacritics : int, cp : int) : int list =
    if cp < 128 then
      if cp >= 65 andalso cp <= 90 then [cp + 32] else [cp]
    else if removeDiacritics <= 0 then
      [CaseFold.foldCodePoint cp]
    else
      let
        val decomp = Normalize.nfdList [cp]
        fun keep c =
          if removeDiacritics >= 2 then
            CodePoint.category c <> CodePoint.NonspacingMark
          else
            not (isCombiningDiacritic1 c)
        val filtered = List.filter keep decomp
      in
        List.map CaseFold.foldCodePoint filtered
      end

  fun unicode61Tokenizer {removeDiacritics : int, tokenChars : string, separators : string} : tokenizer =
    let
      val tokSet = cpSetFromString tokenChars
      val sepSet = cpSetFromString separators

      fun isTokenCp (cp : int) : bool =
        if IntSet.member (sepSet, cp) then false
        else if IntSet.member (tokSet, cp) then true
        else if cp < 128 then
          (cp >= 48 andalso cp <= 57)
          orelse (cp >= 65 andalso cp <= 90)
          orelse (cp >= 97 andalso cp <= 122)
        else
          case CodePoint.major (CodePoint.category cp) of
            CodePoint.Letter => true
          | CodePoint.Number => true
          | CodePoint.Mark => true
          | _ => false

      fun tokenize (s : string) : token list =
        let
          val n = String.size s
          val buf = CharBuf.new 32
          fun flush (startB, endB, acc) =
            if startB < 0 orelse CharBuf.length buf = 0 then
              (CharBuf.clear buf; acc)
            else
              let
                val txt = CharBuf.toString buf
                val () = CharBuf.clear buf
              in
                {text = txt, startByte = startB, endByte = endB, colocated = false} :: acc
              end

          fun loop (i, startB, endB, acc) =
            if i >= n then List.rev (flush (startB, endB, acc))
            else
              let
                val (cp, w) = Utf8.next (s, i)
                val nextI = i + w
              in
                if isTokenCp cp then
                  let
                    val folded = foldUnicode61Cp (removeDiacritics, cp)
                    val sB = if startB < 0 then i else startB
                    val () = List.app (fn c => CharBuf.pushString (buf, Utf8.encode c)) folded
                  in
                    loop (nextI, sB, nextI, acc)
                  end
                else
                  let
                    val acc' = flush (startB, endB, acc)
                  in
                    loop (nextI, ~1, ~1, acc')
                  end
              end
        in
          loop (0, ~1, ~1, [])
        end
    in
      {name = "unicode61", tokenize = tokenize}
    end

  fun asciiTokenizer {tokenChars : string, separators : string} : tokenizer =
    let
      val arr = Array.tabulate (256, fn i =>
        (i >= 128)
        orelse (i >= 48 andalso i <= 57)
        orelse (i >= 65 andalso i <= 90)
        orelse (i >= 97 andalso i <= 122))
      val () = CharVector.app (fn c => Array.update (arr, Char.ord c, true)) tokenChars
      val () = CharVector.app (fn c => Array.update (arr, Char.ord c, false)) separators
      val tokVec = Array.vector arr

      fun tokenize (s : string) : token list =
        let
          val n = String.size s
          val buf = CharBuf.new 32
          fun flush (startB, endB, acc) =
            if startB < 0 orelse CharBuf.length buf = 0 then
              (CharBuf.clear buf; acc)
            else
              let
                val txt = CharBuf.toString buf
                val () = CharBuf.clear buf
              in
                {text = txt, startByte = startB, endByte = endB, colocated = false} :: acc
              end

          fun loop (i, startB, endB, acc) =
            if i >= n then List.rev (flush (startB, endB, acc))
            else
              let
                val c = String.sub (s, i)
                val b = Char.ord c
              in
                if Vector.sub (tokVec, b) then
                  let
                    val lc = Ascii.toLowerChar c
                    val sB = if startB < 0 then i else startB
                    val () = CharBuf.pushChar (buf, lc)
                  in
                    loop (i + 1, sB, i + 1, acc)
                  end
                else
                  loop (i + 1, ~1, ~1, flush (startB, endB, acc))
              end
        in
          loop (0, ~1, ~1, [])
        end
    in
      {name = "ascii", tokenize = tokenize}
    end

  (* ---- Martin Porter (1980) English Stemmer ---- *)

  fun isPureAsciiLower (s : string) : bool =
    let
      val n = String.size s
      fun loop i =
        if i >= n then true
        else
          let val c = String.sub (s, i)
          in (c >= #"a" andalso c <= #"z") andalso loop (i + 1)
          end
    in
      n >= 3 andalso loop 0
    end

  fun porterStem (word : string) : string =
    if not (isPureAsciiLower word) then word
    else
      let
        val len0 = String.size word
        val buf = Array.tabulate (len0 + 8, fn i =>
          if i < len0 then String.sub (word, i) else #"\000")

        fun at i = Array.sub (buf, i)

        fun isCons (i : int) : bool =
          case at i of
            #"a" => false | #"e" => false | #"i" => false
          | #"o" => false | #"u" => false
          | #"y" => if i = 0 then true else not (isCons (i - 1))
          | _ => true

        fun measure (n : int) : int =
          let
            fun skipCons i =
              if i >= n then n
              else if isCons i then skipCons (i + 1)
              else i
            fun countVC (i, m) =
              if i >= n then m
              else
                let
                  fun skipV j =
                    if j >= n then n
                    else if not (isCons j) then skipV (j + 1)
                    else j
                  val j = skipV i
                in
                  if j >= n then m
                  else
                    let
                      fun skipC k =
                        if k >= n then n
                        else if isCons k then skipC (k + 1)
                        else k
                    in
                      countVC (skipC (j + 1), m + 1)
                    end
                end
          in
            countVC (skipCons 0, 0)
          end

        fun hasVowel (n : int) : bool =
          let
            fun loop i =
              if i >= n then false
              else if not (isCons i) then true
              else loop (i + 1)
          in
            loop 0
          end

        fun isDoubleC (n : int) : bool =
          n >= 2 andalso at (n - 1) = at (n - 2) andalso isCons (n - 1)

        fun isCvc (n : int) : bool =
          n >= 3
          andalso isCons (n - 1)
          andalso not (isCons (n - 2))
          andalso isCons (n - 3)
          andalso let val c = at (n - 1)
                in c <> #"w" andalso c <> #"x" andalso c <> #"y"
                end

        fun endsWith (n : int, suf : string) : bool =
          let
            val m = String.size suf
            fun cmp i =
              if i >= m then true
              else at (n - m + i) = String.sub (suf, i) andalso cmp (i + 1)
          in
            n >= m andalso cmp 0
          end

        fun setSuf (stemLen : int, rep : string) : int =
          let
            val m = String.size rep
            fun loop i =
              if i >= m then stemLen + m
              else (Array.update (buf, stemLen + i, String.sub (rep, i)); loop (i + 1))
          in
            loop 0
          end

        fun replaceList (n : int, cond : int -> bool, rules : (string * string) list) : int =
          case rules of
            [] => n
          | (suf, rep) :: rest =>
              if endsWith (n, suf) then
                let val stemLen = n - String.size suf
                in if cond stemLen then setSuf (stemLen, rep) else n
                end
              else replaceList (n, cond, rest)

        (* Step 1a *)
        val n1a =
          if endsWith (len0, "sses") then len0 - 2
          else if endsWith (len0, "ies") then setSuf (len0 - 3, "i")
          else if endsWith (len0, "ss") then len0
          else if endsWith (len0, "s") then len0 - 1
          else len0

        (* Step 1b *)
        val n1b =
          if endsWith (n1a, "eed") then
            let val s = n1a - 3
            in if measure s > 0 then n1a - 1 else n1a
            end
          else
            let
              val (did, nAfter) =
                if endsWith (n1a, "ed") then
                  let val s = n1a - 2
                  in if hasVowel s then (true, s) else (false, n1a)
                  end
                else if endsWith (n1a, "ing") then
                  let val s = n1a - 3
                  in if hasVowel s then (true, s) else (false, n1a)
                  end
                else (false, n1a)
            in
              if not did then nAfter
              else if endsWith (nAfter, "at") orelse endsWith (nAfter, "bl") orelse endsWith (nAfter, "iz") then
                setSuf (nAfter, "e")
              else if isDoubleC nAfter andalso at (nAfter - 1) <> #"l" andalso at (nAfter - 1) <> #"s" andalso at (nAfter - 1) <> #"z" then
                nAfter - 1
              else if measure nAfter = 1 andalso isCvc nAfter then
                setSuf (nAfter, "e")
              else nAfter
            end

        (* Step 1c *)
        val n1c =
          if endsWith (n1b, "y") andalso hasVowel (n1b - 1) then
            setSuf (n1b - 1, "i")
          else n1b

        (* Step 2 *)
        val n2 = replaceList (n1c, fn s => measure s > 0,
          [("ational", "ate"), ("tional", "tion"), ("enci", "ence"), ("anci", "ance"),
           ("izer", "ize"), ("bli", "ble"), ("alli", "al"), ("entli", "ent"),
           ("eli", "e"), ("ousli", "ous"), ("ization", "ize"), ("ation", "ate"),
           ("ator", "ate"), ("alism", "al"), ("iveness", "ive"), ("fulness", "ful"),
           ("ousness", "ous"), ("aliti", "al"), ("iviti", "ive"), ("biliti", "ble"),
           ("logi", "log")])

        (* Step 3 *)
        val n3 = replaceList (n2, fn s => measure s > 0,
          [("icate", "ic"), ("ative", ""), ("alize", "al"), ("iciti", "ic"),
           ("ical", "ic"), ("ful", ""), ("ness", "")])

        (* Step 4 *)
        val n4 =
          if endsWith (n3, "ion") then
            let val s = n3 - 3
            in if measure s > 1 andalso s > 0 andalso (at (s - 1) = #"s" orelse at (s - 1) = #"t") then s
               else n3
            end
          else replaceList (n3, fn s => measure s > 1,
            [("al", ""), ("ance", ""), ("ence", ""), ("er", ""), ("ic", ""),
             ("able", ""), ("ible", ""), ("ant", ""), ("ement", ""), ("ment", ""),
             ("ent", ""), ("ou", ""), ("ism", ""), ("ate", ""), ("iti", ""),
             ("ous", ""), ("ive", ""), ("ize", "")])

        (* Step 5a *)
        val n5a =
          if endsWith (n4, "e") then
            let
              val s = n4 - 1
              val m = measure s
            in
              if m > 1 orelse (m = 1 andalso not (isCvc s)) then s else n4
            end
          else n4

        (* Step 5b *)
        val n5b =
          if measure n5a > 1 andalso isDoubleC n5a andalso at (n5a - 1) = #"l" then
            n5a - 1
          else n5a
      in
        CharVector.tabulate (n5b, fn i => at i)
      end

  fun porterTokenizer (base : tokenizer) : tokenizer =
    {name = "porter",
     tokenize = fn s =>
       List.map (fn tok =>
         {text = porterStem (#text tok),
          startByte = #startByte tok,
          endByte = #endByte tok,
          colocated = #colocated tok}) (#tokenize base s)}

  fun trigramTokenizer {caseSensitive : bool} : tokenizer =
    let
      fun tokenize (s : string) : token list =
        let
          val n = String.size s
          fun collect (i, acc) =
            if i >= n then Vector.fromList (List.rev acc)
            else
              let
                val (cp, w) = Utf8.next (s, i)
                val cp' = if caseSensitive then cp else CaseFold.foldCodePoint cp
              in
                collect (i + w, (cp', i, i + w) :: acc)
              end
          val cps = collect (0, [])
          val m = Vector.length cps
          fun build (i, acc) =
            if i + 2 >= m then List.rev acc
            else
              let
                val (c0, s0, _) = Vector.sub (cps, i)
                val (c1, _, _) = Vector.sub (cps, i + 1)
                val (c2, _, e2) = Vector.sub (cps, i + 2)
                val txt = Utf8.implode [c0, c1, c2]
              in
                build (i + 1, {text = txt, startByte = s0, endByte = e2, colocated = false} :: acc)
              end
        in
          build (0, [])
        end
    in
      {name = "trigram", tokenize = tokenize}
    end

  (* ---- Big-Endian SQLite Varint Codec (shared via SqliteFormat) ---- *)

  fun putVarint64 (buf : ByteBuf.t, w : Word64.word) : unit =
    ByteBuf.pushBytes (buf, SqliteFormat.encodeVarint w)

  fun putVarintInt (buf : ByteBuf.t, n : int) : unit =
    putVarint64 (buf, Word64.fromInt n)

  fun putVarintInt64 (buf : ByteBuf.t, n : Int64.int) : unit =
    putVarint64 (buf, Word64.fromLargeInt (Int64.toLarge n))

  fun getVarint64 (v : Word8Vector.vector, i : int) : Word64.word * int =
    SqliteFormat.decodeVarint (v, i)
    handle SqliteFormat.FormatError _ => (0w0, Word8Vector.length v)

  fun getVarintInt (v : Word8Vector.vector, i : int) : int * int =
    let
      val (w, nextI) = getVarint64 (v, i)
      val clamped =
        if Word64.> (w, 0w1073741823) then 1073741823
        else Word64.toInt w
    in
      (clamped, nextI)
    end

  fun getVarintInt64 (v : Word8Vector.vector, i : int) : Int64.int * int =
    let val (w, nextI) = getVarint64 (v, i)
    in (Int64.fromLarge (Word64.toLargeIntX w), nextI)
    end

  (* ---- Identifier / SQL helpers ---- *)

  fun quoteIdent (s : string) : string =
    let
      val buf = CharBuf.new (String.size s + 4)
      val () = CharBuf.pushChar (buf, #"\"")
      val () = CharVector.app (fn c =>
        if c = #"\"" then CharBuf.pushString (buf, "\"\"")
        else CharBuf.pushChar (buf, c)) s
      val () = CharBuf.pushChar (buf, #"\"")
    in
      CharBuf.toString buf
    end

  fun trimQuotes (s : string) : string =
    let
      val t = Ascii.trim s
      val n = String.size t
    in
      if n >= 2 then
        let
          val c0 = String.sub (t, 0)
          val c1 = String.sub (t, n - 1)
        in
          if (c0 = #"'" andalso c1 = #"'")
             orelse (c0 = #"\"" andalso c1 = #"\"")
             orelse (c0 = #"`" andalso c1 = #"`")
             orelse (c0 = #"[" andalso c1 = #"]") then
            String.substring (t, 1, n - 2)
          else t
        end
      else t
    end

  fun splitWords (s : string) : string list =
    let
      val n = String.size s
      fun skipWs i =
        if i < n andalso Ascii.isSpace (String.sub (s, i)) then skipWs (i + 1) else i
      fun loop (i, acc) =
        let val i0 = skipWs i
        in
          if i0 >= n then List.rev acc
          else
            let
              val c = String.sub (s, i0)
            in
              if c = #"'" orelse c = #"\"" then
                let
                  fun scanQ j =
                    if j >= n then j
                    else if String.sub (s, j) = c then
                      if j + 1 < n andalso String.sub (s, j + 1) = c then scanQ (j + 2)
                      else j + 1
                    else scanQ (j + 1)
                  val i1 = scanQ (i0 + 1)
                  val inner =
                    if i1 > i0 + 1 andalso String.sub (s, i1 - 1) = c then
                      String.substring (s, i0 + 1, i1 - i0 - 2)
                    else String.substring (s, i0 + 1, i1 - i0 - 1)
                in
                  loop (i1, inner :: acc)
                end
              else
                let
                  fun scanW j =
                    if j < n andalso not (Ascii.isSpace (String.sub (s, j))) then scanW (j + 1) else j
                  val i1 = scanW i0
                in
                  loop (i1, String.substring (s, i0, i1 - i0) :: acc)
                end
            end
        end
    in
      loop (0, [])
    end

  (* ---- FTS5 table configuration ---- *)

  datatype content_mode =
      ContentInternal
    | ContentNone
    | ContentExternal of string

  datatype detail_mode =
      DetailFull
    | DetailColumn
    | DetailNone

  type col_spec =
    {name : string,
     unindexed : bool}

  type fts_config =
    {cols : col_spec list,
     tokenizer : tokenizer,
     trigramCaseSensitive : bool,
     prefixes : int list,
     content : content_mode,
     contentRowid : string,
     columnsize : bool,
     contentlessDelete : bool,
     detail : detail_mode}

  fun findTokenizer (extra : tokenizer list, name : string) : tokenizer option =
    let val lc = Ascii.toLower name
    in List.find (fn t => Ascii.toLower (#name t) = lc) extra
    end

  fun buildTokenizerWithMeta (extra : tokenizer list, words : string list) : tokenizer * bool =
    let
      fun parseUnicode61 args =
        let
          fun loop ([], rd, tc, sep) =
                unicode61Tokenizer {removeDiacritics = rd, tokenChars = tc, separators = sep}
            | loop (k :: v :: rest, rd, tc, sep) =
                let val kl = Ascii.toLower k
                in
                  if kl = "remove_diacritics" then
                    loop (rest, Option.getOpt (Int.fromString v, rd), tc, sep)
                  else if kl = "tokenchars" then
                    loop (rest, rd, v, sep)
                  else if kl = "separators" then
                    loop (rest, rd, tc, v)
                  else
                    loop (rest, rd, tc, sep)
                end
            | loop ([_], rd, tc, sep) =
                unicode61Tokenizer {removeDiacritics = rd, tokenChars = tc, separators = sep}
        in
          loop (args, 1, "", "")
        end

      fun parseAscii args =
        let
          fun loop ([], tc, sep) =
                asciiTokenizer {tokenChars = tc, separators = sep}
            | loop (k :: v :: rest, tc, sep) =
                let val kl = Ascii.toLower k
                in
                  if kl = "tokenchars" then loop (rest, v, sep)
                  else if kl = "separators" then loop (rest, tc, v)
                  else loop (rest, tc, sep)
                end
            | loop ([_], tc, sep) =
                asciiTokenizer {tokenChars = tc, separators = sep}
        in
          loop (args, "", "")
        end

      fun parseTrigram args =
        let
          fun loop ([], cs) = (trigramTokenizer {caseSensitive = cs}, cs)
            | loop (k :: v :: rest, cs) =
                if Ascii.toLower k = "case_sensitive" then
                  loop (rest, Option.getOpt (Int.fromString v, 0) <> 0)
                else loop (rest, cs)
            | loop ([_], cs) = (trigramTokenizer {caseSensitive = cs}, cs)
        in
          loop (args, false)
        end
    in
      case words of
        [] => (unicode61Tokenizer {removeDiacritics = 1, tokenChars = "", separators = ""}, false)
      | head :: rest =>
          let val hl = Ascii.toLower head
          in
            if hl = "porter" then
              let
                val (base, trigCs) =
                  case rest of
                    [] => (unicode61Tokenizer {removeDiacritics = 1, tokenChars = "", separators = ""}, false)
                  | _ => buildTokenizerWithMeta (extra, rest)
              in
                (porterTokenizer base, trigCs)
              end
            else if hl = "unicode61" then (parseUnicode61 rest, false)
            else if hl = "ascii" then (parseAscii rest, false)
            else if hl = "trigram" then parseTrigram rest
            else
              case findTokenizer (extra, head) of
                SOME t => (t, false)
              | NONE => (unicode61Tokenizer {removeDiacritics = 1, tokenChars = "", separators = ""}, false)
          end
    end

  fun parseCreateArgs (extraTokenizers : tokenizer list, args : string list) : fts_config =
    let
      fun splitEq (s : string) : (string * string) option =
        let
          val n = String.size s
          fun loop i =
            if i >= n then NONE
            else if String.sub (s, i) = #"=" then
              SOME (Ascii.trim (String.substring (s, 0, i)),
                    Ascii.trim (String.extract (s, i + 1, NONE)))
            else loop (i + 1)
        in
          loop 0
        end

      fun parsePrefixVal (v : string) : int list =
        let
          val ws = String.tokens (fn c => c = #"," orelse Ascii.isSpace c) (trimQuotes v)
          val nums = List.mapPartial Int.fromString ws
        in
          ListSort.sortUnique Int.compare (List.filter (fn x => x > 0) nums)
        end

      fun parseColArg (raw : string) : col_spec =
        let
          val ws = splitWords (Ascii.trim raw)
        in
          case ws of
            [] => {name = "c0", unindexed = false}
          | c :: rest =>
              let val unidx = List.exists (fn w => Ascii.toLower w = "unindexed") rest
              in {name = trimQuotes c, unindexed = unidx}
              end
        end

      fun loop ([], cols, tok, trigCs, pfx, cont, crowid, colsz, clDel, det) =
            {cols = List.rev cols,
             tokenizer = tok,
             trigramCaseSensitive = trigCs,
             prefixes = ListSort.sortUnique Int.compare pfx,
             content = cont,
             contentRowid = crowid,
             columnsize = colsz,
             contentlessDelete = clDel,
             detail = det}
        | loop (arg :: rest, cols, tok, trigCs, pfx, cont, crowid, colsz, clDel, det) =
            case splitEq arg of
              SOME (k, v) =>
                let val kl = Ascii.toLower k
                in
                  if kl = "tokenize" then
                    let
                      val ws = splitWords (trimQuotes v)
                      val (tok', trigCs') = buildTokenizerWithMeta (extraTokenizers, ws)
                    in
                      loop (rest, cols, tok', trigCs', pfx, cont, crowid, colsz, clDel, det)
                    end
                  else if kl = "prefix" then
                    loop (rest, cols, tok, trigCs, pfx @ parsePrefixVal v, cont, crowid, colsz, clDel, det)
                  else if kl = "content" then
                    let
                      val cv = trimQuotes v
                      val cm = if cv = "" then ContentNone else ContentExternal cv
                    in
                      loop (rest, cols, tok, trigCs, pfx, cm, crowid, colsz, clDel, det)
                    end
                  else if kl = "content_rowid" then
                    loop (rest, cols, tok, trigCs, pfx, cont, trimQuotes v, colsz, clDel, det)
                  else if kl = "columnsize" then
                    let val b = Option.getOpt (Int.fromString (trimQuotes v), 1) <> 0
                    in loop (rest, cols, tok, trigCs, pfx, cont, crowid, b, clDel, det)
                    end
                  else if kl = "contentless_delete" then
                    let val b = Option.getOpt (Int.fromString (trimQuotes v), 0) <> 0
                    in loop (rest, cols, tok, trigCs, pfx, cont, crowid, colsz, b, det)
                    end
                  else if kl = "detail" then
                    let
                      val dv = Ascii.toLower (trimQuotes v)
                      val d =
                        if dv = "column" then DetailColumn
                        else if dv = "none" then DetailNone
                        else DetailFull
                    in
                      loop (rest, cols, tok, trigCs, pfx, cont, crowid, colsz, clDel, d)
                    end
                  else
                    loop (rest, cols, tok, trigCs, pfx, cont, crowid, colsz, clDel, det)
                end
            | NONE =>
                loop (rest, parseColArg arg :: cols, tok, trigCs, pfx, cont, crowid, colsz, clDel, det)

      val defTok = unicode61Tokenizer {removeDiacritics = 1, tokenChars = "", separators = ""}
    in
      loop (args, [], defTok, false, [], ContentInternal, "rowid", true, false, DetailFull)
    end

  (* ---- Posting representation & segment binary codec ---- *)

  (* For a single (termKey, rowid):
     - Delete tombstone
     - Positions grouped by column: (colIdx * pos list) list (detail=full)
       or column numbers (detail=column: pos list = []) or empty (detail=none). *)
  datatype doc_entry =
      DocDelete of Int64.int
    | DocPresent of Int64.int * (int * int list) list

  fun entryRowid (DocDelete r) = r
    | entryRowid (DocPresent (r, _)) = r

  fun cmpEntry (a : doc_entry, b : doc_entry) : order =
    Int64.compare (entryRowid a, entryRowid b)

  (* Encode position list for one document according to detail_mode *)
  fun encodePosList (det : detail_mode, colPos : (int * int list) list) : Word8Vector.vector =
    case det of
      DetailNone => Word8Vector.fromList []
    | DetailColumn =>
        let
          val buf = ByteBuf.new 16
          fun loop (_, []) = ()
            | loop (prevCol, (c, _) :: rest) =
                let val delta = (c - prevCol) + 2
                in putVarintInt (buf, delta); loop (c, rest)
                end
        in
          loop (0, colPos);
          ByteBuf.toVector buf
        end
    | DetailFull =>
        let
          val buf = ByteBuf.new 32
          fun emitCol (c, ps) =
            let
              val () =
                if c > 0 then
                  (ByteBuf.pushIntByte (buf, 1); putVarintInt (buf, c))
                else ()
              fun emitPs (_, []) = ()
                | emitPs (prevP, p :: rest) =
                    let val delta = (p - prevP) + 2
                    in putVarintInt (buf, delta); emitPs (p, rest)
                    end
            in
              emitPs (0, ps)
            end
        in
          List.app emitCol colPos;
          ByteBuf.toVector buf
        end

  fun decodePosList (det : detail_mode, v : Word8Vector.vector, startOff : int, byteLen : int) : (int * int list) list =
    let
      val vLen = Word8Vector.length v
      val sOff = Int.max (0, startOff)
      val endOff = Int.min (vLen, sOff + Int.max (0, byteLen))
    in
      case det of
        DetailNone => []
      | DetailColumn =>
          let
            fun loop (i, prevCol, acc) =
              if i >= endOff then List.rev acc
              else
                let
                  val (delta, nextI) = getVarintInt (v, i)
                in
                  if nextI <= i then List.rev acc
                  else
                    let val col = prevCol + (delta - 2)
                    in loop (nextI, col, (col, []) :: acc)
                    end
                end
          in
            loop (sOff, 0, [])
          end
      | DetailFull =>
          let
            fun loop (i, curCol, prevPos, curPs, acc) =
              if i >= endOff then
                let val acc' = if null curPs then acc else (curCol, List.rev curPs) :: acc
                in List.rev acc'
                end
              else
                let
                  val b = Word8.toInt (Word8Vector.sub (v, i))
                in
                  if b = 1 then
                    if i + 1 >= endOff then
                      let val acc' = if null curPs then acc else (curCol, List.rev curPs) :: acc
                      in List.rev acc'
                      end
                    else
                      let
                        val acc' = if null curPs then acc else (curCol, List.rev curPs) :: acc
                        val (newCol, nextI) = getVarintInt (v, i + 1)
                      in
                        if nextI <= i + 1 then List.rev acc'
                        else loop (nextI, newCol, 0, [], acc')
                      end
                  else
                    let
                      val (delta, nextI) = getVarintInt (v, i)
                    in
                      if nextI <= i then
                        let val acc' = if null curPs then acc else (curCol, List.rev curPs) :: acc
                        in List.rev acc'
                        end
                      else
                        let val pos = prevPos + (delta - 2)
                        in loop (nextI, curCol, pos, pos :: curPs, acc)
                        end
                    end
                end
          in
            loop (sOff, 0, 0, [], [])
          end
    end

  fun commonPrefixLen (a : string, b : string) : int =
    let
      val la = String.size a
      val lb = String.size b
      val n = if la < lb then la else lb
      fun loop i =
        if i >= n then n
        else if String.sub (a, i) = String.sub (b, i) then loop (i + 1)
        else i
    in
      loop 0
    end

  (* Shortest prefix of `hi` strictly greater than `lo` in byte order. *)
  fun shortestSeparator (lo : string, hi : string) : string =
    let
      val k = commonPrefixLen (lo, hi)
    in
      if k < String.size hi then String.substring (hi, 0, k + 1)
      else hi
    end

  (* Build binary segment pages + %_idx rows for a sorted list of (termKey, doc_entry list). *)
  type seg_page =
    {pgno : int,
     block : Word8Vector.vector}

  type idx_row =
    {term : Word8Vector.vector,
     pgnoVal : int}

  fun encodeSegment (pgsz : int, det : detail_mode, termList : (string * doc_entry list) list)
      : seg_page list * idx_row list =
    let
      val targetSz = Int.min (65000, Int.max (64, pgsz))
      val curBuf = ByteBuf.new targetSz
      val () = ByteBuf.pushZeros (curBuf, 4) (* reserve iRowidPrev + nPgSz *)
      val curRowidPrev = ref 0
      val needAbsRowidOnPage = ref false
      val curTermOffs : int list ref = ref []
      val curFirstTerm : string option ref = ref NONE
      val curLastTerm : string ref = ref ""
      val prevPageLastTerm : string ref = ref ""
      val prevTermOnPage : string ref = ref ""
      val pgnoRef = ref 1
      val pagesRev : seg_page list ref = ref []
      val idxRev : idx_row list ref = ref []

      fun finalizePage (isMidDoclist : bool) : unit =
        let
          val bodyLen = ByteBuf.length curBuf
          val offs = List.rev (!curTermOffs)
          val () =
            case offs of
              [] => ()
            | o0 :: rest =>
                let
                  fun emitOffs (_, []) = ()
                    | emitOffs (prev, x :: xs) =
                        (putVarintInt (curBuf, x - prev); emitOffs (x, xs))
                in
                  putVarintInt (curBuf, o0);
                  emitOffs (o0, rest)
                end
          val raw = ByteBuf.toVector curBuf
          val arr = Word8Array.tabulate (Word8Vector.length raw, fn i => Word8Vector.sub (raw, i))
          val () = Binary.setU16BE (arr, 0, !curRowidPrev)
          val () = Binary.setU16BE (arr, 2, bodyLen)
          val block = Word8Array.vector arr
          val p = !pgnoRef
          val () = pagesRev := {pgno = p, block = block} :: (!pagesRev)
          val () =
            if p = 1 then
              idxRev := {term = Word8Vector.fromList [], pgnoVal = p * 2} :: (!idxRev)
            else
              case !curFirstTerm of
                NONE => ()
              | SOME ft =>
                  let
                    val sep = shortestSeparator (!prevPageLastTerm, ft)
                  in
                    idxRev := {term = Byte.stringToBytes sep, pgnoVal = p * 2} :: (!idxRev)
                  end
          val () =
            if !curLastTerm <> "" then prevPageLastTerm := !curLastTerm else ()
          val () = pgnoRef := p + 1
          val () = ByteBuf.clear curBuf
          val () = ByteBuf.pushZeros (curBuf, 4)
          val () = curRowidPrev := 0
          val () = needAbsRowidOnPage := isMidDoclist
          val () = curTermOffs := []
          val () = curFirstTerm := NONE
          val () = prevTermOnPage := ""
        in
          ()
        end

      fun writeBytesWithSpan (bytes : Word8Vector.vector) : unit =
        let
          val total = Word8Vector.length bytes
          fun loop off =
            if off >= total then ()
            else
              let
                val avail = targetSz - ByteBuf.length curBuf
              in
                if avail <= 0 then
                  (finalizePage true; loop off)
                else
                  let
                    val chunk = Int.min (avail, total - off)
                    val () = ByteBuf.pushSlice (curBuf, Word8VectorSlice.slice (bytes, off, SOME chunk))
                  in
                    if off + chunk < total then
                      (finalizePage true; loop (off + chunk))
                    else ()
                  end
              end
        in
          loop 0
        end

      fun encodeOneDoc (useAbs : bool, prevRowid : Int64.int, ent : doc_entry) : Word8Vector.vector * Int64.int =
        let
          val dbuf = ByteBuf.new 32
          val rid = entryRowid ent
          val deltaOrAbs = if useAbs then rid else Int64.- (rid, prevRowid)
          val () = putVarintInt64 (dbuf, deltaOrAbs)
          val () =
            case ent of
              DocDelete _ =>
                (case det of
                   DetailNone => ByteBuf.pushIntByte (dbuf, 0)
                 | _ => putVarintInt (dbuf, 1))
            | DocPresent (_, colPos) =>
                (case det of
                   DetailNone => ()
                 | _ =>
                     let
                       val posBytes = encodePosList (det, colPos)
                       val posLen = Word8Vector.length posBytes
                     in
                       putVarintInt (dbuf, posLen * 2);
                       ByteBuf.pushBytes (dbuf, posBytes)
                     end)
        in
          (ByteBuf.toVector dbuf, rid)
        end

      fun processTerm (termKey : string, docs : doc_entry list) : unit =
        if null docs then ()
        else
          let
            (* If almost out of room on current page, flush before starting new term *)
            val keyLen = String.size termKey
            val estHeader = 4 + keyLen + 8
            val () =
              if ByteBuf.length curBuf > 4 andalso ByteBuf.length curBuf + estHeader > targetSz then
                finalizePage false
              else ()
            val () = needAbsRowidOnPage := false
            val termOff = ByteBuf.length curBuf
            val () = curTermOffs := termOff :: (!curTermOffs)
            val () =
              case !curFirstTerm of
                NONE => curFirstTerm := SOME termKey
              | SOME _ => ()
            val () = curLastTerm := termKey
            val tbuf = ByteBuf.new (keyLen + 4)
            val () =
              if !prevTermOnPage = "" then
                (putVarintInt (tbuf, keyLen); ByteBuf.pushString (tbuf, termKey))
              else
                let
                  val k = commonPrefixLen (!prevTermOnPage, termKey)
                  val sufLen = keyLen - k
                in
                  putVarintInt (tbuf, k);
                  putVarintInt (tbuf, sufLen);
                  ByteBuf.pushString (tbuf, String.extract (termKey, k, NONE))
                end
            val () = prevTermOnPage := termKey
            val () = ByteBuf.pushBytes (curBuf, ByteBuf.toVector tbuf)

            fun emitDocs (_, _, []) = ()
              | emitDocs (isFirst, prevRid, d :: rest) =
                  let
                    val useAbs = isFirst orelse !needAbsRowidOnPage
                    val (docBytes, rid) = encodeOneDoc (useAbs, prevRid, d)
                    val docLen = Word8Vector.length docBytes
                    val avail = targetSz - ByteBuf.length curBuf
                  in
                    if docLen <= avail then
                      (if !needAbsRowidOnPage then
                         (curRowidPrev := ByteBuf.length curBuf; needAbsRowidOnPage := false)
                       else ();
                       ByteBuf.pushBytes (curBuf, docBytes);
                       emitDocs (false, rid, rest))
                    else if not isFirst andalso (avail < 4 orelse det = DetailNone) then
                      (* Start cleanly on next page with absolute rowid *)
                      let
                        val () = finalizePage true
                        val (absDocBytes, _) = encodeOneDoc (true, 0 : Int64.int, d)
                      in
                        curRowidPrev := ByteBuf.length curBuf;
                        needAbsRowidOnPage := false;
                        writeBytesWithSpan absDocBytes;
                        emitDocs (false, rid, rest)
                      end
                    else
                      let
                        (* Emit rowid bytes + poslist spanning across page boundary *)
                        val rowidBuf = ByteBuf.new 10
                        val () = putVarintInt64 (rowidBuf, if useAbs then rid else Int64.- (rid, prevRid))
                        val rowidBytes = ByteBuf.toVector rowidBuf
                        val posHeaderAndBody =
                          Word8VectorSlice.vector (Word8VectorSlice.slice (docBytes, Word8Vector.length rowidBytes, NONE))
                        val rowidAvail = targetSz - ByteBuf.length curBuf
                      in
                        if not isFirst andalso rowidAvail < Word8Vector.length rowidBytes then
                          let
                            val () = finalizePage true
                            val (absDocBytes, _) = encodeOneDoc (true, 0 : Int64.int, d)
                          in
                            curRowidPrev := ByteBuf.length curBuf;
                            needAbsRowidOnPage := false;
                            writeBytesWithSpan absDocBytes;
                            emitDocs (false, rid, rest)
                          end
                        else
                          let
                            val () =
                              if !needAbsRowidOnPage then
                                (curRowidPrev := ByteBuf.length curBuf; needAbsRowidOnPage := false)
                              else ()
                            val () = ByteBuf.pushBytes (curBuf, rowidBytes)
                            val () = writeBytesWithSpan posHeaderAndBody
                          in
                            emitDocs (false, rid, rest)
                          end
                      end
                  end
          in
            emitDocs (true, 0 : Int64.int, docs)
          end

      val () = List.app processTerm termList
      val () =
        if ByteBuf.length curBuf > 4 then finalizePage false else ()
    in
      (List.rev (!pagesRev), List.rev (!idxRev))
    end

  (* Decode all pages of one segment cleanly into (termKey * doc_entry list) list *)
  fun decodeSegmentPages (det : detail_mode, pages : Word8Vector.vector list) : (string * doc_entry list) list =
    case pages of
      [] => []
    | _ =>
        let
          (* Concatenate page bodies and track term start positions in the flat stream *)
          val bodyBuf = ByteBuf.new 4096
          val termStartPositions : int list ref = ref []
          val absRowidOffs : IntSet.set ref = ref IntSet.empty
          val curFlatOff = ref 0
          fun collectPage (blk : Word8Vector.vector) : unit =
            let
              val len = Word8Vector.length blk
            in
              if len < 4 then ()
              else
                let
                  val iRowidPrev = Binary.getU16BE (blk, 0)
                  val nPgSz = Binary.getU16BE (blk, 2)
                  val bodyEnd = Int.min (len, nPgSz)
                  val bodyLen = Int.max (0, bodyEnd - 4)
                  val baseOff = !curFlatOff
                  val () =
                    if iRowidPrev >= 4 andalso iRowidPrev < bodyEnd then
                      absRowidOffs := IntSet.add (!absRowidOffs, baseOff + (iRowidPrev - 4))
                    else ()
                  fun readTail (i, prevOff, firstOnPage) =
                    if i >= len then ()
                    else
                      let
                        val (v, nextI) = getVarintInt (blk, i)
                      in
                        if nextI <= i then ()
                        else
                          let
                            val pageOff = if firstOnPage then v else prevOff + v
                            val flatOff = baseOff + (pageOff - 4)
                          in
                            if flatOff >= baseOff andalso flatOff <= baseOff + bodyLen then
                              termStartPositions := flatOff :: (!termStartPositions)
                            else ();
                            readTail (nextI, pageOff, false)
                          end
                      end
                in
                  ByteBuf.pushSlice (bodyBuf, Word8VectorSlice.slice (blk, 4, SOME bodyLen));
                  readTail (bodyEnd, 0, true);
                  curFlatOff := baseOff + bodyLen
                end
            end
          val () = List.app collectPage pages
          val flat = ByteBuf.toVector bodyBuf
          val totalLen = Word8Vector.length flat
          val starts = Array.fromList (List.rev (!termStartPositions))
          val nTerms = Array.length starts

          (* Also track which flat offsets correspond to page boundaries to detect first-term-on-page *)
          val pageBoundarySet : IntSet.set =
            let
              fun loop ([], _, acc) = acc
                | loop (blk :: rest, off, acc) =
                    let
                      val len = Word8Vector.length blk
                      val nPgSz = if len >= 4 then Int.min (len, Binary.getU16BE (blk, 2)) else 4
                      val bodyLen = Int.max (0, nPgSz - 4)
                    in
                      loop (rest, off + bodyLen, IntSet.add (acc, off))
                    end
            in
              loop (pages, 0, IntSet.empty)
            end

          (*Wait: on continuation page boundaries, first term on page has NO nKeep byte!
             Let us check: a term starts at `startOff` with NO nKeep byte iff it is the FIRST term
             of that page! Let us record directly per page which flat offsets are first-term-on-page! *)
          val firstTermOffsets : IntSet.set =
            let
              fun loop ([], _, acc) = acc
                | loop (blk :: rest, off, acc) =
                    let
                      val len = Word8Vector.length blk
                    in
                      if len < 4 then loop (rest, off, acc)
                      else
                        let
                          val nPgSz = Int.min (len, Binary.getU16BE (blk, 2))
                          val bodyLen = Int.max (0, nPgSz - 4)
                          val acc' =
                            if nPgSz < len then
                              let val (firstOff, _) = getVarintInt (blk, nPgSz)
                              in IntSet.add (acc, off + (firstOff - 4))
                              end
                            else acc
                        in
                          loop (rest, off + bodyLen, acc')
                        end
                    end
            in
              loop (pages, 0, IntSet.empty)
            end
          val _ = pageBoundarySet

          fun decodeDoclist (startI : int, endI : int) : doc_entry list =
            let
              val absSet = !absRowidOffs
              val limI = Int.min (totalLen, endI)
              fun loop (i, isFirst, prevRid, acc) =
                if i < 0 orelse i >= limI then List.rev acc
                else
                  let
                    val (deltaOrAbs, i1) = getVarintInt64 (flat, i)
                  in
                    if i1 <= i then List.rev acc
                    else
                      let
                        val rid =
                          if isFirst orelse IntSet.member (absSet, i) then deltaOrAbs
                          else Int64.+ (prevRid, deltaOrAbs)
                      in
                        case det of
                          DetailNone =>
                            if i1 < limI andalso Word8.toInt (Word8Vector.sub (flat, i1)) = 0 then
                              loop (i1 + 1, false, rid, DocDelete rid :: acc)
                            else
                              loop (i1, false, rid, DocPresent (rid, []) :: acc)
                        | _ =>
                            if i1 >= limI then List.rev acc
                            else
                              let
                                val (szAndFlag, i2) = getVarintInt (flat, i1)
                                val isDel = (szAndFlag mod 2) = 1
                                val byteLen = Int.max (0, szAndFlag div 2)
                              in
                                if i2 <= i1 orelse byteLen > limI - i2 then List.rev acc
                                else if isDel then
                                  loop (i2 + byteLen, false, rid, DocDelete rid :: acc)
                                else
                                  let
                                    val colPos = decodePosList (det, flat, i2, byteLen)
                                  in
                                    loop (i2 + byteLen, false, rid, DocPresent (rid, colPos) :: acc)
                                  end
                              end
                      end
                  end
            in
              loop (startI, true, 0 : Int64.int, [])
            end

          fun decodeAll (idx, prevTerm, acc) =
            if idx >= nTerms then List.rev acc
            else
              let
                val sOff = Array.sub (starts, idx)
                val eOff = Int.min (totalLen, if idx + 1 < nTerms then Array.sub (starts, idx + 1) else totalLen)
              in
                if sOff < 0 orelse sOff >= totalLen orelse eOff < sOff then
                  decodeAll (idx + 1, prevTerm, acc)
                else
                  let
                    val isFirstOnPage = IntSet.member (firstTermOffsets, sOff)
                    val decodedOpt =
                      if isFirstOnPage orelse idx = 0 then
                        let val (tLen, i1) = getVarintInt (flat, sOff)
                        in
                          if i1 <= sOff orelse tLen < 0 orelse tLen > eOff - i1 then NONE
                          else
                            let val t = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (flat, i1, SOME tLen)))
                            in SOME (t, i1 + tLen)
                            end
                        end
                      else
                        let
                          val (nKeep, i1) = getVarintInt (flat, sOff)
                          val (nNew, i2) = if i1 < eOff then getVarintInt (flat, i1) else (0, i1)
                        in
                          if i1 <= sOff orelse i2 <= i1 orelse nKeep < 0 orelse nNew < 0 orelse nNew > eOff - i2 then NONE
                          else
                            let
                              val pfx =
                                if nKeep <= String.size prevTerm then String.substring (prevTerm, 0, nKeep)
                                else prevTerm
                              val suf = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (flat, i2, SOME nNew)))
                            in
                              SOME (pfx ^ suf, i2 + nNew)
                            end
                        end
                  in
                    case decodedOpt of
                      NONE => decodeAll (idx + 1, prevTerm, acc)
                    | SOME (termKey, docStart) =>
                        let val docs = decodeDoclist (docStart, eOff)
                        in decodeAll (idx + 1, termKey, (termKey, docs) :: acc)
                        end
                  end
              end
        in
          decodeAll (0, "", [])
        end

  (* ---- FTS5 Query Parser & AST ---- *)

  datatype fts_query =
      QTerm of {term : string, prefix : bool, initial : bool}
    | QPhrase of {terms : {term : string, prefix : bool} list, initial : bool}
    | QNear of {phrases : fts_query list, distance : int}
    | QColFilter of {cols : int list, negate : bool, sub : fts_query}
    | QAnd of fts_query * fts_query
    | QOr of fts_query * fts_query
    | QNot of fts_query * fts_query
    | QMatchAll

  datatype qtok =
      QtWord of string
    | QtString of string
    | QtStar
    | QtCaret
    | QtColon
    | QtLParen
    | QtRParen
    | QtLBrace
    | QtRBrace
    | QtComma
    | QtMinus
    | QtPlus

  fun lexFtsQuery (q : string) : qtok list =
    let
      val n = String.size q
      fun at i = String.sub (q, i)
      fun isDelim c =
        Ascii.isSpace c orelse c = #"(" orelse c = #")" orelse c = #"{"
        orelse c = #"}" orelse c = #":" orelse c = #"*" orelse c = #"^"
        orelse c = #"," orelse c = #"\"" orelse c = #"+"

      fun loop (i, acc) =
        if i >= n then List.rev acc
        else
          let val c = at i
          in
            if Ascii.isSpace c then loop (i + 1, acc)
            else if c = #"(" then loop (i + 1, QtLParen :: acc)
            else if c = #")" then loop (i + 1, QtRParen :: acc)
            else if c = #"{" then loop (i + 1, QtLBrace :: acc)
            else if c = #"}" then loop (i + 1, QtRBrace :: acc)
            else if c = #":" then loop (i + 1, QtColon :: acc)
            else if c = #"*" then loop (i + 1, QtStar :: acc)
            else if c = #"^" then loop (i + 1, QtCaret :: acc)
            else if c = #"," then loop (i + 1, QtComma :: acc)
            else if c = #"+" then loop (i + 1, QtPlus :: acc)
            else if c = #"-" andalso (i + 1 < n andalso (at (i + 1) = #"{" orelse not (isDelim (at (i + 1))))) then
              loop (i + 1, QtMinus :: acc)
            else if c = #"\"" then
              let
                val buf = CharBuf.new 16
                fun scanS j =
                  if j >= n then (CharBuf.toString buf, j)
                  else if at j = #"\"" then
                    if j + 1 < n andalso at (j + 1) = #"\"" then
                      (CharBuf.pushChar (buf, #"\""); scanS (j + 2))
                    else (CharBuf.toString buf, j + 1)
                  else (CharBuf.pushChar (buf, at j); scanS (j + 1))
                val (s, nextI) = scanS (i + 1)
              in
                loop (nextI, QtString s :: acc)
              end
            else
              let
                fun scanW j =
                  if j >= n then j
                  else if isDelim (at j) then j
                  else scanW (j + 1)
                val nextI = scanW i
                val w = String.substring (q, i, nextI - i)
              in
                loop (nextI, QtWord w :: acc)
              end
          end
    in
      loop (0, [])
    end

  fun parseFtsQuery (cfg : fts_config, q : string) : fts_query =
    let
      val toks = lexFtsQuery q
      val tokenize = #tokenize (#tokenizer cfg)
      val maxDepth = 128
      fun syntaxErr msg = raise Fail ("fts5: syntax error: " ^ msg)

      fun findColIndex (name : string) : int option =
        let
          val lc = Ascii.toLower name
          fun loop (_, []) = NONE
            | loop (idx, c :: rest) =
                if Ascii.toLower (#name c) = lc then SOME idx
                else loop (idx + 1, rest)
        in
          loop (0, #cols cfg)
        end

      fun phraseTermsFromText (txt : string, isPrefix : bool) : {term : string, prefix : bool} list =
        let
          val ts = tokenize txt
          val n = List.length ts
          fun mapT (_, []) = []
            | mapT (idx, t :: rest) =
                {term = #text t, prefix = isPrefix andalso idx = n - 1} :: mapT (idx + 1, rest)
        in
          mapT (0, ts)
        end

      fun buildPhraseAst (terms : {term : string, prefix : bool} list, isInitial : bool) : fts_query =
        case terms of
          [] => QTerm {term = "", prefix = false, initial = isInitial}
        | [{term, prefix}] => QTerm {term = term, prefix = prefix, initial = isInitial}
        | _ => QPhrase {terms = terms, initial = isInitial}

      fun isKeywordOp w = w = "OR" orelse w = "AND" orelse w = "NOT"

      fun parseOr (depth : int, ts : qtok list) : fts_query * qtok list =
        let
          val () = if depth > maxDepth then syntaxErr "expression too deep" else ()
          val (lhs, ts1) = parseAnd (depth, ts)
          fun loop (cur, QtWord "OR" :: rest) =
                let val (rhs, rest2) = parseAnd (depth, rest)
                in loop (QOr (cur, rhs), rest2)
                end
            | loop (cur, rest) = (cur, rest)
        in
          loop (lhs, ts1)
        end

      and parseAnd (depth : int, ts : qtok list) : fts_query * qtok list =
        let
          val (lhs, ts1) = parseNot (depth, ts)
          fun startsPrimary (t :: _) =
                (case t of
                   QtWord w => not (isKeywordOp w)
                 | QtString _ => true
                 | QtLParen => true
                 | QtLBrace => true
                 | QtMinus => true
                 | QtCaret => true
                 | _ => false)
            | startsPrimary [] = false
          fun loop (cur, QtWord "AND" :: rest) =
                let val (rhs, rest2) = parseNot (depth, rest)
                in loop (QAnd (cur, rhs), rest2)
                end
            | loop (cur, rest) =
                if startsPrimary rest then
                  let val (rhs, rest2) = parseNot (depth, rest)
                  in loop (QAnd (cur, rhs), rest2)
                  end
                else (cur, rest)
        in
          loop (lhs, ts1)
        end

      and parseNot (depth : int, ts : qtok list) : fts_query * qtok list =
        let
          val (lhs, ts1) = parsePrimary (depth, ts)
          fun loop (cur, QtWord "NOT" :: rest) =
                let val (rhs, rest2) = parsePrimary (depth, rest)
                in loop (QNot (cur, rhs), rest2)
                end
            | loop (cur, rest) = (cur, rest)
        in
          loop (lhs, ts1)
        end

      and parseColFilterList (QtRBrace :: rest, acc) = (List.rev acc, rest)
        | parseColFilterList (QtWord w :: rest, acc) =
            (case findColIndex w of
               SOME idx => parseColFilterList (rest, idx :: acc)
             | NONE => parseColFilterList (rest, acc))
        | parseColFilterList (QtString s :: rest, acc) =
            (case findColIndex s of
               SOME idx => parseColFilterList (rest, idx :: acc)
             | NONE => parseColFilterList (rest, acc))
        | parseColFilterList ([], _) = syntaxErr "unterminated column filter"
        | parseColFilterList (_, _) = syntaxErr "unexpected token in column filter"

      and parseNearArgs (ts : qtok list, phrasesAcc : fts_query list, dist : int) : fts_query list * int * qtok list =
        case ts of
          [] => syntaxErr "unterminated NEAR"
        | QtRParen :: rest =>
            if null phrasesAcc then syntaxErr "empty NEAR"
            else (List.rev phrasesAcc, dist, rest)
        | QtComma :: QtWord dStr :: QtRParen :: rest =>
            if null phrasesAcc then syntaxErr "empty NEAR"
            else
              (case Int.fromString dStr of
                 SOME d =>
                   if d < 0 then syntaxErr "invalid NEAR distance"
                   else (List.rev phrasesAcc, d, rest)
               | NONE => syntaxErr "invalid NEAR distance")
        | QtComma :: _ => syntaxErr "invalid NEAR arguments"
        | _ =>
            let val (p, rest) = parsePhraseOrTerm (false, ts)
            in parseNearArgs (rest, p :: phrasesAcc, dist)
            end

      and parseSingleAtom (ts : qtok list) : {term : string, prefix : bool} list * qtok list =
        case ts of
          QtString s :: QtStar :: rest => (phraseTermsFromText (s, true), rest)
        | QtString s :: rest => (phraseTermsFromText (s, false), rest)
        | QtWord w :: QtStar :: rest =>
            if isKeywordOp w then syntaxErr ("unexpected keyword " ^ w)
            else (phraseTermsFromText (w, true), rest)
        | QtWord w :: rest =>
            if isKeywordOp w then syntaxErr ("unexpected keyword " ^ w)
            else (phraseTermsFromText (w, false), rest)
        | _ => syntaxErr "expected term or phrase"

      and parsePhraseOrTerm (isInitial : bool, ts : qtok list) : fts_query * qtok list =
        let
          val (firstTerms, rest0) = parseSingleAtom ts
          fun chainPlus (accRev, QtPlus :: rest) =
                let val (more, rest2) = parseSingleAtom rest
                in chainPlus (List.revAppend (more, accRev), rest2)
                end
            | chainPlus (accRev, rest) = (List.rev accRev, rest)
          val (allTerms, restFinal) = chainPlus (List.rev firstTerms, rest0)
        in
          (buildPhraseAst (allTerms, isInitial), restFinal)
        end

      and parsePrimary (depth : int, ts : qtok list) : fts_query * qtok list =
        let
          val () = if depth > maxDepth then syntaxErr "expression too deep" else ()
        in
          case ts of
            [] => syntaxErr "unexpected end of query"
          | QtLParen :: rest =>
              let
                val (inner, rest1) = parseOr (depth + 1, rest)
              in
                case rest1 of
                  QtRParen :: r => (inner, r)
                | _ => syntaxErr "missing ')'"
              end
          | QtMinus :: QtWord colName :: QtColon :: rest =>
              let
                val colOpt = findColIndex colName
                val cols = case colOpt of SOME i => [i] | NONE => []
                val (sub, rest1) = parsePrimary (depth + 1, rest)
              in
                (QColFilter {cols = cols, negate = true, sub = sub}, rest1)
              end
          | QtMinus :: QtLBrace :: rest =>
              let
                val (cols, rest1) = parseColFilterList (rest, [])
                val rest2 = case rest1 of QtColon :: r => r | _ => syntaxErr "expected ':' after column filter"
                val (sub, rest3) = parsePrimary (depth + 1, rest2)
              in
                (QColFilter {cols = cols, negate = true, sub = sub}, rest3)
              end
          | QtLBrace :: rest =>
              let
                val (cols, rest1) = parseColFilterList (rest, [])
                val rest2 = case rest1 of QtColon :: r => r | _ => syntaxErr "expected ':' after column filter"
                val (sub, rest3) = parsePrimary (depth + 1, rest2)
              in
                (QColFilter {cols = cols, negate = false, sub = sub}, rest3)
              end
          | QtWord colName :: QtColon :: rest =>
              let
                val colOpt = findColIndex colName
                val cols = case colOpt of SOME i => [i] | NONE => []
                val (sub, rest1) = parsePrimary (depth + 1, rest)
              in
                (QColFilter {cols = cols, negate = false, sub = sub}, rest1)
              end
          | QtWord "NEAR" :: QtLParen :: rest =>
              let val (phrases, dist, rest1) = parseNearArgs (rest, [], 10)
              in (QNear {phrases = phrases, distance = dist}, rest1)
              end
          | QtCaret :: rest => parsePhraseOrTerm (true, rest)
          | _ => parsePhraseOrTerm (false, ts)
        end
    in
      if null toks then syntaxErr "empty query"
      else
        let val (ast, rem) = parseOr (0, toks)
        in
          if not (null rem) then syntaxErr "unexpected trailing tokens"
          else ast
        end
    end

  (* ---- Segment/Index Storage Engine over exec_sql ---- *)

  structure Int64Key =
  struct
    type ord_key = Int64.int
    val compare = Int64.compare
  end
  structure RowMap = OrdMapFn (Int64Key)

  (* A per-document posting: list of (colIdx, positions sorted ascending) *)
  type doc_posting = (int * int list) list

  (* Segment metadata parsed from %_data id=10 *)
  type seg_desc =
    {segid : int,
     pgnoFirst : int,
     pgnoLast : int}

  type fts_index_header =
    {cookie : Word32.word,
     levels : seg_desc list list}

  fun decodeId10 (blk : Word8Vector.vector) : fts_index_header =
    if Word8Vector.length blk < 4 then
      {cookie = 0w0, levels = []}
    else
      let
        val cookie = Binary.getU32BE (blk, 0)
        val len = Word8Vector.length blk
        val (nLevel, i1) = getVarintInt (blk, 4)
        val (_, i2) = getVarintInt (blk, i1) (* nTotalSeg *)
        val (_, i3) = getVarintInt (blk, i2) (* nTotalLeaf *)
        fun readSegs (k, idx, acc) =
          if k <= 0 orelse idx >= len then (List.rev acc, idx)
          else
            let
              val (sid, j1) = getVarintInt (blk, idx)
              val (p1, j2) = if j1 < len then getVarintInt (blk, j1) else (0, j1)
              val (p2, j3) = if j2 < len then getVarintInt (blk, j2) else (0, j2)
            in
              if j3 <= idx then (List.rev acc, len)
              else readSegs (k - 1, j3, {segid = sid, pgnoFirst = p1, pgnoLast = p2} :: acc)
            end
        fun readLevels (lvlLeft, idx, acc) =
          if lvlLeft <= 0 orelse idx >= len then List.rev acc
          else
            let
              val (_, j1) = getVarintInt (blk, idx) (* nMerge *)
              val (nSeg, j2) = if j1 < len then getVarintInt (blk, j1) else (0, j1)
              val (segs, j3) = readSegs (nSeg, j2, [])
            in
              if j3 <= idx then List.rev acc
              else readLevels (lvlLeft - 1, j3, segs :: acc)
            end
      in
        {cookie = cookie, levels = readLevels (nLevel, i3, [])}
      end

  fun encodeId10 (hdr : fts_index_header) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 64
      val () = ByteBuf.pushU32BE (buf, #cookie hdr)
      val lvls = #levels hdr
      val nLevel = List.length lvls
      val nTotalSeg = List.foldl (fn (s, a) => a + List.length s) 0 lvls
      val nTotalLeaf = List.foldl (fn (s, a) =>
        List.foldl (fn (seg, b) => b + Int.max (0, #pgnoLast seg - #pgnoFirst seg + 1)) a s) 0 lvls
      val () = putVarintInt (buf, nLevel)
      val () = putVarintInt (buf, nTotalSeg)
      val () = putVarintInt (buf, nTotalLeaf)
      val () = List.app (fn segs =>
        (putVarintInt (buf, 0);
         putVarintInt (buf, List.length segs);
         List.app (fn seg =>
           (putVarintInt (buf, #segid seg);
            putVarintInt (buf, #pgnoFirst seg);
            putVarintInt (buf, #pgnoLast seg))) segs)) lvls
    in
      ByteBuf.toVector buf
    end

  fun segPageDataId (segid : int, pgno : int) : Int64.int =
    let
      val w = Word64.orb (Word64.<< (Word64.fromInt segid, 0w37), Word64.fromInt pgno)
    in
      Int64.fromLarge (Word64.toLargeIntX w)
    end

  fun decodeTotals (nCols : int, blk : Word8Vector.vector) : Int64.int * Int64.int list =
    let
      val len = Word8Vector.length blk
      fun readList (0, _, acc) = List.rev acc
        | readList (k, i, acc) =
            if i >= len then readList (k - 1, i, (0 : Int64.int) :: acc)
            else
              let val (v, nextI) = getVarintInt64 (blk, i)
              in readList (k - 1, nextI, v :: acc)
              end
    in
      if len = 0 then (0 : Int64.int, List.tabulate (nCols, fn _ => 0 : Int64.int))
      else
        let
          val (totalDocs, i1) = getVarintInt64 (blk, 0)
          val colTotals = readList (nCols, i1, [])
        in
          (totalDocs, colTotals)
        end
    end

  fun encodeTotals (totalDocs : Int64.int, colTotals : Int64.int list) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 32
      val () = putVarintInt64 (buf, totalDocs)
      val () = List.app (fn c => putVarintInt64 (buf, c)) colTotals
    in
      ByteBuf.toVector buf
    end

  fun encodeDocsize (counts : int list) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 16
      val () = List.app (fn c => putVarintInt (buf, c)) counts
    in
      ByteBuf.toVector buf
    end

  fun decodeDocsize (nCols : int, blk : Word8Vector.vector) : int list =
    let
      val len = Word8Vector.length blk
      fun loop (0, _, acc) = List.rev acc
        | loop (k, i, acc) =
            if i >= len then loop (k - 1, i, 0 :: acc)
            else
              let val (c, nextI) = getVarintInt (blk, i)
              in loop (k - 1, nextI, c :: acc)
              end
    in
      loop (nCols, 0, [])
    end

  (* Merge doc_entry lists where newer list overrides older list for same rowid *)
  fun mergeDocEntries (older : doc_entry list, newer : doc_entry list) : doc_entry list =
    let
      fun loop ([], ys, acc) = List.revAppend (acc, ys)
        | loop (xs, [], acc) = List.revAppend (acc, xs)
        | loop (x :: xs, y :: ys, acc) =
            case Int64.compare (entryRowid x, entryRowid y) of
              LESS => loop (xs, y :: ys, x :: acc)
            | GREATER => loop (x :: xs, ys, y :: acc)
            | EQUAL => loop (xs, ys, y :: acc)
    in
      loop (older, newer, [])
    end

  fun mergeTermLists (older : (string * doc_entry list) list, newer : (string * doc_entry list) list)
      : (string * doc_entry list) list =
    let
      fun loop ([], ys, acc) = List.revAppend (acc, ys)
        | loop (xs, [], acc) = List.revAppend (acc, xs)
        | loop ((tx, dx) :: xs, (ty, dy) :: ys, acc) =
            case String.compare (tx, ty) of
              LESS => loop (xs, (ty, dy) :: ys, (tx, dx) :: acc)
            | GREATER => loop ((tx, dx) :: xs, ys, (ty, dy) :: acc)
            | EQUAL => loop (xs, ys, (tx, mergeDocEntries (dx, dy)) :: acc)
    in
      loop (older, newer, [])
    end

  (* ---- FTS5 Virtual Table Instance ---- *)

  type pending_state =
    {entries : doc_entry list StringMap.map,
     docDelta : Int64.int,
     colDeltas : Int64.int list}

  fun emptyPending (nCols : int) : pending_state =
    {entries = StringMap.empty,
     docDelta = 0 : Int64.int,
     colDeltas = List.tabulate (nCols, fn _ => 0 : Int64.int)}

  fun readConfigInt (execSql : SqliteVtab.exec_sql, qConfig : string, key : string, defaultVal : int) : int =
    case execSql ("SELECT v FROM " ^ qConfig ^ " WHERE k = ?", [SqliteValue.Text key]) of
      [[v]] => Int64.toInt (SqliteValue.toInt64 v)
    | _ => defaultVal

  fun readStructure (execSql : SqliteVtab.exec_sql, qData : string, nCols : int) : Int64.int * Int64.int list =
    case execSql ("SELECT block FROM " ^ qData ^ " WHERE id = 1", []) of
      [[SqliteValue.Blob blk]] => decodeTotals (nCols, blk)
    | _ => (0 : Int64.int, List.tabulate (nCols, fn _ => 0 : Int64.int))

  fun readIndexHeader (execSql : SqliteVtab.exec_sql, qData : string) : fts_index_header =
    case execSql ("SELECT block FROM " ^ qData ^ " WHERE id = 10", []) of
      [[SqliteValue.Blob blk]] => decodeId10 blk
    | _ => {cookie = 0w0, levels = []}

  fun readSegment (execSql : SqliteVtab.exec_sql, qData : string, det : detail_mode, seg : seg_desc)
      : (string * doc_entry list) list =
    let
      val loId = segPageDataId (#segid seg, #pgnoFirst seg)
      val hiId = segPageDataId (#segid seg, #pgnoLast seg)
      val rows = execSql (
        "SELECT block FROM " ^ qData ^ " WHERE id >= ? AND id <= ? ORDER BY id ASC",
        [SqliteValue.Int loId, SqliteValue.Int hiId])
      val blocks = List.mapPartial (fn [SqliteValue.Blob b] => SOME b | _ => NONE) rows
    in
      decodeSegmentPages (det, blocks)
    end

  fun loadAllTerms (execSql : SqliteVtab.exec_sql, qData : string, det : detail_mode, pending : pending_state)
      : (string * doc_entry list) list =
    let
      val hdr = readIndexHeader (execSql, qData)
      (* Highest levels are oldest, lowest levels are newest; within a level left-to-right is oldest->newest *)
      val orderedSegs = List.concat (List.rev (#levels hdr))
      val diskMerged =
        List.foldl (fn (seg, acc) =>
          mergeTermLists (acc, readSegment (execSql, qData, det, seg)))
          [] orderedSegs
      val pendList =
        List.map (fn (k, ds) => (k, ListSort.sort cmpEntry ds)) (StringMap.toList (#entries pending))
    in
      mergeTermLists (diskMerged, pendList)
    end

  fun writeNewSegment (execSql : SqliteVtab.exec_sql, qData : string, qIdx : string, pgsz : int, det : detail_mode,
                       segid : int, termList : (string * doc_entry list) list) : seg_desc option =
    if null termList then NONE
    else
      let
        val (pages, idxRows) = encodeSegment (pgsz, det, termList)
        val () = List.app (fn {pgno, block} =>
          let val did = segPageDataId (segid, pgno)
          in ignore (execSql ("INSERT OR REPLACE INTO " ^ qData ^ "(id, block) VALUES (?, ?)",
                              [SqliteValue.Int did, SqliteValue.Blob block]))
          end) pages
        val () = List.app (fn {term, pgnoVal} =>
          ignore (execSql ("INSERT OR REPLACE INTO " ^ qIdx ^ "(segid, term, pgno) VALUES (?, ?, ?)",
                           [SqliteValue.Int (Int64.fromInt segid), SqliteValue.Blob term, SqliteValue.Int (Int64.fromInt pgnoVal)]))) idxRows
        val lastPg = List.foldl (fn ({pgno, ...}, m) => Int.max (pgno, m)) 1 pages
      in
        SOME {segid = segid, pgnoFirst = 1, pgnoLast = lastPg}
      end

  fun nextSegmentId (hdr : fts_index_header) : int =
    let
      val maxId = List.foldl (fn (segs, a) =>
        List.foldl (fn (s, b) => Int.max (#segid s, b)) a segs) 0 (#levels hdr)
    in
      maxId + 1
    end

  fun flushPending (execSql : SqliteVtab.exec_sql, qConfig : string, qData : string, qIdx : string,
                    cfg : fts_config, pendingRef : pending_state ref) : unit =
    let
      val p = !pendingRef
      val nCols = List.length (#cols cfg)
    in
      if StringMap.isEmpty (#entries p) andalso #docDelta p = (0 : Int64.int) then ()
      else
        let
          val pgsz = readConfigInt (execSql, qConfig, "pgsz", 4096)
          val (oldDocs, oldCols) = readStructure (execSql, qData, nCols)
          val newDocs = Int64.max (0 : Int64.int, Int64.+ (oldDocs, #docDelta p))
          val newCols = ListPair.map (fn (a, b) => Int64.max (0 : Int64.int, Int64.+ (a, b))) (oldCols, #colDeltas p)
          val () = ignore (execSql ("INSERT OR REPLACE INTO " ^ qData ^ "(id, block) VALUES (1, ?)",
                                    [SqliteValue.Blob (encodeTotals (newDocs, newCols))]))
          val hdr = readIndexHeader (execSql, qData)
          val segid = nextSegmentId hdr
          val termList =
            List.map (fn (k, ds) =>
              (k, ListSort.sort cmpEntry ds)) (StringMap.toList (#entries p))
          val () =
            case writeNewSegment (execSql, qData, qIdx, pgsz, #detail cfg, segid, termList) of
              NONE => ()
            | SOME newSeg =>
                let
                  val newLevels =
                    case #levels hdr of
                      [] => [[newSeg]]
                    | lvl0 :: rest => (lvl0 @ [newSeg]) :: rest
                  val newHdr = {cookie = #cookie hdr, levels = newLevels}
                in
                  ignore (execSql ("INSERT OR REPLACE INTO " ^ qData ^ "(id, block) VALUES (10, ?)",
                                    [SqliteValue.Blob (encodeId10 newHdr)]))
                end
          val () = pendingRef := emptyPending nCols
        in
          ()
        end
    end

  (* ---- Query Evaluator against Merged Term Map ---- *)

  fun termMapFromList (xs : (string * doc_entry list) list) : doc_posting RowMap.map StringMap.map =
    List.foldl (fn ((k, entries), acc) =>
      let
        val m = List.foldl (fn (ent, rm) =>
          case ent of
            DocDelete rid => RowMap.remove (rm, rid)
          | DocPresent (rid, pos) => RowMap.insert (rm, rid, pos)) RowMap.empty entries
      in
        if RowMap.isEmpty m then acc else StringMap.insert (acc, k, m)
      end) StringMap.empty xs

  fun filterCols (allowed : IntSet.set option, postings : doc_posting) : doc_posting =
    case allowed of
      NONE => postings
    | SOME s => List.filter (fn (c, _) => IntSet.member (s, c)) postings

  fun unionPostings (a : doc_posting, b : doc_posting) : doc_posting =
    let
      fun loop ([], ys) = ys
        | loop (xs, []) = xs
        | loop ((ca, pa) :: xs, (cb, pb) :: ys) =
            if ca < cb then (ca, pa) :: loop (xs, (cb, pb) :: ys)
            else if ca > cb then (cb, pb) :: loop ((ca, pa) :: xs, ys)
            else (ca, ListSort.mergeUnique Int.compare (pa, pb)) :: loop (xs, ys)
    in
      loop (a, b)
    end

  (* Check whether sorted position lists p0, p1, ... contain an adjacent phrase p_0, p_0+1, ... *)
  fun findPhraseInPosLists (initial : bool, posLists : int list list) : int list =
    case posLists of
      [] => []
    | firstPs :: restPs =>
        let
          fun hasPos (p, []) = false
            | hasPos (p, x :: xs) =
                if x = p then true else if x > p then false else hasPos (p, xs)
          fun matchesAt (p, _, []) = true
            | matchesAt (p, offset, ps :: rest) =
                hasPos (p + offset, ps) andalso matchesAt (p, offset + 1, rest)
          val startCands = if initial then List.filter (fn p => p = 0) firstPs else firstPs
        in
          List.filter (fn p => matchesAt (p, 1, restPs)) startCands
        end

  fun lookupTermPostings (termMap : doc_posting RowMap.map StringMap.map, term : string, isPrefix : bool)
      : doc_posting RowMap.map =
    let
      val key = "0" ^ term
    in
      if not isPrefix then
        Option.getOpt (StringMap.find (termMap, key), RowMap.empty)
      else
        let
          (* Scan keys starting with "0" ^ term *)
          val n = String.size key
          fun addIfPrefix (k, rm, acc) =
            if String.size k >= n andalso String.substring (k, 0, n) = key then
              RowMap.unionWith unionPostings (acc, rm)
            else acc
        in
          StringMap.foldli addIfPrefix RowMap.empty termMap
        end
    end

  fun validateQueryForDetail (det : detail_mode, query : fts_query) : unit =
    case query of
      QMatchAll => ()
    | QTerm {initial, ...} =>
        if det <> DetailFull andalso initial then
          raise Fail "fts5: phrase queries are not supported (detail!=full)"
        else ()
    | QPhrase {terms, initial} =>
        if det <> DetailFull andalso (initial orelse List.length terms > 1) then
          raise Fail "fts5: phrase queries are not supported (detail!=full)"
        else ()
    | QNear _ =>
        if det <> DetailFull then
          raise Fail "fts5: NEAR queries are not supported (detail!=full)"
        else ()
    | QColFilter {sub, ...} =>
        if det = DetailNone then
          raise Fail "fts5: column queries are not supported (detail=none)"
        else validateQueryForDetail (det, sub)
    | QAnd (a, b) => (validateQueryForDetail (det, a); validateQueryForDetail (det, b))
    | QOr (a, b) => (validateQueryForDetail (det, a); validateQueryForDetail (det, b))
    | QNot (a, b) => (validateQueryForDetail (det, a); validateQueryForDetail (det, b))

  (* Returns (matching RowMap of doc_posting, phraseDFs : (int * doc_posting RowMap.map) list) *)
  fun evalQuery (det : detail_mode, nCols : int, termMap : doc_posting RowMap.map StringMap.map,
                 allDocIds : unit -> Int64.int list,
                 allowedCols : IntSet.set option, query : fts_query)
      : doc_posting RowMap.map * (int * doc_posting RowMap.map) list =
    let
      val () = validateQueryForDetail (det, query)
      fun allColsSet () =
        let
          fun loop (i, s) = if i >= nCols then s else loop (i + 1, IntSet.add (s, i))
        in
          loop (0, IntSet.empty)
        end

      fun evalPhrase (terms : {term : string, prefix : bool} list, initial : bool, allowed : IntSet.set option)
          : doc_posting RowMap.map =
        case terms of
          [] => RowMap.empty
        | [{term, prefix}] =>
            let
              val rm = lookupTermPostings (termMap, term, prefix)
            in
              if det = DetailNone then
                RowMap.map (fn _ => []) rm
              else
                RowMap.foldli (fn (rid, cp, acc) =>
                  let
                    val cp1 = filterCols (allowed, cp)
                    val cp2 =
                      if initial then
                        List.mapPartial (fn (c, ps) =>
                          let val ps0 = List.filter (fn p => p = 0) ps
                          in if null ps0 then NONE else SOME (c, ps0)
                          end) cp1
                      else cp1
                  in
                    if null cp2 then acc else RowMap.insert (acc, rid, cp2)
                  end) RowMap.empty rm
            end
        | first :: rest =>
            let
              val rm0 = lookupTermPostings (termMap, #term first, #prefix first)
              val restMaps = List.map (fn t => lookupTermPostings (termMap, #term t, #prefix t)) rest
              fun matchDoc (rid, cp0, acc) =
                let
                  val cp0f = filterCols (allowed, cp0)
                  val restForDoc = List.map (fn rm =>
                    case RowMap.find (rm, rid) of
                      NONE => []
                    | SOME cp => filterCols (allowed, cp)) restMaps
                  fun findInCol (c, ps0) =
                    let
                      fun getColPs [] = NONE
                        | getColPs ((cc, ps) :: xs) = if cc = c then SOME ps else getColPs xs
                      val restPsOpts = List.map getColPs restForDoc
                    in
                      if List.exists (not o Option.isSome) restPsOpts then NONE
                      else
                        let
                          val matchedStarts = findPhraseInPosLists (initial, ps0 :: List.map Option.valOf restPsOpts)
                        in
                          if null matchedStarts then NONE else SOME (c, matchedStarts)
                        end
                    end
                  val matchedCols = List.mapPartial findInCol cp0f
                in
                  if null matchedCols then acc else RowMap.insert (acc, rid, matchedCols)
                end
            in
              RowMap.foldli matchDoc RowMap.empty rm0
            end

      fun phraseLen (QTerm _) = 1
        | phraseLen (QPhrase {terms, ...}) = List.length terms
        | phraseLen _ = 1

      fun evalNear (phrases : fts_query list, distance : int, allowed : IntSet.set option)
          : doc_posting RowMap.map * (int * doc_posting RowMap.map) list =
        case phrases of
          [] => (RowMap.empty, [])
        | [p] => go (allowed, p)
        | p0 :: restP =>
            let
              val (rm0, dfs0) = go (allowed, p0)
              val restRes = List.map (fn p => go (allowed, p)) restP
              val allLens = List.map phraseLen phrases
              val allDfs = dfs0 @ List.concat (List.map #2 restRes)
              val restRms = List.map #1 restRes

              fun checkNearInCol (psList : (int * int list) list) : int list =
                (* psList: (phraseTokenLen, sorted start positions) list.
                   O(k * N + N log N) two-pointer sweep over candidate min-end events
                   E = s_a + len_a: a tuple (s_0, ..., s_{k-1}) satisfies
                   max_j(s_j) - min_j(s_j + len_j) <= distance iff for some E,
                   every phrase j has a start position in [E - len_j, E + distance]. *)
                let
                  val vecs = Vector.fromList (List.map (fn (l, ps) => (l, Vector.fromList ps)) psList)
                  val k = Vector.length vecs
                in
                  if k = 0 orelse Vector.exists (fn (_, v) => Vector.length v = 0) vecs then []
                  else
                    let
                      val (_, vec0) = Vector.sub (vecs, 0)
                      val n0 = Vector.length vec0
                      val rawEvents =
                        Vector.foldl (fn ((l, v), acc) =>
                          Vector.foldl (fn (s, a) => (s + l) :: a) acc v) [] vecs
                      val events = ListSort.sortUnique Int.compare rawEvents
                      val ptrs = Array.array (k, 0)
                      val matched = Array.array (n0, false)
                      val hi0Ref = ref 0
                      val markedUpToRef = ref 0
                      fun processEvent (eVal : int) : unit =
                        let
                          val maxAllowed = eVal + distance
                          fun advanceAll (j, allOk) =
                            if j >= k then allOk
                            else
                              let
                                val (lj, vj) = Vector.sub (vecs, j)
                                val nj = Vector.length vj
                                val minStart = eVal - lj
                                fun adv p =
                                  if p < nj andalso Vector.sub (vj, p) < minStart then adv (p + 1)
                                  else p
                                val p' = adv (Array.sub (ptrs, j))
                                val () = Array.update (ptrs, j, p')
                                val okJ = p' < nj andalso Vector.sub (vj, p') <= maxAllowed
                              in
                                advanceAll (j + 1, allOk andalso okJ)
                              end
                        in
                          if advanceAll (0, true) then
                            let
                              val lo0 = Array.sub (ptrs, 0)
                              fun advHi h =
                                if h < n0 andalso Vector.sub (vec0, h) <= maxAllowed then advHi (h + 1)
                                else h
                              val hi0 = advHi (Int.max (!hi0Ref, lo0))
                              val () = hi0Ref := hi0
                              fun mark idx =
                                if idx >= hi0 then ()
                                else (Array.update (matched, idx, true); mark (idx + 1))
                            in
                              mark (Int.max (!markedUpToRef, lo0));
                              if hi0 > !markedUpToRef then markedUpToRef := hi0 else ()
                            end
                          else ()
                        end
                      val () = List.app processEvent events
                      fun collect (i, acc) =
                        if i < 0 then acc
                        else if Array.sub (matched, i) then collect (i - 1, Vector.sub (vec0, i) :: acc)
                        else collect (i - 1, acc)
                    in
                      collect (n0 - 1, [])
                    end
                end

              fun checkDoc (rid, cp0, acc) =
                if List.exists (fn rm => not (Option.isSome (RowMap.find (rm, rid)))) restRms then acc
                else
                  let
                    val allDocCps = cp0 :: List.map (fn rm => Option.valOf (RowMap.find (rm, rid))) restRms
                    fun findInCol (c, _) =
                      let
                        fun getPs [] = NONE
                          | getPs ((cc, ps) :: xs) = if cc = c then SOME ps else getPs xs
                        val colPsOpts = List.map getPs allDocCps
                      in
                        if List.exists (not o Option.isSome) colPsOpts then NONE
                        else
                          let
                            val zipped = ListPair.zip (allLens, List.map Option.valOf colPsOpts)
                            val matched = checkNearInCol zipped
                          in
                            if null matched then NONE else SOME (c, matched)
                          end
                      end
                    val matchedCols = List.mapPartial findInCol cp0
                  in
                    if null matchedCols then acc else RowMap.insert (acc, rid, matchedCols)
                  end
            in
              (RowMap.foldli checkDoc RowMap.empty rm0, allDfs)
            end

      and go (allowed : IntSet.set option, node : fts_query)
          : doc_posting RowMap.map * (int * doc_posting RowMap.map) list =
        case node of
          QMatchAll =>
            let
              val rids = allDocIds ()
              val rm = List.foldl (fn (r, m) => RowMap.insert (m, r, [])) RowMap.empty rids
            in
              (rm, [])
            end
        | QTerm {term, prefix, initial} =>
            let val rm = evalPhrase ([{term = term, prefix = prefix}], initial, allowed)
            in (rm, [(1, rm)])
            end
        | QPhrase {terms, initial} =>
            let val rm = evalPhrase (terms, initial, allowed)
            in (rm, [(List.length terms, rm)])
            end
        | QNear {phrases, distance} =>
            evalNear (phrases, distance, allowed)
        | QColFilter {cols, negate, sub} =>
            let
              val baseSet = Option.getOpt (allowed, allColsSet ())
              val filterSet = List.foldl (fn (c, s) => IntSet.add (s, c)) IntSet.empty cols
              val newSet =
                if negate then IntSet.difference (baseSet, filterSet)
                else IntSet.intersection (baseSet, filterSet)
            in
              go (SOME newSet, sub)
            end
        | QAnd (a, b) =>
            let
              val (ra, dfa) = go (allowed, a)
              val (rb, dfb) = go (allowed, b)
              val r = RowMap.interWith unionPostings (ra, rb)
            in
              (r, dfa @ dfb)
            end
        | QOr (a, b) =>
            let
              val (ra, dfa) = go (allowed, a)
              val (rb, dfb) = go (allowed, b)
              val r = RowMap.unionWith unionPostings (ra, rb)
            in
              (r, dfa @ dfb)
            end
        | QNot (a, b) =>
            let
              val (ra, dfa) = go (allowed, a)
              val (rb, _) = go (allowed, b)
              val r = RowMap.diff (ra, rb)
            in
              (r, dfa)
            end
    in
      go (allowedCols, query)
    end

  fun computeBm25 (det : detail_mode, totalDocs : Int64.int, totalTokensAll : Int64.int,
                   docColSizes : int list, colWeights : real list,
                   rowid : Int64.int, phraseMaps : (int * doc_posting RowMap.map) list) : real =
    let
      val nDocs = Real.fromLargeInt (Int64.toLarge totalDocs)
      val totToks = Real.fromLargeInt (Int64.toLarge totalTokensAll)
    in
      if nDocs <= 0.0 orelse totToks <= 0.0 then 0.0
      else
        let
          val avgdl = totToks / nDocs
          val docLen = Real.fromInt (List.foldl op+ 0 docColSizes)
          val k1 = 1.2
          val b = 0.75
          val weightVec = Vector.fromList colWeights
          val nWeights = Vector.length weightVec
          fun weightAt c =
            if c < nWeights then Vector.sub (weightVec, c) else 1.0
          fun sumPhrase ((_, pm), acc) =
            let
              val df = Real.fromInt (RowMap.size pm)
              val idf = Real.max (1e~6, Math.ln ((nDocs - df + 0.5) / (df + 0.5)))
              val tf =
                case RowMap.find (pm, rowid) of
                  NONE => 0.0
                | SOME colPos =>
                    (case det of
                       DetailNone => 1.0
                     | DetailColumn =>
                         List.foldl (fn ((c, _), s) => s + weightAt c) 0.0 colPos
                     | DetailFull =>
                         List.foldl (fn ((c, ps), s) =>
                           s + weightAt c * Real.fromInt (List.length ps)) 0.0 colPos)
            in
              if tf <= 0.0 then acc
              else acc + idf * (tf * (k1 + 1.0)) / (tf + k1 * (1.0 - b + b * docLen / avgdl))
            end
        in
          ~ (List.foldl sumPhrase 0.0 phraseMaps)
        end
    end

  (* ---- Highlight & Snippet Helpers ---- *)

  fun extractQueryPhrases (q : fts_query) : {terms : {term : string, prefix : bool} list, initial : bool} list =
    case q of
      QMatchAll => []
    | QTerm {term, prefix, initial} => [{terms = [{term = term, prefix = prefix}], initial = initial}]
    | QPhrase p => [p]
    | QNear {phrases, ...} => List.concat (List.map extractQueryPhrases phrases)
    | QColFilter {sub, ...} => extractQueryPhrases sub
    | QAnd (a, b) => extractQueryPhrases a @ extractQueryPhrases b
    | QOr (a, b) => extractQueryPhrases a @ extractQueryPhrases b
    | QNot (a, _) => extractQueryPhrases a

  fun matchByteSpans (tok : tokenizer, text : string, phrases : {terms : {term : string, prefix : bool} list, initial : bool} list)
      : (int * int * int) list =
    let
      val toks = Vector.fromList (#tokenize tok text)
      val n = Vector.length toks
      fun matchTerm (pat : string, isPrefix : bool, t : string) : bool =
        if isPrefix then Ascii.startsWith {prefix = pat, text = t}
        else t = pat

      fun findMatchesForPhrase (pIdx : int, {terms, initial} : {terms : {term : string, prefix : bool} list, initial : bool}, acc) =
        let
          val m = List.length terms
          fun checkAt i =
            if i + m > n then false
            else if initial andalso i <> 0 then false
            else
              let
                fun loop (_, []) = true
                  | loop (j, {term, prefix} :: rest) =
                      matchTerm (term, prefix, #text (Vector.sub (toks, j))) andalso loop (j + 1, rest)
              in
                loop (i, terms)
              end
          val maxI = if initial then Int.min (1, n) else n
          fun scan (i, a) =
            if i >= maxI then a
            else if checkAt i then
              let
                val sB = #startByte (Vector.sub (toks, i))
                val eB = #endByte (Vector.sub (toks, i + m - 1))
              in
                scan (i + 1, (sB, eB, pIdx) :: a)
              end
            else scan (i + 1, a)
        in
          scan (0, acc)
        end

      val raw =
        let
          fun loop (_, [], acc) = acc
            | loop (idx, p :: ps, acc) = loop (idx + 1, ps, findMatchesForPhrase (idx, p, acc))
        in
          loop (0, phrases, [])
        end
      val sorted = ListSort.sort (fn ((s1, e1, _), (s2, e2, _)) =>
        case Int.compare (s1, s2) of
          EQUAL => Int.compare (e1, e2)
        | ord => ord) raw
      fun mergeSpans ([], acc) = List.rev acc
        | mergeSpans ([x], acc) = List.rev (x :: acc)
        | mergeSpans ((s1, e1, p1) :: (s2, e2, p2) :: rest, acc) =
            if s2 <= e1 then mergeSpans ((s1, Int.max (e1, e2), p1) :: rest, acc)
            else mergeSpans ((s2, e2, p2) :: rest, (s1, e1, p1) :: acc)
    in
      mergeSpans (sorted, [])
    end

  fun renderHighlight (text : string, spans : (int * int * int) list, openTag : string, closeTag : string) : string =
    let
      val buf = CharBuf.new (String.size text + 32)
      fun loop (pos, []) =
            if pos < String.size text then
              CharBuf.pushString (buf, String.extract (text, pos, NONE))
            else ()
        | loop (pos, (sB, eB, _) :: rest) =
            (if sB > pos then CharBuf.pushString (buf, String.substring (text, pos, sB - pos)) else ();
             CharBuf.pushString (buf, openTag);
             CharBuf.pushString (buf, String.substring (text, sB, eB - sB));
             CharBuf.pushString (buf, closeTag);
             loop (eB, rest))
    in
      loop (0, spans);
      CharBuf.toString buf
    end

  fun renderSnippet (tok : tokenizer, text : string, phrases : {terms : {term : string, prefix : bool} list, initial : bool} list,
                     openTag : string, closeTag : string, ellipsis : string, maxTokens : int) : string * int =
    let
      val toks = Vector.fromList (#tokenize tok text)
      val nToks = Vector.length toks
      val spans = matchByteSpans (tok, text, phrases)
      val k = Int.max (1, maxTokens)
    in
      if nToks = 0 then (text, 0)
      else if nToks <= k then
        (renderHighlight (text, spans, openTag, closeTag), List.length spans)
      else
        let
          (* O(N + S) two-pointer sweep over sorted non-overlapping spans *)
          val spanVec = Vector.fromList spans
          val nSpans = Vector.length spanVec
          val pCounts = ref IntMap.empty
          val distinctRef = ref 0
          val loRef = ref 0
          val hiRef = ref 0
          fun addSpan p =
            let val prev = Option.getOpt (IntMap.find (!pCounts, p), 0)
            in
              if prev = 0 then distinctRef := !distinctRef + 1 else ();
              pCounts := IntMap.insert (!pCounts, p, prev + 1)
            end
          fun remSpan p =
            let val prev = Option.getOpt (IntMap.find (!pCounts, p), 0)
            in
              if prev <= 1 then
                (pCounts := IntMap.remove (!pCounts, p);
                 distinctRef := Int.max (0, !distinctRef - 1))
              else
                pCounts := IntMap.insert (!pCounts, p, prev - 1)
            end
          fun evalWindow i =
            let
              val wStart = #startByte (Vector.sub (toks, i))
              val wEnd = #endByte (Vector.sub (toks, i + k - 1))
              fun advHi h =
                if h < nSpans andalso #2 (Vector.sub (spanVec, h)) <= wEnd then
                  (addSpan (#3 (Vector.sub (spanVec, h))); advHi (h + 1))
                else h
              val hi = advHi (!hiRef)
              val () = hiRef := hi
              fun advLo l =
                if l < hi andalso #1 (Vector.sub (spanVec, l)) < wStart then
                  (remSpan (#3 (Vector.sub (spanVec, l))); advLo (l + 1))
                else l
              val lo = advLo (!loRef)
              val () = loRef := lo
              val sc = !distinctRef * 1000 + (hi - lo)
            in
              (sc, wStart, wEnd, lo, hi)
            end
          fun findBest (i, best as (bestSc, _, _, _, _)) =
            if i + k > nToks then best
            else
              let val cur as (sc, _, _, _, _) = evalWindow i
              in if sc > bestSc then findBest (i + 1, cur) else findBest (i + 1, best)
              end
          val (bestScore, wStart, wEnd, bestLo, bestHi) = findBest (1, evalWindow 0)
          fun sliceSpans (idx, acc) =
            if idx < bestLo then acc
            else
              let val (s, e, p) = Vector.sub (spanVec, idx)
              in sliceSpans (idx - 1, (s - wStart, e - wStart, p) :: acc)
              end
          val shiftedSpans = sliceSpans (bestHi - 1, [])
          val subText = String.substring (text, wStart, wEnd - wStart)
          val highlighted = renderHighlight (subText, shiftedSpans, openTag, closeTag)
          val prefixEllip = if wStart > 0 then ellipsis else ""
          val suffixEllip = if wEnd < String.size text then ellipsis else ""
        in
          (prefixEllip ^ highlighted ^ suffixEllip, bestScore)
        end
    end

  (* ---- Trigram LIKE / GLOB literal extraction ---- *)

  fun extractTrigramsForPattern (isGlob : bool, caseSensitive : bool, pat : string) : string list =
    let
      val n = String.size pat
      val wild1 = if isGlob then #"?" else #"_"
      val wildN = if isGlob then #"*" else #"%"
      fun splitLit (i, curBuf, acc) =
        if i >= n then
          let val s = CharBuf.toString curBuf
          in List.rev (if String.size s > 0 then s :: acc else acc)
          end
        else
          let val c = String.sub (pat, i)
          in
            if c = wild1 orelse c = wildN orelse (isGlob andalso c = #"[") then
              let
                val s = CharBuf.toString curBuf
                val () = CharBuf.clear curBuf
                val nextI =
                  if isGlob andalso c = #"[" then
                    let
                      fun skipBracket j =
                        if j >= n then n
                        else if String.sub (pat, j) = #"]" then j + 1
                        else skipBracket (j + 1)
                    in skipBracket (i + 1)
                    end
                  else i + 1
              in
                splitLit (nextI, curBuf, if String.size s > 0 then s :: acc else acc)
              end
            else
              (CharBuf.pushChar (curBuf, c); splitLit (i + 1, curBuf, acc))
          end
      val lits = splitLit (0, CharBuf.new 16, [])
      val trigTok = trigramTokenizer {caseSensitive = caseSensitive}
    in
      List.concat (List.map (fn l => List.map #text (#tokenize trigTok l)) lits)
    end

  (* ---- FTS5 vtab instance builder ---- *)

  fun makeFts5Vtab (extraTokenizers : tokenizer list,
                    execSql : SqliteVtab.exec_sql,
                    dbName : string,
                    tblName : string,
                    args : string list,
                    isCreate : bool) : SqliteVtab.vtab =
    let
      val _ = dbName
      val cfg = parseCreateArgs (extraTokenizers, args)
      val qConfig = quoteIdent (tblName ^ "_config")
      val qContent = quoteIdent (tblName ^ "_content")
      val qDocsize = quoteIdent (tblName ^ "_docsize")
      val qData = quoteIdent (tblName ^ "_data")
      val qIdx = quoteIdent (tblName ^ "_idx")
      val cols = #cols cfg
      val nCols = List.length cols
      val tokFn = #tokenize (#tokenizer cfg)
      val pendingRef : pending_state ref = ref (emptyPending nCols)
      val savepointsRef : (int * pending_state) list ref = ref []
      val inTxRef = ref false
      val lastQueryRef : string option ref = ref NONE

      (* Virtual table SQL schema *)
      val schemaSql =
        let
          val colDecls = List.map (fn c => quoteIdent (#name c)) cols
          val hiddenDecls = [quoteIdent tblName ^ " HIDDEN", "rank HIDDEN"]
        in
          "CREATE TABLE x(" ^ String.concatWith ", " (colDecls @ hiddenDecls) ^ ")"
        end

      fun createShadowTables () : unit =
        let
          val () = ignore (execSql ("CREATE TABLE " ^ qConfig ^ "(k PRIMARY KEY, v) WITHOUT ROWID", []))
          val () = ignore (execSql ("INSERT INTO " ^ qConfig ^ "(k, v) VALUES ('version', 4)", []))
          val () =
            case #content cfg of
              ContentInternal =>
                let
                  val cNames = List.tabulate (nCols, fn i => "c" ^ Int.toString i)
                  val colList = String.concatWith ", " ("id INTEGER PRIMARY KEY" :: cNames)
                in
                  ignore (execSql ("CREATE TABLE " ^ qContent ^ "(" ^ colList ^ ")", []))
                end
            | _ => ()
          val () =
            if #columnsize cfg then
              ignore (execSql ("CREATE TABLE " ^ qDocsize ^ "(id INTEGER PRIMARY KEY, sz BLOB)", []))
            else ()
          val () = ignore (execSql ("CREATE TABLE " ^ qData ^ "(id INTEGER PRIMARY KEY, block BLOB)", []))
          val () = ignore (execSql ("INSERT INTO " ^ qData ^ "(id, block) VALUES (1, ?)",
                                    [SqliteValue.Blob (Word8Vector.fromList [])]))
          val () = ignore (execSql ("INSERT INTO " ^ qData ^ "(id, block) VALUES (10, ?)",
                                    [SqliteValue.Blob (Word8Vector.fromList [])]))
          val () = ignore (execSql (
            "CREATE TABLE " ^ qIdx ^ "(segid, term, pgno, PRIMARY KEY(segid, term)) WITHOUT ROWID", []))
        in
          ()
        end

      val () = if isCreate then createShadowTables () else ()

      fun addEntry (key : string, ent : doc_entry) : unit =
        let
          val p = !pendingRef
          val rid = entryRowid ent
          val old = Option.getOpt (StringMap.find (#entries p, key), [])
          val filtered = List.filter (fn e => entryRowid e <> rid) old
        in
          pendingRef :=
            {entries = StringMap.insert (#entries p, key, ent :: filtered),
             docDelta = #docDelta p,
             colDeltas = #colDeltas p}
        end

      fun addDelta (docD : Int64.int, colDs : Int64.int list) : unit =
        let
          val p = !pendingRef
        in
          pendingRef :=
            {entries = #entries p,
             docDelta = Int64.+ (#docDelta p, docD),
             colDeltas = ListPair.map Int64.+ (#colDeltas p, colDs)}
        end

      fun indexDocument (rowid : Int64.int, textVals : string list) : int list =
        let
          (* Per column: tokenize, record positions per term & prefix *)
          val perColTokCounts = ref ([] : int list)
          (* map termKey -> (colIdx * pos list) list *)
          val docTermMap : (int * int list) list StringMap.map ref = ref StringMap.empty

          fun addTermPos (key : string, colIdx : int, pos : int) : unit =
            let
              val cur = Option.getOpt (StringMap.find (!docTermMap, key), [])
              fun insertCol [] = [(colIdx, [pos])]
                | insertCol ((c, ps) :: rest) =
                    if c = colIdx then (c, pos :: ps) :: rest
                    else if c > colIdx then (colIdx, [pos]) :: (c, ps) :: rest
                    else (c, ps) :: insertCol rest
            in
              docTermMap := StringMap.insert (!docTermMap, key, insertCol cur)
            end

          fun processCol (colIdx : int, cspec : col_spec, txt : string) : int =
            if #unindexed cspec then 0
            else
              let
                val toks = tokFn txt
                fun loop (_, [], pos) = pos
                  | loop (prevPos, t :: rest, pos) =
                      let
                        val curPos = if #colocated t then prevPos else pos
                        val w = #text t
                        val () = addTermPos ("0" ^ w, colIdx, curPos)
                        val () =
                          let
                            fun pfxLoop (_, []) = ()
                              | pfxLoop (pIdx, pLen :: pRest) =
                                  (if String.size w >= pLen then
                                     addTermPos (Int.toString pIdx ^ String.substring (w, 0, pLen), colIdx, curPos)
                                   else ();
                                   pfxLoop (pIdx + 1, pRest))
                          in
                            pfxLoop (1, #prefixes cfg)
                          end
                      in
                        loop (curPos, rest, if #colocated t then pos else pos + 1)
                      end
              in
                loop (0, toks, 0)
              end

          val () =
            let
              fun loop (_, [], [], acc) = perColTokCounts := List.rev acc
                | loop (idx, c :: cs, v :: vs, acc) =
                    let val cnt = processCol (idx, c, v)
                    in loop (idx + 1, cs, vs, cnt :: acc)
                    end
                | loop (_, _, _, acc) = perColTokCounts := List.rev acc
            in
              loop (0, cols, textVals, [])
            end

          val () = StringMap.appi (fn (key, colPosRev) =>
            let
              val colPos = List.map (fn (c, ps) => (c, List.rev ps)) colPosRev
            in
              addEntry (key, DocPresent (rowid, colPos))
            end) (!docTermMap)
        in
          !perColTokCounts
        end

      fun deleteDocumentTokens (rowid : Int64.int, textVals : string list) : int list =
        let
          val keys : StringSet.set ref = ref StringSet.empty
          fun processCol (cspec : col_spec, txt : string) : int =
            if #unindexed cspec then 0
            else
              let
                val toks = tokFn txt
                val () = List.app (fn t =>
                  let val w = #text t
                  in
                    keys := StringSet.add (!keys, "0" ^ w);
                    let
                      fun pfxLoop (_, []) = ()
                        | pfxLoop (pIdx, pLen :: pRest) =
                            (if String.size w >= pLen then
                               keys := StringSet.add (!keys, Int.toString pIdx ^ String.substring (w, 0, pLen))
                             else ();
                             pfxLoop (pIdx + 1, pRest))
                    in
                      pfxLoop (1, #prefixes cfg)
                    end
                  end) toks
              in
                List.foldl (fn (t, n) => if #colocated t then n else n + 1) 0 toks
              end
          val counts =
            ListPair.map processCol (cols, textVals)
          val () = StringSet.app (fn k => addEntry (k, DocDelete rowid)) (!keys)
        in
          counts
        end

      fun fetchContentRow (rowid : Int64.int) : SqliteValue.value list option =
        case #content cfg of
          ContentNone => NONE
        | ContentInternal =>
            let
              val cNames = String.concatWith ", " (List.tabulate (nCols, fn i => "c" ^ Int.toString i))
            in
              case execSql ("SELECT " ^ cNames ^ " FROM " ^ qContent ^ " WHERE id = ?", [SqliteValue.Int rowid]) of
                [row] => SOME row
              | _ => NONE
            end
        | ContentExternal extTbl =>
            let
              val cNames = String.concatWith ", " (List.map (fn c => quoteIdent (#name c)) cols)
              val rCol = quoteIdent (#contentRowid cfg)
            in
              case execSql ("SELECT " ^ cNames ^ " FROM " ^ quoteIdent extTbl ^ " WHERE " ^ rCol ^ " = ?",
                            [SqliteValue.Int rowid]) of
                [row] => SOME row
              | _ => NONE
            end

      fun fetchAllRowids () : Int64.int list =
        case #content cfg of
          ContentInternal =>
            List.mapPartial (fn [SqliteValue.Int r] => SOME r | _ => NONE)
              (execSql ("SELECT id FROM " ^ qContent ^ " ORDER BY id ASC", []))
        | ContentExternal extTbl =>
            let val rCol = quoteIdent (#contentRowid cfg)
            in
              List.mapPartial (fn [SqliteValue.Int r] => SOME r | _ => NONE)
                (execSql ("SELECT " ^ rCol ^ " FROM " ^ quoteIdent extTbl ^ " ORDER BY " ^ rCol ^ " ASC", []))
            end
        | ContentNone =>
            if #columnsize cfg then
              List.mapPartial (fn [SqliteValue.Int r] => SOME r | _ => NONE)
                (execSql ("SELECT id FROM " ^ qDocsize ^ " ORDER BY id ASC", []))
            else
              let
                val allTerms = loadAllTerms (execSql, qData, #detail cfg, !pendingRef)
                val s = List.foldl (fn ((_, ds), acc) =>
                  List.foldl (fn (ent, a) =>
                    case ent of
                      DocPresent (r, _) => RowMap.insert (a, r, ())
                    | DocDelete r => RowMap.remove (a, r)) acc ds) RowMap.empty allTerms
              in
                RowMap.keys s
              end

      fun fetchDocsize (rowid : Int64.int) : int list =
        if #columnsize cfg then
          case execSql ("SELECT sz FROM " ^ qDocsize ^ " WHERE id = ?", [SqliteValue.Int rowid]) of
            [[SqliteValue.Blob blk]] => decodeDocsize (nCols, blk)
          | _ => List.tabulate (nCols, fn _ => 0)
        else
          case fetchContentRow rowid of
            NONE => List.tabulate (nCols, fn _ => 0)
          | SOME vals =>
              ListPair.map (fn (c, v) =>
                if #unindexed c then 0
                else List.length (tokFn (SqliteValue.toText v))) (cols, vals)

      fun nextRowid () : Int64.int =
        case #content cfg of
          ContentInternal =>
            (case execSql ("SELECT COALESCE(MAX(id), 0) + 1 FROM " ^ qContent, []) of
               [[SqliteValue.Int r]] => r
             | _ => 1 : Int64.int)
        | _ =>
            if #columnsize cfg then
              (case execSql ("SELECT COALESCE(MAX(id), 0) + 1 FROM " ^ qDocsize, []) of
                 [[SqliteValue.Int r]] => r
               | _ => 1 : Int64.int)
            else 1 : Int64.int

      fun runOptimize () : unit =
        let
          val () = flushPending (execSql, qConfig, qData, qIdx, cfg, pendingRef)
          val allTerms = loadAllTerms (execSql, qData, #detail cfg, !pendingRef)
          val cleanTerms = List.mapPartial (fn (k, ds) =>
            let val live = List.filter (fn DocDelete _ => false | DocPresent _ => true) ds
            in if null live then NONE else SOME (k, live)
            end) allTerms
          val hdr = readIndexHeader (execSql, qData)
          val pgsz = readConfigInt (execSql, qConfig, "pgsz", 4096)
          val () = ignore (execSql ("DELETE FROM " ^ qData ^ " WHERE id > 10", []))
          val () = ignore (execSql ("DELETE FROM " ^ qIdx, []))
          val newCookie = Word32.+ (#cookie hdr, 0w1)
          val newLevels =
            case writeNewSegment (execSql, qData, qIdx, pgsz, #detail cfg, 1, cleanTerms) of
              NONE => []
            | SOME s => [[s]]
          val newHdr = {cookie = newCookie, levels = newLevels}
        in
          ignore (execSql ("INSERT OR REPLACE INTO " ^ qData ^ "(id, block) VALUES (10, ?)",
                            [SqliteValue.Blob (encodeId10 newHdr)]))
        end

      fun runRebuild () : unit =
        let
          val () = pendingRef := emptyPending nCols
          val () = ignore (execSql ("DELETE FROM " ^ qData ^ " WHERE id > 10", []))
          val () = ignore (execSql ("DELETE FROM " ^ qIdx, []))
          val () =
            if #columnsize cfg then ignore (execSql ("DELETE FROM " ^ qDocsize, []))
            else ()
          val rids = fetchAllRowids ()
          val () = List.app (fn rid =>
            case fetchContentRow rid of
              NONE => ()
            | SOME vals =>
                let
                  val texts = List.map SqliteValue.toText vals
                  val counts = indexDocument (rid, texts)
                  val () =
                    if #columnsize cfg then
                      ignore (execSql ("INSERT OR REPLACE INTO " ^ qDocsize ^ "(id, sz) VALUES (?, ?)",
                                        [SqliteValue.Int rid, SqliteValue.Blob (encodeDocsize counts)]))
                    else ()
                  val () = addDelta (1 : Int64.int, List.map Int64.fromInt counts)
                in
                  ()
                end) rids
          val pgsz = readConfigInt (execSql, qConfig, "pgsz", 4096)
          val p = !pendingRef
          val newDocs = #docDelta p
          val newCols = #colDeltas p
          val () = ignore (execSql ("INSERT OR REPLACE INTO " ^ qData ^ "(id, block) VALUES (1, ?)",
                                    [SqliteValue.Blob (encodeTotals (newDocs, newCols))]))
          val termList = List.map (fn (k, ds) => (k, ListSort.sort cmpEntry ds)) (StringMap.toList (#entries p))
          val hdr = readIndexHeader (execSql, qData)
          val newLevels =
            case writeNewSegment (execSql, qData, qIdx, pgsz, #detail cfg, 1, termList) of
              NONE => []
            | SOME s => [[s]]
          val () = ignore (execSql ("INSERT OR REPLACE INTO " ^ qData ^ "(id, block) VALUES (10, ?)",
                                    [SqliteValue.Blob (encodeId10 {cookie = Word32.+ (#cookie hdr, 0w1), levels = newLevels})]))
          val () = pendingRef := emptyPending nCols
        in
          ()
        end

      fun runDeleteAll () : unit =
        let
          val () = pendingRef := emptyPending nCols
          val () = ignore (execSql ("DELETE FROM " ^ qData ^ " WHERE id > 10", []))
          val () = ignore (execSql ("DELETE FROM " ^ qIdx, []))
          val () =
            case #content cfg of
              ContentInternal => ignore (execSql ("DELETE FROM " ^ qContent, []))
            | _ => ()
          val () =
            if #columnsize cfg then ignore (execSql ("DELETE FROM " ^ qDocsize, []))
            else ()
          val () = ignore (execSql ("INSERT OR REPLACE INTO " ^ qData ^ "(id, block) VALUES (1, ?)",
                                    [SqliteValue.Blob (Word8Vector.fromList [])]))
          val () = ignore (execSql ("INSERT OR REPLACE INTO " ^ qData ^ "(id, block) VALUES (10, ?)",
                                    [SqliteValue.Blob (Word8Vector.fromList [])]))
        in
          ()
        end

      fun runIntegrityCheck () : unit =
        let
          val () = flushPending (execSql, qConfig, qData, qIdx, cfg, pendingRef)
          val (totDocs, totCols) = readStructure (execSql, qData, nCols)
          val hdr = readIndexHeader (execSql, qData)
          val allSegs = List.concat (#levels hdr)
          val () = List.app (fn seg =>
            ignore (readSegment (execSql, qData, #detail cfg, seg))) allSegs
          val rids = fetchAllRowids ()
          val docCount = Int64.fromInt (List.length rids)
          val () =
            if #content cfg <> ContentNone andalso docCount <> totDocs then
              raise Fail ("fts5 integrity-check: doc count mismatch")
            else ()
          val () =
            if #columnsize cfg then
              let
                val sumCols = List.foldl (fn (rid, acc) =>
                  let val cs = fetchDocsize rid
                  in ListPair.map (fn (a, c) => Int64.+ (a, Int64.fromInt c)) (acc, cs)
                  end) (List.tabulate (nCols, fn _ => 0 : Int64.int)) rids
              in
                if #content cfg <> ContentNone andalso sumCols <> totCols then
                  raise Fail ("fts5 integrity-check: column token sum mismatch")
                else ()
              end
            else ()
        in
          ()
        end

      fun deleteRow (rowid : Int64.int) : unit =
        case #content cfg of
          ContentNone =>
            if not (#contentlessDelete cfg) then
              raise Fail "fts5: cannot DELETE from contentless fts5 table"
            else
              let
                val hasDocsize =
                  if #columnsize cfg then
                    case execSql ("SELECT sz FROM " ^ qDocsize ^ " WHERE id = ?", [SqliteValue.Int rowid]) of
                      [[SqliteValue.Blob blk]] => SOME (decodeDocsize (nCols, blk))
                    | _ => NONE
                  else NONE
                val allTerms = loadAllTerms (execSql, qData, #detail cfg, !pendingRef)
                val termMap = termMapFromList allTerms
                val hadTerm = ref false
                val () = StringMap.appi (fn (key, rm) =>
                  case RowMap.find (rm, rowid) of
                    SOME _ => (hadTerm := true; addEntry (key, DocDelete rowid))
                  | NONE => ()) termMap
                val existed = Option.isSome hasDocsize orelse !hadTerm
                val counts = Option.getOpt (hasDocsize, List.tabulate (nCols, fn _ => 0))
              in
                if existed then
                  (addDelta (~1 : Int64.int, List.map (fn c => Int64.~ (Int64.fromInt c)) counts);
                   if #columnsize cfg then
                     ignore (execSql ("DELETE FROM " ^ qDocsize ^ " WHERE id = ?", [SqliteValue.Int rowid]))
                   else ();
                   if not (!inTxRef) then flushPending (execSql, qConfig, qData, qIdx, cfg, pendingRef) else ())
                else ()
              end
        | _ =>
            (case fetchContentRow rowid of
               SOME vals =>
                 let
                   val texts = List.map SqliteValue.toText vals
                   val counts = deleteDocumentTokens (rowid, texts)
                   val () = addDelta (~1 : Int64.int, List.map (fn c => Int64.~ (Int64.fromInt c)) counts)
                   val () =
                     case #content cfg of
                       ContentInternal =>
                         ignore (execSql ("DELETE FROM " ^ qContent ^ " WHERE id = ?", [SqliteValue.Int rowid]))
                     | _ => ()
                   val () =
                     if #columnsize cfg then
                       ignore (execSql ("DELETE FROM " ^ qDocsize ^ " WHERE id = ?", [SqliteValue.Int rowid]))
                     else ()
                 in
                   if not (!inTxRef) then flushPending (execSql, qConfig, qData, qIdx, cfg, pendingRef) else ()
                 end
             | NONE => ())

      fun insertRow (rowidOpt : Int64.int option, colVals : SqliteValue.value list) : Int64.int =
        let
          val rid = case rowidOpt of SOME r => r | NONE => nextRowid ()
          val colValVec = Vector.fromList colVals
          val nColVals = Vector.length colValVec
          val padded =
            List.tabulate (nCols, fn i =>
              if i < nColVals then Vector.sub (colValVec, i) else SqliteValue.Null)
          val texts = List.map SqliteValue.toText padded
          val counts = indexDocument (rid, texts)
          val () =
            case #content cfg of
              ContentInternal =>
                let
                  val qs = String.concatWith ", " ("?" :: List.tabulate (nCols, fn _ => "?"))
                  val cNames = String.concatWith ", " ("id" :: List.tabulate (nCols, fn i => "c" ^ Int.toString i))
                in
                  ignore (execSql ("INSERT INTO " ^ qContent ^ "(" ^ cNames ^ ") VALUES (" ^ qs ^ ")",
                                    SqliteValue.Int rid :: padded))
                end
            | _ => ()
          val () =
            if #columnsize cfg then
              ignore (execSql ("INSERT OR REPLACE INTO " ^ qDocsize ^ "(id, sz) VALUES (?, ?)",
                                [SqliteValue.Int rid, SqliteValue.Blob (encodeDocsize counts)]))
            else ()
          val () = addDelta (1 : Int64.int, List.map Int64.fromInt counts)
          val () = if not (!inTxRef) then flushPending (execSql, qConfig, qData, qIdx, cfg, pendingRef) else ()
        in
          rid
        end

      fun doUpdate (opn : SqliteVtab.update_op) : Int64.int =
        case opn of
          SqliteVtab.VtabDelete rid => (deleteRow rid; rid)
        | SqliteVtab.VtabInsert {rowid, values} =>
            let
              val (tblColVal, rankColVal) =
                case List.drop (values, Int.min (nCols, List.length values)) of
                  t :: r :: _ => (t, r)
                | [t] => (t, SqliteValue.Null)
                | [] => (SqliteValue.Null, SqliteValue.Null)
            in
              case tblColVal of
                SqliteValue.Text cmd =>
                  let val cmdL = Ascii.toLower (Ascii.trim cmd)
                  in
                    if cmdL = "optimize" then (runOptimize (); 0 : Int64.int)
                    else if cmdL = "rebuild" then (runRebuild (); 0 : Int64.int)
                    else if cmdL = "integrity-check" then (runIntegrityCheck (); 0 : Int64.int)
                    else if cmdL = "delete-all" then (runDeleteAll (); 0 : Int64.int)
                    else if Ascii.startsWith {prefix = "merge=", text = cmdL} then (runOptimize (); 0 : Int64.int)
                    else if cmdL = "pgsz" then
                      (case rankColVal of
                         SqliteValue.Int p =>
                           let
                             val clamped =
                               if p < (64 : Int64.int) then 64 : Int64.int
                               else if p > (65000 : Int64.int) then 65000 : Int64.int
                               else p
                           in
                             ignore (execSql ("INSERT OR REPLACE INTO " ^ qConfig ^ "(k, v) VALUES ('pgsz', ?)",
                                              [SqliteValue.Int clamped]));
                             0 : Int64.int
                           end
                       | _ => 0 : Int64.int)
                    else if cmdL = "rank" then
                      (ignore (execSql ("INSERT OR REPLACE INTO " ^ qConfig ^ "(k, v) VALUES ('rank', ?)",
                                        [rankColVal]));
                       0 : Int64.int)
                    else if cmdL = "delete" then
                      (case rowid of
                         SOME rid =>
                           let
                             val texts = List.map SqliteValue.toText (List.take (values, Int.min (nCols, List.length values)))
                             val counts = deleteDocumentTokens (rid, texts)
                           in
                             if #columnsize cfg then
                               ignore (execSql ("DELETE FROM " ^ qDocsize ^ " WHERE id = ?", [SqliteValue.Int rid]))
                             else ();
                             addDelta (~1 : Int64.int, List.map (fn c => Int64.~ (Int64.fromInt c)) counts);
                             if not (!inTxRef) then flushPending (execSql, qConfig, qData, qIdx, cfg, pendingRef) else ();
                             rid
                           end
                       | NONE => 0 : Int64.int)
                    else
                      insertRow (rowid, values)
                  end
              | _ => insertRow (rowid, values)
            end
        | SqliteVtab.VtabUpdate {oldRowid, newRowid, values} =>
            (deleteRow oldRowid; insertRow (SOME newRowid, values))

      (* bestIndex: idxNum bits:
           bit 0 (1): MATCH query present (arg 0)
           bit 1 (2): rowid = ? present
           bit 2 (4): ORDER BY rank ASC consumed
           bit 3 (8): trigram LIKE/GLOB pushdown *)
      fun bestIndex (info : SqliteVtab.index_info) : SqliteVtab.index_plan =
        let
          val constraints = #constraints info
          fun findMatch (_, []) = NONE
            | findMatch (i, c :: rest) =
                if #usable c andalso #col c = nCols
                   andalso (#cOp c = SqliteVtab.Match orelse #cOp c = SqliteVtab.Eq) then
                  SOME (i, NONE)
                else if #usable c andalso #col c >= 0 andalso #col c < nCols
                        andalso #cOp c = SqliteVtab.Match then
                  SOME (i, SOME (#col c))
                else findMatch (i + 1, rest)
          fun findRowidEq (_, []) = NONE
            | findRowidEq (i, c :: rest) =
                if #usable c andalso #col c = ~1 andalso #cOp c = SqliteVtab.Eq then SOME i
                else findRowidEq (i + 1, rest)
          fun findLikeGlob (_, []) = NONE
            | findLikeGlob (i, c :: rest) =
                if #usable c andalso #col c >= 0 andalso #col c < nCols
                   andalso (#cOp c = SqliteVtab.Glob
                            orelse (not (#trigramCaseSensitive cfg) andalso #cOp c = SqliteVtab.Like)) then
                  SOME (i, #col c, #cOp c = SqliteVtab.Glob)
                else findLikeGlob (i + 1, rest)

          val matchIdx = findMatch (0, constraints)
          val rowidIdx = findRowidEq (0, constraints)
          val isTrigram = #name (#tokenizer cfg) = "trigram"
          val lgOpt = if isTrigram andalso not (Option.isSome matchIdx) then findLikeGlob (0, constraints) else NONE

          val orderRank =
            case #orderBy info of
              [{col, desc}] => (col = nCols + 1 andalso not desc andalso Option.isSome matchIdx)
            | _ => false

          fun matchIdxStr (colOpt, withRowid) =
            case colOpt of
              SOME col => "colmatch:" ^ Int.toString col
            | NONE => if withRowid then "match+rowid" else "match"

          val (idxNum, idxStr, argMap, estCost, estRows, unique) =
            case (matchIdx, rowidIdx, lgOpt) of
              (SOME (mi, colOpt), SOME ri, _) =>
                (3 + (if orderRank then 4 else 0), matchIdxStr (colOpt, true), [(mi, 1, true), (ri, 2, true)], 5.0, 1 : Int64.int, true)
            | (SOME (mi, colOpt), NONE, _) =>
                (1 + (if orderRank then 4 else 0), matchIdxStr (colOpt, false), [(mi, 1, true)], 20.0, 20 : Int64.int, false)
            | (NONE, SOME ri, _) =>
                (2, "rowid", [(ri, 1, true)], 1.0, 1 : Int64.int, true)
            | (NONE, NONE, SOME (li, col, isGlob)) =>
                (8, (if isGlob then "glob:" else "like:") ^ Int.toString col, [(li, 1, false)], 50.0, 50 : Int64.int, false)
            | (NONE, NONE, NONE) =>
                (0, "scan", [], 1000.0, 1000 : Int64.int, false)

          val usage =
            List.tabulate (List.length constraints, fn i =>
              case List.find (fn (ci, _, _) => ci = i) argMap of
                NONE => {argvIndex = NONE, omit = false}
              | SOME (_, argvI, om) => {argvIndex = SOME argvI, omit = om})
        in
          {usage = usage,
           idxNum = idxNum,
           idxStr = idxStr,
           orderByConsumed = orderRank,
           estimatedCost = estCost,
           estimatedRows = estRows,
           unique = unique}
        end

      fun openCursor () : SqliteVtab.cursor =
        let
          (* Each result row: (rowid, cols option, rank) *)
          val resultsRef : (Int64.int * SqliteValue.value list option * real option) vector ref =
            ref (Vector.fromList [])
          val posRef = ref 0

          fun filter (idxNum : int, idxStr : string, argv : SqliteValue.value list) : unit =
            let
              val _ = idxStr
              val hasMatch = (idxNum mod 2) = 1
              val hasRowid = ((idxNum div 2) mod 2) = 1
              val orderByRank = ((idxNum div 4) mod 2) = 1
              val hasTrigramLG = ((idxNum div 8) mod 2) = 1
              val (totDocs, totCols) =
                let
                  val (d, cs) = readStructure (execSql, qData, nCols)
                  val p = !pendingRef
                in
                  (Int64.+ (d, #docDelta p), ListPair.map Int64.+ (cs, #colDeltas p))
                end
              val totalAll = List.foldl Int64.+ (0 : Int64.int) totCols

              val rows : (Int64.int * SqliteValue.value list option * real option) list =
                if hasMatch then
                  let
                    val qStr = case argv of (v :: _) => SqliteValue.toText v | [] => ""
                    val () = lastQueryRef := SOME qStr
                    val fq = parseFtsQuery (cfg, qStr)
                    val allTerms = loadAllTerms (execSql, qData, #detail cfg, !pendingRef)
                    val termMap = termMapFromList allTerms
                    val allowedCols =
                      if Ascii.startsWith {prefix = "colmatch:", text = idxStr} then
                        Option.map IntSet.singleton (Int.fromString (String.extract (idxStr, 9, NONE)))
                      else NONE
                    val (matchedMap, phraseMaps) = evalQuery (#detail cfg, nCols, termMap, fetchAllRowids, allowedCols, fq)
                    val matchedList =
                      if hasRowid then
                        (case argv of
                           _ :: ridVal :: _ =>
                             let val targetRid = SqliteValue.toInt64 ridVal
                             in
                               case RowMap.find (matchedMap, targetRid) of
                                 NONE => []
                               | SOME _ => [targetRid]
                             end
                         | _ => RowMap.keys matchedMap)
                      else RowMap.keys matchedMap
                    val weights =
                      case execSql ("SELECT v FROM " ^ qConfig ^ " WHERE k = 'rank'", []) of
                        [[SqliteValue.Text rSpec]] =>
                          let
                            val s = Ascii.trim rSpec
                            val n = String.size s
                            fun findLP i = if i >= n then NONE else if String.sub (s, i) = #"(" then SOME i else findLP (i + 1)
                            fun findRP i = if i <= 0 then NONE else if String.sub (s, i) = #")" then SOME i else findRP (i - 1)
                          in
                            case (findLP 0, findRP (n - 1)) of
                              (SOME lp, SOME rp) =>
                                if rp > lp + 1 then
                                  let
                                    val inner = String.substring (s, lp + 1, rp - lp - 1)
                                    val parts = String.tokens (fn c => c = #"," orelse Ascii.isSpace c) inner
                                    val ws = List.mapPartial (fn p =>
                                      Real.fromString (String.map (fn c => if c = #"-" then #"~" else c) p)) parts
                                  in
                                    if null ws then List.tabulate (nCols, fn _ => 1.0)
                                    else ws
                                  end
                                else List.tabulate (nCols, fn _ => 1.0)
                            | _ => List.tabulate (nCols, fn _ => 1.0)
                          end
                      | _ => List.tabulate (nCols, fn _ => 1.0)
                    val scored = List.map (fn rid =>
                      let
                        val docSz = fetchDocsize rid
                        val bm = computeBm25 (#detail cfg, totDocs, totalAll, docSz, weights, rid, phraseMaps)
                      in
                        (rid, fetchContentRow rid, SOME bm)
                      end) matchedList
                  in
                    if orderByRank then
                      ListSort.sort (fn ((r1, _, s1), (r2, _, s2)) =>
                        case Real.compare (Option.getOpt (s1, 0.0), Option.getOpt (s2, 0.0)) of
                          EQUAL => Int64.compare (r1, r2)
                        | ord => ord) scored
                    else scored
                  end
                else if hasRowid then
                  let
                    val targetRid = case argv of (v :: _) => SqliteValue.toInt64 v | [] => 0
                    val allRids = fetchAllRowids ()
                  in
                    if List.exists (fn r => r = targetRid) allRids orelse Option.isSome (fetchContentRow targetRid) then
                      [(targetRid, fetchContentRow targetRid, NONE)]
                    else []
                  end
                else if hasTrigramLG then
                  let
                    val pat = case argv of (v :: _) => SqliteValue.toText v | [] => ""
                    val isGlob = Ascii.startsWith {prefix = "glob:", text = idxStr}
                    val lgAllowed =
                      if String.size idxStr > 5 then
                        Option.map IntSet.singleton (Int.fromString (String.extract (idxStr, 5, NONE)))
                      else NONE
                    val trigrams = extractTrigramsForPattern (isGlob, #trigramCaseSensitive cfg, pat)
                  in
                    if null trigrams then
                      List.map (fn r => (r, fetchContentRow r, NONE)) (fetchAllRowids ())
                    else
                      let
                        val allTerms = loadAllTerms (execSql, qData, #detail cfg, !pendingRef)
                        val termMap = termMapFromList allTerms
                        val q = List.foldl (fn (t, acc) =>
                          let val qt = QTerm {term = t, prefix = false, initial = false}
                          in case acc of QMatchAll => qt | _ => QAnd (acc, qt)
                          end) QMatchAll trigrams
                        val (matchedMap, _) = evalQuery (#detail cfg, nCols, termMap, fetchAllRowids, lgAllowed, q)
                      in
                        List.map (fn r => (r, fetchContentRow r, NONE)) (RowMap.keys matchedMap)
                      end
                  end
                else
                  List.map (fn r => (r, fetchContentRow r, NONE)) (fetchAllRowids ())
            in
              resultsRef := Vector.fromList rows;
              posRef := 0
            end

          fun eof () = !posRef >= Vector.length (!resultsRef)
          fun next () = posRef := !posRef + 1
          fun rowid () = #1 (Vector.sub (!resultsRef, !posRef))
          fun column col =
            let val (rid, valsOpt, rankOpt) = Vector.sub (!resultsRef, !posRef)
            in
              if col = nCols then SqliteValue.Int rid
              else if col = nCols + 1 then
                (case rankOpt of SOME r => SqliteValue.Real r | NONE => SqliteValue.Null)
              else if col >= 0 andalso col < nCols then
                (case valsOpt of
                   SOME vs => Option.getOpt (SqliteUtil.listNthOpt (vs, col), SqliteValue.Null)
                 | NONE => SqliteValue.Null)
              else SqliteValue.Null
            end
          fun close () = resultsRef := Vector.fromList []
        in
          {filter = filter, next = next, eof = eof, column = column, rowid = rowid, close = close}
        end

      fun beginTx () = inTxRef := true
      fun syncTx () = flushPending (execSql, qConfig, qData, qIdx, cfg, pendingRef)
      fun commitTx () =
        (flushPending (execSql, qConfig, qData, qIdx, cfg, pendingRef);
         savepointsRef := [];
         inTxRef := false)
      fun rollbackTx () =
        (pendingRef := emptyPending nCols;
         savepointsRef := [];
         inTxRef := false)
      fun savepointTx (sid : int) : unit =
        (inTxRef := true;
         savepointsRef := (sid, !pendingRef) :: (!savepointsRef))
      fun releaseTx (sid : int) : unit =
        let
          fun drop [] = []
            | drop ((s, _) :: rest) = if s = sid then rest else drop rest
        in
          savepointsRef := drop (!savepointsRef)
        end
      fun rollbackToTx (sid : int) : unit =
        let
          fun restore [] = ()
            | restore ((s, saved) :: rest) =
                if s = sid then
                  (pendingRef := saved;
                   savepointsRef := (s, saved) :: rest)
                else restore rest
        in
          restore (!savepointsRef)
        end

      fun rename (newName : string) : unit =
        let
          val () = flushPending (execSql, qConfig, qData, qIdx, cfg, pendingRef)
          val () = ignore (execSql ("ALTER TABLE " ^ qConfig ^ " RENAME TO " ^ quoteIdent (newName ^ "_config"), []))
          val () = ignore (execSql ("ALTER TABLE " ^ qData ^ " RENAME TO " ^ quoteIdent (newName ^ "_data"), []))
          val () = ignore (execSql ("ALTER TABLE " ^ qIdx ^ " RENAME TO " ^ quoteIdent (newName ^ "_idx"), []))
          val () =
            case #content cfg of
              ContentInternal =>
                ignore (execSql ("ALTER TABLE " ^ qContent ^ " RENAME TO " ^ quoteIdent (newName ^ "_content"), []))
            | _ => ()
          val () =
            if #columnsize cfg then
              ignore (execSql ("ALTER TABLE " ^ qDocsize ^ " RENAME TO " ^ quoteIdent (newName ^ "_docsize"), []))
            else ()
        in
          ()
        end

      fun destroy () : unit =
        let
          val () = ignore (execSql ("DROP TABLE IF EXISTS " ^ qConfig, []))
          val () = ignore (execSql ("DROP TABLE IF EXISTS " ^ qData, []))
          val () = ignore (execSql ("DROP TABLE IF EXISTS " ^ qIdx, []))
          val () = ignore (execSql ("DROP TABLE IF EXISTS " ^ qContent, []))
          val () = ignore (execSql ("DROP TABLE IF EXISTS " ^ qDocsize, []))
        in
          ()
        end
    in
      {schemaSql = schemaSql,
       bestIndex = bestIndex,
       openCursor = openCursor,
       update = SOME doUpdate,
       beginTx = SOME beginTx,
       syncTx = SOME syncTx,
       commitTx = SOME commitTx,
       rollbackTx = SOME rollbackTx,
       savepoint = SOME savepointTx,
       release = SOME releaseTx,
       rollbackTo = SOME rollbackToTx,
       rename = SOME rename,
       disconnect = fn () => flushPending (execSql, qConfig, qData, qIdx, cfg, pendingRef),
       destroy = destroy}
    end

  fun moduleImpl (extraTokenizers : tokenizer list) : SqliteVtab.module_impl =
    {create = SOME (fn (execSql, dbName, tblName, args) =>
        makeFts5Vtab (extraTokenizers, execSql, dbName, tblName, args, true)),
     connect = fn (execSql, dbName, tblName, args) =>
        makeFts5Vtab (extraTokenizers, execSql, dbName, tblName, args, false)}
end

(* Internal FTS5 auxiliary helpers exposed for `SqliteBuiltins` and `Sqlite`
   without polluting the public `SQLITE_FTS5` signature. *)
structure SqliteFts5Internal =
struct
  structure Int64Key =
  struct
    type ord_key = Int64.int
    val compare = Int64.compare
  end
  structure RowMap = OrdMapFn (Int64Key)

  fun parseTokenizerFromArgs (extraTokenizers : SqliteFts5.tokenizer list, args : string list)
      : SqliteFts5.tokenizer =
    let
      fun trimQuotes (s : string) : string =
        let
          val t = Ascii.trim s
          val n = String.size t
        in
          if n >= 2 then
            let
              val c0 = String.sub (t, 0)
              val c1 = String.sub (t, n - 1)
            in
              if (c0 = #"'" andalso c1 = #"'")
                 orelse (c0 = #"\"" andalso c1 = #"\"")
                 orelse (c0 = #"`" andalso c1 = #"`")
                 orelse (c0 = #"[" andalso c1 = #"]") then
                String.substring (t, 1, n - 2)
              else t
            end
          else t
        end

      fun splitWords (s : string) : string list =
        let
          val n = String.size s
          fun skipWs i =
            if i < n andalso Ascii.isSpace (String.sub (s, i)) then skipWs (i + 1) else i
          fun loop (i, acc) =
            let val i0 = skipWs i
            in
              if i0 >= n then List.rev acc
              else
                let val c = String.sub (s, i0)
                in
                  if c = #"'" orelse c = #"\"" then
                    let
                      fun scanQ j =
                        if j >= n then j
                        else if String.sub (s, j) = c then
                          if j + 1 < n andalso String.sub (s, j + 1) = c then scanQ (j + 2)
                          else j + 1
                        else scanQ (j + 1)
                      val i1 = scanQ (i0 + 1)
                      val inner =
                        if i1 > i0 + 1 andalso String.sub (s, i1 - 1) = c then
                          String.substring (s, i0 + 1, i1 - i0 - 2)
                        else String.substring (s, i0 + 1, i1 - i0 - 1)
                    in
                      loop (i1, inner :: acc)
                    end
                  else
                    let
                      fun scanW j =
                        if j < n andalso not (Ascii.isSpace (String.sub (s, j))) then scanW (j + 1) else j
                      val i1 = scanW i0
                    in
                      loop (i1, String.substring (s, i0, i1 - i0) :: acc)
                    end
                end
            end
        in
          loop (0, [])
        end

      fun splitEq (s : string) : (string * string) option =
        let
          val n = String.size s
          fun loop i =
            if i >= n then NONE
            else if String.sub (s, i) = #"=" then
              SOME (Ascii.trim (String.substring (s, 0, i)),
                    Ascii.trim (String.extract (s, i + 1, NONE)))
            else loop (i + 1)
        in
          loop 0
        end

      fun buildFromWords (words : string list) : SqliteFts5.tokenizer =
        let
          fun parseUnicode61 ws =
            let
              fun lp ([], rd, tc, sep) =
                    SqliteFts5.unicode61Tokenizer {removeDiacritics = rd, tokenChars = tc, separators = sep}
                | lp (k :: v :: rest, rd, tc, sep) =
                    let val kl = Ascii.toLower k
                    in
                      if kl = "remove_diacritics" then lp (rest, Option.getOpt (Int.fromString v, rd), tc, sep)
                      else if kl = "tokenchars" then lp (rest, rd, v, sep)
                      else if kl = "separators" then lp (rest, rd, tc, v)
                      else lp (rest, rd, tc, sep)
                    end
                | lp ([_], rd, tc, sep) =
                    SqliteFts5.unicode61Tokenizer {removeDiacritics = rd, tokenChars = tc, separators = sep}
            in
              lp (ws, 1, "", "")
            end
          fun parseAscii ws =
            let
              fun lp ([], tc, sep) = SqliteFts5.asciiTokenizer {tokenChars = tc, separators = sep}
                | lp (k :: v :: rest, tc, sep) =
                    let val kl = Ascii.toLower k
                    in
                      if kl = "tokenchars" then lp (rest, v, sep)
                      else if kl = "separators" then lp (rest, tc, v)
                      else lp (rest, tc, sep)
                    end
                | lp ([_], tc, sep) = SqliteFts5.asciiTokenizer {tokenChars = tc, separators = sep}
            in
              lp (ws, "", "")
            end
          fun parseTrigram ws =
            let
              fun lp ([], cs) = SqliteFts5.trigramTokenizer {caseSensitive = cs}
                | lp (k :: v :: rest, cs) =
                    if Ascii.toLower k = "case_sensitive" then
                      lp (rest, Option.getOpt (Int.fromString v, 0) <> 0)
                    else lp (rest, cs)
                | lp ([_], cs) = SqliteFts5.trigramTokenizer {caseSensitive = cs}
            in
              lp (ws, false)
            end
        in
          case words of
            [] => SqliteFts5.unicode61Tokenizer {removeDiacritics = 1, tokenChars = "", separators = ""}
          | head :: rest =>
              let val hl = Ascii.toLower head
              in
                if hl = "porter" then
                  let
                    val base =
                      case rest of
                        [] => SqliteFts5.unicode61Tokenizer {removeDiacritics = 1, tokenChars = "", separators = ""}
                      | _ => buildFromWords rest
                  in
                    SqliteFts5.porterTokenizer base
                  end
                else if hl = "unicode61" then parseUnicode61 rest
                else if hl = "ascii" then parseAscii rest
                else if hl = "trigram" then parseTrigram rest
                else
                  case List.find (fn t => Ascii.toLower (#name t) = hl) extraTokenizers of
                    SOME t => t
                  | NONE => SqliteFts5.unicode61Tokenizer {removeDiacritics = 1, tokenChars = "", separators = ""}
              end
        end

      fun findTokArg [] = NONE
        | findTokArg (a :: rest) =
            case splitEq a of
              SOME (k, v) =>
                if Ascii.toLower k = "tokenize" then SOME (splitWords (trimQuotes v))
                else findTokArg rest
            | NONE => findTokArg rest
    in
      case findTokArg args of
        SOME ws => buildFromWords ws
      | NONE => SqliteFts5.unicode61Tokenizer {removeDiacritics = 1, tokenChars = "", separators = ""}
    end

  fun extractPhrasesFromQuery (tok : SqliteFts5.tokenizer, qStr : string)
      : ({term : string, prefix : bool} list * bool) list =
    let
      val n = String.size qStr
      fun at i = String.sub (qStr, i)
      fun isDelim c =
        Ascii.isSpace c orelse c = #"(" orelse c = #")" orelse c = #"{"
        orelse c = #"}" orelse c = #":" orelse c = #"*" orelse c = #"^"
        orelse c = #"," orelse c = #"\"" orelse c = #"+"

      fun skipParenGroup (i, depth) =
        if i >= n orelse depth <= 0 then i
        else
          let val c = at i
          in
            if c = #"\"" then
              let
                fun skipQ j =
                  if j >= n then n
                  else if at j = #"\"" then
                    if j + 1 < n andalso at (j + 1) = #"\"" then skipQ (j + 2) else j + 1
                  else skipQ (j + 1)
              in
                skipParenGroup (skipQ (i + 1), depth)
              end
            else if c = #"(" then skipParenGroup (i + 1, depth + 1)
            else if c = #")" then skipParenGroup (i + 1, depth - 1)
            else skipParenGroup (i + 1, depth)
          end

      fun appendOrConcat (concatPrev : bool, terms : {term : string, prefix : bool} list,
                          pendingCaret : bool, acc : ({term : string, prefix : bool} list * bool) list) =
        if null terms then acc
        else if concatPrev then
          case acc of
            (prevTerms, prevInit) :: rest => (prevTerms @ terms, prevInit) :: rest
          | [] => (terms, pendingCaret) :: acc
        else (terms, pendingCaret) :: acc

      fun scanPhrases (i, pendingCaret, skipNext, concatPrev, acc) =
        if i >= n then List.rev acc
        else
          let val c = at i
          in
            if Ascii.isSpace c then
              scanPhrases (i + 1, pendingCaret, skipNext, concatPrev, acc)
            else if c = #"+" then
              scanPhrases (i + 1, pendingCaret, skipNext, not skipNext, acc)
            else if c = #"(" then
              if skipNext then
                scanPhrases (skipParenGroup (i + 1, 1), false, false, false, acc)
              else
                scanPhrases (i + 1, false, false, false, acc)
            else if c = #")" orelse c = #"," then
              scanPhrases (i + 1, false, false, false, acc)
            else if c = #"^" then
              scanPhrases (i + 1, true, skipNext, concatPrev, acc)
            else if c = #"{" then
              let
                fun skipBr j =
                  if j >= n then n
                  else if at j = #"}" then
                    if j + 1 < n andalso at (j + 1) = #":" then j + 2 else j + 1
                  else skipBr (j + 1)
              in
                scanPhrases (skipBr (i + 1), false, skipNext, false, acc)
              end
            else if c = #"\"" then
              let
                val buf = CharBuf.new 16
                fun scanS j =
                  if j >= n then (CharBuf.toString buf, j)
                  else if at j = #"\"" then
                    if j + 1 < n andalso at (j + 1) = #"\"" then
                      (CharBuf.pushChar (buf, #"\""); scanS (j + 2))
                    else (CharBuf.toString buf, j + 1)
                  else (CharBuf.pushChar (buf, at j); scanS (j + 1))
                val (s, i1) = scanS (i + 1)
                val (isPfx, i2) =
                  if i1 < n andalso at i1 = #"*" then (true, i1 + 1) else (false, i1)
              in
                if skipNext then scanPhrases (i2, false, false, false, acc)
                else
                  let
                    val ts = #tokenize tok s
                    val m = List.length ts
                    fun mapT (_, []) = []
                      | mapT (idx, t :: rest) =
                          {term = #text t, prefix = isPfx andalso idx = m - 1} :: mapT (idx + 1, rest)
                    val acc' = appendOrConcat (concatPrev, mapT (0, ts), pendingCaret, acc)
                  in
                    scanPhrases (i2, false, false, false, acc')
                  end
              end
            else
              let
                fun scanW j =
                  if j >= n orelse isDelim (at j) then j else scanW (j + 1)
                val i1 = scanW i
                val w = String.substring (qStr, i, i1 - i)
              in
                if i1 = i then
                  scanPhrases (i + 1, false, skipNext, false, acc)
                else if i1 < n andalso at i1 = #":" then
                  (* column filter `col:` *)
                  scanPhrases (i1 + 1, false, skipNext, false, acc)
                else if w = "AND" orelse w = "OR" orelse w = "NEAR" then
                  scanPhrases (i1, false, false, false, acc)
                else if w = "NOT" then
                  scanPhrases (i1, false, true, false, acc)
                else
                  let
                    val (isPfx, i2) =
                      if i1 < n andalso at i1 = #"*" then (true, i1 + 1) else (false, i1)
                  in
                    if skipNext then scanPhrases (i2, false, false, false, acc)
                    else
                      let
                        val ts = #tokenize tok w
                        val m = List.length ts
                        fun mapT (_, []) = []
                          | mapT (idx, t :: rest) =
                              {term = #text t, prefix = isPfx andalso idx = m - 1} :: mapT (idx + 1, rest)
                        val acc' = appendOrConcat (concatPrev, mapT (0, ts), pendingCaret, acc)
                      in
                        scanPhrases (i2, false, false, false, acc')
                      end
                  end
              end
          end
    in
      scanPhrases (0, false, false, false, [])
    end

  fun findMatchedSpans (tok : SqliteFts5.tokenizer, text : string, queryStr : string) : (int * int * int) list =
    let
      val phrases = extractPhrasesFromQuery (tok, queryStr)
      val textToks = Vector.fromList (#tokenize tok text)
      val n = Vector.length textToks

      fun matchTerm (pat : string, isPrefix : bool, t : string) : bool =
        if isPrefix then Ascii.startsWith {prefix = pat, text = t}
        else t = pat

      fun collectPhrase (pIdx : int, (terms, initial), acc) =
        let
          val m = List.length terms
          fun matchAt i =
            if i + m > n orelse m = 0 then false
            else if initial andalso i <> 0 then false
            else
              let
                fun loop (_, []) = true
                  | loop (j, {term, prefix} :: rest) =
                      matchTerm (term, prefix, #text (Vector.sub (textToks, j))) andalso loop (j + 1, rest)
              in
                loop (i, terms)
              end
          val limit = if initial then Int.min (1, n) else n
          fun scan (i, a) =
            if i >= limit then a
            else if matchAt i then
              let
                val sB = #startByte (Vector.sub (textToks, i))
                val eB = #endByte (Vector.sub (textToks, i + m - 1))
              in
                scan (i + 1, (sB, eB, pIdx) :: a)
              end
            else scan (i + 1, a)
        in
          scan (0, acc)
        end

      fun collectAll (_, [], acc) = acc
        | collectAll (idx, p :: ps, acc) = collectAll (idx + 1, ps, collectPhrase (idx, p, acc))

      val raw = collectAll (0, phrases, [])
      val sorted = ListSort.sort (fn ((s1, e1, _), (s2, e2, _)) =>
        case Int.compare (s1, s2) of
          EQUAL => Int.compare (e1, e2)
        | ord => ord) raw

      fun merge ([], acc) = List.rev acc
        | merge ([x], acc) = List.rev (x :: acc)
        | merge ((s1, e1, p1) :: (s2, e2, p2) :: rest, acc) =
            if s2 <= e1 then merge ((s1, Int.max (e1, e2), p1) :: rest, acc)
            else merge ((s2, e2, p2) :: rest, (s1, e1, p1) :: acc)
    in
      merge (sorted, [])
    end

  fun renderSpans (text : string, spans : (int * int * int) list, openTag : string, closeTag : string) : string =
    let
      val buf = CharBuf.new (String.size text + 32)
      fun emit (pos, []) =
            if pos < String.size text then
              CharBuf.pushString (buf, String.extract (text, pos, NONE))
            else ()
        | emit (pos, (sB, eB, _) :: rest) =
            (if sB > pos then CharBuf.pushString (buf, String.substring (text, pos, sB - pos)) else ();
             CharBuf.pushString (buf, openTag);
             CharBuf.pushString (buf, String.substring (text, sB, eB - sB));
             CharBuf.pushString (buf, closeTag);
             emit (eB, rest))
    in
      emit (0, spans);
      CharBuf.toString buf
    end

  fun highlightText (tok : SqliteFts5.tokenizer, text : string, queryStr : string,
                     openTag : string, closeTag : string) : string =
    renderSpans (text, findMatchedSpans (tok, text, queryStr), openTag, closeTag)

  fun snippetText (tok : SqliteFts5.tokenizer, text : string, queryStr : string,
                   openTag : string, closeTag : string, ellipsis : string, maxTokens : int) : string =
    let
      val textToks = Vector.fromList (#tokenize tok text)
      val nToks = Vector.length textToks
      val k = Int.max (1, maxTokens)
      val spans = findMatchedSpans (tok, text, queryStr)
    in
      if nToks = 0 then text
      else if nToks <= k then
        renderSpans (text, spans, openTag, closeTag)
      else
        let
          val spanVec = Vector.fromList spans
          val nSpans = Vector.length spanVec
          val pCounts = ref IntMap.empty
          val distinctRef = ref 0
          val loRef = ref 0
          val hiRef = ref 0
          fun addSpan p =
            let val prev = Option.getOpt (IntMap.find (!pCounts, p), 0)
            in
              if prev = 0 then distinctRef := !distinctRef + 1 else ();
              pCounts := IntMap.insert (!pCounts, p, prev + 1)
            end
          fun remSpan p =
            let val prev = Option.getOpt (IntMap.find (!pCounts, p), 0)
            in
              if prev <= 1 then
                (pCounts := IntMap.remove (!pCounts, p);
                 distinctRef := Int.max (0, !distinctRef - 1))
              else
                pCounts := IntMap.insert (!pCounts, p, prev - 1)
            end
          fun evalWindow i =
            let
              val wStart = #startByte (Vector.sub (textToks, i))
              val wEnd = #endByte (Vector.sub (textToks, i + k - 1))
              fun advHi h =
                if h < nSpans andalso #2 (Vector.sub (spanVec, h)) <= wEnd then
                  (addSpan (#3 (Vector.sub (spanVec, h))); advHi (h + 1))
                else h
              val hi = advHi (!hiRef)
              val () = hiRef := hi
              fun advLo l =
                if l < hi andalso #1 (Vector.sub (spanVec, l)) < wStart then
                  (remSpan (#3 (Vector.sub (spanVec, l))); advLo (l + 1))
                else l
              val lo = advLo (!loRef)
              val () = loRef := lo
              val sc = !distinctRef * 1000 + (hi - lo)
            in
              (sc, wStart, wEnd, lo, hi)
            end
          fun findBest (i, best as (bestSc, _, _, _, _)) =
            if i + k > nToks then best
            else
              let val cur as (sc, _, _, _, _) = evalWindow i
              in if sc > bestSc then findBest (i + 1, cur) else findBest (i + 1, best)
              end
          val (_, wStart, wEnd, bestLo, bestHi) = findBest (1, evalWindow 0)
          fun sliceSpans (idx, acc) =
            if idx < bestLo then acc
            else
              let val (s, e, p) = Vector.sub (spanVec, idx)
              in sliceSpans (idx - 1, (s - wStart, e - wStart, p) :: acc)
              end
          val shifted = sliceSpans (bestHi - 1, [])
          val sub = String.substring (text, wStart, wEnd - wStart)
          val hl = renderSpans (sub, shifted, openTag, closeTag)
          val pfx = if wStart > 0 then ellipsis else ""
          val sfx = if wEnd < String.size text then ellipsis else ""
        in
          pfx ^ hl ^ sfx
        end
    end

  fun bm25Score {totalDocs : Int64.int, totalTokens : Int64.int, docLengths : int list,
                 colWeights : real list, termFreqs : (int * (int * int) list) list} : real =
    let
      val nDocs = Real.fromLargeInt (Int64.toLarge totalDocs)
      val totToks = Real.fromLargeInt (Int64.toLarge totalTokens)
    in
      if nDocs <= 0.0 orelse totToks <= 0.0 then 0.0
      else
        let
          val avgdl = totToks / nDocs
          val docLen = Real.fromInt (List.foldl op+ 0 docLengths)
          val k1 = 1.2
          val b = 0.75
          val weightVec = Vector.fromList colWeights
          val nWeights = Vector.length weightVec
          fun weightAt c = if c < nWeights then Vector.sub (weightVec, c) else 1.0
          fun sumTerm ((df, colCounts), acc) =
            let
              val rDf = Real.fromInt df
              val idf = Real.max (1e~6, Math.ln ((nDocs - rDf + 0.5) / (rDf + 0.5)))
              val tf = List.foldl (fn ((c, cnt), s) => s + weightAt c * Real.fromInt cnt) 0.0 colCounts
            in
              if tf <= 0.0 then acc
              else acc + idf * (tf * (k1 + 1.0)) / (tf + k1 * (1.0 - b + b * docLen / avgdl))
            end
        in
          ~ (List.foldl sumTerm 0.0 termFreqs)
        end
    end

  fun bm25ScoreWithWeights
      {totalDocs : Int64.int, totalTokens : Int64.int, docLengths : int list,
       termFreqs : (int * (int * int) list) list}
      (colWeights : real list) : real =
    bm25Score
      {totalDocs = totalDocs,
       totalTokens = totalTokens,
       docLengths = docLengths,
       colWeights = colWeights,
       termFreqs = termFreqs}

  val bm25ScoreWeighted = bm25ScoreWithWeights

  fun bm25ForRow {execSql : SqliteVtab.exec_sql,
                  tableName : string,
                  tokenizer : SqliteFts5.tokenizer,
                  rowid : Int64.int,
                  rowVals : SqliteValue.value list,
                  queryStr : string,
                  colWeights : real list} : real =
    let
      fun qIdent s =
        let
          val buf = CharBuf.new (String.size s + 4)
          val () = CharBuf.pushChar (buf, #"\"")
          val () = CharVector.app (fn c =>
            if c = #"\"" then CharBuf.pushString (buf, "\"\"") else CharBuf.pushChar (buf, c)) s
          val () = CharBuf.pushChar (buf, #"\"")
        in
          CharBuf.toString buf
        end

      fun getV64 (v, i) =
        let
          val len = Word8Vector.length v
          fun loop (k, acc) =
            if i + k >= len then (acc, len)
            else
              let val b = Word8.toInt (Word8Vector.sub (v, i + k))
              in
                if k = 8 then (Word64.orb (Word64.<< (acc, 0w8), Word64.fromInt b), i + 9)
                else if b < 128 then (Word64.orb (Word64.<< (acc, 0w7), Word64.fromInt b), i + k + 1)
                else loop (k + 1, Word64.orb (Word64.<< (acc, 0w7), Word64.fromInt (b - 128)))
              end
        in
          loop (0, 0w0)
        end
      fun getVInt (v, i) =
        let
          val (w, j) = getV64 (v, i)
          val c = if Word64.> (w, 0w1073741823) then 1073741823 else Word64.toInt w
        in
          (c, j)
        end
      fun getVI64 (v, i) = let val (w, j) = getV64 (v, i) in (Int64.fromLarge (Word64.toLargeIntX w), j) end

      val nCols = List.length rowVals
      val qData = qIdent (tableName ^ "_data")
      val qDocsize = qIdent (tableName ^ "_docsize")

      val (totalDocs, totalTokens) =
        case execSql ("SELECT block FROM " ^ qData ^ " WHERE id = 1", []) of
          [[SqliteValue.Blob blk]] =>
            let
              val len = Word8Vector.length blk
            in
              if len = 0 then (0 : Int64.int, 0 : Int64.int)
              else
                let
                  val (td, i0) = getVI64 (blk, 0)
                  fun sumC (0, _, acc) = acc
                    | sumC (k, idx, acc) =
                        if idx >= len then acc
                        else let val (c, nextI) = getVI64 (blk, idx) in sumC (k - 1, nextI, Int64.+ (acc, c)) end
                in
                  (td, sumC (nCols, i0, 0 : Int64.int))
                end
            end
        | _ => (0 : Int64.int, 0 : Int64.int)

      val docLengths =
        case execSql ("SELECT sz FROM " ^ qDocsize ^ " WHERE id = ?", [SqliteValue.Int rowid]) of
          [[SqliteValue.Blob blk]] =>
            let
              val len = Word8Vector.length blk
              fun loop (0, _, acc) = List.rev acc
                | loop (k, idx, acc) =
                    if idx >= len then loop (k - 1, idx, 0 :: acc)
                    else let val (c, nextI) = getVInt (blk, idx) in loop (k - 1, nextI, c :: acc) end
            in
              loop (nCols, 0, [])
            end
        | _ => List.map (fn v => List.length (#tokenize tokenizer (SqliteValue.toText v))) rowVals

      val detKind =
        case execSql ("SELECT sql FROM sqlite_schema WHERE type = 'table' AND name = ?",
                      [SqliteValue.Text tableName]) of
          [[SqliteValue.Text ddl]] =>
            let val u = Ascii.toLower ddl
            in
              if String.isSubstring "detail=none" u orelse String.isSubstring "detail = none" u
                 orelse String.isSubstring "detail='none'" u then 2
              else if String.isSubstring "detail=column" u orelse String.isSubstring "detail = column" u
                      orelse String.isSubstring "detail='column'" u then 1
              else 0
            end
        | _ => 0

      (* Read doc counts per term from %_data segments *)
      val segIds =
        case execSql ("SELECT block FROM " ^ qData ^ " WHERE id = 10", []) of
          [[SqliteValue.Blob blk]] =>
            if Word8Vector.length blk < 4 then []
            else
              let
                val len = Word8Vector.length blk
                val (nLvl, i1) = getVInt (blk, 4)
                val (_, i2) = getVInt (blk, i1)
                val (_, i3) = getVInt (blk, i2)
                fun readSegs (k, idx, acc) =
                  if k <= 0 orelse idx >= len then (List.rev acc, idx)
                  else
                    let
                      val (sid, j1) = getVInt (blk, idx)
                      val (p1, j2) = if j1 < len then getVInt (blk, j1) else (0, j1)
                      val (p2, j3) = if j2 < len then getVInt (blk, j2) else (0, j2)
                    in
                      if j3 <= idx then (List.rev acc, len)
                      else readSegs (k - 1, j3, (sid, p1, p2) :: acc)
                    end
                fun readLvls (l, idx, acc) =
                  if l <= 0 orelse idx >= len then List.concat (List.rev acc)
                  else
                    let
                      val (_, j1) = getVInt (blk, idx)
                      val (ns, j2) = if j1 < len then getVInt (blk, j1) else (0, j1)
                      val (ss, j3) = readSegs (ns, j2, [])
                    in
                      if j3 <= idx then List.concat (List.rev acc)
                      else readLvls (l - 1, j3, ss :: acc)
                    end
              in
                readLvls (nLvl, i3, [])
              end
        | _ => []

      fun decodeSeg (sid, p1, p2) : (string * (Int64.int * (int * int) list option) list) list =
        let
          fun pgId p = Int64.fromLarge (Word64.toLargeIntX (Word64.orb (Word64.<< (Word64.fromInt sid, 0w37), Word64.fromInt p)))
          val rows = execSql ("SELECT block FROM " ^ qData ^ " WHERE id >= ? AND id <= ? ORDER BY id ASC",
                              [SqliteValue.Int (pgId p1), SqliteValue.Int (pgId p2)])
          val blks = List.mapPartial (fn [SqliteValue.Blob b] => SOME b | _ => NONE) rows
          val bodyBuf = ByteBuf.new 1024
          val startsRev = ref []
          val firsts = ref IntSet.empty
          val absSet = ref IntSet.empty
          val flatOff = ref 0
          val () = List.app (fn blk =>
            let val len = Word8Vector.length blk
            in
              if len < 4 then ()
              else
                let
                  val iPrev = Binary.getU16BE (blk, 0)
                  val nPg = Int.min (len, Binary.getU16BE (blk, 2))
                  val bLen = Int.max (0, nPg - 4)
                  val base = !flatOff
                  val () = if iPrev >= 4 andalso iPrev < nPg then absSet := IntSet.add (!absSet, base + (iPrev - 4)) else ()
                  fun rdTail (i, prev, first) =
                    if i >= len then ()
                    else
                      let
                        val (v, ni) = getVInt (blk, i)
                      in
                        if ni <= i then ()
                        else
                          let
                            val po = if first then v else prev + v
                            val fo = base + (po - 4)
                          in
                            if fo >= base andalso fo <= base + bLen then
                              (if first then firsts := IntSet.add (!firsts, fo) else ();
                               startsRev := fo :: (!startsRev))
                            else ();
                            rdTail (ni, po, false)
                          end
                      end
                in
                  ByteBuf.pushSlice (bodyBuf, Word8VectorSlice.slice (blk, 4, SOME bLen));
                  rdTail (nPg, 0, true);
                  flatOff := base + bLen
                end
            end) blks
          val flat = ByteBuf.toVector bodyBuf
          val tot = Word8Vector.length flat
          val starts = Array.fromList (List.rev (!startsRev))
          val nt = Array.length starts
          val absS = !absSet

          fun decPos (s, bl) =
            let
              val s0 = Int.max (0, s)
              val lim = Int.min (tot, s0 + Int.max (0, bl))
            in
              if detKind = 2 then []
              else if detKind = 1 then
                let
                  fun lp (i, pc, acc) =
                    if i >= lim then List.rev acc
                    else
                      let val (d, ni) = getVInt (flat, i)
                      in if ni <= i then List.rev acc else lp (ni, pc + (d - 2), (pc + (d - 2), 1) :: acc)
                      end
                in lp (s0, 0, []) end
              else
                let
                  fun lp (i, curC, cnt, acc) =
                    if i >= lim then
                      let val acc' = if cnt > 0 then (curC, cnt) :: acc else acc in List.rev acc' end
                    else if Word8.toInt (Word8Vector.sub (flat, i)) = 1 then
                      if i + 1 >= lim then
                        let val acc' = if cnt > 0 then (curC, cnt) :: acc else acc in List.rev acc' end
                      else
                        let
                          val acc' = if cnt > 0 then (curC, cnt) :: acc else acc
                          val (nc, ni) = getVInt (flat, i + 1)
                        in if ni <= i + 1 then List.rev acc' else lp (ni, nc, 0, acc') end
                    else
                      let val (_, ni) = getVInt (flat, i)
                      in
                        if ni <= i then
                          let val acc' = if cnt > 0 then (curC, cnt) :: acc else acc in List.rev acc' end
                        else lp (ni, curC, cnt + 1, acc)
                      end
                in lp (s0, 0, 0, []) end
            end

          fun decDocs (si, ei) =
            let
              val lim = Int.min (tot, ei)
              fun lp (i, first, prev, acc) =
                if i < 0 orelse i >= lim then List.rev acc
                else
                  let
                    val (da, i1) = getVI64 (flat, i)
                  in
                    if i1 <= i then List.rev acc
                    else
                      let
                        val rid = if first orelse IntSet.member (absS, i) then da else Int64.+ (prev, da)
                      in
                        if detKind = 2 then
                          if i1 < lim andalso Word8.toInt (Word8Vector.sub (flat, i1)) = 0 then
                            lp (i1 + 1, false, rid, (rid, NONE) :: acc)
                          else lp (i1, false, rid, (rid, SOME [(0, 1)]) :: acc)
                        else if i1 >= lim then List.rev acc
                        else
                          let
                            val (sf, i2) = getVInt (flat, i1)
                            val isDel = (sf mod 2) = 1
                            val bl = Int.max (0, sf div 2)
                          in
                            if i2 <= i1 orelse bl > lim - i2 then List.rev acc
                            else if isDel then lp (i2 + bl, false, rid, (rid, NONE) :: acc)
                            else lp (i2 + bl, false, rid, (rid, SOME (decPos (i2, bl))) :: acc)
                          end
                      end
                  end
            in lp (si, true, 0 : Int64.int, []) end

          fun decTerms (idx, prevT, acc) =
            if idx >= nt then List.rev acc
            else
              let
                val sOff = Array.sub (starts, idx)
                val eOff = Int.min (tot, if idx + 1 < nt then Array.sub (starts, idx + 1) else tot)
              in
                if sOff < 0 orelse sOff >= tot orelse eOff < sOff then
                  decTerms (idx + 1, prevT, acc)
                else
                  let
                    val decOpt =
                      if idx = 0 orelse IntSet.member (!firsts, sOff) then
                        let val (tl, i1) = getVInt (flat, sOff)
                        in
                          if i1 <= sOff orelse tl < 0 orelse tl > eOff - i1 then NONE
                          else SOME (Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (flat, i1, SOME tl))), i1 + tl)
                        end
                      else
                        let
                          val (nk, i1) = getVInt (flat, sOff)
                          val (nn, i2) = if i1 < eOff then getVInt (flat, i1) else (0, i1)
                        in
                          if i1 <= sOff orelse i2 <= i1 orelse nk < 0 orelse nn < 0 orelse nn > eOff - i2 then NONE
                          else
                            let
                              val pfx = if nk <= String.size prevT then String.substring (prevT, 0, nk) else prevT
                              val suf = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (flat, i2, SOME nn)))
                            in SOME (pfx ^ suf, i2 + nn) end
                        end
                  in
                    case decOpt of
                      NONE => decTerms (idx + 1, prevT, acc)
                    | SOME (tKey, dStart) =>
                        let val docs = decDocs (dStart, eOff)
                        in decTerms (idx + 1, tKey, (tKey, docs) :: acc) end
                  end
              end
        in
          decTerms (0, "", [])
        end

      val termDocMaps =
        List.foldl (fn (seg, acc) =>
          List.foldl (fn ((tKey, docs), mAcc) =>
            let
              val prevMap = Option.getOpt (StringMap.find (mAcc, tKey), RowMap.empty)
              val nextMap = List.foldl (fn ((rid, opt), m) =>
                case opt of NONE => RowMap.remove (m, rid) | SOME cs => RowMap.insert (m, rid, cs)) prevMap docs
            in
              if RowMap.isEmpty nextMap then StringMap.remove (mAcc, tKey)
              else StringMap.insert (mAcc, tKey, nextMap)
            end) acc (decodeSeg seg)) StringMap.empty segIds

      val phrases = extractPhrasesFromQuery (tokenizer, queryStr)
      val termFreqs = List.map (fn (terms, _) =>
        case terms of
          [{term, prefix}] =>
            let
              val key = "0" ^ term
              val matchingMap =
                if not prefix then Option.getOpt (StringMap.find (termDocMaps, key), RowMap.empty)
                else
                  let val n = String.size key
                  in
                    StringMap.foldli (fn (k, rm, a) =>
                      if String.size k >= n andalso String.substring (k, 0, n) = key then
                        RowMap.unionWith (fn (c1, c2) => c1 @ c2) (a, rm)
                      else a) RowMap.empty termDocMaps
                  end
              val df = RowMap.size matchingMap
              val colCounts = Option.getOpt (RowMap.find (matchingMap, rowid), [])
            in
              (df, colCounts)
            end
        | _ =>
            (* Multi-term phrase: compute df & colCounts across matching terms *)
            let
              val maps = List.map (fn {term, prefix = _} =>
                Option.getOpt (StringMap.find (termDocMaps, "0" ^ term), RowMap.empty)) terms
            in
              case maps of
                [] => (0, [])
              | m0 :: restM =>
                  let
                    val common = List.foldl (fn (m, a) =>
                      RowMap.interWith (fn (x, _) => x) (a, m)) m0 restM
                    val df = RowMap.size common
                    val colCounts = Option.getOpt (RowMap.find (common, rowid), [])
                  in
                    (df, colCounts)
                  end
            end) phrases
    in
      bm25ScoreWithWeights
        {totalDocs = totalDocs,
         totalTokens = totalTokens,
         docLengths = docLengths,
         termFreqs = termFreqs}
        colWeights
    end
end
