(* Dialect-aware INI formatting & value escaping helpers shared by IniStream,
   Ini, IniBuild, and IniDoc (docs/plans/lib/ini.md, M3/M5). *)
structure IniEmitter =
struct
  fun serErr (code, msg) =
    raise IniPos.IniError {
      category = IniPos.Serialization,
      code = code,
      message = msg,
      span = IniPos.emptySpan,
      context = NONE
    }

  fun formatSectionHeader (opts : IniConfig.emit_config, name : string, subOpt : string option) : string =
    case subOpt of
      NONE =>
        (case #dialect opts of
           IniConfig.Freedesktop =>
             if String.size name = 0 orelse not (CharVector.all IniLexer.isFreedesktopGroupChar name) then
               serErr ("SE01", "invalid Freedesktop group name: " ^ name)
             else "[" ^ name ^ "]"
         | _ =>
             if CharVector.exists (fn c => c = #"\n" orelse c = #"\r") name then
               serErr ("SE02", "section name cannot contain newline")
             else "[" ^ name ^ "]")
    | SOME sub =>
        let
          val buf = CharBuf.new 64
          val () = CharBuf.pushChar (buf, #"[")
          val () = CharBuf.pushString (buf, name)
          val () = CharBuf.pushString (buf, " \"")
          val n = String.size sub
          fun loop i =
            if i >= n then ()
            else
              let val c = String.sub (sub, i)
              in
                if c = #"\n" orelse c = #"\r" then serErr ("SE03", "subsection name cannot contain newline")
                else if c = #"\"" then (CharBuf.pushString (buf, "\\\""); loop (i + 1))
                else if c = #"\\" then (CharBuf.pushString (buf, "\\\\"); loop (i + 1))
                else (CharBuf.pushChar (buf, c); loop (i + 1))
              end
          val () = loop 0
          val () = CharBuf.pushString (buf, "\"]")
        in
          CharBuf.toString buf
        end

  fun escapeDoubleQuoted (s : string, isGit : bool) : string =
    let
      val buf = CharBuf.new 64
      val () = CharBuf.pushChar (buf, #"\"")
      val n = String.size s
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i)
          in
            (case c of
               #"\\" => CharBuf.pushString (buf, "\\\\")
             | #"\"" => CharBuf.pushString (buf, "\\\"")
             | #"\n" => CharBuf.pushString (buf, "\\n")
             | #"\t" => CharBuf.pushString (buf, "\\t")
             | #"\008" => if isGit then CharBuf.pushString (buf, "\\b") else CharBuf.pushChar (buf, c)
             | #"\r" => if isGit then CharBuf.pushChar (buf, c) else CharBuf.pushString (buf, "\\r")
             | #"\000" => if isGit then serErr ("SE04", "NUL byte not supported in Git value") else CharBuf.pushString (buf, "\\0")
             | _ => CharBuf.pushChar (buf, c));
            loop (i + 1)
          end
      val () = loop 0
      val () = CharBuf.pushChar (buf, #"\"")
    in
      CharBuf.toString buf
    end

  fun escapeFreedesktop (s : string) : string =
    let
      val buf = CharBuf.new 64
      val n = String.size s
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i)
          in
            (if i = 0 andalso c = #" " then CharBuf.pushString (buf, "\\s")
             else
               case c of
                 #"\\" => CharBuf.pushString (buf, "\\\\")
               | #"\n" => CharBuf.pushString (buf, "\\n")
               | #"\t" => CharBuf.pushString (buf, "\\t")
               | #"\r" => CharBuf.pushString (buf, "\\r")
               | _ => CharBuf.pushChar (buf, c));
            loop (i + 1)
          end
      val () = loop 0
    in
      CharBuf.toString buf
    end

  fun needsGitQuote (s : string) : bool =
    let
      val n = String.size s
    in
      if n = 0 then false
      else
        IniLexer.isHspace (String.sub (s, 0))
        orelse IniLexer.isHspace (String.sub (s, n - 1))
        orelse CharVector.exists (fn c => c = #"#" orelse c = #";" orelse c = #"\"" orelse c = #"\\"
                                          orelse c = #"\n" orelse c = #"\t" orelse c = #"\008") s
    end

  fun needsStandardQuote (s : string) : bool =
    let
      val n = String.size s
    in
      if n = 0 then false
      else
        IniLexer.isHspace (String.sub (s, 0))
        orelse IniLexer.isHspace (String.sub (s, n - 1))
        orelse String.sub (s, 0) = #"\""
        orelse String.sub (s, 0) = #"'"
        orelse CharVector.exists (fn c => c = #"\n" orelse c = #"\r" orelse c = #";") s
    end

  fun formatPythonValue (opts : IniConfig.emit_config, s : string) : string =
    let
      val eol = #lineEnding opts
      val contIndent = if String.size (#indent opts) > 0 then #indent opts ^ "  " else "  "
      val lines = String.fields (fn c => c = #"\n") s
    in
      case lines of
        [] => ""
      | [one] => one
      | first :: rest =>
          String.concatWith (eol ^ contIndent) (first :: rest)
    end

  fun formatValue (opts : IniConfig.emit_config, v : string) : string =
    case #dialect opts of
      IniConfig.Freedesktop => escapeFreedesktop v
    | IniConfig.Git =>
        if #quoteValues opts orelse needsGitQuote v then escapeDoubleQuoted (v, true) else v
    | IniConfig.Python => formatPythonValue (opts, v)
    | IniConfig.Php =>
        if #quoteValues opts orelse needsStandardQuote v then escapeDoubleQuoted (v, false) else v
    | IniConfig.Strict =>
        if #quoteValues opts orelse needsStandardQuote v then escapeDoubleQuoted (v, false) else v
    | IniConfig.Windows =>
        if #quoteValues opts orelse (String.size v > 0 andalso (IniLexer.isHspace (String.sub (v, 0)) orelse IniLexer.isHspace (String.sub (v, String.size v - 1)))) then
          "\"" ^ v ^ "\""
        else v
    | IniConfig.Systemd =>
        let
          val lines = String.fields (fn c => c = #"\n") v
        in
          String.concatWith (" \\" ^ #lineEnding opts ^ "  ") lines
        end
    | _ =>
        if #quoteValues opts then escapeDoubleQuoted (v, false) else v

  fun formatKeyWithArray (key : string, arrayKey : IniLexer.array_key option) : string =
    case arrayKey of
      NONE => key
    | SOME IniLexer.ArrayPush => key ^ "[]"
    | SOME (IniLexer.ArrayAssoc sub) => key ^ "[" ^ sub ^ "]"

  fun formatEntryLine (opts : IniConfig.emit_config,
                       key : string,
                       arrayKey : IniLexer.array_key option,
                       delimOpt : char option,
                       valOpt : string option) : string =
    let
      val kStr = formatKeyWithArray (key, arrayKey)
      val ind = #indent opts
    in
      case valOpt of
        NONE => ind ^ kStr
      | SOME v =>
          let
            val d = Option.getOpt (delimOpt, #delimiter opts)
            val sep =
              if #spaceAroundDelimiter opts then " " ^ String.str d ^ " "
              else String.str d
            val vStr = formatValue (opts, v)
          in
            if String.size vStr = 0 andalso #spaceAroundDelimiter opts then
              ind ^ kStr ^ " " ^ String.str d
            else
              ind ^ kStr ^ sep ^ vStr
          end
    end
end
