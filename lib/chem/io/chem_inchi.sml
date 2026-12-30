(* Pure Standard ML '97 InChI layer parser, bit-exact SHA-256 InChIKey
   computation, and organic-subset Standard InChI writer.

   Implements: CHEM_INCHI *)
structure ChemInchi :> CHEM_INCHI =
struct
  fun isDigit (c : char) : bool = c >= #"0" andalso c <= #"9"
  fun isUpper (c : char) : bool = c >= #"A" andalso c <= #"Z"
  fun isLower (c : char) : bool = c >= #"a" andalso c <= #"z"
  fun isSpace (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  fun stripUtf8Bom (s : string) : string =
    if String.size s >= 3
       andalso Char.ord (String.sub (s, 0)) = 239
       andalso Char.ord (String.sub (s, 1)) = 187
       andalso Char.ord (String.sub (s, 2)) = 191
    then String.substring (s, 3, String.size s - 3)
    else s

  fun trim (s : string) : string =
    Substring.string (Substring.dropr isSpace (Substring.dropl isSpace (Substring.full s)))

  (* ---- Bit-exact IUPAC InChIKey from SHA-256 ---- *)

  fun extractBitsLE (digest : Word8Vector.vector, startBit : int, width : int) : int =
    let
      fun loop (k, acc, pow2) =
        if k >= width then acc
        else
          let
            val bIdx = startBit + k
            val byteVal = Word8.toInt (Word8Vector.sub (digest, bIdx div 8))
            val bit = Word.toInt (Word.andb (Word.>> (Word.fromInt byteVal, Word.fromInt (bIdx mod 8)), 0w1))
          in
            loop (k + 1, acc + bit * pow2, pow2 * 2)
          end
    in
      loop (0, 0, 1)
    end

  fun encodeTriplet (raw14 : int) : string =
    let
      val c =
        if raw14 >= 12168 then raw14 + 1192
        else if raw14 >= 2704 then raw14 + 676
        else raw14
      val c0 = Char.chr (65 + c div 676)
      val c1 = Char.chr (65 + (c div 26) mod 26)
      val c2 = Char.chr (65 + c mod 26)
    in
      String.implode [c0, c1, c2]
    end

  fun encodeDoublet (raw9 : int) : string =
    let
      val c0 = Char.chr (65 + raw9 div 26)
      val c1 = Char.chr (65 + raw9 mod 26)
    in
      String.implode [c0, c1]
    end

  fun hashBlock (s : string, numTriplets : int) : string =
    let
      val digest = Sha256.digestString s
      fun collectTriplets (i, acc) =
        if i >= numTriplets then String.concat (List.rev acc)
        else
          let val t = encodeTriplet (extractBitsLE (digest, 14 * i, 14))
          in collectTriplets (i + 1, t :: acc)
          end
      val trips = collectTriplets (0, [])
      val doub = encodeDoublet (extractBitsLE (digest, 14 * numTriplets, 9))
    in
      trips ^ doub
    end

  fun parseAsciiSignedIntInf (s : string) : IntInf.int option =
    let
      val t = trim s
      val n = String.size t
      fun allDigs i =
        if i >= n then true
        else isDigit (String.sub (t, i)) andalso allDigs (i + 1)
    in
      if n = 0 then NONE
      else
        let
          val c0 = String.sub (t, 0)
          val (isNeg, start) =
            if c0 = #"-" then (true, 1)
            else if c0 = #"+" then (false, 1)
            else (false, 0)
        in
          if start >= n orelse not (allDigs start) then NONE
          else
            let
              val digits = if start = 0 then t else String.substring (t, start, n - start)
              val smlStr = if isNeg then "~" ^ digits else digits
            in
              IntInf.fromString smlStr
            end
        end
    end

  fun parseProtonationSum (pBody : string) : IntInf.int =
    let
      val parts = String.fields (fn c => c = #";") pBody
      fun sumPart (p, acc) =
        let
          val t = trim p
          val n = String.size t
          fun findStar i =
            if i >= n then NONE
            else if String.sub (t, i) = #"*" then SOME i
            else findStar (i + 1)
        in
          if t = "" then acc
          else
            case findStar 0 of
              SOME starIdx =>
                let
                  val mStr = String.substring (t, 0, starIdx)
                  val vStr = String.substring (t, starIdx + 1, n - starIdx - 1)
                in
                  case (parseAsciiSignedIntInf mStr, parseAsciiSignedIntInf vStr) of
                    (SOME m, SOME v) => IntInf.+ (acc, IntInf.* (m, v))
                  | _ => acc
                end
            | NONE =>
                (case parseAsciiSignedIntInf t of
                   SOME v => IntInf.+ (acc, v)
                 | NONE => acc)
        end
    in
      List.foldl sumPart (IntInf.fromInt 0) parts
    end

  fun inchiToKey (raw : string) : string =
    let
      val s = trim (stripUtf8Bom raw)
      val (flagChar, rest) =
        if String.isPrefix "InChI=1S/" s then
          (#"S", String.substring (s, 9, String.size s - 9))
        else if String.isPrefix "InChI=1/" s then
          (#"N", String.substring (s, 8, String.size s - 8))
        else
          ChemError.fail (ChemError.Syntax, "INCHI-PREFIX",
            "InChI string must start with 'InChI=1S/' or 'InChI=1/'")
      val () =
        if String.size rest = 0 then
          ChemError.fail (ChemError.Syntax, "INCHI-EMPTY", "empty InChI body")
        else ()
      val segs = String.fields (fn c => c = #"/") rest
      val formula = hd segs
      val tailSegs = tl segs

      fun splitTopAndAux ([], topAcc, auxAcc) = (List.rev topAcc, List.rev auxAcc)
        | splitTopAndAux (seg :: ss, topAcc, auxAcc) =
            if seg <> "" andalso (String.sub (seg, 0) = #"f" orelse String.sub (seg, 0) = #"r") then
              (List.rev topAcc, seg :: ss)
            else
              splitTopAndAux (ss, seg :: topAcc, auxAcc)

      val (topLayers, auxLayers) = splitTopAndAux (tailSegs, [], [])
      val majParts = ref [formula]
      val minParts = ref ([] : string list)
      val protRef = ref (IntInf.fromInt 0)

      val () =
        List.app (fn seg =>
          if seg = "" then ()
          else
            let val tag = String.sub (seg, 0)
            in
              if tag = #"c" orelse tag = #"h" orelse tag = #"q" orelse tag = #"z" then
                majParts := ("/" ^ seg) :: !majParts
              else if tag = #"p" then
                protRef := parseProtonationSum (String.substring (seg, 1, String.size seg - 1))
              else
                minParts := ("/" ^ seg) :: !minParts
            end) topLayers

      val () =
        List.app (fn seg =>
          minParts := ("/" ^ seg) :: !minParts) auxLayers

      val majStr = String.concat (List.rev (!majParts))
      val minStr = String.concat (List.rev (!minParts))
      val minInput = if minStr = "" then "" else minStr ^ minStr
      val majHash = hashBlock (majStr, 4)
      val minHash = hashBlock (minInput, 2)
      val pVal = !protRef
      val protChar =
        if IntInf.>= (pVal, IntInf.fromInt ~12) andalso IntInf.<= (pVal, IntInf.fromInt 12) then
          Char.chr (78 + IntInf.toInt pVal)
        else #"A"
    in
      majHash ^ "-" ^ minHash ^ String.str flagChar ^ "A-" ^ String.str protChar
    end

  (* ---- Shared InChI Atom & Parity Helpers ---- *)

  fun stdAtomicMassInt (z : int) : int =
    if z = 0 then 0
    else Real.round (ChemElement.atomicWeight z)

  fun parityIsOdd (xs : int list, ys : int list) : bool =
    let
      val n = List.length xs
    in
      if n <> List.length ys then false
      else
        let
          val xArr = Array.fromList xs
          val yArr = Array.fromList ys
          val pos = Array.array (n, 0)
          fun mapI i =
            if i >= n then true
            else
              let
                val v = Array.sub (xArr, i)
                fun findJ j =
                  if j >= n then ~1
                  else if Array.sub (yArr, j) = v then j
                  else findJ (j + 1)
                val j = findJ 0
              in
                if j < 0 then false
                else (Array.update (pos, i, j); mapI (i + 1))
              end
        in
          if not (mapI 0) then false
          else
            let
              val inv = ref 0
              fun loopI i =
                if i >= n then ()
                else
                  let
                    val pi = Array.sub (pos, i)
                    fun loopJ j =
                      if j >= n then ()
                      else (if pi > Array.sub (pos, j) then inv := !inv + 1 else ();
                            loopJ (j + 1))
                  in
                    loopJ (i + 1);
                    loopI (i + 1)
                  end
              val () = loopI 0
            in
              (!inv mod 2) = 1
            end
        end
    end

  (* ---- Pure-SML InChI Layer Parser ---- *)

  fun parseUintFrom (s : string, i : int) : int * int =
    let
      val len = String.size s
      fun lp (k, acc) =
        if k < len andalso isDigit (String.sub (s, k)) then
          let val d = Char.ord (String.sub (s, k)) - Char.ord #"0"
          in
            if acc > 100000000 then
              ChemError.fail (ChemError.Syntax, "INCHI-INT", "integer overflow in InChI")
            else lp (k + 1, acc * 10 + d)
          end
        else (acc, k)
    in
      lp (i, 0)
    end

  fun parseSignedFrom (s : string, i : int) : int * int =
    let
      val len = String.size s
    in
      if i >= len then (0, i)
      else
        let
          val c = String.sub (s, i)
        in
          if c = #"+" then
            if i + 1 < len andalso isDigit (String.sub (s, i + 1)) then parseUintFrom (s, i + 1)
            else (1, i + 1)
          else if c = #"-" then
            if i + 1 < len andalso isDigit (String.sub (s, i + 1)) then
              let val (v, j) = parseUintFrom (s, i + 1)
              in (~v, j)
              end
            else (~1, i + 1)
          else if isDigit c then parseUintFrom (s, i)
          else (0, i)
        end
    end

  fun parseUintInfFrom (s : string, i : int) : IntInf.int * int =
    let
      val len = String.size s
      val ten = IntInf.fromInt 10
      val cap = IntInf.* (IntInf.fromInt 1000000, IntInf.fromInt 1000000)
      fun lp (k, acc) =
        if k < len andalso isDigit (String.sub (s, k)) then
          let
            val d = IntInf.fromInt (Char.ord (String.sub (s, k)) - Char.ord #"0")
            val acc' = if IntInf.> (acc, cap) then acc else IntInf.+ (IntInf.* (acc, ten), d)
          in
            lp (k + 1, acc')
          end
        else (acc, k)
    in
      lp (i, IntInf.fromInt 0)
    end

  fun parseFormulaComponentCounts (compStr : string, maxAtoms : IntInf.int)
      : int * (int * int) list * int * IntInf.int =
    let
      val s = trim compStr
      val len = String.size s
      val () =
        if len = 0 then
          ChemError.fail (ChemError.Syntax, "INCHI-FORMULA", "empty formula component")
        else ()
      val (multInf, i0) =
        if isDigit (String.sub (s, 0)) then parseUintInfFrom (s, 0)
        else (IntInf.fromInt 1, 0)
      val () =
        if IntInf.<= (multInf, IntInf.fromInt 0) then
          ChemError.fail (ChemError.Syntax, "INCHI-FORMULA", "zero component multiplier in InChI formula")
        else if IntInf.> (multInf, maxAtoms) then
          ChemError.fail (ChemError.LimitExceeded, "INCHI-MAX-ATOMS",
            "InChI component multiplier exceeds maxAtoms")
        else ()
      val mult = IntInf.toInt multInf
      fun parseElems (i, acc, hCountInf, heavyPerCopy) =
        if i >= len then (List.rev acc, hCountInf, heavyPerCopy)
        else
          let val c1 = String.sub (s, i)
          in
            if not (isUpper c1) then
              ChemError.fail (ChemError.Syntax, "INCHI-ELEM",
                "invalid element in InChI formula '" ^ s ^ "'")
            else
              let
                val (sym, i1) =
                  if i + 1 < len andalso isLower (String.sub (s, i + 1)) then
                    (String.substring (s, i, 2), i + 2)
                  else (String.str c1, i + 1)
                val z =
                  case ChemElement.bySymbol sym of
                    SOME e => #atomicNum e
                  | NONE => ChemError.fail (ChemError.Syntax, "INCHI-ELEM", "unknown element " ^ sym)
                val (cntInf, i2) =
                  if i1 < len andalso isDigit (String.sub (s, i1)) then parseUintInfFrom (s, i1)
                  else (IntInf.fromInt 1, i1)
                val () =
                  if IntInf.<= (cntInf, IntInf.fromInt 0) then
                    ChemError.fail (ChemError.Syntax, "INCHI-FORMULA", "zero element count in InChI formula")
                  else if IntInf.> (cntInf, maxAtoms) then
                    ChemError.fail (ChemError.LimitExceeded, "INCHI-MAX-ATOMS",
                      "InChI formula atom count exceeds maxAtoms")
                  else ()
                val cnt = IntInf.toInt cntInf
              in
                if z = 1 then
                  let val hNext = IntInf.+ (hCountInf, cntInf)
                  in
                    if IntInf.> (hNext, IntInf.* (maxAtoms, IntInf.fromInt 8)) then
                      ChemError.fail (ChemError.LimitExceeded, "INCHI-MAX-ATOMS",
                        "InChI formula hydrogen count exceeds limits")
                    else parseElems (i2, acc, hNext, heavyPerCopy)
                  end
                else parseElems (i2, (z, cnt) :: acc, hCountInf, IntInf.+ (heavyPerCopy, cntInf))
              end
          end
      val (heavyPairs, hCntInf, heavyPerCopy) = parseElems (i0, [], IntInf.fromInt 0, IntInf.fromInt 0)
    in
      case heavyPairs of
        [] =>
          let
            val () =
              if IntInf.> (hCntInf, maxAtoms) then
                ChemError.fail (ChemError.LimitExceeded, "INCHI-MAX-ATOMS",
                  "InChI pure-hydrogen atom count exceeds maxAtoms")
              else ()
            val hCnt = IntInf.toInt hCntInf
            val pureH = if hCnt > 0 then [(1, hCnt)] else []
            val est = IntInf.* (multInf, hCntInf)
          in
            (mult, pureH, 0, est)
          end
      | _ => (mult, heavyPairs, IntInf.toInt hCntInf, IntInf.* (multInf, heavyPerCopy))
    end

  fun expandMultipliedSegments (s : string, maxSegs : int) : string list =
    let
      val segs = String.fields (fn c => c = #";") s
      val maxInf = IntInf.fromInt maxSegs
      fun expandAll ([], _, acc) = List.concat (List.rev acc)
        | expandAll (seg :: rest, totalSegs, acc) =
            let
              val t = trim seg
              val len = String.size t
            in
              if len > 0 andalso isDigit (String.sub (t, 0)) then
                let val (mInf, i1) = parseUintInfFrom (t, 0)
                in
                  if i1 < len andalso String.sub (t, i1) = #"*" then
                    let
                      val () =
                        if IntInf.<= (mInf, IntInf.fromInt 0) then
                          ChemError.fail (ChemError.Syntax, "INCHI-SEG-MULT",
                            "zero component multiplier in InChI layer")
                        else ()
                      val newTotal = IntInf.+ (totalSegs, mInf)
                      val () =
                        if IntInf.> (newTotal, maxInf) then
                          ChemError.fail (ChemError.LimitExceeded, "INCHI-MAX-SEGMENTS",
                            "InChI component multiplier exceeds limits")
                        else ()
                      val m = IntInf.toInt mInf
                      val body = String.substring (t, i1 + 1, len - i1 - 1)
                    in
                      expandAll (rest, newTotal, List.tabulate (m, fn _ => body) :: acc)
                    end
                  else
                    let val newTotal = IntInf.+ (totalSegs, IntInf.fromInt 1)
                    in
                      if IntInf.> (newTotal, maxInf) then
                        ChemError.fail (ChemError.LimitExceeded, "INCHI-MAX-SEGMENTS",
                          "InChI segment count exceeds limits")
                      else expandAll (rest, newTotal, [t] :: acc)
                    end
                end
              else
                let val newTotal = IntInf.+ (totalSegs, IntInf.fromInt 1)
                in
                  if IntInf.> (newTotal, maxInf) then
                    ChemError.fail (ChemError.LimitExceeded, "INCHI-MAX-SEGMENTS",
                      "InChI segment count exceeds limits")
                  else expandAll (rest, newTotal, [t] :: acc)
                end
            end
    in
      expandAll (segs, IntInf.fromInt 0, [])
    end

  fun parseConnectivityComp (cStr : string, numAtoms : int, maxDepth : int, maxBonds : int) : (int * int) list =
    let
      val s = trim cStr
      val len = String.size s
      val edges = ref ([] : (int * int) list)
      val edgeCount = ref 0
      val adjSeen : int list array = Array.array (numAtoms + 1, [])
      val stack : int list ref = ref []

      fun addEdge (u1 : int, v1 : int) =
        if u1 < 1 orelse u1 > numAtoms orelse v1 < 1 orelse v1 > numAtoms orelse u1 = v1 then
          ChemError.fail (ChemError.Syntax, "INCHI-CONN-IDX",
            "InChI connectivity atom index out of range")
        else
          let
            val a = Int.min (u1, v1)
            val b = Int.max (u1, v1)
          in
            if List.exists (fn y => y = b) (Array.sub (adjSeen, a)) then ()
            else if !edgeCount >= maxBonds then
              ChemError.fail (ChemError.LimitExceeded, "INCHI-MAX-BONDS",
                "InChI connectivity edge count exceeds maxBonds")
            else
              (Array.update (adjSeen, a, b :: Array.sub (adjSeen, a));
               edgeCount := !edgeCount + 1;
               edges := (a, b) :: !edges)
          end

      fun step (i : int, curr : int option, depth : int) : unit =
        if i >= len then
          if not (List.null (!stack)) then
            ChemError.fail (ChemError.Syntax, "INCHI-CONN-PAREN", "unclosed '(' in /c layer")
          else ()
        else
          let val c = String.sub (s, i)
          in
            if c = #"-" then step (i + 1, curr, depth)
            else if c = #"(" then
              (case curr of
                 NONE => ChemError.fail (ChemError.Syntax, "INCHI-CONN-PAREN", "unexpected '(' in /c")
               | SOME u =>
                   if depth >= maxDepth then
                     ChemError.fail (ChemError.LimitExceeded, "INCHI-DEPTH",
                       "InChI /c branch depth exceeds maxSmilesBranchDepth")
                   else (stack := u :: !stack; step (i + 1, SOME u, depth + 1)))
            else if c = #"," then
              (case !stack of
                 [] => ChemError.fail (ChemError.Syntax, "INCHI-CONN-COMMA", "',' outside '(...)' in /c")
               | top :: _ => step (i + 1, SOME top, depth))
            else if c = #")" then
              (case !stack of
                 [] => ChemError.fail (ChemError.Syntax, "INCHI-CONN-RPAREN", "unmatched ')' in /c")
               | top :: rest => (stack := rest; step (i + 1, SOME top, depth - 1)))
            else if isDigit c then
              let val (num, nextI) = parseUintFrom (s, i)
              in
                (case curr of
                   NONE => ()
                 | SOME prev => addEdge (prev, num));
                step (nextI, SOME num, depth)
              end
            else
              ChemError.fail (ChemError.Syntax, "INCHI-CONN-CHAR",
                "unexpected character '" ^ String.str c ^ "' in /c layer")
          end
    in
      if s <> "" then step (0, NONE, 0) else ();
      List.rev (!edges)
    end

  fun parseExactUint (s : string, code : string, ctx : string) : int =
    let
      val n = String.size s
      val (v, endI) = parseUintFrom (s, 0)
    in
      if n = 0 orelse endI <> n then
        ChemError.fail (ChemError.Syntax, code, "invalid unsigned integer '" ^ s ^ "' in " ^ ctx)
      else v
    end

  fun parseAtomListSpec (spec : string, numAtoms : int) : int list =
    let
      val parts = String.fields (fn c => c = #",") spec
      fun expandPart p =
        case String.fields (fn c => c = #"-") p of
          [aStr] =>
            let val a = parseExactUint (aStr, "INCHI-H-IDX", "/h atom index")
            in
              if a >= 1 andalso a <= numAtoms then [a]
              else ChemError.fail (ChemError.Syntax, "INCHI-H-IDX", "atom index out of range in /h")
            end
        | [aStr, bStr] =>
            let
              val a = parseExactUint (aStr, "INCHI-H-RNG", "/h range start")
              val b = parseExactUint (bStr, "INCHI-H-RNG", "/h range end")
            in
              if a >= 1 andalso a <= b andalso b <= numAtoms then
                List.tabulate (b - a + 1, fn k => a + k)
              else ChemError.fail (ChemError.Syntax, "INCHI-H-RNG", "atom range out of range in /h")
            end
        | _ => ChemError.fail (ChemError.Syntax, "INCHI-H-FMT", "malformed range in /h")
    in
      List.concat (List.map expandPart parts)
    end

  type mobile_h_group = {
    hCount : int,
    charge : int,
    atoms : int list
  }

  fun parseHydrogenComp (hStr : string, numAtoms : int) : int array * mobile_h_group list =
    let
      val s = trim hStr
      val len = String.size s
      val fixedH = Array.array (numAtoms + 1, 0)
      val mobile = ref ([] : mobile_h_group list)

      (* Split top-level commas outside (...) *)
      fun splitTopCommas () =
        let
          fun lp (i, paren, start, acc) =
            if i >= len then
              let val last = String.substring (s, start, len - start)
              in List.rev (if last = "" then acc else last :: acc)
              end
            else
              let val c = String.sub (s, i)
              in
                if c = #"(" then lp (i + 1, paren + 1, start, acc)
                else if c = #")" then lp (i + 1, Int.max (0, paren - 1), start, acc)
                else if c = #"," andalso paren = 0 then
                  lp (i + 1, 0, i + 1, String.substring (s, start, i - start) :: acc)
                else lp (i + 1, paren, start, acc)
              end
        in
          if s = "" then [] else lp (0, 0, 0, [])
        end

      fun findHChar (str : string, i : int) : int option =
        if i >= String.size str then NONE
        else if String.sub (str, i) = #"H" then SOME i
        else findHChar (str, i + 1)

      fun processItems ([], pending) =
            (case pending of
               [] => ()
             | p :: _ => ChemError.fail (ChemError.Syntax, "INCHI-H-SPEC",
                 "missing 'H' in /h item " ^ p))
        | processItems (rawItem :: rest, pending) =
            let val item = trim rawItem
            in
              if item = "" then processItems (rest, pending)
              else if String.isPrefix "(" item andalso String.isSuffix ")" item then
                let
                  val () =
                    case pending of
                      [] => ()
                    | p :: _ => ChemError.fail (ChemError.Syntax, "INCHI-H-SPEC",
                        "missing 'H' in /h item " ^ p)
                  val inner = String.substring (item, 1, String.size item - 2)
                  val parts = String.fields (fn c => c = #",") inner
                in
                  case parts of
                    hdr :: atomStrs =>
                      let
                        val hLen = String.size hdr
                        val () =
                          if hLen = 0 orelse String.sub (hdr, 0) <> #"H" then
                            ChemError.fail (ChemError.Syntax, "INCHI-MOB-H", "invalid mobile-H group " ^ item)
                          else ()
                        val (cnt, i1) =
                          if hLen > 1 andalso isDigit (String.sub (hdr, 1)) then parseUintFrom (hdr, 1)
                          else (1, 1)
                        val chg =
                          if i1 < hLen then
                            if String.sub (hdr, i1) = #"-" then ~1
                            else if String.sub (hdr, i1) = #"+" then 1
                            else 0
                          else 0
                        val atoms = List.concat (List.map (fn x => parseAtomListSpec (x, numAtoms)) atomStrs)
                      in
                        mobile := {hCount = cnt, charge = chg, atoms = atoms} :: !mobile;
                        processItems (rest, [])
                      end
                  | [] => processItems (rest, [])
                end
              else
                case findHChar (item, 0) of
                  NONE => processItems (rest, item :: pending)
                | SOME hIdx =>
                    let
                      val tailAtomSpec = String.substring (item, 0, hIdx)
                      val allAtomSpecs = List.rev (tailAtomSpec :: pending)
                      val atomSpec = String.concatWith "," allAtomSpecs
                      val hCnt =
                        if hIdx + 1 < String.size item then
                          let
                            val cntStr = String.substring (item, hIdx + 1, String.size item - hIdx - 1)
                            val cVal = parseExactUint (cntStr, "INCHI-H-CNT", "/h hydrogen count")
                          in
                            if cVal < 1 orelse cVal > 64 then
                              ChemError.fail (ChemError.Syntax, "INCHI-H-CNT",
                                "invalid hydrogen count in /h item " ^ item)
                            else cVal
                          end
                        else 1
                      val atoms = parseAtomListSpec (atomSpec, numAtoms)
                    in
                      List.app (fn a => Array.update (fixedH, a, Array.sub (fixedH, a) + hCnt)) atoms;
                      processItems (rest, [])
                    end
            end

      val () = processItems (splitTopCommas (), [])
    in
      (fixedH, List.rev (!mobile))
    end

  fun parse (raw : string) : ChemMol.t =
    let
      val lim = ChemLimits.defaults
      val s = trim (stripUtf8Bom raw)
      val () =
        if IntInf.> (IntInf.fromInt (String.size s), #maxInputBytes lim) then
          ChemError.fail (ChemError.LimitExceeded, "INCHI-INPUT", "InChI input exceeds maxInputBytes")
        else ()
      val rest =
        if String.isPrefix "InChI=1S/" s then String.substring (s, 9, String.size s - 9)
        else if String.isPrefix "InChI=1/" s then String.substring (s, 8, String.size s - 8)
        else ChemError.fail (ChemError.Syntax, "INCHI-PREFIX",
               "InChI must start with 'InChI=1S/' or 'InChI=1/'")
      val segs = String.fields (fn c => c = #"/") rest
      val formulaSeg = hd segs
      val tailSegs = tl segs

      (* Parse main layers, plus /i isotopic sublayers and fixed-H /f/h override *)
      val connLayer = ref ""
      val hLayer = ref ""
      val qLayer = ref ""
      val pLayer = ref ""
      val bLayer = ref ""
      val tLayer = ref ""
      val mLayer = ref ""
      val sLayer = ref ""
      val iLayer = ref ""
      val ihLayer = ref ""

      fun collectLayers ([], _, _) = ()
        | collectLayers (seg :: ss, inFixed, inIso) =
            if seg = "" then collectLayers (ss, inFixed, inIso)
            else
              let val tag = String.sub (seg, 0)
                  val body = String.substring (seg, 1, String.size seg - 1)
              in
                if tag = #"r" then () (* stop before reconnected metal layer *)
                else if tag = #"f" then collectLayers (ss, true, false)
                else if inFixed then
                  (if tag = #"h" then hLayer := body else ();
                   collectLayers (ss, true, false))
                else if inIso then
                  (if tag = #"h" then ihLayer := body
                   else if tag = #"b" andalso !bLayer = "" then bLayer := body
                   else if tag = #"t" andalso !tLayer = "" then tLayer := body
                   else if tag = #"m" andalso !mLayer = "" then mLayer := body
                   else if tag = #"s" andalso !sLayer = "" then sLayer := body
                   else ();
                   collectLayers (ss, false, true))
                else
                  (case tag of
                     #"c" => (connLayer := body; collectLayers (ss, false, false))
                   | #"h" => (hLayer := body; collectLayers (ss, false, false))
                   | #"q" => (qLayer := body; collectLayers (ss, false, false))
                   | #"p" => (pLayer := body; collectLayers (ss, false, false))
                   | #"b" => (bLayer := body; collectLayers (ss, false, false))
                   | #"t" => (tLayer := body; collectLayers (ss, false, false))
                   | #"m" => (mLayer := body; collectLayers (ss, false, false))
                   | #"s" => (sLayer := body; collectLayers (ss, false, false))
                   | #"i" => (iLayer := body; collectLayers (ss, false, true))
                   | _ => collectLayers (ss, false, false))
              end
      val () = collectLayers (tailSegs, false, false)

      (* Pre-validate formula atom and component counts in IntInf before any List.tabulate *)
      val maxAtomsInf = IntInf.fromInt (#maxAtoms lim)
      val rawFormComps = String.fields (fn c => c = #".") formulaSeg
      val parsedFormComps = List.map (fn fc => parseFormulaComponentCounts (fc, maxAtomsInf)) rawFormComps
      val totalAtomsEstInf =
        List.foldl (fn ((_, _, _, est), acc) =>
          let val s = IntInf.+ (acc, est)
          in
            if IntInf.> (s, maxAtomsInf) then
              ChemError.fail (ChemError.LimitExceeded, "INCHI-MAX-ATOMS",
                "InChI atom count exceeds maxAtoms")
            else s
          end) (IntInf.fromInt 0) parsedFormComps
      val totalCompsEstInf =
        List.foldl (fn ((mult, _, _, _), acc) =>
          let val s = IntInf.+ (acc, IntInf.fromInt mult)
          in
            if IntInf.> (s, maxAtomsInf) then
              ChemError.fail (ChemError.LimitExceeded, "INCHI-MAX-ATOMS",
                "InChI component count exceeds maxAtoms")
            else s
          end) (IntInf.fromInt 0) parsedFormComps
      val () = ignore totalAtomsEstInf
      val () = ignore totalCompsEstInf

      val compAtomsList : (int list * int) list =
        List.concat (List.map (fn (mult, pairs, compH, _) =>
          let
            val atomZs = List.concat (List.map (fn (z, c) => List.tabulate (c, fn _ => z)) pairs)
          in
            List.tabulate (mult, fn _ => (atomZs, compH))
          end) parsedFormComps)

      val numComps = List.length compAtomsList
      val maxSegs = Int.max (numComps, #maxAtoms lim)

      val connComps = Vector.fromList (if !connLayer = "" then [] else expandMultipliedSegments (!connLayer, maxSegs))
      val hComps = Vector.fromList (if !hLayer = "" then [] else expandMultipliedSegments (!hLayer, maxSegs))
      val qComps = Vector.fromList (if !qLayer = "" then [] else expandMultipliedSegments (!qLayer, maxSegs))
      val pComps = Vector.fromList (if !pLayer = "" then [] else expandMultipliedSegments (!pLayer, maxSegs))
      val bComps = Vector.fromList (if !bLayer = "" then [] else expandMultipliedSegments (!bLayer, maxSegs))
      val tComps = Vector.fromList (if !tLayer = "" then [] else expandMultipliedSegments (!tLayer, maxSegs))
      val mComps = Vector.fromList (if !mLayer = "" then [] else expandMultipliedSegments (!mLayer, maxSegs))
      val sComps = Vector.fromList (if !sLayer = "" then [] else expandMultipliedSegments (!sLayer, maxSegs))
      val iComps = Vector.fromList (if !iLayer = "" then [] else expandMultipliedSegments (!iLayer, maxSegs))
      val ihComps = Vector.fromList (if !ihLayer = "" then [] else expandMultipliedSegments (!ihLayer, maxSegs))

      fun nthOrEmpty (xs : string vector, k : int) : string =
        if k >= 0 andalso k < Vector.length xs then Vector.sub (xs, k) else ""

      val bld = ChemMol.Builder.new ()
      val totalBondsRef = ref 0

      (* Per-component build *)
      fun buildComponent (compIdx : int, (atomZs : int list, formulaTotalH : int),
                          (globalOff : int, stereoGrpAtoms : int list)) =
        let
          val n = List.length atomZs
          val zArr = Vector.fromList atomZs
          val remBonds = Int.max (0, #maxBonds lim - !totalBondsRef)
          val edges = parseConnectivityComp (nthOrEmpty (connComps, compIdx), n, #maxSmilesBranchDepth lim, remBonds)
          val () =
            if !totalBondsRef + List.length edges > #maxBonds lim then
              ChemError.fail (ChemError.LimitExceeded, "INCHI-MAX-BONDS", "exceeded maxBonds")
            else totalBondsRef := !totalBondsRef + List.length edges

          val (fixedH, mobGroups) = parseHydrogenComp (nthOrEmpty (hComps, compIdx), n)
          val qComp =
            let val qs = trim (nthOrEmpty (qComps, compIdx))
            in if qs = "" then 0 else #1 (parseSignedFrom (qs, 0))
            end
          val pComp =
            let val ps = trim (nthOrEmpty (pComps, compIdx))
            in if ps = "" then 0 else #1 (parseSignedFrom (ps, 0))
            end

          val adj : int list array = Array.array (n + 1, [])
          val () =
            List.app (fn (u, v) =>
              (Array.update (adj, u, v :: Array.sub (adj, u));
               Array.update (adj, v, u :: Array.sub (adj, v)))) edges
          val deg = Array.tabulate (n + 1, fn u => if u = 0 then 0 else List.length (Array.sub (adj, u)))

          (* Distribute mobile-H counts *)
          val hArr = Array.tabulate (n + 1, fn u => if u = 0 then 0 else Array.sub (fixedH, u))
          val qArr = Array.array (n + 1, 0)
          val () =
            List.app (fn {hCount, charge, atoms} =>
              let
                fun addHs (0, _) = ()
                  | addHs (rem, []) = ()
                  | addHs (rem, a :: rest) =
                      let
                        val curH = Array.sub (hArr, a)
                        val z = Vector.sub (zArr, a - 1)
                        val defV = case ChemElement.defaultValences z of v :: _ => v | [] => 2
                        val cap = Int.max (0, defV - Array.sub (deg, a) - curH)
                      in
                        if cap > 0 then
                          (Array.update (hArr, a, curH + 1);
                           addHs (rem - 1, rest @ [a]))
                        else addHs (rem, rest)
                      end
              in
                addHs (hCount, atoms);
                if charge <> 0 andalso not (List.null atoms) then
                  let val target = List.last atoms
                  in Array.update (qArr, target, Array.sub (qArr, target) + charge)
                  end
                else ()
              end) mobGroups

          (* If pure H component (e.g. H2) and /h didn't set hArr, account for bonds *)
          val () =
            if n = 1 andalso Vector.sub (zArr, 0) = 1 andalso formulaTotalH = 0 then ()
            else ()

          (* Apply component /q charge if not already assigned via mobile-H *)
          val curQSum = Array.foldl op+ 0 qArr
          val remQ = qComp - curQSum
          val () =
            if remQ = 0 then ()
            else if n = 1 then Array.update (qArr, 1, Array.sub (qArr, 1) + remQ)
            else
              (* Assign charge to atom with largest valence mismatch or heteroatom *)
              let
                fun scoreForCharge a =
                  let
                    val z = Vector.sub (zArr, a - 1)
                    val d = Array.sub (deg, a)
                    val h = Array.sub (hArr, a)
                    val defV = case ChemElement.defaultValences z of v :: _ => v | [] => 1
                    val diff = (d + h) - defV
                  in
                    if remQ > 0 then
                      (if diff > 0 then 100 else 0) + (if z = 7 orelse z = 15 orelse z = 16 then 20 else 0)
                    else
                      (if diff < 0 then 100 else 0) + (if z = 8 orelse z = 16 orelse z = 7 then 20 else 0)
                  end
                val bestA =
                  let
                    fun lp (a, best, bestS) =
                      if a > n then best
                      else
                        let val sc = scoreForCharge a
                        in if sc > bestS then lp (a + 1, a, sc) else lp (a + 1, best, bestS)
                        end
                  in lp (1, 1, ~1000)
                  end
              in
                Array.update (qArr, bestA, Array.sub (qArr, bestA) + remQ)
              end

          (* Apply component /p protonation (adds pComp H+ or removes -pComp H+) *)
          val () =
            let
              val maxProt = Int.max (16, 4 * n)
              val () =
                if Int.abs pComp > maxProt then
                  ChemError.fail (ChemError.Valence, "INCHI-PROT",
                    "InChI /p protonation magnitude exceeds allowed valence bound")
                else ()
              fun applyProt p =
                if p = 0 then ()
                else if p > 0 then
                  let
                    fun findBase a =
                      if a > n then 1
                      else
                        let
                          val z = Vector.sub (zArr, a - 1)
                          val q = Array.sub (qArr, a)
                        in
                          if q < 0 then a
                          else if z = 7 orelse z = 8 orelse z = 16 then a
                          else findBase (a + 1)
                        end
                    val target = findBase 1
                  in
                    Array.update (qArr, target, Array.sub (qArr, target) + 1);
                    if not (n = 1 andalso Vector.sub (zArr, 0) = 1) then
                      Array.update (hArr, target, Array.sub (hArr, target) + 1)
                    else ();
                    applyProt (p - 1)
                  end
                else
                  let
                    fun findAcid (a, best, bestSc) =
                      if a > n then best
                      else
                        let
                          val z = Vector.sub (zArr, a - 1)
                          val h = Array.sub (hArr, a)
                          val sc =
                            if h <= 0 then ~100
                            else if z = 8 orelse z = 16 then 30
                            else if z = 7 then 20
                            else 1
                        in
                          if sc > bestSc then findAcid (a + 1, a, sc)
                          else findAcid (a + 1, best, bestSc)
                        end
                    val target = findAcid (1, 1, ~100)
                  in
                    Array.update (qArr, target, Array.sub (qArr, target) - 1);
                    if Array.sub (hArr, target) > 0 then
                      Array.update (hArr, target, Array.sub (hArr, target) - 1)
                    else ();
                    applyProt (p + 1)
                  end
            in
              applyProt pComp
            end

          (* Normalize nitro / N-oxide to [N+]-[O-] so valence passes ChemPerceive.sanitize *)
          val () =
            let
              fun fixNitro a =
                if a > n then ()
                else
                  let
                    val z = Vector.sub (zArr, a - 1)
                    val q = Array.sub (qArr, a)
                    val d = Array.sub (deg, a)
                    val h = Array.sub (hArr, a)
                  in
                    if z = 7 andalso q = 0 andalso h = 0 andalso d >= 3 then
                      let
                        val termO =
                          List.find (fn nbr =>
                            Vector.sub (zArr, nbr - 1) = 8 andalso Array.sub (deg, nbr) = 1
                            andalso Array.sub (hArr, nbr) = 0 andalso Array.sub (qArr, nbr) = 0)
                            (Array.sub (adj, a))
                      in
                        case termO of
                          SOME oAtom =>
                            (Array.update (qArr, a, 1);
                             Array.update (qArr, oAtom, ~1))
                        | NONE => ()
                      end
                    else ();
                    fixNitro (a + 1)
                  end
            in
              fixNitro 1
            end

          (* Compute target valence deficit per atom *)
          fun targetValFor (a : int) : int =
            let
              val z = Vector.sub (zArr, a - 1)
              val q = Array.sub (qArr, a)
              val d = Array.sub (deg, a)
              val h = Array.sub (hArr, a)
              val used = d + h
              val defVals = ChemElement.defaultValences z
              val adjVals =
                if z = 6 orelse z = 14 then List.map (fn v => Int.max (0, v - Int.abs q)) defVals
                else if z = 7 orelse z = 8 orelse z = 9 orelse z = 15 orelse z = 16
                        orelse z = 17 orelse z = 33 orelse z = 34 orelse z = 35 orelse z = 53 then
                  List.map (fn v => Int.max (0, v + q)) defVals
                else defVals
              fun pick [] = used
                | pick (v :: vs) = if used <= v then v else pick vs
            in
              pick adjVals
            end

          val deficit = Array.tabulate (n + 1, fn a =>
            if a = 0 then 0
            else Int.max (0, targetValFor a - Array.sub (deg, a) - Array.sub (hArr, a)))

          val m = List.length edges
          val edgeArr = Vector.fromList edges
          val edgeOrder = Array.array (m, 1)

          (* Step 1: Forced multiple bonds (terminal heteroatoms / unique capacity) *)
          val () =
            let
              fun propagate () =
                let
                  val changed = ref false
                  fun checkEdge eIdx =
                    if eIdx >= m then ()
                    else
                      let
                        val (u, v) = Vector.sub (edgeArr, eIdx)
                        val du = Array.sub (deficit, u)
                        val dv = Array.sub (deficit, v)
                      in
                        if du > 0 andalso dv > 0 then
                          let
                            val uEligible = List.length (List.filter (fn x => Array.sub (deficit, x) > 0) (Array.sub (adj, u)))
                            val vEligible = List.length (List.filter (fn x => Array.sub (deficit, x) > 0) (Array.sub (adj, v)))
                            val deg1Term = Array.sub (deg, u) = 1 orelse Array.sub (deg, v) = 1
                          in
                            if deg1Term orelse uEligible = 1 orelse vEligible = 1 then
                              let
                                val cur = Array.sub (edgeOrder, eIdx)
                                val add = Int.min (3 - cur, Int.min (du, dv))
                              in
                                if add > 0 then
                                  (Array.update (edgeOrder, eIdx, cur + add);
                                   Array.update (deficit, u, du - add);
                                   Array.update (deficit, v, dv - add);
                                   changed := true)
                                else ()
                              end
                            else ()
                          end
                        else ();
                        checkEdge (eIdx + 1)
                      end
                  val () = checkEdge 0
                in
                  if !changed then propagate () else ()
                end
            in
              propagate ()
            end

          (* Step 2: Blossom matching on remaining deficits (handles double bonds, conjugated & aromatic rings) *)
          val () =
            let
              fun matchLoop pass =
                if pass >= 2 then ()
                else
                  let
                    val activeToDense = Array.array (n + 1, ~1)
                    val k = ref 0
                    fun markA a =
                      if a > n then ()
                      else
                        (if Array.sub (deficit, a) > 0 then
                           (Array.update (activeToDense, a, !k); k := !k + 1)
                         else ();
                         markA (a + 1))
                    val () = markA 1
                  in
                    if !k < 2 then ()
                    else
                      let
                        val subEdges = DynArray.new (m, (0, 0))
                        val subOrig = DynArray.new (m, 0)
                        fun addE eIdx =
                          if eIdx >= m then ()
                          else
                            let
                              val (u, v) = Vector.sub (edgeArr, eIdx)
                              val du = Array.sub (activeToDense, u)
                              val dv = Array.sub (activeToDense, v)
                            in
                              if du >= 0 andalso dv >= 0 andalso Array.sub (edgeOrder, eIdx) < 3 then
                                (DynArray.push (subEdges, (du, dv));
                                 DynArray.push (subOrig, eIdx))
                              else ();
                              addE (eIdx + 1)
                            end
                        val () = addE 0
                      in
                        if DynArray.length subEdges = 0 then ()
                        else
                          let
                            val csr = GraphCsr.fromEdgesUnweighted {
                              direction = GraphCsr.Undirected,
                              nodeCount = !k,
                              edges = DynArray.toList subEdges
                            }
                            val res = GraphMatch.blossomCardinality (GraphCsr.fullView csr)
                          in
                            List.app (fn se =>
                              let
                                val eIdx = DynArray.sub (subOrig, se)
                                val (u, v) = Vector.sub (edgeArr, eIdx)
                              in
                                Array.update (edgeOrder, eIdx, Array.sub (edgeOrder, eIdx) + 1);
                                Array.update (deficit, u, Array.sub (deficit, u) - 1);
                                Array.update (deficit, v, Array.sub (deficit, v) - 1)
                              end) (#edges res);
                            if not (List.null (#edges res)) then matchLoop (pass + 1) else ()
                          end
                      end
                  end
            in
              matchLoop 0
            end

          (* Isotopes /i and /i/h *)
          val isoArr = Array.array (n + 1, NONE : int option)
          val deutArr = Array.array (n + 1, 0)
          val tritArr = Array.array (n + 1, 0)
          val () =
            let val isStr = trim (nthOrEmpty (iComps, compIdx))
            in
              if isStr = "" then ()
              else
                List.app (fn item0 =>
                  let val item = trim item0
                  in
                    if item = "" then ()
                    else
                      let
                        val (a, i1) = parseUintFrom (item, 0)
                        val itemLen = String.size item
                        fun parseSpec pos =
                          if pos >= itemLen then ()
                          else
                            let val c = String.sub (item, pos)
                            in
                              if c = #"+" orelse c = #"-" then
                                let
                                  val (delta, nextPos) = parseSignedFrom (item, pos)
                                  val z = Vector.sub (zArr, a - 1)
                                  val massNum = stdAtomicMassInt z + delta
                                in
                                  if massNum < 1 then
                                    ChemError.fail (ChemError.Valence, "INCHI-ISO",
                                      "InChI /i isotope shift yields non-positive mass number")
                                  else
                                    (Array.update (isoArr, a, SOME massNum);
                                     parseSpec nextPos)
                                end
                              else if c = #"D" then
                                let
                                  val (cnt, nextPos) =
                                    if pos + 1 < itemLen andalso isDigit (String.sub (item, pos + 1)) then
                                      parseUintFrom (item, pos + 1)
                                    else (1, pos + 1)
                                in
                                  Array.update (deutArr, a, Array.sub (deutArr, a) + cnt);
                                  parseSpec nextPos
                                end
                              else if c = #"T" then
                                let
                                  val (cnt, nextPos) =
                                    if pos + 1 < itemLen andalso isDigit (String.sub (item, pos + 1)) then
                                      parseUintFrom (item, pos + 1)
                                    else (1, pos + 1)
                                in
                                  Array.update (tritArr, a, Array.sub (tritArr, a) + cnt);
                                  parseSpec nextPos
                                end
                              else if c = #"H" then
                                let
                                  val (_, nextPos) =
                                    if pos + 1 < itemLen andalso isDigit (String.sub (item, pos + 1)) then
                                      parseUintFrom (item, pos + 1)
                                    else (1, pos + 1)
                                in
                                  parseSpec nextPos
                                end
                              else parseSpec (pos + 1)
                            end
                      in
                        if a >= 1 andalso a <= n andalso i1 < itemLen then parseSpec i1
                        else ()
                      end
                  end) (String.fields (fn c => c = #",") isStr)
            end

          (* Isotopic exchangeable/attached hydrogens /i/h (e.g. /i/hD2, /i/hD, /i/h1D) *)
          val () =
            let
              val ihStr = trim (nthOrEmpty (ihComps, compIdx))
              fun availH a = Int.max (0, Array.sub (hArr, a) - Array.sub (deutArr, a) - Array.sub (tritArr, a))
              val mobAtomSet = List.concat (List.map #atoms mobGroups)
              fun distributeIso (isTrit : bool, count : int, candAtoms : int list) : int =
                let
                  fun addOne (rem, []) = rem
                    | addOne (0, _) = 0
                    | addOne (rem, a :: rest) =
                        if availH a > 0 then
                          (if isTrit then Array.update (tritArr, a, Array.sub (tritArr, a) + 1)
                           else Array.update (deutArr, a, Array.sub (deutArr, a) + 1);
                           addOne (rem - 1, rest @ [a]))
                        else addOne (rem, rest)
                in
                  addOne (count, candAtoms)
                end
              fun allCompAtomsByPref () =
                let
                  val allA = List.tabulate (n, fn k => k + 1)
                  val hetero = List.filter (fn a =>
                    let val z = Vector.sub (zArr, a - 1)
                    in z = 8 orelse z = 7 orelse z = 16
                    end) allA
                  val rest = List.filter (fn a =>
                    let val z = Vector.sub (zArr, a - 1)
                    in z <> 8 andalso z <> 7 andalso z <> 16
                    end) allA
                in
                  mobAtomSet @ hetero @ rest
                end
            in
              if ihStr = "" then ()
              else
                let
                  val ihLen = String.size ihStr
                  fun splitTopCommas () =
                    let
                      fun lp (i, paren, start, acc) =
                        if i >= ihLen then
                          let val last = String.substring (ihStr, start, ihLen - start)
                          in List.rev (if last = "" then acc else last :: acc)
                          end
                        else
                          let val c = String.sub (ihStr, i)
                          in
                            if c = #"(" then lp (i + 1, paren + 1, start, acc)
                            else if c = #")" then lp (i + 1, Int.max (0, paren - 1), start, acc)
                            else if c = #"," andalso paren = 0 then
                              lp (i + 1, 0, i + 1, String.substring (ihStr, start, i - start) :: acc)
                            else lp (i + 1, paren, start, acc)
                          end
                    in
                      lp (0, 0, 0, [])
                    end
                  fun parseDTLoop (str : string, pos : int, cands : int list) : unit =
                    if pos >= String.size str then ()
                    else
                      let val c = String.sub (str, pos)
                      in
                        if c = #"D" orelse c = #"T" then
                          let
                            val (cnt, nextPos) =
                              if pos + 1 < String.size str andalso isDigit (String.sub (str, pos + 1)) then
                                parseUintFrom (str, pos + 1)
                              else (1, pos + 1)
                          in
                            ignore (distributeIso (c = #"T", cnt, cands));
                            parseDTLoop (str, nextPos, cands)
                          end
                        else if c = #"H" then
                          let
                            val (_, nextPos) =
                              if pos + 1 < String.size str andalso isDigit (String.sub (str, pos + 1)) then
                                parseUintFrom (str, pos + 1)
                              else (1, pos + 1)
                          in
                            parseDTLoop (str, nextPos, cands)
                          end
                        else parseDTLoop (str, pos + 1, cands)
                      end
                  fun handleIhItem rawItem =
                    let val item = trim rawItem
                    in
                      if item = "" then ()
                      else if String.isPrefix "(" item andalso String.isSuffix ")" item then
                        let
                          val inner = String.substring (item, 1, String.size item - 2)
                          val parts = String.fields (fn c => c = #",") inner
                        in
                          case parts of
                            hdr :: atomStrs =>
                              let val atoms = List.concat (List.map (fn x => parseAtomListSpec (x, n)) atomStrs)
                              in parseDTLoop (hdr, 0, atoms)
                              end
                          | [] => ()
                        end
                      else
                        let
                          fun findFirstDT i =
                            if i >= String.size item then NONE
                            else
                              let val c = String.sub (item, i)
                              in if c = #"D" orelse c = #"T" orelse c = #"H" then SOME i
                                 else findFirstDT (i + 1)
                              end
                        in
                          case findFirstDT 0 of
                            NONE => ()
                          | SOME 0 => parseDTLoop (item, 0, allCompAtomsByPref ())
                          | SOME dtIdx =>
                              let
                                val spec = String.substring (item, 0, dtIdx)
                                val atoms = parseAtomListSpec (spec, n)
                              in
                                parseDTLoop (item, dtIdx, atoms)
                              end
                        end
                    end
                in
                  List.app handleIhItem (splitTopCommas ())
                end
            end

          fun remExplicitH (a : int) : int =
            let
              val isoUsed = Int.min (Array.sub (hArr, a), Array.sub (deutArr, a) + Array.sub (tritArr, a))
            in
              Int.max (0, Array.sub (hArr, a) - isoUsed)
            end

          (* Create atoms in Builder (recording their ChemMol atom_id = globalOff + a - 1) *)
          val () =
            let
              fun addA a =
                if a > n then ()
                else
                  let
                    val z = Vector.sub (zArr, a - 1)
                    val at : ChemMol.atom = {
                      atomicNum = z,
                      formalCharge = Array.sub (qArr, a),
                      isotope = Array.sub (isoArr, a),
                      explicitH = remExplicitH a,
                      implicitH = 0,
                      radicals = 0,
                      aromatic = false,
                      hybridization = ChemMol.HybUnspecified,
                      stereo = ChemMol.AtomStereoNone,
                      cip = NONE,
                      atomMap = NONE,
                      props = []
                    }
                  in
                    ignore (ChemMol.Builder.addAtom (bld, at));
                    addA (a + 1)
                  end
            in
              addA 1
            end

          (* Double-bond stereo /b *)
          val adjEdgeIdx : (int * int) list array = Array.array (n + 1, [])
          val () =
            let
              fun buildAdjEdge eIdx =
                if eIdx >= m then ()
                else
                  let val (eu, ev) = Vector.sub (edgeArr, eIdx)
                  in
                    Array.update (adjEdgeIdx, eu, (ev, eIdx) :: Array.sub (adjEdgeIdx, eu));
                    Array.update (adjEdgeIdx, ev, (eu, eIdx) :: Array.sub (adjEdgeIdx, ev));
                    buildAdjEdge (eIdx + 1)
                  end
            in
              buildAdjEdge 0
            end
          val edgeStereo = Array.array (m, (ChemMol.BondStereoNone, NONE : (int * int) option))
          val () =
            let val bStr = trim (nthOrEmpty (bComps, compIdx))
            in
              if bStr = "" then ()
              else
                List.app (fn item0 =>
                  let val item = trim item0
                  in
                    if item = "" then ()
                    else
                      let
                        val (u, i1) = parseUintFrom (item, 0)
                        val i2 = if i1 < String.size item andalso String.sub (item, i1) = #"-" then i1 + 1 else i1
                        val (v, i3) = parseUintFrom (item, i2)
                        val signC = if i3 < String.size item then String.sub (item, i3) else #"?"
                        val edgeOpt =
                          if u >= 1 andalso u <= n then
                            Option.map #2 (List.find (fn (nbr, _) => nbr = v) (Array.sub (adjEdgeIdx, u)))
                          else NONE
                      in
                        case edgeOpt of
                          SOME eIdx =>
                            let
                              val maxNbrU = List.foldl Int.max 0 (List.filter (fn x => x <> v) (Array.sub (adj, u)))
                              val maxNbrV = List.foldl Int.max 0 (List.filter (fn x => x <> u) (Array.sub (adj, v)))
                              val (eu, ev) = Vector.sub (edgeArr, eIdx)
                              val (su, sv) =
                                if eu = u then (maxNbrU, maxNbrV) else (maxNbrV, maxNbrU)
                              val saOpt = if su > 0 andalso sv > 0 then
                                            SOME (globalOff + su - 1, globalOff + sv - 1)
                                          else NONE
                              val bSt =
                                if signC = #"+" then ChemMol.StereoTrans
                                else if signC = #"-" then ChemMol.StereoCis
                                else ChemMol.BondStereoNone
                            in
                              Array.update (edgeStereo, eIdx, (bSt, saOpt))
                            end
                        | NONE => ()
                      end
                  end) (String.fields (fn c => c = #",") bStr)
            end

          (* Add bonds in ascending eIdx order *)
          val atomBondNbrs : int list array = Array.array (n + 1, [])
          val () =
            let
              fun addE eIdx =
                if eIdx >= m then ()
                else
                  let
                    val (u, v) = Vector.sub (edgeArr, eIdx)
                    val ord =
                      case Array.sub (edgeOrder, eIdx) of
                        2 => ChemMol.Double
                      | 3 => ChemMol.Triple
                      | _ => ChemMol.Single
                    val (bSt, saOpt) = Array.sub (edgeStereo, eIdx)
                    val bd : ChemMol.bond = {
                      src = globalOff + u - 1,
                      dst = globalOff + v - 1,
                      order = ord,
                      aromatic = false,
                      conjugated = false,
                      stereo = bSt,
                      cip = NONE,
                      dir = ChemMol.DirNone,
                      stereoAtoms = saOpt
                    }
                  in
                    ignore (ChemMol.Builder.addBond (bld, bd));
                    Array.update (atomBondNbrs, u, v :: Array.sub (atomBondNbrs, u));
                    Array.update (atomBondNbrs, v, u :: Array.sub (atomBondNbrs, v));
                    addE (eIdx + 1)
                  end
              fun revAll a =
                if a > n then ()
                else (Array.update (atomBondNbrs, a, List.rev (Array.sub (atomBondNbrs, a))); revAll (a + 1))
            in
              addE 0;
              revAll 1
            end

          (* Tetrahedral stereo /t, /m, /s *)
          val compStereoAtoms = ref ([] : int list)
          val () =
            let
              val tStr = trim (nthOrEmpty (tComps, compIdx))
              val mStr = trim (nthOrEmpty (mComps, compIdx))
              val sStr = trim (nthOrEmpty (sComps, compIdx))
              val invM = (mStr = "1")
            in
              if tStr = "" then ()
              else
                List.app (fn item0 =>
                  let val item = trim item0
                  in
                    if item = "" then ()
                    else
                      let
                        val (a, i1) = parseUintFrom (item, 0)
                        val signC = if i1 < String.size item then String.sub (item, i1) else #"?"
                      in
                        if a >= 1 andalso a <= n andalso (signC = #"+" orelse signC = #"-") then
                          let
                            val rawCW = (signC = #"+")
                            val inchiCW = if invM then not rawCW else rawCW
                            val nbrsInBondOrder = Array.sub (atomBondNbrs, a)
                            val hCnt = Array.sub (hArr, a)
                            val ascInchi =
                              (if hCnt = 1 andalso List.length nbrsInBondOrder = 3 then [0] else [])
                              @ ListSort.sort Int.compare nbrsInBondOrder
                            val molOrder =
                              nbrsInBondOrder @
                              (if hCnt = 1 andalso List.length nbrsInBondOrder = 3 then [0] else [])
                            val finalCW =
                              if List.length ascInchi = 4 andalso List.length molOrder = 4
                                 andalso parityIsOdd (ascInchi, molOrder)
                              then not inchiCW
                              else inchiCW
                            val st = if finalCW then ChemMol.TetraCW else ChemMol.TetraCCW
                            val gid = globalOff + a - 1
                            val curAt : ChemMol.atom = {
                              atomicNum = Vector.sub (zArr, a - 1),
                              formalCharge = Array.sub (qArr, a),
                              isotope = Array.sub (isoArr, a),
                              explicitH = remExplicitH a,
                              implicitH = 0,
                              radicals = 0,
                              aromatic = false,
                              hybridization = ChemMol.HybUnspecified,
                              stereo = st,
                              cip = NONE,
                              atomMap = NONE,
                              props = []
                            }
                          in
                            ChemMol.Builder.setAtom (bld, gid, curAt);
                            compStereoAtoms := gid :: !compStereoAtoms
                          end
                        else ()
                      end
                  end) (String.fields (fn c => c = #",") tStr);
              if not (List.null (!compStereoAtoms)) then
                if sStr = "2" then
                  ChemMol.Builder.addStereoGroup (bld, {
                    kind = ChemMol.StereoOr 1,
                    atoms = List.rev (!compStereoAtoms)
                  })
                else if sStr = "3" then
                  ChemMol.Builder.addStereoGroup (bld, {
                    kind = ChemMol.StereoAnd 1,
                    atoms = List.rev (!compStereoAtoms)
                  })
                else ()
              else ()
            end

          (* Materialize explicit Deuterium [2H] and Tritium [3H] atoms attached to parent atoms *)
          val addedIsoH = ref 0
          val () =
            let
              fun addIsoHsForAtom a =
                if a > n then ()
                else
                  let
                    val hTot = Array.sub (hArr, a)
                    val dCnt = Int.min (hTot, Array.sub (deutArr, a))
                    val tCnt = Int.min (hTot - dCnt, Array.sub (tritArr, a))
                    val parentGid = globalOff + a - 1
                    fun emitH (0, _) = ()
                      | emitH (k, massNum) =
                          if globalOff + n + !addedIsoH >= #maxAtoms lim then
                            ChemError.fail (ChemError.LimitExceeded, "INCHI-MAX-ATOMS",
                              "InChI deuterium/tritium count exceeds maxAtoms")
                          else if !totalBondsRef >= #maxBonds lim then
                            ChemError.fail (ChemError.LimitExceeded, "INCHI-MAX-BONDS",
                              "InChI deuterium/tritium bond count exceeds maxBonds")
                          else
                            let
                              val hAt : ChemMol.atom = {
                                atomicNum = 1,
                                formalCharge = 0,
                                isotope = SOME massNum,
                                explicitH = 0,
                                implicitH = 0,
                                radicals = 0,
                                aromatic = false,
                                hybridization = ChemMol.S,
                                stereo = ChemMol.AtomStereoNone,
                                cip = NONE,
                                atomMap = NONE,
                                props = []
                              }
                              val hGid = ChemMol.Builder.addAtom (bld, hAt)
                              val hBd : ChemMol.bond = {
                                src = parentGid,
                                dst = hGid,
                                order = ChemMol.Single,
                                aromatic = false,
                                conjugated = false,
                                stereo = ChemMol.BondStereoNone,
                                cip = NONE,
                                dir = ChemMol.DirNone,
                                stereoAtoms = NONE
                              }
                            in
                              ignore (ChemMol.Builder.addBond (bld, hBd));
                              addedIsoH := !addedIsoH + 1;
                              totalBondsRef := !totalBondsRef + 1;
                              emitH (k - 1, massNum)
                            end
                  in
                    emitH (dCnt, 2);
                    emitH (tCnt, 3);
                    addIsoHsForAtom (a + 1)
                  end
            in
              addIsoHsForAtom 1
            end
        in
          (globalOff + n + !addedIsoH, stereoGrpAtoms @ List.rev (!compStereoAtoms))
        end

      val (_, _) =
        let
          fun lp (idx, [], acc) = acc
            | lp (idx, c :: cs, acc) = lp (idx + 1, cs, buildComponent (idx, c, acc))
        in
          lp (0, compAtomsList, (0, []))
        end

      val rawMol = ChemMol.Builder.freeze bld
    in
      ChemPerceive.sanitize ChemPerceive.defaultOptions rawMol
    end

  (* ---- Organic-Subset Standard InChI Writer ---- *)

  fun isOrganicInchiElement (z : int) : bool =
    z = 1 orelse z = 5 orelse z = 6 orelse z = 7 orelse z = 8 orelse z = 9
    orelse z = 14 orelse z = 15 orelse z = 16 orelse z = 17
    orelse z = 33 orelse z = 34 orelse z = 35 orelse z = 53

  fun hillElementCmp (z1 : int, z2 : int) : order =
    if z1 = z2 then EQUAL
    else if z1 = 6 then LESS
    else if z2 = 6 then GREATER
    else if z1 = 1 then LESS
    else if z2 = 1 then GREATER
    else String.compare (ChemElement.symbol z1, ChemElement.symbol z2)

  fun formatHillCounts (counts : (int * int) list) : string =
    let
      val sorted = ListSort.sort (fn ((z1, _), (z2, _)) => hillElementCmp (z1, z2)) counts
      fun fmt (z, c) =
        let val s = ChemElement.symbol z
        in if c = 1 then s else s ^ Int.toString c
        end
    in
      String.concat (List.map fmt sorted)
    end

  fun cmpIntList ([], []) = EQUAL
    | cmpIntList ([], _) = LESS
    | cmpIntList (_, []) = GREATER
    | cmpIntList (x :: xs, y :: ys) =
        case Int.compare (x, y) of
          EQUAL => cmpIntList (xs, ys)
        | ord => ord

  fun canonicalizeInchiComponent (compMol : ChemMol.t)
      : int vector * ChemMol.t * string * string * int * string * string * string * string =
    let
      (* Fold removable explicit H into parent heavy atom, keep pure-H components intact *)
      val hasHeavy =
        let
          val n0 = ChemMol.atomCount compMol
          fun check i =
            if i >= n0 then false
            else if #atomicNum (ChemMol.atom (compMol, i)) <> 1 then true
            else check (i + 1)
        in check 0
        end
      val mol =
        if hasHeavy then
          ChemMol.removeHydrogens {keepChiral = false, keepIsotopes = false, keepMapped = false} compMol
        else compMol

      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol

      (* Full atom invariants (atomicNum, degree, totalH, formalCharge, isotope, radicals)
         plus edge-subdivided bond order/stereo virtual nodes for permutation-invariant nauty canonicalization *)
      fun atomInv (a : int) : int * int list =
        let
          val at = ChemMol.atom (mol, a)
          val z = #atomicNum at
          val deg = ChemMol.degree (mol, a)
          val totH = ChemMol.totalHydrogens (mol, a)
          val q = #formalCharge at + 100
          val iso = Option.getOpt (#isotope at, 0)
          val rad = #radicals at
        in
          (z, [deg, totH, q, iso, rad])
        end

      fun cmpAtomInv ((z1, ls1, _), (z2, ls2, _)) : order =
        case hillElementCmp (z1, z2) of
          EQUAL => cmpIntList (ls1, ls2)
        | ord => ord

      val atomInvs = List.tabulate (n, fn a =>
        let val (z, ls) = atomInv a in (z, ls, a) end)
      val sortedAtoms = ListSort.sort cmpAtomInv atomInvs

      val cArr = Array.array (n + m, 0)
      fun assignAtomC ([], _, nextC) = nextC
        | assignAtomC ((z, ls, a) :: rest, prevOpt, c) =
            let
              val (cUse, nextC) =
                case prevOpt of
                  NONE => (c, c + 1)
                | SOME (pz, pls) =>
                    if pz = z andalso cmpIntList (ls, pls) = EQUAL then (c - 1, c)
                    else (c, c + 1)
            in
              Array.update (cArr, a, cUse);
              assignAtomC (rest, SOME (z, ls), nextC)
            end
      val bondColorBase = assignAtomC (sortedAtoms, NONE, 0)

      fun bondInv (b : int) : int list =
        let
          val bd = ChemMol.bond (mol, b)
          val ordRank =
            if #aromatic bd then 5
            else
              case #order bd of
                ChemMol.Single => 1
              | ChemMol.Double => 2
              | ChemMol.Triple => 3
              | ChemMol.Quadruple => 4
              | ChemMol.Aromatic => 5
              | ChemMol.Dative => 6
              | ChemMol.Hydrogen => 7
              | ChemMol.BondAny => 8
          val stRank =
            case #stereo bd of
              ChemMol.StereoE => 1
            | ChemMol.StereoTrans => 1
            | ChemMol.StereoZ => 2
            | ChemMol.StereoCis => 2
            | _ => 0
        in
          [ordRank, stRank]
        end

      val bondInvs = List.tabulate (m, fn b => (bondInv b, b))
      val sortedBonds = ListSort.sort (fn ((l1, _), (l2, _)) => cmpIntList (l1, l2)) bondInvs
      fun assignBondC ([], _, _) = ()
        | assignBondC ((ls, b) :: rest, prevOpt, c) =
            let
              val (cUse, nextC) =
                case prevOpt of
                  NONE => (c, c + 1)
                | SOME pls =>
                    if cmpIntList (ls, pls) = EQUAL then (c - 1, c)
                    else (c, c + 1)
            in
              Array.update (cArr, n + b, cUse);
              assignBondC (rest, SOME ls, nextC)
            end
      val () = assignBondC (sortedBonds, NONE, bondColorBase)
      val initColors = Array.vector cArr

      val subEdges =
        List.concat (List.tabulate (m, fn b =>
          let val bd = ChemMol.bond (mol, b)
          in [(#src bd, n + b), (n + b, #dst bd)]
          end))
      val subCsr = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = n + m,
        edges = subEdges
      }
      val nauty = GraphIso.canonicalNauty
        {limits = GraphLimits.defaultLimits, nodeColors = SOME initColors}
        (GraphCsr.fullView subCsr)

      (* Order atoms strictly by Hill element order first, then nauty canonicalOrder *)
      val nautyRank = Array.array (n + m, 0)
      val () = Vector.appi (fn (r, a) => Array.update (nautyRank, a, r)) (#canonicalOrder nauty)

      val atomOrderList =
        ListSort.sort (fn (a1, a2) =>
          let
            val z1 = #atomicNum (ChemMol.atom (mol, a1))
            val z2 = #atomicNum (ChemMol.atom (mol, a2))
          in
            case hillElementCmp (z1, z2) of
              EQUAL => Int.compare (Array.sub (nautyRank, a1), Array.sub (nautyRank, a2))
            | ord => ord
          end) (List.tabulate (n, fn i => i))

      (* 1-based InChI number for each atom *)
      val inchiNum = Array.array (n, 0)
      val numToAtom = Array.array (n + 1, 0)
      val () =
        let
          fun assignNums (_, []) = ()
            | assignNums (i, a :: rest) =
                (Array.update (inchiNum, a, i + 1);
                 Array.update (numToAtom, i + 1, a);
                 assignNums (i + 1, rest))
        in
          assignNums (0, atomOrderList)
        end

      (* Formula counts *)
      val elemCountMap = ref (IntMap.empty : int IntMap.map)
      val () =
        let
          fun countA a =
            if a >= n then ()
            else
              let
                val at = ChemMol.atom (mol, a)
                val z = #atomicNum at
                val h = #explicitH at + #implicitH at
                val prevZ = case IntMap.find (!elemCountMap, z) of SOME k => k | NONE => 0
                val m1 = IntMap.insert (!elemCountMap, z, prevZ + 1)
                val m2 =
                  if h > 0 then
                    let val prevH = case IntMap.find (m1, 1) of SOME k => k | NONE => 0
                    in IntMap.insert (m1, 1, prevH + h)
                    end
                  else m1
              in
                elemCountMap := m2;
                countA (a + 1)
              end
        in
          countA 0
        end
      val formulaStr = formatHillCounts (IntMap.toList (!elemCountMap))

      (* Build /c connectivity string via canonical DFS from InChI atom 1 *)
      val connStr =
        if ChemMol.bondCount mol = 0 then ""
        else
          let
            val m = ChemMol.bondCount mol
            val vis = Array.array (n + 1, false)
            val edgeSeen = Array.array (m, false)
            val sortedNbrs = Array.tabulate (n + 1, fn u1 =>
              if u1 = 0 then []
              else
                let val a = Array.sub (numToAtom, u1)
                in
                  ListSort.sort (fn ((x1, _), (x2, _)) => Int.compare (x1, x2))
                    (List.map (fn (nbr, b) => (Array.sub (inchiNum, nbr), b))
                       (ChemMol.neighbors (mol, a)))
                end)

            fun dfs (u1 : int) : string =
              let
                val () = Array.update (vis, u1, true)
                val nbrs = Array.sub (sortedNbrs, u1)
                fun collectParts ([], acc) = List.rev acc
                  | collectParts ((v1, b) :: rest, acc) =
                      if Array.sub (edgeSeen, b) then collectParts (rest, acc)
                      else
                        (Array.update (edgeSeen, b, true);
                         if not (Array.sub (vis, v1)) then
                           let val sub = dfs v1
                           in collectParts (rest, sub :: acc)
                           end
                         else
                           collectParts (rest, Int.toString v1 :: acc))
                val parts = collectParts (nbrs, [])
              in
                case parts of
                  [] => Int.toString u1
                | _ =>
                    (* Shortest branches in (...), longest/last as continuation *)
                    let
                      val revParts = List.rev parts
                      val cont = hd revParts
                      val branches = List.rev (tl revParts)
                      val brStr = String.concat (List.map (fn p => "(" ^ p ^ ")") branches)
                      val sep = if brStr = "" then "-" else ""
                    in
                      Int.toString u1 ^ brStr ^ sep ^ cont
                    end
              end
          in
            dfs 1
          end

      (* Mobile-H detection for simple carboxylic acid / amide / amidine groups *)
      val atomH = Array.tabulate (n + 1, fn u1 =>
        if u1 = 0 then 0
        else
          let val at = ChemMol.atom (mol, Array.sub (numToAtom, u1))
          in #explicitH at + #implicitH at
          end)
      val mobileGroups = ref ([] : (int * int list) list)

      val () =
        let
          fun findMob a =
            if a >= n then ()
            else
              let
                val at = ChemMol.atom (mol, a)
                val z = #atomicNum at
              in
                if z = 6 orelse z = 15 orelse z = 16 then
                  let
                    val nbrs = ChemMol.neighbors (mol, a)
                    val termO =
                      List.mapPartial (fn (nbr, _) =>
                        let
                          val nat = ChemMol.atom (mol, nbr)
                          val nz = #atomicNum nat
                        in
                          if (nz = 8 orelse nz = 16) andalso ChemMol.degree (mol, nbr) = 1
                             andalso #formalCharge nat = 0
                          then SOME (Array.sub (inchiNum, nbr))
                          else NONE
                        end) nbrs
                  in
                    if List.length termO >= 2 then
                      let
                        val sortedO = ListSort.sort Int.compare termO
                        val totH = List.foldl (fn (o1, s) => s + Array.sub (atomH, o1)) 0 sortedO
                      in
                        if totH > 0 andalso totH < List.length sortedO then
                          (List.app (fn o1 => Array.update (atomH, o1, 0)) sortedO;
                           mobileGroups := (totH, sortedO) :: !mobileGroups)
                        else ()
                      end
                    else ()
                  end
                else ();
                findMob (a + 1)
              end
        in
          findMob 0
        end

      (* Format fixed /h layer + mobile-H groups *)
      val hStr =
        if not hasHeavy then ""
        else
          let
            val byCount = ref (IntMap.empty : int list IntMap.map)
            fun gather u1 =
              if u1 > n then ()
              else
                let val h = Array.sub (atomH, u1)
                in
                  if h > 0 then
                    let val prev = case IntMap.find (!byCount, h) of SOME xs => xs | NONE => []
                    in byCount := IntMap.insert (!byCount, h, u1 :: prev)
                    end
                  else ();
                  gather (u1 + 1)
                end
            val () = gather 1

            fun fmtRanges (nums : int list) : string =
              let
                val sorted = ListSort.sort Int.compare nums
                fun grp ([], curStart, curEnd, acc) =
                      let val piece = if curStart = curEnd then Int.toString curStart
                                      else Int.toString curStart ^ "-" ^ Int.toString curEnd
                      in List.rev (piece :: acc)
                      end
                  | grp (x :: xs, curStart, curEnd, acc) =
                      if x = curEnd + 1 then grp (xs, curStart, x, acc)
                      else
                        let val piece = if curStart = curEnd then Int.toString curStart
                                        else Int.toString curStart ^ "-" ^ Int.toString curEnd
                        in grp (xs, x, x, piece :: acc)
                        end
              in
                case sorted of
                  [] => ""
                | x :: xs => String.concatWith "," (grp (xs, x, x, []))
              end

            val fixedParts =
              List.map (fn (hCnt, uList) =>
                fmtRanges uList ^ "H" ^ (if hCnt = 1 then "" else Int.toString hCnt))
                (IntMap.toList (!byCount))

            val mobParts =
              List.map (fn (hCnt, uList) =>
                "(H" ^ (if hCnt = 1 then "" else Int.toString hCnt) ^ ","
                ^ String.concatWith "," (List.map Int.toString uList) ^ ")")
                (ListSort.sort (fn ((_, l1), (_, l2)) => cmpIntList (l1, l2)) (!mobileGroups))
          in
            String.concatWith "," (fixedParts @ mobParts)
          end

      (* Charge *)
      val netCharge =
        let
          fun sumQ (a, acc) =
            if a >= n then acc
            else sumQ (a + 1, acc + #formalCharge (ChemMol.atom (mol, a)))
        in
          sumQ (0, 0)
        end

      (* Double-bond stereo /b *)
      val bStr =
        let
          val m = ChemMol.bondCount mol
          val items = ref ([] : (int * int * string) list)
          fun scanB b =
            if b >= m then ()
            else
              let
                val bd = ChemMol.bond (mol, b)
                val st = #stereo bd
              in
                if #order bd = ChemMol.Double
                   andalso (st = ChemMol.StereoCis orelse st = ChemMol.StereoTrans
                            orelse st = ChemMol.StereoE orelse st = ChemMol.StereoZ)
                then
                  let
                    val u = #src bd
                    val v = #dst bd
                    val u1 = Array.sub (inchiNum, u)
                    val v1 = Array.sub (inchiNum, v)
                    val (hi, lo, uAtom, vAtom) =
                      if u1 > v1 then (u1, v1, u, v) else (v1, u1, v, u)
                    fun maxNbr (center, other) =
                      List.foldl (fn ((nbr, _), best) =>
                        if nbr = other then best
                        else
                          let val ni = Array.sub (inchiNum, nbr)
                          in if ni > best then ni else best
                          end) 0 (ChemMol.neighbors (mol, center))
                    val maxNU = maxNbr (uAtom, vAtom)
                    val maxNV = maxNbr (vAtom, uAtom)
                  in
                    if maxNU > 0 andalso maxNV > 0 then
                      let
                        fun isCisRel (s1, s2) =
                          let
                            val aU = Array.sub (numToAtom, maxNU)
                            val aV = Array.sub (numToAtom, maxNV)
                            val sU = if #src bd = uAtom then s1 else s2
                            val sV = if #src bd = uAtom then s2 else s1
                          in
                            (aU = sU) <> (aV = sV)
                          end
                        fun isTransRel (s1, s2) =
                          let
                            val aU = Array.sub (numToAtom, maxNU)
                            val aV = Array.sub (numToAtom, maxNV)
                            val sU = if #src bd = uAtom then s1 else s2
                            val sV = if #src bd = uAtom then s2 else s1
                          in
                            (aU = sU) = (aV = sV)
                          end
                        val isTrans =
                          case (#stereoAtoms bd, st) of
                            (SOME (s1, s2), ChemMol.StereoCis) => isCisRel (s1, s2)
                          | (SOME (s1, s2), ChemMol.StereoZ) => isCisRel (s1, s2)
                          | (SOME (s1, s2), ChemMol.StereoTrans) => isTransRel (s1, s2)
                          | (SOME (s1, s2), ChemMol.StereoE) => isTransRel (s1, s2)
                          | (NONE, ChemMol.StereoE) => true
                          | (NONE, ChemMol.StereoZ) => false
                          | _ => true
                        val signStr = if isTrans then "+" else "-"
                      in
                        items := (hi, lo, Int.toString hi ^ "-" ^ Int.toString lo ^ signStr) :: !items
                      end
                    else ()
                  end
                else ();
                scanB (b + 1)
              end
          val () = scanB 0
          val sorted = ListSort.sort (fn ((h1, l1, _), (h2, l2, _)) =>
            case Int.compare (h1, h2) of
              EQUAL => Int.compare (l1, l2)
            | ord => ord) (!items)
        in
          String.concatWith "," (List.map #3 sorted)
        end

      (* Tetrahedral stereo /t, /m *)
      val (tStr, mStr) =
        let
          val centers = ref ([] : (int * bool) list)
          fun scanA u1 =
            if u1 > n then ()
            else
              let
                val a = Array.sub (numToAtom, u1)
                val at = ChemMol.atom (mol, a)
                val st = #stereo at
              in
                if st = ChemMol.TetraCW orelse st = ChemMol.TetraCCW then
                  let
                    val nbrs = List.map (fn (nbr, _) => Array.sub (inchiNum, nbr)) (ChemMol.neighbors (mol, a))
                    val hCnt = #explicitH at + #implicitH at
                    val molOrder =
                      nbrs @ (if List.length nbrs = 3 andalso hCnt = 1 then [0] else [])
                    val ascInchi =
                      (if List.length nbrs = 3 andalso hCnt = 1 then [0] else [])
                      @ ListSort.sort Int.compare nbrs
                  in
                    if List.length molOrder = 4 andalso List.length ascInchi = 4 then
                      let
                        val molCW = (st = ChemMol.TetraCW)
                        val inchiCW =
                          if parityIsOdd (molOrder, ascInchi) then not molCW else molCW
                      in
                        centers := (u1, inchiCW) :: !centers
                      end
                    else ()
                  end
                else ();
                scanA (u1 + 1)
              end
          val () = scanA 1
          val sorted = List.rev (!centers)
        in
          case sorted of
            [] => ("", "")
          | (_, firstCW) :: _ =>
              (* Canonicalize /t so first center is '-', setting /m1 if inverted *)
              let
                val inv = firstCW
                val ts =
                  String.concatWith ","
                    (List.map (fn (u1, isCW) =>
                      let val effCW = if inv then not isCW else isCW
                      in Int.toString u1 ^ (if effCW then "+" else "-")
                      end) sorted)
                val ms = if inv then "1" else "0"
              in
                (ts, ms)
              end
        end

      (* Isotopic layer /i *)
      val iStr =
        let
          val items = ref ([] : string list)
          fun scanA u1 =
            if u1 > n then ()
            else
              let
                val a = Array.sub (numToAtom, u1)
                val at = ChemMol.atom (mol, a)
              in
                (case #isotope at of
                   NONE => ()
                 | SOME mn =>
                     let
                       val delta = mn - stdAtomicMassInt (#atomicNum at)
                     in
                       if delta > 0 then
                         items := (Int.toString u1 ^ "+" ^ Int.toString delta) :: !items
                       else if delta < 0 then
                         items := (Int.toString u1 ^ "-" ^ Int.toString (~delta)) :: !items
                       else ()
                     end);
                scanA (u1 + 1)
              end
          val () = scanA 1
        in
          String.concatWith "," (List.rev (!items))
        end
    in
      (Array.vector inchiNum, mol, formulaStr, connStr, netCharge, hStr, bStr, tStr, mStr ^ "|" ^ iStr)
    end

  fun toInchi (mol0 : ChemMol.t) : {inchi : string, inchiKey : string, warnings : string list} =
    let
      val n0 = ChemMol.atomCount mol0
    in
      if n0 = 0 then
        ChemError.fail (ChemError.Format, "INCHI-EMPTY-MOL", "cannot generate InChI for empty molecule")
      else
        let
          val mol1 =
            case ChemMol.sanitizeState mol0 of
              ChemMol.Unsanitized => ChemPerceive.sanitize ChemPerceive.defaultOptions mol0
            | ChemMol.Sanitized _ => mol0
          val m1 = ChemMol.bondCount mol1
          fun hasArom b =
            if b >= m1 then false
            else if #order (ChemMol.bond (mol1, b)) = ChemMol.Aromatic then true
            else hasArom (b + 1)
          val mol =
            if hasArom 0 then ChemPerceive.kekulize {clearAromaticFlags = false} mol1
            else mol1

          val warnings = ref ([] : string list)
          val () =
            let
              val n = ChemMol.atomCount mol
              fun checkOrg a =
                if a >= n then ()
                else
                  let val z = #atomicNum (ChemMol.atom (mol, a))
                  in
                    if not (isOrganicInchiElement z) then
                      warnings := "non-organic element or organometallic coordination represented without IUPAC metal disconnection" :: !warnings
                    else checkOrg (a + 1)
                  end
            in
              checkOrg 0
            end

          val comps = ChemMol.splitFragments mol
          val compResults = List.map canonicalizeInchiComponent comps
          (* Sort components canonically by (formula, conn, h) *)
          val sortedComps =
            ListSort.sort (fn (c1, c2) =>
              case String.compare (#3 c1, #3 c2) of
                EQUAL =>
                  (case String.compare (#4 c1, #4 c2) of
                     EQUAL => String.compare (#6 c1, #6 c2)
                   | ord => ord)
              | ord => ord) compResults

          val formulas = String.concatWith "." (List.map #3 sortedComps)
          val hasAnyConn = List.exists (fn c => #4 c <> "") sortedComps
          val hasAnyH = List.exists (fn c => #6 c <> "") sortedComps
          val hasAnyQ = List.exists (fn c => #5 c <> 0) sortedComps
          val hasAnyB = List.exists (fn c => #7 c <> "") sortedComps
          val hasAnyT = List.exists (fn c => #8 c <> "") sortedComps

          fun unpackMI s =
            case String.fields (fn c => c = #"|") s of
              [ms, is] => (ms, is)
            | _ => ("", "")
          val hasAnyI = List.exists (fn c => #2 (unpackMI (#9 c)) <> "") sortedComps

          val layers = ref ["InChI=1S/" ^ formulas]
          val () =
            if hasAnyConn then
              layers := ("/c" ^ String.concatWith ";" (List.map #4 sortedComps)) :: !layers
            else ()
          val () =
            if hasAnyH then
              layers := ("/h" ^ String.concatWith ";" (List.map #6 sortedComps)) :: !layers
            else ()
          val () =
            if hasAnyQ then
              let
                fun fmtQ q =
                  if q = 0 then ""
                  else if q > 0 then "+" ^ Int.toString q
                  else "-" ^ Int.toString (~q)
              in
                layers := ("/q" ^ String.concatWith ";" (List.map (fn c => fmtQ (#5 c)) sortedComps)) :: !layers
              end
            else ()
          val () =
            if hasAnyB then
              layers := ("/b" ^ String.concatWith ";" (List.map #7 sortedComps)) :: !layers
            else ()
          val () =
            if hasAnyT then
              let
                val ts = String.concatWith ";" (List.map #8 sortedComps)
                val ms = String.concatWith ";" (List.map (fn c => #1 (unpackMI (#9 c))) sortedComps)
                val sGroups = ChemMol.stereoGroups mol
                val sLayer =
                  case sGroups of
                    [] => "/s1"
                  | sg :: _ =>
                      (case #kind sg of
                         ChemMol.StereoAbs => "/s1"
                       | ChemMol.StereoOr _ => "/s2"
                       | ChemMol.StereoAnd _ => "/s3")
              in
                layers := ("/t" ^ ts ^ "/m" ^ ms ^ sLayer) :: !layers
              end
            else ()
          val () =
            if hasAnyI then
              layers := ("/i" ^ String.concatWith ";" (List.map (fn c => #2 (unpackMI (#9 c))) sortedComps)) :: !layers
            else ()

          val inchi = String.concat (List.rev (!layers))
          val key = inchiToKey inchi
        in
          {inchi = inchi, inchiKey = key, warnings = !warnings}
        end
    end

  fun toInchiKey (mol : ChemMol.t) : string =
    #inchiKey (toInchi mol)
end
