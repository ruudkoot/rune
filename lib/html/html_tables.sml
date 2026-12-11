(* HTML helper tables for void, rawtext, rcdata elements, boolean attributes,
   and Windows-1252 numeric character reference substitutions. *)

structure HtmlTables =
struct
  fun lowerStr s =
    String.map (fn c => if c >= #"A" andalso c <= #"Z" then chr (ord c + 32) else c) s

  fun isVoidElement name =
    case lowerStr name of
        "area" => true
      | "base" => true
      | "br" => true
      | "col" => true
      | "embed" => true
      | "hr" => true
      | "img" => true
      | "input" => true
      | "link" => true
      | "meta" => true
      | "param" => true
      | "source" => true
      | "track" => true
      | "wbr" => true
      | _ => false

  fun isRawTextElement name =
    case lowerStr name of
        "style" => true
      | "xmp" => true
      | "iframe" => true
      | "noembed" => true
      | "noframes" => true
      | _ => false

  fun isRcdataElement name =
    case lowerStr name of
        "title" => true
      | "textarea" => true
      | _ => false

  fun isScriptElement name =
    lowerStr name = "script"

  fun isPlaintextElement name =
    lowerStr name = "plaintext"

  fun isBooleanAttr name =
    case lowerStr name of
        "allowfullscreen" => true
      | "async" => true
      | "autofocus" => true
      | "autoplay" => true
      | "checked" => true
      | "controls" => true
      | "default" => true
      | "defer" => true
      | "disabled" => true
      | "formnovalidate" => true
      | "hidden" => true
      | "inert" => true
      | "ismap" => true
      | "itemscope" => true
      | "loop" => true
      | "multiple" => true
      | "muted" => true
      | "nomodule" => true
      | "novalidate" => true
      | "open" => true
      | "playsinline" => true
      | "readonly" => true
      | "required" => true
      | "reversed" => true
      | "selected" => true
      | _ => false

  fun lookupWindows1252 cp =
    case cp of
        0x80 => SOME 0x20AC
      | 0x82 => SOME 0x201A
      | 0x83 => SOME 0x0192
      | 0x84 => SOME 0x201E
      | 0x85 => SOME 0x2026
      | 0x86 => SOME 0x2020
      | 0x87 => SOME 0x2021
      | 0x88 => SOME 0x02C6
      | 0x89 => SOME 0x2030
      | 0x8A => SOME 0x0160
      | 0x8B => SOME 0x2039
      | 0x8C => SOME 0x0152
      | 0x8E => SOME 0x017D
      | 0x91 => SOME 0x2018
      | 0x92 => SOME 0x2019
      | 0x93 => SOME 0x201C
      | 0x94 => SOME 0x201D
      | 0x95 => SOME 0x2022
      | 0x96 => SOME 0x2013
      | 0x97 => SOME 0x2014
      | 0x98 => SOME 0x02DC
      | 0x99 => SOME 0x2122
      | 0x9A => SOME 0x0161
      | 0x9B => SOME 0x203A
      | 0x9C => SOME 0x0153
      | 0x9E => SOME 0x017E
      | 0x9F => SOME 0x0178
      | _ => NONE
end
