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

  fun parseParams (s : string, start : int) : (string * string) list option =
    let
      val n = String.size s
      fun scanSemi i =
        let val j = skipOws (s, i) in
          if j >= n then SOME []
          else if String.sub (s, j) = #";" then scanParam (skipOws (s, j + 1))
          else NONE
        end
      and scanParam i =
        if i >= n then SOME []
        else if String.sub (s, i) = #";" then scanParam (skipOws (s, i + 1))
        else
          let
            fun scanName k =
              if k < n andalso isTchar (String.sub (s, k)) then scanName (k + 1) else k
            val eq0 = scanName i
            val name = lowerAscii (String.substring (s, i, eq0 - i))
            val eq1 = skipOws (s, eq0)
          in
            if name = "" orelse eq1 >= n orelse String.sub (s, eq1) <> #"=" then NONE
            else
              let val vStart = skipOws (s, eq1 + 1) in
                if vStart >= n then NONE
                else if String.sub (s, vStart) = #"\"" then
                  (case parseQuoted (s, vStart) of
                     NONE => NONE
                   | SOME (v, after) =>
                       (case scanSemi after of
                          NONE => NONE
                        | SOME rest => SOME ((name, v) :: rest)))
                else
                  let
                    fun scanVal k =
                      if k < n andalso isTchar (String.sub (s, k)) then scanVal (k + 1) else k
                    val vEnd = scanVal vStart
                  in
                    if vEnd = vStart then NONE
                    else
                      case scanSemi vEnd of
                        NONE => NONE
                      | SOME rest => SOME ((name, String.substring (s, vStart, vEnd - vStart)) :: rest)
                  end
              end
          end
    in
      scanSemi start
    end

  fun parse (s : string) : t option =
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
            val sub = lowerAscii (trimOws (String.substring (trimmed, sl + 1, semi - sl - 1)))
          in
            if not (isToken typ) orelse not (isToken sub) then NONE
            else
              case parseParams (trimmed, semi) of
                NONE => NONE
              | SOME ps => SOME {type_ = typ, subtype = sub, params = ps}
          end
    end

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

  fun specificity (mt : t) : int =
    let
      val typeScore =
        if #type_ mt = "*" andalso #subtype mt = "*" then 0
        else if #subtype mt = "*" then 1
        else 2
    in
      typeScore * 1000 + List.length (#params mt)
    end

  fun insertSorted (x : accept_range, [] : accept_range list) = [x]
    | insertSorted (x, y :: ys) =
        if #q x > #q y then x :: y :: ys
        else if Real.== (#q x, #q y) andalso specificity (#mediaType x) > specificity (#mediaType y) then x :: y :: ys
        else y :: insertSorted (x, ys)

  fun parseAccept (header : string) : accept_range list =
    let
      val parts = splitCommaOutsideQuotes header
      fun extractRange raw =
        case parse raw of
          NONE => NONE
        | SOME mt =>
            let
              fun takeBeforeQ ([], acc) = (List.rev acc, SOME 1.0)
                | takeBeforeQ ((k, v) :: rest, acc) =
                    if k = "q" then
                      (case parseQ v of
                         SOME q => (List.rev acc, SOME q)
                       | NONE => ([], NONE))
                    else takeBeforeQ (rest, (k, v) :: acc)
            in
              if #type_ mt = "*" andalso #subtype mt <> "*" then NONE
              else
                case takeBeforeQ (#params mt, []) of
                  (_, NONE) => NONE
                | (ps, SOME q) =>
                    SOME {mediaType = {type_ = #type_ mt, subtype = #subtype mt, params = ps}, q = q}
            end
    in
      List.foldl (fn (part, acc) =>
        if trimOws part = "" then acc
        else
          case extractRange part of
            SOME r => insertSorted (r, acc)
          | NONE => acc) [] parts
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
        fun bestRangeFor (cand : t) : (real * int) option =
          List.foldl (fn (r : accept_range, best) =>
            if not (matches (#mediaType r, cand)) then best
            else
              let val sp = specificity (#mediaType r) in
                case best of
                  NONE => SOME (#q r, sp)
                | SOME (_, bsp) => if sp > bsp then SOME (#q r, sp) else best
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
                        if q > bq orelse (Real.== (q, bq) andalso sp > bsp) then
                          pick (rest, SOME (cand, q, sp))
                        else pick (rest, bestOpt)
      in
        pick (offered, NONE)
      end
end
