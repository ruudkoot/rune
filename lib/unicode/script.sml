(* Pure-SML Unicode UAX #24 Script, Script_Extensions, Joining_Type, and
   Blocks over Unicode 18.0.0 tables in lib/unicode/script_data.sml. *)

(* Implements: SCRIPT *)
structure Script :> SCRIPT =
struct
  structure D = UnicodeScriptData

  val version = D.version

  datatype joining_type = JoinU | JoinC | JoinT | JoinL | JoinR | JoinD

  val once = UnicodeUtil.once

  fun lookupRange (v : int vector) (cp : int) (defaultVal : int) : int =
    let
      fun go (lo, hi) =
        if lo >= hi then defaultVal
        else
          let
            val m = (lo + hi) div 2
            val a = Vector.sub (v, 3 * m)
            val b = Vector.sub (v, 3 * m + 1)
          in
            if cp < a then go (lo, m)
            else if cp > b then go (m + 1, hi)
            else Vector.sub (v, 3 * m + 2)
          end
    in
      go (0, Vector.length v div 3)
    end

  fun scriptAt (idx : int) : string =
    String.substring (D.scriptNames, 4 * idx, 4)

  fun scriptIndex (cp : int) : int =
    if cp < 0 orelse cp > 0x10FFFF then 0
    else lookupRange (D.scripts ()) cp 0

  fun script cp = scriptAt (scriptIndex cp)

  val extOffsets : unit -> int vector = once (fn () =>
    let
      val raw = D.scriptExtSets ()
      val n = Vector.length raw
      fun go (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let val len = Vector.sub (raw, i)
          in go (i + 1 + len, i :: acc) end
    in
      go (0, [])
    end)

  fun scriptExtensions (cp : int) : string list =
    if cp < 0 orelse cp > 0x10FFFF then ["Zzzz"]
    else
      let
        val sid = lookupRange (D.scriptExt ()) cp 0
      in
        if sid = 0 then [script cp]
        else
          let
            val raw = D.scriptExtSets ()
            val off = Vector.sub (extOffsets (), sid)
            val len = Vector.sub (raw, off)
          in
            List.tabulate (len, fn j => scriptAt (Vector.sub (raw, off + 1 + j)))
          end
      end

  fun isCommonOrInherited (sc : string) : bool =
    sc = "Zyyy" orelse sc = "Zinh" orelse sc = "Zzzz"

  fun canonBracket (cp : int) : int =
    if cp = 0x2329 then 0x3008
    else if cp = 0x232A then 0x3009
    else cp

  fun resolveScripts (cps : int vector) : string vector =
    let
      val len = Vector.length cps
    in
      if len = 0 then Vector.fromList []
      else
        let
          val scArr = Array.tabulate (len, fn i => script (Vector.sub (cps, i)))
          fun findFirst i =
            if i >= len then "Latn"
            else
              let val s = Array.sub (scArr, i)
              in if isCommonOrInherited s then findFirst (i + 1) else s end
          val firstConcrete = findFirst 0
          (* Bracket stack capped at 63 entries per UAX #9 BD16. *)
          val maxBracketDepth = 63
          fun resolve (i, curSc, brStack, stkLen) =
            if i >= len then ()
            else
              let
                val cp = Vector.sub (cps, i)
                val sc = Array.sub (scArr, i)
              in
                if not (isCommonOrInherited sc) then
                  resolve (i + 1, sc, brStack, stkLen)
                else
                  case Bidi.pairedBracket cp of
                    SOME (pairCp, Bidi.BracketOpen) =>
                      (Array.update (scArr, i, curSc);
                       if stkLen < maxBracketDepth then
                         resolve (i + 1, curSc, (canonBracket pairCp, curSc) :: brStack, stkLen + 1)
                       else
                         resolve (i + 1, curSc, brStack, stkLen))
                  | SOME (_, Bidi.BracketClose) =>
                      let
                        val want = canonBracket cp
                        fun findMatch ([], _) = NONE
                          | findMatch ((expCp, openSc) :: rest, dropped) =
                              if expCp = want then SOME (openSc, rest, dropped + 1)
                              else findMatch (rest, dropped + 1)
                      in
                        case findMatch (brStack, 0) of
                          SOME (openSc, restStk, dropped) =>
                            (Array.update (scArr, i, openSc);
                             resolve (i + 1, openSc, restStk, stkLen - dropped))
                        | NONE =>
                            (Array.update (scArr, i, curSc);
                             resolve (i + 1, curSc, brStack, stkLen))
                      end
                  | NONE =>
                      (Array.update (scArr, i, curSc);
                       resolve (i + 1, curSc, brStack, stkLen))
              end
          val () = resolve (0, firstConcrete, [], 0)
        in
          Array.vector scArr
        end
    end

  fun joiningType (cp : int) : joining_type =
    if cp < 0 orelse cp > 0x10FFFF then JoinU
    else
      case lookupRange (D.joiningType ()) cp 0 of
        1 => JoinC
      | 2 => JoinT
      | 3 => JoinL
      | 4 => JoinR
      | 5 => JoinD
      | _ => JoinU

  val blocksVec : unit -> (string * int * int) vector = once (fn () =>
    let
      val bounds = D.blockBounds ()
      val n = Vector.length D.blockNames
    in
      Vector.tabulate (n, fn i =>
        (Vector.sub (D.blockNames, i),
         Vector.sub (bounds, 2 * i),
         Vector.sub (bounds, 2 * i + 1)))
    end)

  fun blocks () = blocksVec ()

  fun block (cp : int) : string option =
    if cp < 0 orelse cp > 0x10FFFF then NONE
    else
      let
        val bounds = D.blockBounds ()
        fun go (lo, hi) =
          if lo >= hi then NONE
          else
            let
              val m = (lo + hi) div 2
              val a = Vector.sub (bounds, 2 * m)
              val b = Vector.sub (bounds, 2 * m + 1)
            in
              if cp < a then go (lo, m)
              else if cp > b then go (m + 1, hi)
              else SOME (Vector.sub (D.blockNames, m))
            end
      in
        go (0, Vector.length D.blockNames)
      end

  fun normalizeName (s : string) : string =
    let
      val n = String.size s
      fun go (i, acc) =
        if i >= n then String.implode (List.rev acc)
        else
          let val c = String.sub (s, i)
          in
            if Ascii.isSpace c orelse c = #"-" orelse c = #"_" then go (i + 1, acc)
            else go (i + 1, Ascii.toLowerChar c :: acc)
          end
    in
      go (0, [])
    end

  fun sortByNorm (xs : (string * int * int) list) : (string * int * int) list =
    UnicodeUtil.sortBy (fn ((a, _, _), (b, _, _)) => String.<= (a, b)) xs

  val normBlocks : unit -> (string * int * int) vector = once (fn () =>
    let
      val raw = blocksVec ()
      val list = Vector.foldr (fn ((nm, lo, hi), acc) => (normalizeName nm, lo, hi) :: acc) [] raw
    in
      Vector.fromList (sortByNorm list)
    end)

  fun blockRange (rawName : string) : (int * int) option =
    let
      val key = normalizeName rawName
      val v = normBlocks ()
      fun go (lo, hi) =
        if lo >= hi then NONE
        else
          let
            val m = (lo + hi) div 2
            val (nm, bLo, bHi) = Vector.sub (v, m)
          in
            case String.compare (key, nm) of
              LESS => go (lo, m)
            | GREATER => go (m + 1, hi)
            | EQUAL => SOME (bLo, bHi)
          end
    in
      go (0, Vector.length v)
    end
end
