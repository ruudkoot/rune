(* Validating SML '97 combinators for constructing INI documents
   (docs/plans/lib/ini.md, M5). *)

(* Implements: INI_BUILD *)
structure IniBuild :> INI_BUILD =
struct
  datatype item =
      ItemEntry of {key : string, arrayKey : IniStream.array_key option, value : string option, isListSep : char option, listItems : string list option}
    | ItemComment of string
    | ItemBlank

  datatype block =
      BlockRoot of item list
    | BlockSection of {name : string, subsection : string option, items : item list}
    | BlockComment of string

  fun checkUtf8 s = IniInput.validateUtf8 (NONE, s)

  fun formatIntAscii (n : int) : string =
    if n < 0 then "-" ^ IntInf.toString (IntInf.~ (IntInf.fromInt n))
    else Int.toString n

  fun formatIntInfAscii (n : IntInf.int) : string =
    if IntInf.< (n, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ n)
    else IntInf.toString n

  fun formatRealAscii (x : real) : string =
    if not (Real.isFinite x) then
      raise IniPos.IniError {
        category = IniPos.Serialization,
        code = "B001",
        message = "cannot format non-finite real in IniBuild.realEntry",
        span = IniPos.emptySpan,
        context = NONE
      }
    else
      String.map (fn #"~" => #"-" | c => c) (Real.toString x)

  fun entry (k, v) =
    (checkUtf8 k; checkUtf8 v;
     ItemEntry {key = k, arrayKey = NONE, value = SOME v, isListSep = NONE, listItems = NONE})

  fun optEntry (k, vo) =
    case vo of
      NONE => []
    | SOME v => [entry (k, v)]

  fun flag k =
    (checkUtf8 k;
     ItemEntry {key = k, arrayKey = NONE, value = NONE, isListSep = NONE, listItems = NONE})

  fun boolEntry (k, b) = entry (k, if b then "true" else "false")
  fun intEntry (k, n) = entry (k, formatIntAscii n)
  fun intInfEntry (k, n) = entry (k, formatIntInfAscii n)
  fun realEntry (k, x) = entry (k, formatRealAscii x)

  fun listEntry sep (k, xs) =
    (checkUtf8 k; List.app checkUtf8 xs;
     ItemEntry {key = k, arrayKey = NONE, value = NONE, isListSep = SOME sep, listItems = SOME xs})

  fun localizedEntry (k, locale, v) =
    let
      val () = (checkUtf8 k; checkUtf8 locale; checkUtf8 v)
      val () =
        if String.size locale = 0
           orelse CharVector.exists (fn c => c = #"[" orelse c = #"]" orelse c = #"\n" orelse c = #"\r" orelse c = #"\000" orelse c = #"=") locale then
          IniEmitter.serErr ("B002", "invalid locale identifier in localizedEntry: " ^ locale)
        else ()
    in
      entry (k ^ "[" ^ locale ^ "]", v)
    end

  fun arrayPushEntry (k, v) =
    (checkUtf8 k; checkUtf8 v;
     ItemEntry {key = k, arrayKey = SOME IniStream.ArrayPush, value = SOME v, isListSep = NONE, listItems = NONE})

  fun arrayAssocEntry (k, sub, v) =
    (checkUtf8 k; checkUtf8 sub; checkUtf8 v;
     ItemEntry {key = k, arrayKey = SOME (IniStream.ArrayAssoc sub), value = SOME v, isListSep = NONE, listItems = NONE})

  fun comment text = (checkUtf8 text; ItemComment text)
  val blank = ItemBlank

  fun root items = BlockRoot items
  fun section (name, items) = (checkUtf8 name; BlockSection {name = name, subsection = NONE, items = items})
  fun subsection (name, sub, items) =
    (checkUtf8 name; checkUtf8 sub;
     BlockSection {name = name, subsection = SOME sub, items = items})
  fun sectionComment text = (checkUtf8 text; BlockComment text)

  fun formatListValue (dial : IniConfig.dialect, sep : char, xs : string list) : string =
    if dial = IniConfig.Freedesktop then
      let
        fun escItem s =
          let
            val buf = CharBuf.new 64
            val n = String.size s
            fun loop i =
              if i >= n then CharBuf.toString buf
              else
                let val c = String.sub (s, i)
                in
                  (if c = #"\000" then IniEmitter.serErr ("SE04", "NUL byte not supported in Freedesktop list")
                   else if i = 0 andalso c = #" " then CharBuf.pushString (buf, "\\s")
                   else if c = sep then (CharBuf.pushChar (buf, #"\\"); CharBuf.pushChar (buf, sep))
                   else
                     case c of
                       #"\\" => CharBuf.pushString (buf, "\\\\")
                     | #"\n" => CharBuf.pushString (buf, "\\n")
                     | #"\t" => CharBuf.pushString (buf, "\\t")
                     | #"\r" => CharBuf.pushString (buf, "\\r")
                     | _ => CharBuf.pushChar (buf, c));
                  loop (i + 1)
                end
          in
            loop 0
          end
      in
        if List.null xs then ""
        else String.concatWith (String.str sep) (List.map escItem xs) ^ String.str sep
      end
    else String.concatWith (String.str sep ^ " ") xs

  fun toLexArrayKey (ak : IniStream.array_key option) : IniLexer.array_key option =
    case ak of
      NONE => NONE
    | SOME IniStream.ArrayPush => SOME IniLexer.ArrayPush
    | SOME (IniStream.ArrayAssoc s) => SOME (IniLexer.ArrayAssoc s)

  fun renderInternal (opts : IniConfig.emit_config, allowRootOverride : bool option, blocks : block list) : string =
    let
      val buf = CharBuf.new 64
      val dial = #dialect opts
      val eol = #lineEnding opts
      val pfxStr = String.str (#commentPrefix opts)
      val forbidRoot =
        case allowRootOverride of
          SOME b => not b
        | NONE =>
            dial = IniConfig.Python orelse dial = IniConfig.Git
            orelse dial = IniConfig.Freedesktop orelse dial = IniConfig.Systemd
      val hasEmittedSection = ref false
      val hasEmittedAny = ref false

      fun emitComment txt =
        let
          val () =
            if CharVector.exists (fn c => c = #"\000") txt then
              IniEmitter.serErr ("SE12", "comment cannot contain NUL")
            else ()
          val lines = IniEmitter.splitLines txt
        in
          List.app (fn ln =>
            let val body = if String.size ln = 0 then "" else " " ^ ln
            in CharBuf.pushString (buf, pfxStr ^ body ^ eol) end) lines;
          hasEmittedAny := true
        end

      fun emitItem it =
        case it of
          ItemComment txt => emitComment txt
        | ItemBlank => (CharBuf.pushString (buf, eol); hasEmittedAny := true)
        | ItemEntry {key, arrayKey, value, isListSep, listItems} =>
            let
              val () =
                if not (!hasEmittedSection) andalso forbidRoot then
                  IniEmitter.serErr ("SE11", "dialect forbids root entries before first section")
                else ()
              val lexAk = toLexArrayKey arrayKey
              val (valOpt, delimOpt) =
                case (isListSep, listItems) of
                  (SOME sep, SOME xs) =>
                    let val formatted = formatListValue (dial, sep, xs)
                    in (SOME formatted, SOME (#delimiter opts)) end
                | _ =>
                    (case value of
                       NONE => (NONE, NONE)
                     | SOME v => (SOME v, SOME (#delimiter opts)))
            in
              if dial = IniConfig.Freedesktop andalso Option.isSome isListSep then
                let
                  val () = IniEmitter.validateKey (opts, key, lexAk)
                  val sepStr = if #spaceAroundDelimiter opts then " = " else "="
                  val vStr = Option.getOpt (valOpt, "")
                in
                  CharBuf.pushString (buf, #indent opts ^ key ^ sepStr ^ vStr ^ eol);
                  hasEmittedAny := true
                end
              else
                let
                  val line = IniEmitter.formatEntryLine (opts, key, lexAk, delimOpt, valOpt)
                in
                  CharBuf.pushString (buf, line ^ eol);
                  hasEmittedAny := true
                end
            end

      fun emitBlock blk =
        case blk of
          BlockComment txt => emitComment txt
        | BlockRoot items => List.app emitItem items
        | BlockSection {name, subsection, items} =>
            let
              val () =
                if !hasEmittedAny andalso #blankLineBetweenSections opts then
                  CharBuf.pushString (buf, eol)
                else ()
              val hdr = IniEmitter.formatSectionHeader (opts, name, subsection)
            in
              CharBuf.pushString (buf, hdr ^ eol);
              hasEmittedSection := true;
              hasEmittedAny := true;
              List.app emitItem items
            end

      val () = List.app emitBlock blocks
    in
      CharBuf.toString buf
    end

  fun render (opts : IniConfig.emit_config) (blocks : block list) : string =
    renderInternal (opts, NONE, blocks)

  fun build (cfg : IniConfig.config) (blocks : block list) : Ini.document =
    let
      val base = IniConfig.emitFor (IniConfig.dialectOf cfg)
      val delim = case IniConfig.delimitersOf cfg of d :: _ => d | [] => #delimiter base
      val cPfx = case IniConfig.commentPrefixesOf cfg of c :: _ => c | [] => #commentPrefix base
      val opts : IniConfig.emit_config = {
        dialect = #dialect base,
        delimiter = delim,
        spaceAroundDelimiter = #spaceAroundDelimiter base,
        indent = #indent base,
        commentPrefix = cPfx,
        blankLineBetweenSections = #blankLineBetweenSections base,
        sortSections = #sortSections base,
        sortKeys = #sortKeys base,
        quoteValues = #quoteValues base,
        lineEnding = #lineEnding base,
        encoding = #encoding base,
        emitBom = #emitBom base
      }
      val text = renderInternal (opts, SOME (IniConfig.allowRootKeysOf cfg), blocks)
    in
      Ini.parseWith cfg text
    end
end
