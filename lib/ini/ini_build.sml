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
    (checkUtf8 k; checkUtf8 locale; checkUtf8 v;
     entry (k ^ "[" ^ locale ^ "]", v))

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
              if i >= n then CharBuf.contents buf
              else
                let val c = String.sub (s, i)
                in
                  (if i = 0 andalso c = #" " then CharBuf.pushString (buf, "\\s")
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

  fun render (opts : IniConfig.emit_config) (blocks : block list) : string =
    let
      val buf = CharBuf.new 64
      val w = IniStream.writerToSink opts (fn s => CharBuf.pushString (buf, s))
      val dial = #dialect opts
      val () = IniStream.writeEvent (w, IniStream.StartDocument {encoding = #encoding opts, hasBom = #emitBom opts})
      fun emitItem it =
        case it of
          ItemComment txt =>
            IniStream.writeEvent (w, IniStream.Comment {prefix = #commentPrefix opts, text = " " ^ txt, inline = false})
        | ItemBlank => IniStream.writeEvent (w, IniStream.BlankLine)
        | ItemEntry {key, arrayKey, value, isListSep, listItems} =>
            let
              val () = IniLexer.validateKey (IniConfig.preset dial, NONE, 0, 1, 1, key)
              val (valOpt, delimOpt) =
                case (isListSep, listItems) of
                  (SOME sep, SOME xs) =>
                    let
                      val formatted = formatListValue (dial, sep, xs)
                    in
                      (SOME formatted, SOME (#delimiter opts))
                    end
                | _ =>
                    (case value of
                       NONE => (NONE, NONE)
                     | SOME v => (SOME v, SOME (#delimiter opts)))
            in
              if dial = IniConfig.Freedesktop andalso Option.isSome isListSep then
                (* Freedesktop list is already escaped by formatListValue; write raw line cleanly *)
                let
                  val sepStr = if #spaceAroundDelimiter opts then " = " else "="
                  val vStr = Option.getOpt (valOpt, "")
                in
                  CharBuf.pushString (buf, #indent opts ^ key ^ sepStr ^ vStr ^ #lineEnding opts)
                end
              else
                IniStream.writeEvent (w, IniStream.Entry {
                  key = key, arrayKey = arrayKey, delimiter = delimOpt,
                  value = valOpt, rawValue = valOpt
                })
            end
      fun emitBlock blk =
        case blk of
          BlockComment txt =>
            IniStream.writeEvent (w, IniStream.Comment {prefix = #commentPrefix opts, text = " " ^ txt, inline = false})
        | BlockRoot items => List.app emitItem items
        | BlockSection {name, subsection, items} =>
            (IniStream.writeEvent (w, IniStream.SectionHeader {
               name = name, subsection = subsection,
               rawHeader = IniEmitter.formatSectionHeader (opts, name, subsection)
             });
             List.app emitItem items)
      val () = List.app emitBlock blocks
      val () = IniStream.writeEvent (w, IniStream.EndDocument)
      val () = IniStream.finishWriter w
    in
      CharBuf.contents buf
    end

  fun build (cfg : IniConfig.config) (blocks : block list) : Ini.document =
    let
      val opts = IniConfig.emitFor (IniConfig.dialectOf cfg)
      (* Render and parse back through cfg so all dialect policies, duplicates,
         root-key checks, and valueless policies are strictly enforced! *)
      val text = render opts blocks
    in
      Ini.parseWith cfg text
    end
end
