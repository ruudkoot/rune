(* IETF BCP 47 (RFC 5646) language tag validation/canonicalization and
   RFC 4647 Basic & Extended language-range filtering.

   Implements: BCP47 *)
structure Bcp47 :> BCP47 =
struct
  type tag = {
    raw : string,
    language : string,
    extlangs : string list,
    script : string option,
    region : string option,
    variants : string list,
    extensions : (char * string list) list,
    privateUse : string list,
    grandfathered : bool
  }

  fun toLower s = Ascii.toLower s
  fun toUpper s = Ascii.toUpper s

  fun titleCase s =
    if String.size s = 0 then ""
    else String.str (Ascii.toUpperChar (String.sub (s, 0))) ^ Ascii.toLower (String.extract (s, 1, NONE))

  fun allAlpha s = String.size s > 0 andalso CharVector.all Ascii.isAlpha s
  fun allDigit s = String.size s > 0 andalso CharVector.all Ascii.isDigit s
  fun allAlnum s = String.size s > 0 andalso CharVector.all Ascii.isAlphaNum s

  (* RFC 5646 section 2.1 irregular + regular grandfathered tags:
     (lowercased, RFC 5646 section 2.1.1 recommended canonical casing) *)
  val grandfatheredTags : (string * string) list = [
    ("en-gb-oed", "en-GB-oed"),
    ("i-ami", "i-ami"), ("i-bnn", "i-bnn"), ("i-default", "i-default"),
    ("i-enochian", "i-enochian"), ("i-hak", "i-hak"), ("i-klingon", "i-klingon"),
    ("i-lux", "i-lux"), ("i-mingo", "i-mingo"), ("i-navajo", "i-navajo"),
    ("i-pwn", "i-pwn"), ("i-tao", "i-tao"), ("i-tay", "i-tay"), ("i-tsu", "i-tsu"),
    ("sgn-be-fr", "sgn-BE-FR"), ("sgn-be-nl", "sgn-BE-NL"), ("sgn-ch-de", "sgn-CH-DE"),
    ("art-lojban", "art-lojban"), ("cel-gaulish", "cel-gaulish"),
    ("no-bok", "no-bok"), ("no-nyn", "no-nyn"),
    ("zh-guoyu", "zh-guoyu"), ("zh-hakka", "zh-hakka"),
    ("zh-min", "zh-min"), ("zh-min-nan", "zh-min-nan"), ("zh-xiang", "zh-xiang")
  ]

  fun findGrandfathered low =
    case List.find (fn (g, _) => g = low) grandfatheredTags of
      SOME (_, canon) => SOME canon
    | NONE => NONE

  fun isGrandfathered low = Option.isSome (findGrandfathered low)

  fun isXsdLanguage (s : string) : bool =
    let
      val parts = String.fields (fn c => c = #"-") s
      fun okSub (isFirst, p) =
        let val n = String.size p
        in
          n >= 1 andalso n <= 8
          andalso CharVector.all (if isFirst then Ascii.isAlpha else Ascii.isAlphaNum) p
        end
    in
      case parts of
        [] => false
      | first :: rest => okSub (true, first) andalso List.all (fn p => okSub (false, p)) rest
    end

  fun parse (raw : string) : tag option =
    if String.size raw = 0 then NONE
    else
      let
        val low = toLower raw
      in
        if isGrandfathered low then
          SOME {
            raw = raw, language = low, extlangs = [], script = NONE, region = NONE,
            variants = [], extensions = [], privateUse = [], grandfathered = true
          }
        else
          let
            val subs = String.fields (fn c => c = #"-") low
          in
            if List.exists (fn p => String.size p = 0) subs then NONE
            else
              case subs of
                [] => NONE
              | "x" :: rest =>
                  if not (null rest) andalso List.all (fn p => String.size p >= 1 andalso String.size p <= 8 andalso allAlnum p) rest then
                    SOME {
                      raw = raw, language = "", extlangs = [], script = NONE, region = NONE,
                      variants = [], extensions = [], privateUse = rest, grandfathered = false
                    }
                  else NONE
              | lang :: rest0 =>
                  let
                    val ln = String.size lang
                  in
                    if not (allAlpha lang) orelse ln < 2 orelse ln > 8 then NONE
                    else
                      let
                        fun parseExt (ps, k, acc) =
                          if ln > 3 orelse k >= 3 then (List.rev acc, ps)
                          else
                            case ps of
                              p :: r =>
                                if String.size p = 3 andalso allAlpha p then parseExt (r, k + 1, p :: acc)
                                else (List.rev acc, ps)
                            | [] => (List.rev acc, [])
                        val (extlangs, rest1) = parseExt (rest0, 0, [])

                        val (scriptOpt, rest2) =
                          case rest1 of
                            p :: r => if String.size p = 4 andalso allAlpha p then (SOME (titleCase p), r) else (NONE, rest1)
                          | [] => (NONE, [])

                        val (regionOpt, rest3) =
                          case rest2 of
                            p :: r =>
                              if String.size p = 2 andalso allAlpha p then (SOME (toUpper p), r)
                              else if String.size p = 3 andalso allDigit p then (SOME p, r)
                              else (NONE, rest2)
                          | [] => (NONE, [])

                        fun isVariant p =
                          let val n = String.size p
                          in
                            (n >= 5 andalso n <= 8 andalso allAlnum p)
                            orelse (n = 4 andalso Ascii.isDigit (String.sub (p, 0)) andalso allAlnum p)
                          end
                        fun parseVars (ps, acc) =
                          case ps of
                            p :: r =>
                              if isVariant p then
                                if List.exists (fn v => v = p) acc then NONE
                                else parseVars (r, p :: acc)
                              else SOME (List.rev acc, ps)
                          | [] => SOME (List.rev acc, [])
                      in
                        case parseVars (rest3, []) of
                          NONE => NONE
                        | SOME (variants, rest4) =>
                            let
                              fun parseExts (ps, seen, acc) =
                                case ps of
                                  [] => SOME (List.rev acc, [])
                                | p :: r =>
                                    if String.size p = 1 andalso p <> "x" andalso Ascii.isAlphaNum (String.sub (p, 0)) then
                                      let val sg = String.sub (p, 0)
                                      in
                                        if List.exists (fn c => c = sg) seen then NONE
                                        else
                                          let
                                            fun takeParts (qs, pAcc) =
                                              case qs of
                                                q :: qr =>
                                                  if String.size q >= 2 andalso String.size q <= 8 andalso allAlnum q then
                                                    takeParts (qr, q :: pAcc)
                                                  else (List.rev pAcc, qs)
                                              | [] => (List.rev pAcc, [])
                                            val (eparts, rAfter) = takeParts (r, [])
                                          in
                                            if null eparts then NONE
                                            else parseExts (rAfter, sg :: seen, (sg, eparts) :: acc)
                                          end
                                      end
                                    else SOME (List.rev acc, ps)
                            in
                              case parseExts (rest4, [], []) of
                                NONE => NONE
                              | SOME (extensions, rest5) =>
                                  let
                                    val privRes =
                                      case rest5 of
                                        [] => SOME []
                                      | "x" :: pr =>
                                          if not (null pr) andalso List.all (fn p => String.size p >= 1 andalso String.size p <= 8 andalso allAlnum p) pr then
                                            SOME pr
                                          else NONE
                                      | _ => NONE
                                  in
                                    case privRes of
                                      NONE => NONE
                                    | SOME priv =>
                                        SOME {
                                          raw = raw, language = lang, extlangs = extlangs,
                                          script = scriptOpt, region = regionOpt,
                                          variants = variants, extensions = extensions,
                                          privateUse = priv, grandfathered = false
                                        }
                                  end
                            end
                      end
                  end
          end
      end

  fun isValid s = Option.isSome (parse s)

  fun canonicalize s =
    case parse s of
      NONE => NONE
    | SOME t =>
        if #grandfathered t then
          SOME (case findGrandfathered (#language t) of SOME c => c | NONE => #language t)
        else
          let
            val parts =
              (if #language t = "" then [] else [#language t])
              @ #extlangs t
              @ (case #script t of SOME sc => [sc] | NONE => [])
              @ (case #region t of SOME rg => [rg] | NONE => [])
              @ #variants t
              @ List.concat (List.map (fn (c, ps) => String.str c :: ps) (#extensions t))
              @ (if null (#privateUse t) then [] else "x" :: #privateUse t)
          in SOME (String.concatWith "-" parts) end

  (* RFC 4647 section 3.3.1 Basic Filtering *)
  fun matchBasic {tag : string, range : string} : bool =
    let
      val l = toLower tag
      val r = toLower range
    in
      if l = "" orelse r = "" then false
      else if r = "*" then true
      else l = r orelse String.isPrefix (r ^ "-") l
    end

  (* RFC 4647 section 3.3.2 Extended Filtering *)
  fun matchExtended {tag : string, range : string} : bool =
    let
      val l = toLower tag
      val r = toLower range
    in
      if l = "" orelse r = "" then false
      else if r = "*" then true
      else
        let
          val tSubs = String.fields (fn c => c = #"-") l
          val rSubs = String.fields (fn c => c = #"-") r
          fun eqSub (rs, ts) = rs = "*" orelse rs = ts
          fun step ([], _) = true
            | step ("*" :: rs, ts) = step (rs, ts)
            | step (_ :: _, []) = false
            | step (rs as (r1 :: rRest), t1 :: tRest) =
                if r1 = t1 then step (rRest, tRest)
                else if String.size t1 = 1 then false
                else step (rs, tRest)
        in
          case (rSubs, tSubs) of
            (r0 :: rRest, t0 :: tRest) =>
              if eqSub (r0, t0) then step (rRest, tRest) else false
          | _ => false
        end
    end
end
