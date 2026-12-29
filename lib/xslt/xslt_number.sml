(* XSLT 3.0 <xsl:number> counting (single, multiple, any) and format-string
   token rendering (docs/plans/lib/xml-part2.md, M10). *)

structure XsltNumber =
struct
  open XsltAst

  fun isAlnumCp (cp : int) : bool =
    (cp >= 0x30 andalso cp <= 0x39) orelse
    (cp >= 0x41 andalso cp <= 0x5A) orelse
    (cp >= 0x61 andalso cp <= 0x7A) orelse
    (cp >= 0xC0)

  datatype fmt_part =
      FmtSep of string
    | FmtTok of string

  fun parseFormatString (fmt : string) : string * (string * string) list * string =
    let
      val n = size fmt
      fun scan (i, parts) =
        if i >= n then List.rev parts
        else
          case Utf8.decode (fmt, i) of
            NONE => List.rev parts
          | SOME (cp, len) =>
              let
                val wantAlnum = isAlnumCp cp
                fun run j =
                  if j >= n then j
                  else
                    case Utf8.decode (fmt, j) of
                      SOME (cp2, len2) =>
                        if isAlnumCp cp2 = wantAlnum then run (j + len2) else j
                    | NONE => j
                val stop = run (i + len)
                val seg = String.substring (fmt, i, stop - i)
                val p = if wantAlnum then FmtTok seg else FmtSep seg
              in
                scan (stop, p :: parts)
              end
      val parts = scan (0, [])
      val (prefix, rest1) =
        case parts of
          FmtSep s :: r => (s, r)
        | _ => ("", parts)
      fun collectPairs ([], acc) = (List.rev acc, "")
        | collectPairs ([FmtSep s], acc) = (List.rev acc, s)
        | collectPairs (FmtTok t :: FmtSep s :: (rest as FmtTok _ :: _), acc) =
            collectPairs (rest, (t, s) :: acc)
        | collectPairs ([FmtTok t, FmtSep s], acc) =
            (List.rev ((t, ".") :: acc), s)
        | collectPairs ([FmtTok t], acc) =
            (List.rev ((t, ".") :: acc), "")
        | collectPairs (FmtTok t :: rest, acc) =
            collectPairs (rest, (t, ".") :: acc)
        | collectPairs (FmtSep _ :: rest, acc) =
            collectPairs (rest, acc)
      val (pairs, suffix) = collectPairs (rest1, [])
    in
      (prefix, if null pairs then [("1", ".")] else pairs, suffix)
    end

  fun toRoman (n : IntInf.int, upper : bool) : string =
    if n <= 0 orelse n > 3999 then IntInf.toString n
    else
      let
        val table = [
          (1000, "M"), (900, "CM"), (500, "D"), (400, "CD"),
          (100, "C"), (90, "XC"), (50, "L"), (40, "XL"),
          (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")
        ]
        fun go (rem, [], acc) = String.concat (List.rev acc)
          | go (rem, (v, s) :: ts, acc) =
              let val iv = IntInf.fromInt v
              in
                if rem >= iv then go (rem - iv, (v, s) :: ts, s :: acc)
                else go (rem, ts, acc)
              end
        val res = go (n, table, [])
      in
        if upper then res else Ascii.toLower res
      end

  fun toAlpha (n : IntInf.int, upper : bool) : string =
    if n <= 0 then IntInf.toString n
    else
      let
        val base = if upper then ord #"A" else ord #"a"
        val twentySix = IntInf.fromInt 26
        fun go (rem, acc) =
          if rem <= 0 then String.implode acc
          else
            let
              val r1 = rem - 1
              val d = IntInf.toInt (IntInf.mod (r1, twentySix))
              val q = IntInf.div (r1, twentySix)
            in
              go (q, chr (base + d) :: acc)
            end
      in
        go (n, [])
      end

  fun toWordsEn (n : IntInf.int) : string =
    let
      val ones = Vector.fromList [
        "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine",
        "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen",
        "seventeen", "eighteen", "nineteen"
      ]
      val tens = Vector.fromList [
        "", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"
      ]
      fun under1000 k =
        if k < 20 then Vector.sub (ones, k)
        else if k < 100 then
          let val t = k div 10 val r = k mod 10
          in Vector.sub (tens, t) ^ (if r = 0 then "" else "-" ^ Vector.sub (ones, r)) end
        else
          let val h = k div 100 val r = k mod 100
          in Vector.sub (ones, h) ^ " hundred" ^ (if r = 0 then "" else " " ^ under1000 r) end
    in
      if n < 0 then "minus " ^ toWordsEn (~n)
      else if n < 1000 then under1000 (IntInf.toInt n)
      else if n < 1000000 then
        let val th = IntInf.toInt (IntInf.div (n, 1000))
            val r = IntInf.toInt (IntInf.mod (n, 1000))
        in under1000 th ^ " thousand" ^ (if r = 0 then "" else " " ^ under1000 r) end
      else IntInf.toString n
    end

  fun applyGrouping (digits : string, sepOpt : string option, sizeOpt : int option) : string =
    case (sepOpt, sizeOpt) of
      (SOME sep, SOME gsize) =>
        if sep = "" orelse gsize <= 0 then digits
        else
          let
            val n = size digits
            fun loop (i, count, acc) =
              if i < 0 then String.concat acc
              else
                let
                  val ch = str (String.sub (digits, i))
                  val acc1 =
                    if count > 0 andalso count mod gsize = 0 then ch :: sep :: acc
                    else ch :: acc
                in
                  loop (i - 1, count + 1, acc1)
                end
          in
            loop (n - 1, 0, [])
          end
    | _ => digits

  fun formatDecimal (n : IntInf.int, minWidth : int, sepOpt : string option, sizeOpt : int option) : string =
    let
      val isNeg = n < 0
      val raw = IntInf.toString (if isNeg then ~n else n)
      val padLen = Int.max (0, minWidth - size raw)
      val padded = CharVector.tabulate (padLen, fn _ => #"0") ^ raw
      val grouped = applyGrouping (padded, sepOpt, sizeOpt)
    in
      if isNeg then "-" ^ grouped else grouped
    end

  fun allDigits s =
    size s > 0 andalso CharVector.all Ascii.isDigit s

  fun formatOne (n : IntInf.int, tok : string, sepOpt : string option, sizeOpt : int option) : string =
    if tok = "a" then toAlpha (n, false)
    else if tok = "A" then toAlpha (n, true)
    else if tok = "i" then toRoman (n, false)
    else if tok = "I" then toRoman (n, true)
    else if tok = "w" then toWordsEn n
    else if tok = "W" then Ascii.toUpper (toWordsEn n)
    else if tok = "Ww" then
      let val w = toWordsEn n
      in
        if size w = 0 then w
        else str (Ascii.toUpperChar (String.sub (w, 0))) ^ String.extract (w, 1, NONE)
      end
    else if allDigits tok then
      formatDecimal (n, size tok, sepOpt, sizeOpt)
    else
      formatDecimal (n, 1, sepOpt, sizeOpt)

  fun formatNumbers (nums : IntInf.int list,
                     fmtOpt : string option,
                     sepOpt : string option,
                     sizeOpt : int option) : string =
    case nums of
      [] => ""
    | _ =>
        let
          val fmt = Option.getOpt (fmtOpt, "1")
          val (prefix, pairs, suffix) = parseFormatString fmt
          val pairVec = Vector.fromList pairs
          val pairLen = Vector.length pairVec
          fun getTokSep idx =
            if idx < pairLen then Vector.sub (pairVec, idx)
            else Vector.sub (pairVec, pairLen - 1)
          fun render ([], _, acc) = String.concat (List.rev acc)
            | render ([x], idx, acc) =
                let val (tok, _) = getTokSep idx
                in render ([], idx + 1, formatOne (x, tok, sepOpt, sizeOpt) :: acc) end
            | render (x :: xs, idx, acc) =
                let val (tok, sep) = getTokSep idx
                in render (xs, idx + 1, sep :: formatOne (x, tok, sepOpt, sizeOpt) :: acc) end
        in
          prefix ^ render (nums, 0, []) ^ suffix
        end

  fun defaultCountMatches (target : Xdm.node, candidate : Xdm.node) : bool =
    if Xdm.nodeKind target <> Xdm.nodeKind candidate then false
    else
      case (Xdm.nodeName target, Xdm.nodeName candidate) of
        (SOME q1, SOME q2) => XmlName.equalExpanded (q1, q2)
      | (NONE, NONE) => true
      | _ => false

  fun computeNumbers (schemas : Xsd.schema list,
                      dc : XPath.dynamic_context,
                      target : Xdm.node,
                      level : string,
                      countPat : pattern option,
                      fromPat : pattern option) : IntInf.int list =
    let
      fun matchesCount n =
        case countPat of
          SOME p => XsltPattern.matchesWithSchemas (schemas, dc, p, Xdm.Node n)
        | NONE => defaultCountMatches (target, n)

      fun matchesFrom n =
        case fromPat of
          SOME p => XsltPattern.matchesWithSchemas (schemas, dc, p, Xdm.Node n)
        | NONE => false

      fun siblingPos n =
        let
          val prevs = Xdm.precedingSiblings n
          val cnt = List.length (List.filter matchesCount prevs)
        in
          IntInf.fromInt (cnt + 1)
        end

      val ancOrSelfRev = target :: List.rev (Xdm.ancestors target)
    in
      case level of
        "single" =>
          let
            (* XSLT 3.0 section 12.2: counted node must be a strict descendant of nearest matching 'from' *)
            fun findTarget [] = NONE
              | findTarget (n :: rest) =
                  if matchesFrom n then NONE
                  else if matchesCount n then SOME n
                  else findTarget rest
          in
            case findTarget ancOrSelfRev of
              SOME a => [siblingPos a]
            | NONE => []
          end

      | "multiple" =>
          let
            (* XSLT 3.0 section 12.2: collect matching ancestors strictly below nearest matching 'from' *)
            fun collect ([], acc) = acc
              | collect (n :: rest, acc) =
                  if matchesFrom n then acc
                  else
                    let val acc1 = if matchesCount n then n :: acc else acc
                    in collect (rest, acc1) end
            val matchedAncs = collect (ancOrSelfRev, [])
          in
            List.map siblingPos matchedAncs
          end

      | "any" =>
          let
            val r = Xdm.root target
            val targetIsAttr = Xdm.nodeKind target = Xdm.AttributeNode
            (* Walk document order up to target, resetting on 'from' (strictly after 'from') *)
            fun walkNode (n : Xdm.node, cnt : int) : int * bool =
              if Xdm.sameNode (n, target) then
                if matchesFrom n then (0, true)
                else (if matchesCount n then cnt + 1 else cnt, true)
              else
                let
                  val cnt1 =
                    if matchesFrom n then 0
                    else if matchesCount n then cnt + 1
                    else cnt
                in
                  case Xdm.nodeKind n of
                    Xdm.ElementNode =>
                      let
                        val (cnt2, done2) =
                          if targetIsAttr then walkList (Xdm.attributes n, cnt1)
                          else (cnt1, false)
                      in
                        if done2 then (cnt2, true)
                        else walkList (Xdm.children n, cnt2)
                      end
                  | Xdm.DocumentNode => walkList (Xdm.children n, cnt1)
                  | _ => (cnt1, false)
                end
            and walkList ([], cnt) = (cnt, false)
              | walkList (x :: xs, cnt) =
                  let val (cnt1, done1) = walkNode (x, cnt)
                  in if done1 then (cnt1, true) else walkList (xs, cnt1) end
            val (total, _) = walkNode (r, 0)
          in
            if total = 0 then [] else [IntInf.fromInt total]
          end

      | other =>
          fail ("XTSE0020", "Invalid xsl:number level='" ^ other ^ "'", NONE)
    end
end
