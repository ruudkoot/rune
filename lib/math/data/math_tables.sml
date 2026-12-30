(* Consolidated external mathematical table hooks bridging `MathData` to pure
   `lib/math/*` libraries across both PARI/GP data packages (`seadata`,
   `elldata`, `galdata`, `galpol`, `nflistdata`, `nftables`) and Magma-domain
   open datasets (`conway`, `smallgrp`, `transgrp`, `primgrp`, `bklc`,
   `polytopes`, `lmfdb`).

   Implements: MATH_TABLES *)

structure MathTables :> MATH_TABLES =
struct
  type sea_hook = int -> IntInf.int vector vector option

  type ell_entry_raw = {
    name : string,
    model : Rational.t list,
    generators : (Rational.t * Rational.t) list
  }

  type ell_hook = int -> ell_entry_raw list option

  type gal_hook = {
    readBytes : string -> Word8Vector.vector option,
    readNames : int -> string vector option,
    readPolText : int * int * string -> string option
  }

  type nf_hook = {
    readA5Bucket : int * int -> (IntInf.int * IntInf.int vector) list option,
    readQtExprs : int * int * IntInf.int -> IntInf.int vector list option,
    readNfTable : string -> (IntInf.int vector * IntInf.int) list option
  }

  type conway_hook = IntInf.int * int -> IntInf.int vector option

  type small_group_hook = {
    countOfOrder : int -> int option,
    loadSpec : int * int -> MathData.datum option
  }

  type perm_db_hook = {
    countOfDegree : int -> int option,
    loadGens : int * int -> {name : string, order : IntInf.int, gens : int vector list} option
  }

  type bklc_hook = IntInf.int * int * int -> {
    lowerBound : int,
    upperBound : int,
    genRowsOpt : IntInf.int vector vector option
  } option

  type polytope_hook = int * int -> IntInf.int vector vector option

  type lmfdb_hook = string * string -> (string * string) list option

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val negOneI : IntInf.int = IntInf.fromInt ~1

  fun validateRelPath (oper : string, relPath : string) : unit =
    let
      fun bad msg = MathError.raiseError (MathError.Domain, oper, msg)
      val n = String.size relPath
      fun hasForbidden i =
        if i >= n then false
        else
          let val c = String.sub (relPath, i)
          in c = #"\000" orelse c = #"\\" orelse hasForbidden (i + 1) end
    in
      if n = 0 then bad "empty relative data path"
      else if hasForbidden 0 then bad ("invalid character in data path '" ^ relPath ^ "'")
      else
        let
          val {isAbs, vol, arcs} = OS.Path.fromString relPath
        in
          if isAbs orelse String.size vol > 0 orelse null arcs then
            bad ("data path must be relative: '" ^ relPath ^ "'")
          else if List.exists (fn a => a = "" orelse a = "." orelse a = "..") arcs then
            bad ("path traversal not permitted in data path: '" ^ relPath ^ "'")
          else ()
        end
    end

  fun evalIntOpt (d : MathData.datum) : IntInf.int option =
    case d of
      MathData.DInt k => SOME k
    | MathData.DNeg x => Option.map IntInf.~ (evalIntOpt x)
    | _ => NONE

  fun evalSmallIntOpt (d : MathData.datum) : int option =
    case evalIntOpt d of
      NONE => NONE
    | SOME k => (SOME (IntInf.toInt k) handle Overflow => NONE)

  fun evalRatOpt (d : MathData.datum) : Rational.t option =
    case d of
      MathData.DInt k => SOME (Rational.fromIntInf k)
    | MathData.DRat q => SOME q
    | MathData.DNeg x => Option.map Rational.~ (evalRatOpt x)
    | _ => NONE

  fun datumToIntVecOpt (d : MathData.datum) : IntInf.int vector option =
    case d of
      MathData.DVec v =>
        let
          val items = Vector.foldr (fn (e, acc) =>
            case acc of
              NONE => NONE
            | SOME xs => (case evalIntOpt e of SOME k => SOME (k :: xs) | NONE => NONE))
            (SOME []) v
        in
          Option.map Vector.fromList items
        end
    | MathData.DVecSmall v => SOME (Vector.map IntInf.fromInt v)
    | _ => NONE

  fun trim (s : string) : string =
    let
      val n = String.size s
      fun findStart i =
        if i >= n then n
        else if Char.isSpace (String.sub (s, i)) then findStart (i + 1)
        else i
      fun findEnd i =
        if i <= 0 then 0
        else if Char.isSpace (String.sub (s, i - 1)) then findEnd (i - 1)
        else i
      val a = findStart 0
      val b = findEnd n
    in
      if b <= a then "" else String.substring (s, a, b - a)
    end

  fun asciiLower (s : string) : string =
    String.map Char.toLower s

  (* Strip `#` and `\\` comments outside double-quoted string literals. *)
  fun stripLineComment (s : string) : string =
    let
      val n = String.size s
      fun go (i, inStr, escaped) =
        if i >= n then n
        else
          let val c = String.sub (s, i)
          in
            if inStr then
              if escaped then go (i + 1, true, false)
              else if c = #"\\" then go (i + 1, true, true)
              else if c = #"\"" then go (i + 1, false, false)
              else go (i + 1, true, false)
            else if c = #"\"" then go (i + 1, true, false)
            else if c = #"#" then i
            else if c = #"\\" andalso i + 1 < n andalso String.sub (s, i + 1) = #"\\" then i
            else go (i + 1, false, false)
          end
      val stop = go (0, false, false)
    in
      trim (String.substring (s, 0, stop))
    end

  fun stripTrailingDelim (s : string) : string =
    let
      val n = String.size s
    in
      if n > 0 then
        let val last = String.sub (s, n - 1)
        in
          if last = #"," orelse last = #";" then
            trim (String.substring (s, 0, n - 1))
          else s
        end
      else s
    end

  fun isGapWrapperLine (s : string) : bool =
    let
      val n = String.size s
      fun hasAssign i =
        if i + 1 >= n then false
        else if String.sub (s, i) = #":" andalso String.sub (s, i + 1) = #"=" then true
        else hasAssign (i + 1)
    in
      s = ""
      orelse s = "["
      orelse s = "]"
      orelse s = "];"
      orelse s = "],"
      orelse s = "0]"
      orelse s = "0];"
      orelse s = "0 ];"
      orelse s = "0 ]"
      orelse s = ");"
      orelse hasAssign 0
    end

  fun parseExactIntInf (s : string) : IntInf.int option =
    let
      val t = trim s
      val n = String.size t
    in
      if n = 0 then NONE
      else
        let
          val (neg, start) =
            case String.sub (t, 0) of
              #"-" => (true, 1)
            | #"~" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          fun allDigits i =
            if i >= n then i > start
            else Char.isDigit (String.sub (t, i)) andalso allDigits (i + 1)
        in
          if not (allDigits start) then NONE
          else
            let
              val digits = String.substring (t, start, n - start)
            in
              case IntInf.fromString digits of
                NONE => NONE
              | SOME v => SOME (if neg then IntInf.~ v else v)
            end
        end
    end

  fun parseExactInt (s : string) : int option =
    case parseExactIntInf s of
      NONE => NONE
    | SOME k => (SOME (IntInf.toInt k) handle Overflow => NONE)

  fun splitOnTabOutsideQuotes (s : string) : string list option =
    let
      val n = String.size s
      fun findTab (i, inStr, esc) =
        if i >= n then false
        else
          let val c = String.sub (s, i)
          in
            if inStr then
              if esc then findTab (i + 1, true, false)
              else if c = #"\\" then findTab (i + 1, true, true)
              else if c = #"\"" then findTab (i + 1, false, false)
              else findTab (i + 1, true, false)
            else if c = #"\"" then findTab (i + 1, true, false)
            else if c = #"\t" then true
            else findTab (i + 1, false, false)
          end
    in
      if not (findTab (0, false, false)) then NONE
      else SOME (String.fields (fn c => c = #"\t") s)
    end

  fun readOptionalPackageText (cfg : MathData.config, pkg : MathData.package, relPath : string)
      : string option =
    SOME (MathData.readPackageText (cfg, pkg, relPath))
    handle MathError.Error {kind = MathError.DataMissing, ...} => NONE

  (* ---- seadata hook ---- *)

  fun seaHook (cfg : MathData.config) : sea_hook =
    fn level : int =>
      if level < 2 orelse not (MathData.hasPackage (cfg, MathData.SeaData)) then NONE
      else
        let
          val d = MathData.loadPackageFile (cfg, MathData.SeaData, "sea" ^ Int.toString level)
        in
          case d of
            MathData.DVec rows =>
              if Vector.length rows = level + 2 then
                let
                  val parsed = Vector.foldr (fn (r, acc) =>
                    case acc of
                      NONE => NONE
                    | SOME xs =>
                        (case datumToIntVecOpt r of
                           SOME v => SOME (v :: xs)
                         | NONE => NONE)) (SOME []) rows
                in
                  Option.map Vector.fromList parsed
                end
              else NONE
          | _ => NONE
        end
        handle MathError.Error {kind = MathError.DataMissing, ...} => NONE

  (* ---- elldata hook ---- *)

  fun sortByCond (xs : (int * ell_entry_raw list) list) : (int * ell_entry_raw list) list =
    let
      fun merge ([], ys) = ys
        | merge (xs', []) = xs'
        | merge (x :: xr, y :: yr) =
            if #1 x <= #1 y then x :: merge (xr, y :: yr)
            else y :: merge (x :: xr, yr)
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
      fun msort [] = []
        | msort [x] = [x]
        | msort lst =
            let val (l, r) = split (lst, [], [])
            in merge (msort l, msort r) end
    in
      msort xs
    end

  fun mergeSortedConds (xs : (int * ell_entry_raw list) list) : (int * ell_entry_raw list) list =
    case xs of
      [] => []
    | [x] => [x]
    | (c1, es1) :: (c2, es2) :: rest =>
        if c1 = c2 then mergeSortedConds ((c1, es1 @ es2) :: rest)
        else (c1, es1) :: mergeSortedConds ((c2, es2) :: rest)

  fun parseEllDatum (d : MathData.datum) : (int * ell_entry_raw list) vector =
    let
      fun parsePt (MathData.DVec v) =
            if Vector.length v = 2 then
              (case (evalRatOpt (Vector.sub (v, 0)), evalRatOpt (Vector.sub (v, 1))) of
                 (SOME x, SOME y) => SOME (x, y)
               | _ => NONE)
            else NONE
        | parsePt _ = NONE

      fun parseEntry (MathData.DVec v) : ell_entry_raw option =
            if Vector.length v < 3 then NONE
            else
              (case (Vector.sub (v, 0), Vector.sub (v, 1), Vector.sub (v, 2)) of
                 (MathData.DStr nm, MathData.DVec wVec, MathData.DVec gVec) =>
                   if Vector.length wVec <> 5 then NONE
                   else
                     let
                       val wListOpt = Vector.foldr (fn (e, acc) =>
                         case acc of
                           NONE => NONE
                         | SOME xs => (case evalRatOpt e of SOME r => SOME (r :: xs) | NONE => NONE))
                         (SOME []) wVec
                       val gs = List.mapPartial parsePt (Vector.foldr op:: [] gVec)
                     in
                       case wListOpt of
                         SOME wList => SOME {name = nm, model = wList, generators = gs}
                       | NONE => NONE
                     end
               | _ => NONE)
        | parseEntry _ = NONE

      val rawPairs =
        case d of
          MathData.DVec outer =>
            let
              fun collectGrp (grp : MathData.datum vector) : (int * ell_entry_raw list) option =
                if Vector.length grp < 2 then NONE
                else
                  case Vector.sub (grp, 0) of
                    MathData.DInt n =>
                      let
                        val cond = IntInf.toInt n handle Overflow => ~1
                      in
                        if cond < 1 then NONE
                        else
                          let
                            fun go (j, acc) =
                              if j >= Vector.length grp then List.rev acc
                              else
                                case parseEntry (Vector.sub (grp, j)) of
                                  SOME ent => go (j + 1, ent :: acc)
                                | NONE => go (j + 1, acc)
                          in
                            SOME (cond, go (1, []))
                          end
                      end
                  | _ => NONE
            in
              Vector.foldr (fn (e, acc) =>
                case e of
                  MathData.DVec grp =>
                    (case collectGrp grp of
                       SOME pair => pair :: acc
                     | NONE => acc)
                | _ => acc) [] outer
            end
        | _ => []
    in
      Vector.fromList (mergeSortedConds (sortByCond rawPairs))
    end

  fun bsearchEll (bucketVec : (int * ell_entry_raw list) vector, cond : int) : ell_entry_raw list =
    let
      fun go (lo, hi) =
        if lo > hi then []
        else
          let
            val mid = lo + (hi - lo) div 2
            val (c, entries) = Vector.sub (bucketVec, mid)
          in
            if c = cond then entries
            else if c < cond then go (mid + 1, hi)
            else go (lo, mid - 1)
          end
    in
      go (0, Vector.length bucketVec - 1)
    end

  fun ellHook (cfg : MathData.config) : ell_hook =
    let
      val cacheRef : (int * (int * ell_entry_raw list) vector option) option ref = ref NONE
      fun loadFile (k : int) : (int * ell_entry_raw list) vector option =
        case !cacheRef of
          SOME (cachedK, res) =>
            if cachedK = k then res
            else
              let val res' = loadFileUncached k
              in cacheRef := SOME (k, res'); res' end
        | NONE =>
            let val res' = loadFileUncached k
            in cacheRef := SOME (k, res'); res' end
      and loadFileUncached (k : int) : (int * ell_entry_raw list) vector option =
        if not (MathData.hasPackage (cfg, MathData.EllData)) then NONE
        else
          let
            val d = MathData.loadPackageFile (cfg, MathData.EllData, "ell" ^ Int.toString k)
          in
            SOME (parseEllDatum d)
          end
          handle MathError.Error {kind = MathError.DataMissing, ...} => NONE
    in
      fn cond : int =>
        if cond < 1 then NONE
        else
          case loadFile (cond div 1000) of
            NONE => NONE
          | SOME bucketVec => SOME (bsearchEll (bucketVec, cond))
    end

  (* ---- galdata / galpol hook ---- *)

  fun galHook (cfg : MathData.config) : gal_hook =
    {
      readBytes = fn relPath =>
        (SOME (MathData.readPackageBytes (cfg, MathData.GalData, relPath))
         handle MathError.Error {kind = MathError.DataMissing, ...} => NONE),
      readNames = fn n =>
        if n < 1 orelse not (MathData.hasPackage (cfg, MathData.GalData)) then NONE
        else
          let
            val d = MathData.loadPackageFile (cfg, MathData.GalData, "NAM" ^ Int.toString n)
          in
            case d of
              MathData.DVec v =>
                SOME (Vector.map (fn item =>
                  case item of
                    MathData.DStr s => s
                  | _ => "") v)
            | _ => NONE
          end
          handle MathError.Error {kind = MathError.DataMissing, ...} => NONE,
      readPolText = fn (ord, idx, fileName) =>
        if ord < 1 orelse idx < 1 orelse not (MathData.hasPackage (cfg, MathData.GalPol)) then NONE
        else
          let
            val () = validateRelPath ("MathTables.galHook.readPolText", fileName)
            val relPath = OS.Path.concat (OS.Path.concat (Int.toString ord, Int.toString idx), fileName)
          in
            SOME (MathData.readPackageText (cfg, MathData.GalPol, relPath))
            handle MathError.Error {kind = MathError.DataMissing, ...} => NONE
          end
    }

  (* ---- nflistdata / nftables hook ---- *)

  exception BadQtExpr

  fun bitLen (x : IntInf.int) : int =
    let val ax = IntInf.abs x
    in if ax = zeroI then 1 else IntInf.log2 ax + 1 end

  fun checkPolyCoeffs (bdg : MathBudget.t, oper : string, v : IntInf.int vector) : unit =
    let
      val maxBits = #maxBits bdg
    in
      Vector.app (fn c =>
        if c <> zeroI andalso bitLen c > maxBits then
          MathBudget.checkBits (bdg, oper, bitLen c)
        else ()) v
    end

  fun trimPolyVec (v : IntInf.int vector) : IntInf.int vector =
    let
      fun lastNonZero i =
        if i < 0 then 0
        else if Vector.sub (v, i) <> zeroI then i + 1
        else lastNonZero (i - 1)
      val len = lastNonZero (Vector.length v - 1)
    in
      Vector.tabulate (len, fn i => Vector.sub (v, i))
    end

  fun vecAdd (bdg : MathBudget.t, a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
    let
      val na = Vector.length a
      val nb = Vector.length b
      val n = Int.max (na, nb)
      val res = trimPolyVec (Vector.tabulate (n, fn i =>
        let
          val va = if i < na then Vector.sub (a, i) else zeroI
          val vb = if i < nb then Vector.sub (b, i) else zeroI
        in
          IntInf.+ (va, vb)
        end))
      val () = checkPolyCoeffs (bdg, "MathTables.nfHook.readQtExprs", res)
    in
      res
    end

  fun vecNeg (a : IntInf.int vector) : IntInf.int vector =
    Vector.map IntInf.~ a

  fun vecSub (bdg : MathBudget.t, a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
    vecAdd (bdg, a, vecNeg b)

  fun vecMul (bdg : MathBudget.t, a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      if na = 0 orelse nb = 0 then Vector.fromList []
      else
        let
          val degInf = IntInf.+ (IntInf.fromInt (na - 1), IntInf.fromInt (nb - 1))
          val maxDegInf = IntInf.fromInt (#maxDegree bdg)
          val () =
            if IntInf.> (degInf, maxDegInf) then
              MathError.raiseError
                (MathError.Budget, "MathTables.nfHook.readQtExprs",
                 "polynomial degree " ^ IntInf.toString degInf ^ " exceeds budget " ^ IntInf.toString maxDegInf)
            else ()
          val arr = Array.array (na + nb - 1, zeroI)
          fun li i =
            if i >= na then ()
            else
              let
                val ai = Vector.sub (a, i)
                fun lj j =
                  if j >= nb then ()
                  else
                    (Array.update (arr, i + j, IntInf.+ (Array.sub (arr, i + j), IntInf.* (ai, Vector.sub (b, j))));
                     lj (j + 1))
              in
                if ai <> zeroI then lj 0 else ();
                li (i + 1)
              end
          val () = li 0
          val res = trimPolyVec (Array.vector arr)
          val () = checkPolyCoeffs (bdg, "MathTables.nfHook.readQtExprs", res)
        in
          res
        end
    end

  fun vecPow (bdg : MathBudget.t, a : IntInf.int vector, e : int) : IntInf.int vector =
    if e < 0 then raise BadQtExpr
    else if e = 0 then Vector.fromList [oneI]
    else if Vector.length a = 0 then Vector.fromList []
    else if Vector.length a = 1 then
      let
        val c = Vector.sub (a, 0)
      in
        if c = oneI then Vector.fromList [oneI]
        else if c = negOneI then Vector.fromList [if e mod 2 = 0 then oneI else negOneI]
        else
          let
            val estBits = IntInf.* (IntInf.fromInt e, IntInf.fromInt (bitLen c))
            val maxBitsInf = IntInf.fromInt (#maxBits bdg)
            val () =
              if IntInf.> (estBits, maxBitsInf) then
                MathError.raiseError
                  (MathError.Budget, "MathTables.nfHook.readQtExprs",
                   "integer exponentiation bit size exceeds budget " ^ IntInf.toString maxBitsInf)
              else ()
            fun powI (base, k, acc) =
              if k = 0 then acc
              else
                let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
                in
                  if k = 1 then acc'
                  else powI (IntInf.* (base, base), k div 2, acc')
                end
            val r = powI (c, e, oneI)
          in
            Vector.fromList [r]
          end
      end
    else
      let
        val degA = Vector.length a - 1
        val degInf = IntInf.* (IntInf.fromInt degA, IntInf.fromInt e)
        val maxDegInf = IntInf.fromInt (#maxDegree bdg)
        val () =
          if IntInf.> (degInf, maxDegInf) then
            MathError.raiseError
              (MathError.Budget, "MathTables.nfHook.readQtExprs",
               "polynomial degree " ^ IntInf.toString degInf ^ " exceeds budget " ^ IntInf.toString maxDegInf)
          else ()
        fun go (base, k, acc) =
          if k = 0 then acc
          else
            let val acc' = if k mod 2 = 1 then vecMul (bdg, acc, base) else acc in
              if k = 1 then acc'
              else go (vecMul (bdg, base, base), k div 2, acc')
            end
      in
        go (a, e, Vector.fromList [oneI])
      end

  fun evalQtDatumAtT (bdg : MathBudget.t, deg : int, d : MathData.datum, tVal : IntInf.int)
      : IntInf.int vector option =
    let
      val vecFromT =
        case d of
          MathData.DVec v =>
            if Vector.length v = deg + 1 then
              let
                fun evalCoeff (MathData.DVec csV) : IntInf.int option =
                      let
                        val nC = Vector.length csV
                        fun go (j, acc) =
                          if j < 0 then SOME acc
                          else
                            case evalIntOpt (Vector.sub (csV, j)) of
                              SOME k => go (j - 1, IntInf.+ (IntInf.* (acc, tVal), k))
                            | NONE => NONE
                      in
                        go (nC - 1, zeroI)
                      end
                  | evalCoeff other = evalIntOpt other
                val itemsOpt = Vector.foldr (fn (item, acc) =>
                  case acc of
                    NONE => NONE
                  | SOME xs => (case evalCoeff item of SOME k => SOME (k :: xs) | NONE => NONE))
                  (SOME []) v
              in
                Option.map (fn xs => trimPolyVec (Vector.fromList xs)) itemsOpt
              end
            else NONE
        | _ => NONE
    in
      case vecFromT of
        SOME cs =>
          if Vector.length cs = deg + 1 then SOME cs else NONE
      | NONE =>
          (case d of
             MathData.DVec _ => NONE
           | _ =>
               let
                 fun eval (node : MathData.datum) : IntInf.int vector =
                   case node of
                     MathData.DInt k => if k = zeroI then Vector.fromList [] else Vector.fromList [k]
                   | MathData.DRat q =>
                       if Rational.den q = oneI then
                         let val n = Rational.num q
                         in if n = zeroI then Vector.fromList [] else Vector.fromList [n] end
                       else raise BadQtExpr
                   | MathData.DVar "x" => Vector.fromList [zeroI, oneI]
                   | MathData.DVar "t" => if tVal = zeroI then Vector.fromList [] else Vector.fromList [tVal]
                   | MathData.DVar "a" => if tVal = zeroI then Vector.fromList [] else Vector.fromList [tVal]
                   | MathData.DVar _ => Vector.fromList [zeroI, oneI]
                   | MathData.DNeg a => vecNeg (eval a)
                   | MathData.DAdd (a, b) => vecAdd (bdg, eval a, eval b)
                   | MathData.DSub (a, b) => vecSub (bdg, eval a, eval b)
                   | MathData.DMul (a, b) => vecMul (bdg, eval a, eval b)
                   | MathData.DPow (a, e) => vecPow (bdg, eval a, e)
                   | _ => raise BadQtExpr
                 val cs = eval d
               in
                 if Vector.length cs = deg + 1 then SOME cs else NONE
               end
               handle BadQtExpr => NONE
                    | MathError.Error {kind = MathError.Domain, ...} => NONE)
    end

  fun nfHook (cfg : MathData.config) : nf_hook =
    let
      val qtCacheRef : ((int * int) * MathData.datum list option) option ref = ref NONE
      fun loadQtData (deg : int, tIdx : int) : MathData.datum list option =
        case !qtCacheRef of
          SOME ((d0, t0), res) =>
            if d0 = deg andalso t0 = tIdx then res
            else
              let val res' = loadQtUncached (deg, tIdx)
              in qtCacheRef := SOME ((deg, tIdx), res'); res' end
        | NONE =>
            let val res' = loadQtUncached (deg, tIdx)
            in qtCacheRef := SOME ((deg, tIdx), res'); res' end
      and loadQtUncached (deg : int, tIdx : int) : MathData.datum list option =
        if deg < 0 orelse tIdx < 0 orelse not (MathData.hasPackage (cfg, MathData.NfListData)) then NONE
        else
          let
            val relPath = OS.Path.concat (OS.Path.concat (Int.toString deg, Int.toString tIdx), "QT")
          in
            SOME (MathData.loadPackageLines (cfg, MathData.NfListData, relPath))
            handle MathError.Error {kind = MathError.DataMissing, ...} => NONE
                 | MathError.Error {kind = MathError.Domain, ...} => NONE
          end
    in
      {
        readA5Bucket = fn (realFlag, bucket) =>
          if realFlag < 0 orelse bucket < 0 orelse not (MathData.hasPackage (cfg, MathData.NfListData)) then NONE
          else
            let
              val relPath =
                OS.Path.concat (OS.Path.concat (OS.Path.concat ("5", "4"), Int.toString realFlag),
                                Int.toString bucket)
              val lines =
                SOME (MathData.loadPackageLines (cfg, MathData.NfListData, relPath))
                handle MathError.Error {kind = MathError.DataMissing, ...} => NONE
              fun parseEntry (MathData.DVec v) =
                    if Vector.length v >= 2 then
                      (case (datumToIntVecOpt (Vector.sub (v, 0)), evalIntOpt (Vector.sub (v, 1))) of
                         (SOME csV, SOME fVal) => SOME (fVal, csV)
                       | _ => NONE)
                    else NONE
                | parseEntry _ = NONE
            in
              case lines of
                NONE => SOME []
              | SOME ds => SOME (List.mapPartial parseEntry ds)
            end,
        readQtExprs = fn (deg, tIdx, tVal) =>
          if deg < 0 orelse tIdx < 0 then NONE
          else
            (case loadQtData (deg, tIdx) of
               NONE => NONE
             | SOME ds => SOME (List.mapPartial (fn d => evalQtDatumAtT (#budget cfg, deg, d, tVal)) ds)),
        readNfTable = fn gName =>
          if not (MathData.hasPackage (cfg, MathData.NfTables)) then NONE
          else
            let
              val () = validateRelPath ("MathTables.nfHook.readNfTable", gName)
              val lines =
                SOME (MathData.loadPackageLines (cfg, MathData.NfTables, gName))
                handle MathError.Error {kind = MathError.DataMissing, ...} => NONE
              fun parseEntry (MathData.DVec v) =
                    if Vector.length v >= 2 then
                      (case (datumToIntVecOpt (Vector.sub (v, 0)), evalIntOpt (Vector.sub (v, 1))) of
                         (SOME csV, SOME disc) => SOME (csV, disc)
                       | _ => NONE)
                    else NONE
                | parseEntry _ = NONE
            in
              Option.map (List.mapPartial parseEntry) lines
            end
      }
    end

  (* ---- Magma open-dataset hooks ---- *)

  (* ---- 1. Conway polynomials hook (`conway`) ---- *)

  fun normalizeConwayCoeffs (p : IntInf.int, deg : int, cs : IntInf.int vector)
      : IntInf.int vector option =
    if Vector.length cs <> deg + 1 then NONE
    else
      let
        val norm = Vector.map (fn c => IntInf.mod (c, p)) cs
      in
        if Vector.sub (norm, deg) = oneI then SOME norm else NONE
      end

  fun matchConwayDatum (allowImplicitP : bool, p : IntInf.int, deg : int, d : MathData.datum)
      : IntInf.int vector option =
    let
      val degInf = IntInf.fromInt deg
      fun checkSingle (MathData.DVec v) =
            let
              val len = Vector.length v
            in
              if len = 3 then
                (case (evalIntOpt (Vector.sub (v, 0)),
                       evalIntOpt (Vector.sub (v, 1)),
                       datumToIntVecOpt (Vector.sub (v, 2))) of
                   (SOME ep, SOME en, SOME cs) =>
                     if ep = p andalso en = degInf then normalizeConwayCoeffs (p, deg, cs)
                     else NONE
                 | _ => NONE)
              else if allowImplicitP andalso len = 2 then
                (case (evalIntOpt (Vector.sub (v, 0)),
                       datumToIntVecOpt (Vector.sub (v, 1))) of
                   (SOME en, SOME cs) =>
                     if en = degInf then normalizeConwayCoeffs (p, deg, cs)
                     else NONE
                 | _ => NONE)
              else NONE
            end
        | checkSingle _ = NONE
    in
      case checkSingle d of
        SOME res => SOME res
      | NONE =>
          (case d of
             MathData.DVec outer =>
               let
                 val m = Vector.length outer
                 fun scan i =
                   if i >= m then NONE
                   else
                     case checkSingle (Vector.sub (outer, i)) of
                       SOME res => SOME res
                     | NONE => scan (i + 1)
               in
                 scan 0
               end
           | _ => NONE)
    end

  fun searchConwayText (bdg : MathBudget.t, allowImplicitP : bool, p : IntInf.int, deg : int, text : string)
      : IntInf.int vector option =
    let
      val lines = String.fields (fn c => c = #"\n") text
      fun scan [] = NONE
        | scan (rawLine :: rest) =
            let
              val cleaned = stripTrailingDelim (stripLineComment rawLine)
            in
              if isGapWrapperLine cleaned then scan rest
              else
                let
                  val dOpt =
                    SOME (MathData.parseDatum (bdg, cleaned))
                    handle MathError.Error {kind = MathError.Domain, ...} => NONE
                in
                  case dOpt of
                    NONE => scan rest
                  | SOME d =>
                      (case matchConwayDatum (allowImplicitP, p, deg, d) of
                         SOME cs => SOME cs
                       | NONE => scan rest)
                end
            end
    in
      scan lines
    end

  fun conwayHook (cfg : MathData.config) : conway_hook =
    fn (p : IntInf.int, deg : int) =>
      if IntInf.< (p, twoI) orelse deg < 1 orelse not (MathData.hasPackage (cfg, MathData.ConwayPolys)) then NONE
      else
        let
          val bdg = #budget cfg
          val perPrime = "conway_" ^ IntInf.toString p ^ ".txt"
        in
          case readOptionalPackageText (cfg, MathData.ConwayPolys, perPrime) of
            SOME txt => searchConwayText (bdg, true, p, deg, txt)
          | NONE =>
              (case readOptionalPackageText (cfg, MathData.ConwayPolys, "conway.txt") of
                 SOME txt => searchConwayText (bdg, false, p, deg, txt)
               | NONE =>
                   (case readOptionalPackageText (cfg, MathData.ConwayPolys, "CPimport.txt") of
                      SOME txt => searchConwayText (bdg, false, p, deg, txt)
                    | NONE => NONE))
        end

  (* ---- 2. SmallGroups hook (`smallgrp`) ---- *)

  fun isStructuredDatum (d : MathData.datum) : bool =
    case d of
      MathData.DVec v =>
        let
          val n = Vector.length v
          fun hasNonInt i =
            if i >= n then false
            else
              case Vector.sub (v, i) of
                MathData.DInt _ => hasNonInt (i + 1)
              | MathData.DNeg (MathData.DInt _) => hasNonInt (i + 1)
              | _ => true
        in
          hasNonInt 0
        end
    | _ => false

  fun unwrapSingleLineDatumList (d : MathData.datum) : MathData.datum list =
    case d of
      MathData.DVec outer =>
        let
          val n = Vector.length outer
          fun allVecs i =
            if i >= n then true
            else
              case Vector.sub (outer, i) of
                MathData.DVec _ => allVecs (i + 1)
              | _ => false
        in
          if n = 0 then []
          else if n >= 2 andalso allVecs 0 then
            Vector.foldr op:: [] outer
          else if n = 1 andalso isStructuredDatum (Vector.sub (outer, 0)) then
            [Vector.sub (outer, 0)]
          else
            [d]
        end
    | _ => [d]

  fun parseSmallGroupEntries (bdg : MathBudget.t, text : string) : (int * MathData.datum) list =
    let
      val rawLines = String.fields (fn c => c = #"\n") text
      val nonEmpty =
        List.rev (List.foldl (fn (rawLine, acc) =>
          let
            val stripped = stripLineComment rawLine
            val cleaned = stripTrailingDelim stripped
          in
            if isGapWrapperLine cleaned then acc else (stripped, cleaned) :: acc
          end) [] rawLines)
    in
      case nonEmpty of
        [] => []
      | [(stripped, cleaned)] =>
          (case splitOnTabOutsideQuotes stripped of
             SOME (idStr :: payloadRest) =>
               (case parseExactInt idStr of
                  SOME id =>
                    if id >= 1 then
                      let
                        val payloadStr = trim (String.concatWith "\t" payloadRest)
                        val dOpt =
                          SOME (MathData.parseDatum (bdg, payloadStr))
                          handle MathError.Error {kind = MathError.Domain, ...} => NONE
                      in
                        case dOpt of
                          SOME d => [(id, d)]
                        | NONE => []
                      end
                    else []
                | NONE => [])
           | _ =>
               let
                 val dOpt =
                   SOME (MathData.parseDatum (bdg, cleaned))
                   handle MathError.Error {kind = MathError.Domain, ...} => NONE
               in
                 case dOpt of
                   NONE => []
                 | SOME d =>
                     let
                       val items = unwrapSingleLineDatumList d
                       fun numberFrom (_, []) = []
                         | numberFrom (k, x :: xs) = (k, x) :: numberFrom (k + 1, xs)
                     in
                       numberFrom (1, items)
                     end
               end)
      | lines =>
          let
            fun step ((stripped, cleaned), (nextId, acc)) =
              case splitOnTabOutsideQuotes stripped of
                SOME (idStr :: payloadRest) =>
                  (case parseExactInt idStr of
                     SOME id =>
                       if id >= 1 then
                         let
                           val payloadStr = trim (String.concatWith "\t" payloadRest)
                           val dOpt =
                             SOME (MathData.parseDatum (bdg, payloadStr))
                             handle MathError.Error {kind = MathError.Domain, ...} => NONE
                         in
                           case dOpt of
                             SOME d => (nextId + 1, (id, d) :: acc)
                           | NONE => (nextId, acc)
                         end
                       else (nextId, acc)
                   | NONE => (nextId, acc))
              | _ =>
                  let
                    val dOpt =
                      SOME (MathData.parseDatum (bdg, cleaned))
                      handle MathError.Error {kind = MathError.Domain, ...} => NONE
                  in
                    case dOpt of
                      SOME d => (nextId + 1, (nextId, d) :: acc)
                    | NONE => (nextId, acc)
                  end
            val (_, revEntries) = List.foldl step (1, []) lines
          in
            List.rev revEntries
          end
    end

  fun smallGroupHook (cfg : MathData.config) : small_group_hook =
    let
      fun loadOrder (order : int) : (int * MathData.datum) list option =
        if order < 1 orelse not (MathData.hasPackage (cfg, MathData.SmallGroups)) then NONE
        else
          let
            val relPath = "order_" ^ Int.toString order ^ ".txt"
          in
            case readOptionalPackageText (cfg, MathData.SmallGroups, relPath) of
              NONE => NONE
            | SOME txt => SOME (parseSmallGroupEntries (#budget cfg, txt))
          end
    in
      {
        countOfOrder = fn order =>
          Option.map List.length (loadOrder order),
        loadSpec = fn (order, id) =>
          if id < 1 then NONE
          else
            case loadOrder order of
              NONE => NONE
            | SOME entries =>
                (case List.find (fn (k, _) => k = id) entries of
                   SOME (_, d) => SOME d
                 | NONE => NONE)
      }
    end

  (* ---- 3 & 4. TransitiveGroups / PrimitiveGroups hooks (`transgrp`, `primgrp`) ---- *)

  fun validatePermImages (deg : int, imgs : int vector) : int vector option =
    if deg < 1 orelse Vector.length imgs <> deg then NONE
    else
      let
        val seen = Array.array (deg, false)
        fun check i =
          if i >= deg then true
          else
            let val v = Vector.sub (imgs, i)
            in
              if v < 1 orelse v > deg then false
              else if Array.sub (seen, v - 1) then false
              else (Array.update (seen, v - 1, true); check (i + 1))
            end
      in
        if check 0 then SOME imgs else NONE
      end

  (* Parse GAP disjoint/product cycle notation such as `"(1,2,3)(4,5)"` or `"()"`
     into a validated 1-based right-action image vector on `{1, ..., deg}`. *)
  fun parseCycleString (deg : int, text : string) : int vector option =
    if deg < 1 then NONE
    else
      let
        val s = trim text
        val n = String.size s
        val img = Array.tabulate (deg, fn i => i + 1)

        fun skipWs i =
          if i < n andalso Char.isSpace (String.sub (s, i)) then skipWs (i + 1) else i

        fun readPosInt i =
          let
            val start = skipWs i
            fun scan j =
              if j < n andalso Char.isDigit (String.sub (s, j)) then scan (j + 1) else j
            val stop = scan start
          in
            if stop = start then NONE
            else
              case parseExactInt (String.substring (s, start, stop - start)) of
                SOME k => if k >= 1 andalso k <= deg then SOME (k, stop) else NONE
              | NONE => NONE
          end

        fun applyCycle (pts : int list) : bool =
          case pts of
            [] => true
          | [_] => true
          | first :: _ =>
              let
                val seen = Array.array (deg, false)
                val step = Array.tabulate (deg, fn i => i + 1)
                fun build [] = true
                  | build [last] =
                      if Array.sub (seen, last - 1) then false
                      else (Array.update (seen, last - 1, true);
                            Array.update (step, last - 1, first);
                            true)
                  | build (a :: (rest as b :: _)) =
                      if Array.sub (seen, a - 1) then false
                      else (Array.update (seen, a - 1, true);
                            Array.update (step, a - 1, b);
                            build rest)
              in
                if not (build pts) then false
                else
                  let
                    fun compose j =
                      if j >= deg then true
                      else
                        let val cur = Array.sub (img, j)
                        in Array.update (img, j, Array.sub (step, cur - 1)); compose (j + 1) end
                  in
                    compose 0
                  end
              end

        fun parseOneCycle i =
          let
            val j = skipWs i
          in
            if j < n andalso String.sub (s, j) = #")" then SOME ([], j + 1)
            else
              let
                fun items (pos, acc) =
                  case readPosInt pos of
                    NONE => NONE
                  | SOME (k, pos1) =>
                      let val pos2 = skipWs pos1
                      in
                        if pos2 >= n then NONE
                        else
                          case String.sub (s, pos2) of
                            #"," => items (pos2 + 1, k :: acc)
                          | #")" => SOME (List.rev (k :: acc), pos2 + 1)
                          | _ => NONE
                      end
              in
                items (j, [])
              end
          end

        fun parseAll (i, count) =
          let val j = skipWs i
          in
            if j >= n then count > 0
            else if String.sub (s, j) = #"(" then
              (case parseOneCycle (j + 1) of
                 NONE => false
               | SOME (pts, nextIdx) =>
                   applyCycle pts andalso parseAll (nextIdx, count + 1))
            else false
          end
      in
        if n = 0 then NONE
        else if parseAll (0, 0) then SOME (Array.vector img)
        else NONE
      end

  fun parsePermGenDatum (deg : int, d : MathData.datum) : int vector option =
    case d of
      MathData.DVecSmall v => validatePermImages (deg, v)
    | MathData.DVec v =>
        let
          val intsOpt = Vector.foldr (fn (e, acc) =>
            case acc of
              NONE => NONE
            | SOME xs =>
                (case evalSmallIntOpt e of
                   SOME k => SOME (k :: xs)
                 | NONE => NONE)) (SOME []) v
        in
          case intsOpt of
            SOME xs => validatePermImages (deg, Vector.fromList xs)
          | NONE => NONE
        end
    | MathData.DStr s => parseCycleString (deg, s)
    | _ => NONE

  fun parsePermGensDatum (deg : int, d : MathData.datum) : int vector list option =
    case d of
      MathData.DVec v =>
        Vector.foldr (fn (g, acc) =>
          case acc of
            NONE => NONE
          | SOME xs =>
              (case parsePermGenDatum (deg, g) of
                 SOME perm => SOME (perm :: xs)
               | NONE => NONE)) (SOME []) v
    | _ => NONE

  type perm_db_entry = int * {name : string, order : IntInf.int, gens : int vector list}

  fun parsePermEntryDatum (deg : int, fallbackId : int, d : MathData.datum) : perm_db_entry option =
    case d of
      MathData.DVec v =>
        let
          val len = Vector.length v
        in
          if len = 3 then
            (case (Vector.sub (v, 0), evalIntOpt (Vector.sub (v, 1)), parsePermGensDatum (deg, Vector.sub (v, 2))) of
               (MathData.DStr nm, SOME ord, SOME gs) =>
                 if IntInf.>= (ord, oneI) then SOME (fallbackId, {name = nm, order = ord, gens = gs})
                 else NONE
             | _ => NONE)
          else if len = 4 then
            (case (evalSmallIntOpt (Vector.sub (v, 0)), Vector.sub (v, 1),
                   evalIntOpt (Vector.sub (v, 2)), parsePermGensDatum (deg, Vector.sub (v, 3))) of
               (SOME id, MathData.DStr nm, SOME ord, SOME gs) =>
                 if id >= 1 andalso IntInf.>= (ord, oneI) then
                   SOME (id, {name = nm, order = ord, gens = gs})
                 else NONE
             | _ => NONE)
          else NONE
        end
    | _ => NONE

  fun parsePermGensField (bdg : MathBudget.t, deg : int, raw : string) : int vector list option =
    let
      val s = trim raw
    in
      if s = "" then SOME []
      else if String.sub (s, 0) = #"[" then
        let
          val dOpt =
            SOME (MathData.parseDatum (bdg, s))
            handle MathError.Error {kind = MathError.Domain, ...} => NONE
        in
          case dOpt of
            SOME d => parsePermGensDatum (deg, d)
          | NONE => NONE
        end
      else
        let
          val parts = List.filter (fn p => String.size p > 0) (List.map trim (String.fields (fn c => c = #";") s))
          fun parseParts [] = SOME []
            | parseParts (p :: ps) =
                (case (parseCycleString (deg, p), parseParts ps) of
                   (SOME g, SOME gs) => SOME (g :: gs)
                 | _ => NONE)
        in
          parseParts parts
        end
    end

  fun parsePermDbEntries (bdg : MathBudget.t, deg : int, text : string) : perm_db_entry list =
    let
      val rawLines = String.fields (fn c => c = #"\n") text
      val nonEmpty =
        List.rev (List.foldl (fn (rawLine, acc) =>
          let
            val stripped = stripLineComment rawLine
            val cleaned = stripTrailingDelim stripped
          in
            if isGapWrapperLine cleaned then acc else (stripped, cleaned) :: acc
          end) [] rawLines)

      fun parseTsvEntry (cols : string list, fallbackId : int) : perm_db_entry option =
        case cols of
          [nm, ordStr, gensStr] =>
            (case (parseExactIntInf ordStr, parsePermGensField (bdg, deg, gensStr)) of
               (SOME ord, SOME gs) =>
                 if IntInf.>= (ord, oneI) then SOME (fallbackId, {name = trim nm, order = ord, gens = gs})
                 else NONE
             | _ => NONE)
        | [idStr, nm, ordStr, gensStr] =>
            (case (parseExactInt idStr, parseExactIntInf ordStr, parsePermGensField (bdg, deg, gensStr)) of
               (SOME id, SOME ord, SOME gs) =>
                 if id >= 1 andalso IntInf.>= (ord, oneI) then
                   SOME (id, {name = trim nm, order = ord, gens = gs})
                 else NONE
             | _ => NONE)
        | _ => NONE

      fun parseDatumList (ds : MathData.datum list) : perm_db_entry list =
        let
          fun go (_, [], acc) = List.rev acc
            | go (nextId, d :: rest, acc) =
                case parsePermEntryDatum (deg, nextId, d) of
                  SOME ent => go (nextId + 1, rest, ent :: acc)
                | NONE => go (nextId, rest, acc)
        in
          go (1, ds, [])
        end
    in
      case nonEmpty of
        [] => []
      | [(stripped, cleaned)] =>
          (case splitOnTabOutsideQuotes stripped of
             SOME cols =>
               (case parseTsvEntry (cols, 1) of
                  SOME ent => [ent]
                | NONE => [])
           | NONE =>
               let
                 val dOpt =
                   SOME (MathData.parseDatum (bdg, cleaned))
                   handle MathError.Error {kind = MathError.Domain, ...} => NONE
               in
                 case dOpt of
                   NONE => []
                 | SOME d =>
                     (case parsePermEntryDatum (deg, 1, d) of
                        SOME ent => [ent]
                      | NONE =>
                          (case d of
                             MathData.DVec outer => parseDatumList (Vector.foldr op:: [] outer)
                           | _ => []))
               end)
      | lines =>
          let
            fun step ((stripped, cleaned), (nextId, acc)) =
              case splitOnTabOutsideQuotes stripped of
                SOME cols =>
                  (case parseTsvEntry (cols, nextId) of
                     SOME ent => (nextId + 1, ent :: acc)
                   | NONE => (nextId, acc))
              | NONE =>
                  let
                    val dOpt =
                      SOME (MathData.parseDatum (bdg, cleaned))
                      handle MathError.Error {kind = MathError.Domain, ...} => NONE
                  in
                    case dOpt of
                      NONE => (nextId, acc)
                    | SOME d =>
                        (case parsePermEntryDatum (deg, nextId, d) of
                           SOME ent => (nextId + 1, ent :: acc)
                         | NONE => (nextId, acc))
                  end
            val (_, revEntries) = List.foldl step (1, []) lines
          in
            List.rev revEntries
          end
    end

  fun mkPermDbHook (cfg : MathData.config, pkg : MathData.package) : perm_db_hook =
    let
      fun loadDeg (deg : int) : perm_db_entry list option =
        if deg < 1 orelse not (MathData.hasPackage (cfg, pkg)) then NONE
        else
          let
            val relPath = "deg_" ^ Int.toString deg ^ ".txt"
          in
            case readOptionalPackageText (cfg, pkg, relPath) of
              NONE => NONE
            | SOME txt => SOME (parsePermDbEntries (#budget cfg, deg, txt))
          end
    in
      {
        countOfDegree = fn deg =>
          Option.map List.length (loadDeg deg),
        loadGens = fn (deg, id) =>
          if id < 1 then NONE
          else
            case loadDeg deg of
              NONE => NONE
            | SOME entries =>
                (case List.find (fn (k, _) => k = id) entries of
                   SOME (_, recVal) => SOME recVal
                 | NONE => NONE)
      }
    end

  fun transGroupHook (cfg : MathData.config) : perm_db_hook =
    mkPermDbHook (cfg, MathData.TransGroups)

  fun primGroupHook (cfg : MathData.config) : perm_db_hook =
    mkPermDbHook (cfg, MathData.PrimGroups)

  (* ---- 5. BKLC linear-code table hook (`bklc`) ---- *)

  fun parseBklcGenMatrix (bdg : MathBudget.t, k : int, n : int, raw : string)
      : IntInf.int vector vector option option =
    let
      val s = trim raw
      val lower = asciiLower s
    in
      if s = "" orelse s = "-" orelse lower = "none" then SOME NONE
      else
        let
          val () = MathBudget.checkMatrixDim (bdg, "MathTables.bklcHook", k, n)
          val rowsOpt : IntInf.int vector vector option =
            if String.sub (s, 0) = #"[" then
              let
                val dOpt =
                  SOME (MathData.parseDatum (bdg, s))
                  handle MathError.Error {kind = MathError.Domain, ...} => NONE
              in
                case dOpt of
                  SOME (MathData.DVec outer) =>
                    let
                      val parsed = Vector.foldr (fn (r, acc) =>
                        case acc of
                          NONE => NONE
                        | SOME xs =>
                            (case datumToIntVecOpt r of
                               SOME rv => SOME (rv :: xs)
                             | NONE => NONE)) (SOME []) outer
                    in
                      Option.map Vector.fromList parsed
                    end
                | _ => NONE
              end
            else
              let
                val rowStrs = List.filter (fn r => String.size r > 0)
                                (List.map trim (String.fields (fn c => c = #";") s))
                fun parseRow (rStr : string) : IntInf.int vector option =
                  let
                    val toks = String.tokens (fn c => Char.isSpace c orelse c = #",") rStr
                    fun parseToks [] = SOME []
                      | parseToks (t :: ts) =
                          (case (parseExactIntInf t, parseToks ts) of
                             (SOME v, SOME vs) => SOME (v :: vs)
                           | _ => NONE)
                  in
                    Option.map Vector.fromList (parseToks toks)
                  end
                fun parseAll [] = SOME []
                  | parseAll (r :: rs) =
                      (case (parseRow r, parseAll rs) of
                         (SOME rv, SOME rvs) => SOME (rv :: rvs)
                       | _ => NONE)
              in
                Option.map Vector.fromList (parseAll rowStrs)
              end
        in
          case rowsOpt of
            NONE => NONE
          | SOME mat =>
              if Vector.length mat = k andalso
                 Vector.foldl (fn (r, ok) => ok andalso Vector.length r = n) true mat
              then SOME (SOME mat)
              else NONE
        end
    end

  fun bklcHook (cfg : MathData.config) : bklc_hook =
    fn (q : IntInf.int, n : int, k : int) =>
      if IntInf.< (q, twoI) orelse n < 1 orelse k < 0 orelse k > n
         orelse not (MathData.hasPackage (cfg, MathData.BklcCodes))
      then NONE
      else
        let
          val bdg = #budget cfg
          val relPath = "q_" ^ IntInf.toString q ^ ".tsv"
        in
          case readOptionalPackageText (cfg, MathData.BklcCodes, relPath) of
            NONE => NONE
          | SOME txt =>
              let
                val rows = MathData.parseTsvLines (bdg, txt)
                val (hasQCol, dataRows) =
                  case rows of
                    [] => (false, [])
                  | first :: rest =>
                      if Vector.length first >= 1 andalso parseExactInt (Vector.sub (first, 0)) = NONE then
                        (asciiLower (trim (Vector.sub (first, 0))) = "q", rest)
                      else (false, rows)
                fun scan [] = NONE
                  | scan (row :: rest) =
                      let
                        val m = Vector.length row
                        val matched =
                          if hasQCol then
                            if m < 5 then NONE
                            else
                              (case (parseExactIntInf (Vector.sub (row, 0)),
                                     parseExactInt (Vector.sub (row, 1)),
                                     parseExactInt (Vector.sub (row, 2)),
                                     parseExactInt (Vector.sub (row, 3)),
                                     parseExactInt (Vector.sub (row, 4))) of
                                 (SOME rq, SOME rn, SOME rk, SOME lo, SOME hi) =>
                                   if rq = q andalso rn = n andalso rk = k andalso lo >= 0 andalso hi >= lo then
                                     let val genStr = if m >= 6 then Vector.sub (row, 5) else ""
                                     in
                                       case parseBklcGenMatrix (bdg, k, n, genStr) of
                                         SOME genOpt => SOME {lowerBound = lo, upperBound = hi, genRowsOpt = genOpt}
                                       | NONE => NONE
                                     end
                                   else NONE
                               | _ => NONE)
                          else
                            if m < 4 then NONE
                            else
                              (case (parseExactInt (Vector.sub (row, 0)),
                                     parseExactInt (Vector.sub (row, 1)),
                                     parseExactInt (Vector.sub (row, 2)),
                                     parseExactInt (Vector.sub (row, 3))) of
                                 (SOME rn, SOME rk, SOME lo, SOME hi) =>
                                   if rn = n andalso rk = k andalso lo >= 0 andalso hi >= lo then
                                     let val genStr = if m >= 5 then Vector.sub (row, 4) else ""
                                     in
                                       case parseBklcGenMatrix (bdg, k, n, genStr) of
                                         SOME genOpt => SOME {lowerBound = lo, upperBound = hi, genRowsOpt = genOpt}
                                       | NONE => NONE
                                     end
                                   else NONE
                               | _ => NONE)
                      in
                        case matched of
                          SOME res => SOME res
                        | NONE => scan rest
                      end
              in
                scan dataRows
              end
        end

  (* ---- 6. PALP / Kreuzer-Skarke reflexive polytope hook (`polytopes`) ---- *)

  fun transposeIntMat (mat : IntInf.int vector vector) : IntInf.int vector vector =
    let
      val r = Vector.length mat
    in
      if r = 0 then Vector.fromList []
      else
        let
          val c = Vector.length (Vector.sub (mat, 0))
        in
          Vector.tabulate (c, fn j =>
            Vector.tabulate (r, fn i => Vector.sub (Vector.sub (mat, i), j)))
        end
    end

  fun parsePalpPolytopes (bdg : MathBudget.t, dim : int, targetId : int, text : string)
      : IntInf.int vector vector option =
    let
      val lines = String.fields (fn c => c = #"\n") text
      fun nextNonEmpty [] = []
        | nextNonEmpty (raw :: rest) =
            let val s = stripLineComment raw
            in if s = "" then nextNonEmpty rest else s :: rest end

      fun parseIntRow (expectedCols : int, line : string) : IntInf.int vector option =
        let
          val toks = String.tokens Char.isSpace line
          fun parseAll [] = SOME []
            | parseAll (t :: ts) =
                (case (parseExactIntInf t, parseAll ts) of
                   (SOME v, SOME vs) => SOME (v :: vs)
                 | _ => NONE)
        in
          if List.length toks <> expectedCols then NONE
          else Option.map Vector.fromList (parseAll toks)
        end

      fun takeRows (0, rem, acc) = SOME (List.rev acc, rem)
        | takeRows (_, [], _) = NONE
        | takeRows (k, raw :: rest, acc) =
            let val s = stripLineComment raw
            in
              if s = "" then takeRows (k, rest, acc)
              else takeRows (k - 1, rest, s :: acc)
            end

      fun parseDatumMode (curId : int, rem : string list) : IntInf.int vector vector option =
        case nextNonEmpty rem of
          [] => NONE
        | line :: rest =>
            let
              val cleaned = stripTrailingDelim line
            in
              if isGapWrapperLine cleaned then parseDatumMode (curId, rest)
              else if curId < targetId then parseDatumMode (curId + 1, rest)
              else
                let
                  val dOpt =
                    SOME (MathData.parseDatum (bdg, cleaned))
                    handle MathError.Error {kind = MathError.Domain, ...} => NONE
                in
                  case dOpt of
                    SOME (MathData.DVec outer) =>
                      let
                        val rowsOpt = Vector.foldr (fn (r, acc) =>
                          case acc of
                            NONE => NONE
                          | SOME xs =>
                              (case datumToIntVecOpt r of
                                 SOME rv =>
                                   if Vector.length rv = dim then SOME (rv :: xs) else NONE
                               | NONE => NONE)) (SOME []) outer
                      in
                        Option.map Vector.fromList rowsOpt
                      end
                  | _ => NONE
                end
            end

      fun parsePalpBlocks (curId : int, rem : string list) : IntInf.int vector vector option =
        case nextNonEmpty rem of
          [] => NONE
        | hdr :: rest =>
            (case String.tokens Char.isSpace hdr of
               rStr :: cStr :: _ =>
                 (case (parseExactInt rStr, parseExactInt cStr) of
                    (SOME r, SOME c) =>
                      if r < 1 orelse c < 1 then NONE
                      else
                        let
                          val () = MathBudget.checkMatrixDim (bdg, "MathTables.polytopeHook", r, c)
                        in
                          case takeRows (r, rest, []) of
                            NONE => NONE
                          | SOME (rowLines, afterBlock) =>
                              if curId < targetId then parsePalpBlocks (curId + 1, afterBlock)
                              else
                                let
                                  fun build [] = SOME []
                                    | build (rl :: rls) =
                                        (case (parseIntRow (c, rl), build rls) of
                                           (SOME rv, SOME rvs) => SOME (rv :: rvs)
                                         | _ => NONE)
                                in
                                  case build rowLines of
                                    NONE => NONE
                                  | SOME rows =>
                                      let val mat = Vector.fromList rows
                                      in
                                        if r = dim andalso c > dim then SOME (transposeIntMat mat)
                                        else if c = dim andalso r > dim then SOME mat
                                        else if c = dim then SOME mat
                                        else if r = dim then SOME (transposeIntMat mat)
                                        else NONE
                                      end
                                end
                        end
                  | _ => NONE)
             | _ => NONE)
    in
      case nextNonEmpty lines of
        [] => NONE
      | first :: _ =>
          if String.sub (first, 0) = #"[" then parseDatumMode (1, lines)
          else parsePalpBlocks (1, lines)
    end

  fun polytopeHook (cfg : MathData.config) : polytope_hook =
    fn (dim : int, id : int) =>
      if dim < 1 orelse id < 1 orelse not (MathData.hasPackage (cfg, MathData.ReflexivePolytopes)) then NONE
      else
        let
          val relPath = "dim_" ^ Int.toString dim ^ ".txt"
        in
          case readOptionalPackageText (cfg, MathData.ReflexivePolytopes, relPath) of
            NONE => NONE
          | SOME txt => parsePalpPolytopes (#budget cfg, dim, id, txt)
        end

  (* ---- 7. LMFDB table hook (`lmfdb`) ---- *)

  fun findLabelCol (headers : string vector) : int =
    let
      val n = Vector.length headers
      fun search (target : string, i : int) : int option =
        if i >= n then NONE
        else if asciiLower (trim (Vector.sub (headers, i))) = target then SOME i
        else search (target, i + 1)
    in
      case search ("label", 0) of
        SOME idx => idx
      | NONE =>
          (case search ("lmfdb_label", 0) of
             SOME idx => idx
           | NONE => 0)
    end

  fun lmfdbHook (cfg : MathData.config) : lmfdb_hook =
    fn (collection : string, label : string) =>
      let
        val () = validateRelPath ("MathTables.lmfdbHook", collection)
      in
        if String.size label = 0 orelse not (MathData.hasPackage (cfg, MathData.LmfdbTables)) then NONE
        else
          let
            val relPath =
              if String.isSuffix ".tsv" collection orelse String.isSuffix ".tsv.gz" collection then
                collection
              else
                collection ^ ".tsv"
          in
            case readOptionalPackageText (cfg, MathData.LmfdbTables, relPath) of
              NONE => NONE
            | SOME txt =>
                (case MathData.parseTsvLines (#budget cfg, txt) of
                   [] => NONE
                 | headers :: dataRows =>
                     let
                       val labelCol = findLabelCol headers
                       val numCols = Vector.length headers
                       fun scan [] = NONE
                         | scan (row :: rest) =
                             if labelCol < Vector.length row andalso Vector.sub (row, labelCol) = label then
                               SOME (List.tabulate (numCols, fn i =>
                                 (Vector.sub (headers, i),
                                  if i < Vector.length row then Vector.sub (row, i) else "")))
                             else scan rest
                     in
                       scan dataRows
                     end)
          end
      end
end
