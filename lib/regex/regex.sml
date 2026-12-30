(* Unicode regular expressions for XML Schema 1.1 Appendix G, XPath/XQuery
   Functions and Operators 3.1 section 7.6, RFC 9485 I-Regexp, and PCRE-lite
   (docs/plans/lib/xml-part2.md M2, docs/plans/lib/nlp.md M2). *)

(* Implements: REGEX *)
structure Regex :> REGEX =
struct
  datatype dialect = datatype RegexAst.dialect

  type flags = RegexAst.flags

  val defaultFlags : flags = {
    dotAll = false,
    multiLine = false,
    caseInsensitive = false,
    ignoreWhitespace = false,
    literal = false
  }

  exception RegexError of {
    code : string,
    offset : int,
    message : string
  }

  type span = {start : int, length : int}

  type match_result = {
    whole : span,
    groups : span option vector
  }

  datatype analyze_part =
      NonMatch of string
    | Match of {text : string, groups : (int * string) list}

  datatype regex = RE of {
    prog : RegexVm.program,
    dialect : dialect,
    flags : flags,
    groupNames : (string * int) list,
    zeroLen : bool
  }

  val defaultMaxSteps = 1000000

  fun wrapLimit (d : dialect, f : unit -> 'a) : 'a =
    f ()
    handle RegexVm.StepLimitExceeded =>
      raise RegexError {
        code = if d = PcreLite then "PCRE-STEPS" else "FORX0002",
        offset = 0,
        message = "regular expression step limit exceeded"
      }

  fun compile {dialect : dialect, flags : flags, maxSteps : int option} (pattern : string) : regex =
    let
      val budget =
        case maxSteps of
          NONE => defaultMaxSteps
        | SOME n =>
            if n <= 0 then
              raise RegexError {
                code = "FORX0001",
                offset = 0,
                message = "maxSteps must be positive"
              }
            else n
      val parsed =
        RegexAst.parse {dialect = dialect, flags = flags} pattern
        handle RegexAst.SyntaxError e => raise RegexError e
      val prog =
        RegexVm.compile {
          dialect = dialect,
          flags = flags,
          expr = #expr parsed,
          numGroups = #numGroups parsed,
          usesBacktrackVm = #usesBacktrackVm parsed,
          maxSteps = budget
        }
        handle RegexAst.SyntaxError e => raise RegexError e
      val zeroLen =
        wrapLimit (dialect, fn () => RegexVm.isMatchEmpty (prog, Int.max (budget, defaultMaxSteps)))
    in
      RE {
        prog = prog,
        dialect = dialect,
        flags = flags,
        groupNames = #groupNames parsed,
        zeroLen = zeroLen
      }
    end

  fun groupNames (RE r) : (string * int) list = #groupNames r

  fun matchesZeroLength (RE r) : bool = #zeroLen r

  fun isMatch (RE r, input : string) : bool =
    wrapLimit (#dialect r, fn () => RegexVm.isMatch (#prog r, input))

  fun toMatchResult (m : RegexVm.raw_match) : match_result =
    {whole = #whole m, groups = #groups m}

  fun findFirst (RE r, input : string) : match_result option =
    wrapLimit (#dialect r, fn () => Option.map toMatchResult (RegexVm.findFirst (#prog r, input)))

  fun findFrom (RE r, input : string, startByte : int) : match_result option =
    if startByte < 0 orelse startByte > size input then
      raise Subscript
    else
      let
        val (cps, offs) = RegexVm.decodeInput input
      in
        case RegexVm.findByteBoundary (offs, startByte) of
          NONE =>
            raise RegexError {
              code = "PCRE-OFFSET",
              offset = startByte,
              message = "start offset is not on a UTF-8 code-point boundary"
            }
        | SOME startIdx =>
            let val anchored = (#dialect r = Xsd1_1 orelse #dialect r = IRegexp)
            in
              if anchored andalso startByte > 0 then NONE
              else
                wrapLimit (#dialect r, fn () =>
                  Option.map toMatchResult (RegexVm.findFirstAt (#prog r, cps, offs, startIdx)))
            end
      end

  fun findAllRaw (RE r, input : string) : RegexVm.raw_match list =
    wrapLimit (#dialect r, fn () => RegexVm.findAll (#prog r, input))

  fun findAll (re : regex, input : string) : match_result list =
    List.map toMatchResult (findAllRaw (re, input))

  datatype rep_part =
      RepLit of string
    | RepGroup of int

  fun parseReplacement (numGroups : int, literalMode : bool, rep : string) : rep_part list =
    if literalMode then [RepLit rep]
    else
      let
        val n = size rep
        fun flushLit (start, finish, acc) =
          if finish > start then RepLit (String.substring (rep, start, finish - start)) :: acc
          else acc
        fun isAscDigit c = c >= #"0" andalso c <= #"9"
        fun go (i, litStart, acc) =
          if i >= n then List.rev (flushLit (litStart, n, acc))
          else
            let val c = String.sub (rep, i)
            in
              if c = #"\\" then
                if i + 1 >= n then
                  raise RegexError {
                    code = "FORX0004",
                    offset = i,
                    message = "trailing backslash in replacement string"
                  }
                else
                  let val next = String.sub (rep, i + 1)
                  in
                    if next = #"\\" orelse next = #"$" then
                      let val acc' = RepLit (str next) :: flushLit (litStart, i, acc)
                      in go (i + 2, i + 2, acc') end
                    else
                      raise RegexError {
                        code = "FORX0004",
                        offset = i,
                        message = "invalid escape in replacement string (only \\\\ and \\$ allowed)"
                      }
                  end
              else if c = #"$" then
                if i + 1 >= n then
                  raise RegexError {
                    code = "FORX0004",
                    offset = i,
                    message = "trailing '$' in replacement string"
                  }
                else
                  let val d1 = String.sub (rep, i + 1)
                  in
                    if not (isAscDigit d1) then
                      raise RegexError {
                        code = "FORX0004",
                        offset = i,
                        message = "'$' must be followed by a digit in replacement string"
                      }
                    else if d1 = #"0" then
                      let val acc' = RepGroup 0 :: flushLit (litStart, i, acc)
                      in go (i + 2, i + 2, acc') end
                    else
                      let
                        val firstVal = Char.ord d1 - Char.ord #"0"
                        fun extend (j, v) =
                          if j >= n then (j, v)
                          else
                            let val dj = String.sub (rep, j)
                            in
                              if isAscDigit dj then
                                let val cand = v * 10 + (Char.ord dj - Char.ord #"0")
                                in
                                  if cand <= numGroups then extend (j + 1, cand)
                                  else (j, v)
                                end
                              else (j, v)
                            end
                        val (nextIdx, gNum) = extend (i + 2, firstVal)
                        val acc' = RepGroup gNum :: flushLit (litStart, i, acc)
                      in
                        go (nextIdx, nextIdx, acc')
                      end
                  end
              else
                go (i + 1, litStart, acc)
            end
      in
        go (0, 0, [])
      end

  fun checkNonZeroLength (RE r) =
    if #zeroLen r then
      raise RegexError {
        code = "FORX0003",
        offset = 0,
        message = "regular expression matches the zero-length string"
      }
    else ()

  fun expandRep (input : string, m : RegexVm.raw_match, parts : rep_part list, acc : string list) : string list =
    let
      val groups = #groups m
      val numG = Vector.length groups
      val whole = #whole m
      fun one (RepLit s, a) = s :: a
        | one (RepGroup 0, a) = String.substring (input, #start whole, #length whole) :: a
        | one (RepGroup g, a) =
            if g >= 1 andalso g <= numG then
              case Vector.sub (groups, g - 1) of
                SOME sp => String.substring (input, #start sp, #length sp) :: a
              | NONE => a
            else a
    in
      List.foldl one acc parts
    end

  fun replace (re as RE r, input : string, replacement : string) : string =
    let
      val () = checkNonZeroLength re
      val parts = parseReplacement (RegexVm.numGroups (#prog r), #literal (#flags r), replacement)
      val matches = findAllRaw (re, input)
      val total = size input
      fun stitch ([], prev, acc) =
            let val acc' = if prev < total then String.substring (input, prev, total - prev) :: acc else acc
            in String.concat (List.rev acc') end
        | stitch (m :: ms, prev, acc) =
            let
              val sp = #whole m
              val st = #start sp
              val en = st + #length sp
              val acc1 = if st > prev then String.substring (input, prev, st - prev) :: acc else acc
              val acc2 = expandRep (input, m, parts, acc1)
            in
              stitch (ms, en, acc2)
            end
    in
      stitch (matches, 0, [])
    end

  fun tokenize (re : regex, input : string) : string list =
    let
      val () = checkNonZeroLength re
      val total = size input
    in
      if total = 0 then []
      else
        let
          val matches = findAllRaw (re, input)
          fun split ([] : RegexVm.raw_match list, prev, acc) =
                List.rev (String.substring (input, prev, total - prev) :: acc)
            | split (m :: ms, prev, acc) =
                let
                  val sp = #whole m
                  val st = #start sp
                  val en = st + #length sp
                in
                  split (ms, en, String.substring (input, prev, st - prev) :: acc)
                end
        in
          split (matches, 0, [])
        end
    end

  fun analyze (re : regex, input : string) : analyze_part list =
    let
      val () = checkNonZeroLength re
      val total = size input
    in
      if total = 0 then []
      else
        let
          val matches = findAllRaw (re, input)
          fun extractGroups (gs : span option vector) : (int * string) list =
            let
              val ng = Vector.length gs
              fun go (i, acc) =
                if i >= ng then List.rev acc
                else
                  case Vector.sub (gs, i) of
                    NONE => go (i + 1, acc)
                  | SOME sp =>
                      go (i + 1, (i + 1, String.substring (input, #start sp, #length sp)) :: acc)
            in go (0, []) end
          fun walk ([] : RegexVm.raw_match list, prev, acc) =
                let
                  val acc' =
                    if prev < total then
                      NonMatch (String.substring (input, prev, total - prev)) :: acc
                    else acc
                in List.rev acc' end
            | walk (m :: ms, prev, acc) =
                let
                  val sp = #whole m
                  val st = #start sp
                  val en = st + #length sp
                  val acc1 =
                    if st > prev then
                      NonMatch (String.substring (input, prev, st - prev)) :: acc
                    else acc
                  val part = Match {
                    text = String.substring (input, st, #length sp),
                    groups = extractGroups (#groups m)
                  }
                in
                  walk (ms, en, part :: acc1)
                end
        in
          walk (matches, 0, [])
        end
    end
end
