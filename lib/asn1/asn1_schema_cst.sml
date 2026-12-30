(* Internal lossless byte-span-preserving Concrete Syntax Tree for surgical
   minimal-diff updating of `.asn` / `.asn1` schema source files. *)
structure Asn1SchemaCst =
struct
  structure L = Asn1SchemaLex
  structure P = Asn1SchemaParse
  structure R = Asn1SchemaResolve

  type doc = {
    cfg : Asn1Config.config,
    originalLen : int,
    untouchedBytes : int,
    rewritten : int,
    inserted : int,
    deleted : int,
    text : string,
    modules : Asn1Schema.module_ast list
  }

  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenNodes : int,
    insertedNodes : int,
    deletedNodes : int
  }

  fun fail (code, msg) =
    raise Asn1Pos.Asn1Error {
      category = Asn1Pos.Schema, code = code, message = msg,
      span = Asn1Pos.emptySpan, context = NONE
    }

  fun detectEol s =
    let
      val n = size s
      fun lp i =
        if i >= n then "\n"
        else if String.sub (s, i) = #"\n" then
          if i > 0 andalso String.sub (s, i - 1) = #"\r" then "\r\n" else "\n"
        else lp (i + 1)
    in lp 0 end

  fun indentAt (src, off) =
    let
      fun findBol i =
        if i <= 0 then 0
        else if String.sub (src, i - 1) = #"\n" then i
        else findBol (i - 1)
      val bol = findBol (Int.min (off, size src))
      fun countSp i =
        if i < size src andalso (String.sub (src, i) = #" " orelse String.sub (src, i) = #"\t")
        then countSp (i + 1) else i
      val endSp = countSp bol
    in
      String.substring (src, bol, endSp - bol)
    end

  fun parseWith (cfg, src) : doc =
    let
      val mods = Asn1Schema.parseModules cfg src
    in
      {cfg = cfg, originalLen = size src, untouchedBytes = size src,
       rewritten = 0, inserted = 0, deleted = 0, text = src, modules = mods}
    end

  fun splice (d : doc, startOff, endOff, replacement, rewDelta, insDelta, delDelta) : doc =
    let
      val src = #text d
      val n = size src
      val s = Int.max (0, Int.min (n, startOff))
      val e = Int.max (s, Int.min (n, endOff))
      val newText = String.substring (src, 0, s) ^ replacement ^ String.substring (src, e, n - e)
      val mods = Asn1Schema.parseModules (#cfg d) newText
      val replacedLen = e - s
      val untouched' = Int.max (0, #untouchedBytes d - replacedLen)
    in
      {cfg = #cfg d, originalLen = #originalLen d, untouchedBytes = untouched',
       rewritten = #rewritten d + rewDelta,
       inserted = #inserted d + insDelta,
       deleted = #deleted d + delDelta,
       text = newText, modules = mods}
    end

  (* ---- Token-Indexed Exact Span Locator ---- *)

  type assign_span = {
    name : string,
    startOff : int,
    assignOpEnd : int,
    endOff : int,
    rhsStartIdx : int,
    rhsEndIdx : int
  }

  type mod_span = {
    name : string,
    headerStart : int,
    defStart : int,
    tagsStart : int,
    tagsEnd : int,
    beginEnd : int,
    exportsEnd : int option,
    endStart : int,
    endEnd : int,
    importsSpan : (int * int) option, (* span of IMPORTS ... ; *)
    tokStartIdx : int,
    tokEndIdx : int,
    assignSpans : assign_span list
  }

  fun assignInfoOf (a : Asn1Schema.assignment) : string * Asn1Pos.span =
    case a of
        Asn1Schema.TypeAssign {name, span, ...} => (name, span)
      | Asn1Schema.ValueAssign {name, span, ...} => (name, span)
      | Asn1Schema.ClassAssign {name, span, ...} => (name, span)
      | Asn1Schema.ObjectAssign {name, span, ...} => (name, span)
      | Asn1Schema.ObjectSetAssign {name, span, ...} => (name, span)

  fun buildAssignSpansFromAst (toks, tokStartIdx, tokEndIdx, assigns : Asn1Schema.assignment list) : assign_span list =
    let
      fun tk i = Vector.sub (toks, i)
      fun advanceToStart (j, off) =
        if j >= tokEndIdx then tokEndIdx
        else if #startOff (tk j) >= off then j
        else advanceToStart (j + 1, off)
      fun advanceToEnd (j, off) =
        if j >= tokEndIdx then tokEndIdx
        else if #startOff (tk j) >= off then j
        else advanceToEnd (j + 1, off)
      fun findTopAssign (j, lim, depth) =
        if j >= lim then NONE
        else
          case #kind (tk j) of
              L.KLBrace => findTopAssign (j + 1, lim, depth + 1)
            | L.KRBrace => findTopAssign (j + 1, lim, Int.max (0, depth - 1))
            | L.KLParen => findTopAssign (j + 1, lim, depth + 1)
            | L.KRParen => findTopAssign (j + 1, lim, Int.max (0, depth - 1))
            | L.KAssign => if depth = 0 then SOME j else findTopAssign (j + 1, lim, depth)
            | _ => findTopAssign (j + 1, lim, depth)
      fun lp (_, [], acc) = List.rev acc
        | lp (curIdx, a :: rest, acc) =
            let
              val (nm, sp) = assignInfoOf a
              val sOff = IntInf.toInt (#byteOffset (#startPos sp))
              val eOff = IntInf.toInt (#byteOffset (#endPos sp))
              val sIdx = advanceToStart (curIdx, sOff)
              val eIdx = advanceToEnd (sIdx, eOff)
              val opIdx =
                case findTopAssign (sIdx, eIdx, 0) of
                    SOME k => k
                  | NONE => sIdx
              val aspan : assign_span = {
                name = nm,
                startOff = sOff,
                assignOpEnd = #endOff (tk opIdx),
                endOff = eOff,
                rhsStartIdx = Int.min (opIdx + 1, eIdx),
                rhsEndIdx = eIdx
              }
            in lp (eIdx, rest, aspan :: acc) end
    in
      lp (tokStartIdx, assigns, [])
    end

  fun locateModules (cfg, src) : L.token vector * mod_span list =
    let
      val toks = Vector.fromList (L.lex (cfg, src))
      val parsedMods = Asn1Schema.parseModules cfg src
      val len = Vector.length toks
      fun tk i = Vector.sub (toks, Int.min (i, len - 1))
      fun isKw (i, w) = case #kind (tk i) of L.KIdent s => s = w | _ => false
      fun scanMod (i, pMods, acc) =
        if i >= len - 1 then List.rev acc
        else
          case #kind (tk i) of
              L.KEof => List.rev acc
            | L.KIdent modName =>
                let
                  val hStart = #startOff (tk i)
                  fun findKw (j, w) =
                    if j >= len - 1 then fail ("E_CST_MOD", "missing '" ^ w ^ "' in module " ^ modName)
                    else if isKw (j, w) then j else findKw (j + 1, w)
                  val defIdx = findKw (i + 1, "DEFINITIONS")
                  val beginIdx = findKw (defIdx + 1, "BEGIN")
                  (* Find tagging clause span between DEFINITIONS and ::= *)
                  val assignIdx =
                    let
                      fun lp j = if j >= beginIdx then beginIdx
                                 else case #kind (tk j) of L.KAssign => j | _ => lp (j + 1)
                    in lp (defIdx + 1) end
                  val tagsStart = #endOff (tk defIdx)
                  val tagsEnd = #startOff (tk assignIdx)
                  (* Locate matching END (top-level depth 0) *)
                  fun findEnd j depth =
                    if j >= len - 1 then fail ("E_CST_MOD", "missing END in module " ^ modName)
                    else
                      case #kind (tk j) of
                          L.KLBrace => findEnd (j + 1) (depth + 1)
                        | L.KRBrace => findEnd (j + 1) (Int.max (0, depth - 1))
                        | L.KIdent "END" => if depth = 0 then j else findEnd (j + 1) depth
                        | _ => findEnd (j + 1) depth
                  val endIdx = findEnd (beginIdx + 1) 0
                  (* Locate optional EXPORTS ... ; and IMPORTS ... ; *)
                  val (expEndOpt, impOpt) =
                    let
                      fun findSemi k =
                        if k >= endIdx then NONE
                        else case #kind (tk k) of L.KSemi => SOME k | _ => findSemi (k + 1)
                      fun checkImp (j, expEnd) =
                        if j >= endIdx then (expEnd, NONE)
                        else if isKw (j, "IMPORTS") then
                          case findSemi (j + 1) of
                              SOME sk => (expEnd, SOME (#startOff (tk j), #endOff (tk sk)))
                            | NONE => (expEnd, NONE)
                        else (expEnd, NONE)
                    in
                      if beginIdx + 1 < endIdx andalso isKw (beginIdx + 1, "EXPORTS") then
                        case findSemi (beginIdx + 2) of
                            SOME sk => checkImp (sk + 1, SOME (#endOff (tk sk)))
                          | NONE => (NONE, NONE)
                      else checkImp (beginIdx + 1, NONE)
                    end
                  val (modAssigns, restPMods) =
                    case pMods of
                        pm :: pms => (#assignments pm, pms)
                      | [] => ([], [])
                  val aSpans = buildAssignSpansFromAst (toks, beginIdx + 1, endIdx, modAssigns)
                  val ms : mod_span = {
                    name = modName, headerStart = hStart,
                    defStart = #startOff (tk defIdx),
                    tagsStart = tagsStart, tagsEnd = tagsEnd,
                    beginEnd = #endOff (tk beginIdx),
                    exportsEnd = expEndOpt,
                    endStart = #startOff (tk endIdx),
                    endEnd = #endOff (tk endIdx),
                    importsSpan = impOpt,
                    tokStartIdx = beginIdx + 1,
                    tokEndIdx = endIdx,
                    assignSpans = aSpans
                  }
                in scanMod (endIdx + 1, restPMods, ms :: acc) end
            | _ => scanMod (i + 1, pMods, acc)
    in
      (toks, scanMod (0, parsedMods, []))
    end

  fun findModule (cfg, src, modName) =
    let val (toks, mods) = locateModules (cfg, src)
    in
      case List.find (fn m => #name m = modName) mods of
          SOME m => (toks, m)
        | NONE => fail ("E_CST_NO_MOD", "module '" ^ modName ^ "' not found")
    end

  fun locateAssignments (_, ms : mod_span) : assign_span list = #assignSpans ms

  fun findAssignment (toks, ms, name) =
    case List.find (fn a => #name a = name) (locateAssignments (toks, ms)) of
        SOME a => a
      | NONE => fail ("E_CST_NO_ASSIGN", "assignment '" ^ name ^ "' not found in module '" ^ #name ms ^ "'")

  (* Find `{ ... }` block of a SEQUENCE/SET/CHOICE inside an assignment's RHS,
     returning `(lbraceIdx, rbraceIdx, ellipsisIdxOpt, componentSpans)`. *)
  type comp_span = {
    name : string,
    startOff : int,
    endOff : int,
    commaOff : int option
  }

  fun locateComponents (toks, a : assign_span) =
    let
      fun tk i = Vector.sub (toks, i)
      val rEnd = #rhsEndIdx a
      fun findLBrace i =
        if i >= rEnd then fail ("E_CST_NO_BLOCK", "assignment '" ^ #name a ^ "' has no '{ ... }' block")
        else case #kind (tk i) of L.KLBrace => i | _ => findLBrace (i + 1)
      val lb = findLBrace (#rhsStartIdx a)
      fun findRBrace i d =
        if i >= rEnd then fail ("E_CST_NO_BLOCK", "unclosed '{' in '" ^ #name a ^ "'")
        else
          case #kind (tk i) of
              L.KLBrace => findRBrace (i + 1) (d + 1)
            | L.KRBrace => if d = 1 then i else findRBrace (i + 1) (d - 1)
            | _ => findRBrace (i + 1) d
      val rb = findRBrace (lb + 1) 1
      (* Split top-level comma-separated items inside `(lb + 1 .. rb - 1)` *)
      fun scanItems i depth curStart ellOpt acc =
        if i >= rb then
          let
            val acc' =
              if curStart < rb then
                case #kind (tk curStart) of
                    L.KEllipsis => acc
                  | L.KIdent nm =>
                      {name = nm, startOff = #startOff (tk curStart),
                       endOff = #endOff (tk (rb - 1)), commaOff = NONE} :: acc
                  | _ => acc
              else acc
          in (ellOpt, List.rev acc') end
        else
          case #kind (tk i) of
              L.KLBrace => scanItems (i + 1) (depth + 1) curStart ellOpt acc
            | L.KRBrace => scanItems (i + 1) (Int.max (0, depth - 1)) curStart ellOpt acc
            | L.KLParen => scanItems (i + 1) (depth + 1) curStart ellOpt acc
            | L.KRParen => scanItems (i + 1) (Int.max (0, depth - 1)) curStart ellOpt acc
            | L.KExtOpen => scanItems (i + 1) (depth + 1) curStart ellOpt acc
            | L.KExtClose => scanItems (i + 1) (Int.max (0, depth - 1)) curStart ellOpt acc
            | L.KEllipsis =>
                if depth = 0 then scanItems (i + 1) 0 curStart (SOME i) acc
                else scanItems (i + 1) depth curStart ellOpt acc
            | L.KComma =>
                if depth = 0 then
                  let
                    val acc' =
                      if curStart < i then
                        case #kind (tk curStart) of
                            L.KEllipsis => acc
                          | L.KIdent nm =>
                              {name = nm, startOff = #startOff (tk curStart),
                               endOff = #endOff (tk (i - 1)), commaOff = SOME (#startOff (tk i))} :: acc
                          | _ => acc
                      else acc
                  in scanItems (i + 1) 0 (i + 1) ellOpt acc' end
                else scanItems (i + 1) depth curStart ellOpt acc
            | _ => scanItems (i + 1) depth curStart ellOpt acc
      val (ellOpt, comps) = scanItems (lb + 1) 0 (lb + 1) NONE []
    in
      (lb, rb, ellOpt, comps)
    end

  fun renderType (ty : Asn1Schema.asn_type) =
    let
      val dummyMod : Asn1Schema.module_ast = {
        name = "_Tmp", oid = NONE, defaultTags = Asn1Schema.ExplicitTags,
        extensibilityImplied = false, exports = NONE, imports = [],
        assignments = [Asn1Schema.TypeAssign {name = "_T", params = [], typ = ty, span = Asn1Pos.emptySpan}],
        span = Asn1Pos.emptySpan
      }
      val full = Asn1Schema.formatModule Asn1Config.defaultEmit dummyMod
      val prefix = "_Tmp DEFINITIONS EXPLICIT TAGS ::= BEGIN\n\n_T ::= "
      val suffix = "\n\nEND\n"
    in
      if String.isPrefix prefix full andalso String.isSuffix suffix full
         andalso size full >= size prefix + size suffix
      then Ascii.trim (String.substring (full, size prefix, size full - size prefix - size suffix))
      else Ascii.trim full
    end

  fun renderComp (c : Asn1Schema.component) =
    if #name c = "$COMPONENTS_OF" then "COMPONENTS OF " ^ renderType (#typ c)
    else
      let
        val suf =
          case #defaultVal c of
              SOME v => " DEFAULT " ^ Asn1.pretty 80 v
            | NONE => if #optional c then " OPTIONAL" else ""
      in #name c ^ " " ^ renderType (#typ c) ^ suf end

  fun setType (d : doc, modName, typeName, newTy) =
    let
      val (toks, ms) = findModule (#cfg d, #text d, modName)
      val a = findAssignment (toks, ms, typeName)
      val rhsStart = #startOff (Vector.sub (toks, #rhsStartIdx a))
      val rendered = renderType newTy
    in
      splice (d, rhsStart, #endOff a, rendered, 1, 0, 0)
    end

  fun addType (d : doc, modName, typeName, typ, commentOpt) =
    let
      val (_, ms) = findModule (#cfg d, #text d, modName)
      val eol = detectEol (#text d)
      val cmt = case commentOpt of SOME s => "-- " ^ s ^ eol | NONE => ""
      val body = cmt ^ typeName ^ " ::= " ^ renderType typ ^ eol ^ eol
    in
      splice (d, #endStart ms, #endStart ms, eol ^ body, 0, 1, 0)
    end

  fun removeAssignment (d : doc, modName, name) =
    let
      val (toks, ms) = findModule (#cfg d, #text d, modName)
      val a = findAssignment (toks, ms, name)
      val src = #text d
      val n = size src
      (* Expand end to swallow trailing newline if on its own line *)
      val e1 =
        let
          fun skipWs i =
            if i < n andalso (String.sub (src, i) = #" " orelse String.sub (src, i) = #"\t") then skipWs (i + 1)
            else if i < n andalso String.sub (src, i) = #"\r" then
              if i + 1 < n andalso String.sub (src, i + 1) = #"\n" then i + 2 else i + 1
            else if i < n andalso String.sub (src, i) = #"\n" then i + 1
            else i
        in skipWs (#endOff a) end
    in
      splice (d, #startOff a, e1, "", 0, 0, 1)
    end

  fun setValue (d : doc, modName, valName, typ, v) =
    let
      val (toks, ms) = findModule (#cfg d, #text d, modName)
      val eol = detectEol (#text d)
      val valStr = Asn1.pretty 80 v
    in
      case List.find (fn a => #name a = valName) (locateAssignments (toks, ms)) of
          SOME a =>
            let val rhsStart = #startOff (Vector.sub (toks, #rhsStartIdx a))
            in splice (d, rhsStart, #endOff a, valStr, 1, 0, 0) end
        | NONE =>
            let val line = valName ^ " " ^ renderType typ ^ " ::= " ^ valStr ^ eol
            in splice (d, #endStart ms, #endStart ms, eol ^ line ^ eol, 0, 1, 0) end
    end

  (* Insert a component inside a SEQUENCE/SET preserving exact indentation & inline comments! *)
  fun insertFieldHelper (d : doc, modName, typeName, comp, asExtension) =
    let
      val (toks, ms) = findModule (#cfg d, #text d, modName)
      val a = findAssignment (toks, ms, typeName)
      val (lb, rb, ellOpt, comps) = locateComponents (toks, a)
      val src = #text d
      val eol = detectEol src
      val rbraceTok = Vector.sub (toks, rb)
      val fieldInd =
        case comps of
            first :: _ => indentAt (src, #startOff first)
          | [] => indentAt (src, #startOff a) ^ "  "
      val rendered = renderComp comp
    in
      if null comps andalso not (isSome ellOpt) then
        let
          val body =
            if asExtension then eol ^ fieldInd ^ "...," ^ eol ^ fieldInd ^ rendered ^ eol ^ indentAt (src, #startOff rbraceTok)
            else eol ^ fieldInd ^ rendered ^ eol ^ indentAt (src, #startOff rbraceTok)
        in splice (d, #endOff (Vector.sub (toks, lb)), #startOff rbraceTok, body, 0, 1, 0) end
      else
        let
          (* Last token inside `{ ... }` before `}` *)
          val lastTok = Vector.sub (toks, rb - 1)
          val hasTrailingComma = case #kind lastTok of L.KComma => true | _ => false
          val needsEllipsis = asExtension andalso not (isSome ellOpt)
          (* Place comma right after `lastTok` (BEFORE any inline `-- comment` on that line!) *)
          val insertPos = #endOff lastTok
          (* Find end of line after `lastTok` so new field lands cleanly on the next line *)
          fun findEol i =
            if i >= #startOff rbraceTok then #startOff rbraceTok
            else if String.sub (src, i) = #"\n" then i + 1
            else findEol (i + 1)
          val afterLine = findEol insertPos
          val restOfPrevLine = String.substring (src, insertPos, afterLine - insertPos)
          val commaPrefix = if hasTrailingComma then "" else ","
          val newlinePrefix =
            if size restOfPrevLine > 0 andalso String.sub (restOfPrevLine, size restOfPrevLine - 1) = #"\n"
            then "" else eol
          val ellLine = if needsEllipsis then fieldInd ^ "...," ^ eol else ""
          val replacement = commaPrefix ^ restOfPrevLine ^ newlinePrefix ^ ellLine ^ fieldInd ^ rendered ^ eol
        in
          splice (d, insertPos, afterLine, replacement, 0, 1, 0)
        end
    end

  fun addField (d, modName, typeName, comp) = insertFieldHelper (d, modName, typeName, comp, false)
  fun addExtensionField (d, modName, typeName, comp) = insertFieldHelper (d, modName, typeName, comp, true)

  fun removeField (d : doc, modName, typeName, fieldName) =
    let
      val (toks, ms) = findModule (#cfg d, #text d, modName)
      val a = findAssignment (toks, ms, typeName)
      val (_, rb, ellOpt, comps) = locateComponents (toks, a)
      val src = #text d
      fun findPrev ([], _) = fail ("E_CST_NO_FIELD", "field '" ^ fieldName ^ "' not found in '" ^ typeName ^ "'")
        | findPrev (c :: rest, prevOpt) =
            if #name c = fieldName then (prevOpt, c, rest)
            else findPrev (rest, SOME c)
      val (prevOpt, target, after) = findPrev (comps, NONE)
      val rbStart = #startOff (Vector.sub (toks, rb))
      val cutEnd =
        let
          val baseEnd =
            case #commaOff target of
                SOME co => co + 1
              | NONE => #endOff target
          fun eatLine i =
            if i >= rbStart then i
            else if String.sub (src, i) = #"\n" then i + 1
            else if String.sub (src, i) = #" " orelse String.sub (src, i) = #"\t" orelse String.sub (src, i) = #"\r"
            then eatLine (i + 1)
            else i
        in eatLine baseEnd end
      fun hasNewline (s, e) =
        let fun lp i = if i >= e then false else if String.sub (src, i) = #"\n" then true else lp (i + 1)
        in lp s end
      fun bolBefore off =
        let
          fun lp i =
            if i <= 0 then 0
            else
              let val ch = String.sub (src, i - 1)
              in if ch = #" " orelse ch = #"\t" then lp (i - 1) else i end
        in lp off end
      val ellBeforeTarget =
        case ellOpt of
            SOME ei => #startOff (Vector.sub (toks, ei)) < #startOff target
          | NONE => false
      val isTrulyLast =
        null after andalso (case ellOpt of NONE => true | SOME _ => ellBeforeTarget)
      val prevCommaOpt =
        if not isTrulyLast then NONE
        else if ellBeforeTarget then
          let
            val ei = valOf ellOpt
            val prevAfterEll =
              case prevOpt of
                  SOME p => #startOff p > #startOff (Vector.sub (toks, ei))
                | NONE => false
          in
            if prevAfterEll then Option.mapPartial #commaOff prevOpt
            else if ei + 1 < rb then
              case #kind (Vector.sub (toks, ei + 1)) of
                  L.KComma => SOME (#startOff (Vector.sub (toks, ei + 1)))
                | _ => NONE
            else NONE
          end
        else Option.mapPartial #commaOff prevOpt
    in
      case prevCommaOpt of
          SOME co =>
            if hasNewline (co + 1, #startOff target) then
              let
                val tStart = bolBefore (#startOff target)
                val preservedTail = String.substring (src, co + 1, tStart - (co + 1))
              in splice (d, co, cutEnd, preservedTail, 0, 0, 1) end
            else splice (d, co, cutEnd, "", 0, 0, 1)
        | NONE => splice (d, bolBefore (#startOff target), cutEnd, "", 0, 0, 1)
    end

  fun addImport (d : doc, modName, fromMod, symbol) =
    let
      val (_, ms) = findModule (#cfg d, #text d, modName)
      val src = #text d
      val eol = detectEol src
    in
      case #importsSpan ms of
          NONE =>
            let
              val insertAt = getOpt (#exportsEnd ms, #beginEnd ms)
              val clause = eol ^ eol ^ "IMPORTS" ^ eol ^ "  " ^ symbol ^ " FROM " ^ fromMod ^ ";" ^ eol
            in splice (d, insertAt, insertAt, clause, 0, 1, 0) end
        | SOME (iStart, iEnd) =>
            let
              (* Insert before the terminating `;` of IMPORTS *)
              val semiPos = iEnd - 1
              val insertion = eol ^ "  " ^ symbol ^ " FROM " ^ fromMod
            in splice (d, semiPos, semiPos, insertion, 0, 1, 0) end
    end

  fun setModuleTagging (d : doc, modName, mode) =
    let
      val (_, ms) = findModule (#cfg d, #text d, modName)
      val curSlice = String.substring (#text d, #tagsStart ms, #tagsEnd ms - #tagsStart ms)
      val hasExt = String.isSubstring "EXTENSIBILITY" curSlice
      val tagStr =
        case mode of
            Asn1Schema.ExplicitTags => " EXPLICIT TAGS"
          | Asn1Schema.ImplicitTags => " IMPLICIT TAGS"
          | Asn1Schema.AutomaticTags => " AUTOMATIC TAGS"
      val extStr = if hasExt then " EXTENSIBILITY IMPLIED" else ""
    in
      splice (d, #tagsStart ms, #tagsEnd ms, tagStr ^ extStr ^ " ", 1, 0, 0)
    end

  fun diffStats (d : doc) : diff_stats = {
    totalBytes = size (#text d),
    preservedBytes = #untouchedBytes d,
    rewrittenNodes = #rewritten d,
    insertedNodes = #inserted d,
    deletedNodes = #deleted d
  }
end
