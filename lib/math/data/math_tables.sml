(* Consolidated external PARI/GP mathematical table hooks bridging `MathData`
   to pure `lib/math/{poly,nf,curve}`.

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

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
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

  fun isReadableRegularFile (path : string) : bool =
    let
      val isDir = OS.FileSys.isDir path handle OS.SysErr _ => false
    in
      not isDir
      andalso (OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false)
    end

  fun evalIntOpt (d : MathData.datum) : IntInf.int option =
    case d of
      MathData.DInt k => SOME k
    | MathData.DNeg x => Option.map IntInf.~ (evalIntOpt x)
    | _ => NONE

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
    | _ => NONE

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

  fun readBoundedPkgBytes (cfg : MathData.config, pkg : MathData.package, relPath : string, oper : string)
      : Word8Vector.vector option =
    let
      val maxB = #maxDataBytes (#budget cfg)
      val () =
        if maxB < 0 then
          MathError.raiseError (MathError.Budget, oper, "negative maxDataBytes budget")
        else ()
      val () = validateRelPath (oper, relPath)
    in
      case MathData.resolveDataDir cfg of
        NONE => NONE
      | SOME root =>
          let
            val pkgDir = OS.Path.concat (root, MathData.packageName pkg)
            val full = OS.Path.concat (pkgDir, relPath)
            val isDir = OS.FileSys.isDir pkgDir handle OS.SysErr _ => false
          in
            if not isDir then NONE
            else if isReadableRegularFile full then
              if String.isSuffix ".gz" full then
                SOME (Byte.stringToBytes (MathData.readPackageText (cfg, pkg, relPath)))
                handle MathError.Error {kind = MathError.DataMissing, ...} => NONE
              else
                SOME (FileIo.readBytesBounded (IntInf.fromInt maxB, full))
                handle FileIo.FileTooLarge {limit, ...} =>
                  MathError.raiseError
                    (MathError.Budget, oper,
                     "data file '" ^ full ^ "' exceeds budget of " ^ IntInf.toString limit ^ " bytes")
                | OS.SysErr _ => NONE
                | IO.Io _ => NONE
            else if not (String.isSuffix ".gz" full) andalso isReadableRegularFile (full ^ ".gz") then
              SOME (Byte.stringToBytes (MathData.readPackageText (cfg, pkg, relPath)))
              handle MathError.Error {kind = MathError.DataMissing, ...} => NONE
            else NONE
          end
    end

  fun galHook (cfg : MathData.config) : gal_hook =
    {
      readBytes = fn relPath =>
        readBoundedPkgBytes (cfg, MathData.GalData, relPath, "MathTables.galHook.readBytes"),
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
end
