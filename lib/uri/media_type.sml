(* RFC 9110 section 8.3.1 Media Type parser, formatter, and `Accept` content
   negotiation (6-host Tier A portable).

   Implements: MEDIA_TYPE *)
structure MediaType :> MEDIA_TYPE =
struct
  type t = {
    type_ : string,
    subtype : string,
    params : (string * string) list
  }

  type accept_range = {
    mediaType : t,
    q : real
  }

  fun lowerAscii s =
    String.map (fn c => if c >= #"A" andalso c <= #"Z" then Char.chr (Char.ord c + 32) else c) s

  fun isOws c = c = #" " orelse c = #"\t"

  (* RFC 9110 section 5.6.2 token tchar *)
  fun isTchar c =
    Ascii.isAlphaNum c
    orelse c = #"!" orelse c = #"#" orelse c = #"$" orelse c = #"%"
    orelse c = #"&" orelse c = #"'" orelse c = #"*" orelse c = #"+"
    orelse c = #"-" orelse c = #"." orelse c = #"^" orelse c = #"_"
    orelse c = #"`" orelse c = #"|" orelse c = #"~"

  fun isToken s =
    String.size s > 0 andalso CharVector.all isTchar s

  fun trimOws s =
    let
      val n = String.size s
      fun left i = if i < n andalso isOws (String.sub (s, i)) then left (i + 1) else i
      fun right i = if i > 0 andalso isOws (String.sub (s, i - 1)) then right (i - 1) else i
      val l = left 0
      val r = right n
    in
      if r <= l then "" else String.substring (s, l, r - l)
    end

  fun trimTrailingOws s =
    let
      val n = String.size s
      fun right i = if i > 0 andalso isOws (String.sub (s, i - 1)) then right (i - 1) else i
      val r = right n
    in
      if r = n then s else String.substring (s, 0, r)
    end

  fun parseQuoted (s : string, start : int) : (string * int) option =
    let
      val n = String.size s
      fun loop (i, acc) =
        if i >= n then NONE
        else
          let val c = String.sub (s, i) in
            if c = #"\"" then SOME (String.concat (List.rev acc), i + 1)
            else if c = #"\\" then
              if i + 1 >= n then NONE
              else
                let val nxt = String.sub (s, i + 1)
                    val oNxt = Char.ord nxt
                in
                  if oNxt = 9 orelse (oNxt >= 32 andalso oNxt <> 127) then
                    loop (i + 2, String.str nxt :: acc)
                  else NONE
                end
            else
              let val oc = Char.ord c in
                if oc = 9 orelse (oc >= 32 andalso oc <> 127) then
                  loop (i + 1, String.str c :: acc)
                else NONE
              end
          end
    in
      if start < n andalso String.sub (s, start) = #"\"" then loop (start + 1, [])
      else NONE
    end

  fun skipOws (s : string, i : int) : int =
    let val n = String.size s in
      if i < n andalso isOws (String.sub (s, i)) then skipOws (s, i + 1) else i
    end

  (* Tail-recursive RFC 9110 section 5.6.6 parameter parser (forbids OWS around
     '='). When `allowAcceptExt` is true, also accepts RFC 9110 section 12.5.1
     valueless accept-ext tokens after `q`. *)
  fun parseParamsRaw (allowAcceptExt : bool, s : string, start : int)
      : (string * string * bool) list option =
    let
      val n = String.size s
      fun scanToken k =
        if k < n andalso isTchar (String.sub (s, k)) then scanToken (k + 1) else k
      fun scanSemi (i, seenQ, acc) =
        let val j = skipOws (s, i) in
          if j >= n then SOME (List.rev acc)
          else if String.sub (s, j) = #";" then scanParam (skipOws (s, j + 1), seenQ, acc)
          else NONE
        end
      and scanParam (i, seenQ, acc) =
        if i >= n then SOME (List.rev acc)
        else if String.sub (s, i) = #";" then scanParam (skipOws (s, i + 1), seenQ, acc)
        else
          let
            val eq0 = scanToken i
            val name = lowerAscii (String.substring (s, i, eq0 - i))
          in
            if name = "" then NONE
            else if eq0 < n andalso String.sub (s, eq0) = #"=" then
              let val vStart = eq0 + 1 in
                if vStart >= n then NONE
                else if String.sub (s, vStart) = #"\"" then
                  (case parseQuoted (s, vStart) of
                     NONE => NONE
                   | SOME (v, after) =>
                       scanSemi (after, seenQ orelse name = "q", (name, v, true) :: acc))
                else
                  let val vEnd = scanToken vStart in
                    if vEnd = vStart then NONE
                    else
                      let val v = String.substring (s, vStart, vEnd - vStart) in
                        scanSemi (vEnd, seenQ orelse name = "q", (name, v, false) :: acc)
                      end
                  end
              end
            else if allowAcceptExt andalso seenQ then
              scanSemi (eq0, true, acc)
            else
              NONE
          end
    in
      scanSemi (start, false, [])
    end

  fun parseInternal (allowAcceptExt : bool, s : string)
      : (string * string * (string * string * bool) list) option =
    let
      val trimmed = trimOws s
      val n = String.size trimmed
      fun findSlash i =
        if i >= n then NONE
        else if String.sub (trimmed, i) = #"/" then SOME i
        else findSlash (i + 1)
      fun findSemi i =
        if i >= n then n
        else if String.sub (trimmed, i) = #";" then i
        else findSemi (i + 1)
    in
      case findSlash 0 of
        NONE => NONE
      | SOME sl =>
          let
            val semi = findSemi (sl + 1)
            val typ = lowerAscii (String.substring (trimmed, 0, sl))
            val sub = lowerAscii (trimTrailingOws (String.substring (trimmed, sl + 1, semi - sl - 1)))
          in
            if not (isToken typ) orelse not (isToken sub) then NONE
            else
              case parseParamsRaw (allowAcceptExt, trimmed, semi) of
                NONE => NONE
              | SOME ps => SOME (typ, sub, ps)
          end
    end

  fun parse (s : string) : t option =
    case parseInternal (false, s) of
      NONE => NONE
    | SOME (typ, sub, ps) =>
        SOME {type_ = typ, subtype = sub, params = List.map (fn (k, v, _) => (k, v)) ps}

  fun quoteParamValue v =
    if isToken v then v
    else
      "\""
      ^ String.translate (fn #"\\" => "\\\\" | #"\"" => "\\\"" | c => String.str c) v
      ^ "\""

  fun essence (mt : t) : string =
    #type_ mt ^ "/" ^ #subtype mt

  fun toString (mt : t) : string =
    let
      val base = essence mt
      val ps =
        String.concat (List.map (fn (k, v) => "; " ^ lowerAscii k ^ "=" ^ quoteParamValue v) (#params mt))
    in
      base ^ ps
    end

  fun param (mt : t, name : string) : string option =
    let val want = lowerAscii name in
      case List.find (fn (k, _) => lowerAscii k = want) (#params mt) of
        SOME (_, v) => SOME v
      | NONE => NONE
    end

  (* Parse RFC 9110 qvalue: 0(\.[0-9]{0,3})? | 1(\.0{0,3})? *)
  fun parseQ (s : string) : real option =
    let val n = String.size s in
      if n = 0 then NONE
      else if s = "0" orelse s = "0." then SOME 0.0
      else if s = "1" orelse s = "1." orelse s = "1.0" orelse s = "1.00" orelse s = "1.000" then SOME 1.0
      else if n >= 3 andalso n <= 5 andalso String.sub (s, 0) = #"0" andalso String.sub (s, 1) = #"." then
        let
          val digits = String.extract (s, 2, NONE)
        in
          if CharVector.all Ascii.isDigit digits then Real.fromString s else NONE
        end
      else NONE
    end

  fun splitCommaOutsideQuotes (s : string) : string list =
    let
      val n = String.size s
      fun loop (i, start, inQ, esc, acc) =
        if i >= n then List.rev (String.substring (s, start, n - start) :: acc)
        else
          let val c = String.sub (s, i) in
            if esc then loop (i + 1, start, inQ, false, acc)
            else if inQ then
              if c = #"\\" then loop (i + 1, start, true, true, acc)
              else if c = #"\"" then loop (i + 1, start, false, false, acc)
              else loop (i + 1, start, true, false, acc)
            else if c = #"\"" then loop (i + 1, start, true, false, acc)
            else if c = #"," then loop (i + 1, i + 1, false, false, String.substring (s, start, i - start) :: acc)
            else loop (i + 1, start, false, false, acc)
          end
    in
      loop (0, 0, false, false, [])
    end

  fun specificity (mt : t) : int * int =
    let
      val typeScore =
        if #type_ mt = "*" andalso #subtype mt = "*" then 0
        else if #subtype mt = "*" then 1
        else 2
    in
      (typeScore, List.length (#params mt))
    end

  fun specGt ((a1, a2) : int * int, (b1, b2) : int * int) : bool =
    a1 > b1 orelse (a1 = b1 andalso a2 > b2)

  fun rangeBetter (x : accept_range, y : accept_range) : bool =
    #q x > #q y
    orelse (Real.== (#q x, #q y) andalso specGt (specificity (#mediaType x), specificity (#mediaType y)))

  fun mergeRanges (xs, ys, acc) =
    case (xs, ys) of
      ([], rest) => List.revAppend (acc, rest)
    | (rest, []) => List.revAppend (acc, rest)
    | (x :: xr, y :: yr) =>
        if rangeBetter (y, x) then mergeRanges (xs, yr, y :: acc)
        else mergeRanges (xr, ys, x :: acc)

  fun mergeSortRanges (rs : accept_range list) : accept_range list =
    let
      fun pairUp ([], acc) = List.rev acc
        | pairUp ([a], acc) = List.rev (a :: acc)
        | pairUp (a :: b :: rest, acc) = pairUp (rest, mergeRanges (a, b, []) :: acc)
      fun pass [] = []
        | pass [sorted] = sorted
        | pass runs = pass (pairUp (runs, []))
    in
      pass (List.map (fn r => [r]) rs)
    end

  fun parseAccept (header : string) : accept_range list =
    let
      val parts = splitCommaOutsideQuotes header
      fun extractRange raw =
        case parseInternal (true, raw) of
          NONE => NONE
        | SOME (typ, sub, ps) =>
            let
              fun takeBeforeQ ([], acc) = (List.rev acc, SOME 1.0)
                | takeBeforeQ ((k, v, isQuoted) :: rest, acc) =
                    if k = "q" then
                      if isQuoted then ([], NONE)
                      else
                        (case parseQ v of
                           SOME q => (List.rev acc, SOME q)
                         | NONE => ([], NONE))
                    else takeBeforeQ (rest, (k, v) :: acc)
            in
              if typ = "*" andalso sub <> "*" then NONE
              else
                case takeBeforeQ (ps, []) of
                  (_, NONE) => NONE
                | (mParams, SOME q) =>
                    SOME {mediaType = {type_ = typ, subtype = sub, params = mParams}, q = q}
            end
      val unsorted =
        List.mapPartial (fn part => if trimOws part = "" then NONE else extractRange part) parts
    in
      mergeSortRanges unsorted
    end

  fun matches (range : t, cand : t) : bool =
    let
      val typeOk = #type_ range = "*" orelse #type_ range = #type_ cand
      val subOk = #subtype range = "*" orelse #subtype range = #subtype cand
      val paramsOk =
        List.all (fn (k, v) =>
          case param (cand, k) of
            SOME cv => lowerAscii cv = lowerAscii v
          | NONE => false) (#params range)
    in
      typeOk andalso subOk andalso paramsOk
    end

  fun negotiate {accept : string, offered : t list} : t option =
    if trimOws accept = "" then
      (case offered of x :: _ => SOME x | [] => NONE)
    else
      let
        val ranges = parseAccept accept
        fun bestRangeFor (cand : t) : (real * (int * int)) option =
          List.foldl (fn (r : accept_range, best) =>
            if not (matches (#mediaType r, cand)) then best
            else
              let val sp = specificity (#mediaType r) in
                case best of
                  NONE => SOME (#q r, sp)
                | SOME (_, bsp) => if specGt (sp, bsp) then SOME (#q r, sp) else best
              end) NONE ranges
        fun pick ([], bestOpt) = Option.map #1 bestOpt
          | pick (cand :: rest, bestOpt) =
              case bestRangeFor cand of
                NONE => pick (rest, bestOpt)
              | SOME (q, sp) =>
                  if q <= 0.0 then pick (rest, bestOpt)
                  else
                    case bestOpt of
                      NONE => pick (rest, SOME (cand, q, sp))
                    | SOME (_, bq, bsp) =>
                        if q > bq orelse (Real.== (q, bq) andalso specGt (sp, bsp)) then
                          pick (rest, SOME (cand, q, sp))
                        else pick (rest, bestOpt)
      in
        pick (offered, NONE)
      end
end
