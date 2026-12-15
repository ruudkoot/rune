(* Locale-independent US-ASCII character classification, case folding, and trimming
   (docs/plans/lib/lib-refactor1.md, D4 / C.1). *)

(* Implements: ASCII *)
structure Ascii :> ASCII =
struct
  fun isSpace c =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\012" orelse c = #"\r"

  fun isDigit c =
    c >= #"0" andalso c <= #"9"

  fun isHexDigit c =
    (c >= #"0" andalso c <= #"9")
    orelse (c >= #"a" andalso c <= #"f")
    orelse (c >= #"A" andalso c <= #"F")

  fun hexVal c =
    if c >= #"0" andalso c <= #"9" then SOME (Char.ord c - Char.ord #"0")
    else if c >= #"a" andalso c <= #"f" then SOME (Char.ord c - Char.ord #"a" + 10)
    else if c >= #"A" andalso c <= #"F" then SOME (Char.ord c - Char.ord #"A" + 10)
    else NONE

  fun isAlpha c =
    (c >= #"A" andalso c <= #"Z") orelse (c >= #"a" andalso c <= #"z")

  fun isAlphaNum c =
    isAlpha c orelse isDigit c

  fun toLowerChar c =
    if c >= #"A" andalso c <= #"Z" then Char.chr (Char.ord c + 32) else c

  fun toUpperChar c =
    if c >= #"a" andalso c <= #"z" then Char.chr (Char.ord c - 32) else c

  fun hasUpper s =
    let
      val n = String.size s
      fun loop i =
        if i >= n then false
        else
          let val c = String.sub (s, i)
          in (c >= #"A" andalso c <= #"Z") orelse loop (i + 1) end
    in
      loop 0
    end

  fun hasLower s =
    let
      val n = String.size s
      fun loop i =
        if i >= n then false
        else
          let val c = String.sub (s, i)
          in (c >= #"a" andalso c <= #"z") orelse loop (i + 1) end
    in
      loop 0
    end

  fun toLower s =
    if hasUpper s then CharVector.map toLowerChar s else s

  fun toUpper s =
    if hasLower s then CharVector.map toUpperChar s else s

  fun eqIgnoreCase (a, b) =
    let
      val n = String.size a
    in
      if n <> String.size b then false
      else
        let
          fun loop i =
            if i >= n then true
            else toLowerChar (String.sub (a, i)) = toLowerChar (String.sub (b, i))
                 andalso loop (i + 1)
        in
          loop 0
        end
    end

  fun trimLeftWith p s =
    let
      val n = String.size s
      fun lo i = if i < n andalso p (String.sub (s, i)) then lo (i + 1) else i
      val a = lo 0
    in
      if a = 0 then s
      else if a = n then ""
      else String.substring (s, a, n - a)
    end

  fun trimRightWith p s =
    let
      val n = String.size s
      fun hi i = if i > 0 andalso p (String.sub (s, i - 1)) then hi (i - 1) else i
      val b = hi n
    in
      if b = n then s
      else if b = 0 then ""
      else String.substring (s, 0, b)
    end

  fun trimWith p s =
    let
      val n = String.size s
      fun lo i = if i < n andalso p (String.sub (s, i)) then lo (i + 1) else i
      val a = lo 0
    in
      if a = n then ""
      else
        let
          fun hi i = if i > a andalso p (String.sub (s, i - 1)) then hi (i - 1) else i
          val b = hi n
        in
          if a = 0 andalso b = n then s
          else String.substring (s, a, b - a)
        end
    end

  fun trim s = trimWith isSpace s
  fun trimLeft s = trimLeftWith isSpace s
  fun trimRight s = trimRightWith isSpace s

  fun startsWith {prefix, text} = String.isPrefix prefix text
  fun endsWith {suffix, text} = String.isSuffix suffix text
end
