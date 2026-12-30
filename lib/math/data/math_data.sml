(* Bounded pure-SML reader for external mathematical data packages
   (PARI/GP `elldata`, `seadata`, `galdata`, `galpol`, `nflistdata`, `nftables`
   plus Magma-domain open datasets `conway`, `smallgrp`, `transgrp`, `primgrp`,
   `perfgrp`, `bklc`, `polytopes`, `lmfdb`, and custom packages), supporting
   plain-text, raw binary, TSV, and pre-allocation bounded `.gz` files.

   Implements: MATH_DATA *)

structure MathData :> MATH_DATA =
struct
  datatype datum =
      DInt of IntInf.int
    | DRat of Rational.t
    | DStr of string
    | DVec of datum vector
    | DVecSmall of int vector
    | DVar of string
    | DAdd of datum * datum
    | DSub of datum * datum
    | DMul of datum * datum
    | DPow of datum * int
    | DNeg of datum

  datatype package =
      EllData
    | SeaData
    | GalData
    | GalPol
    | NfListData
    | NfTables
    | ConwayPolys
    | SmallGroups
    | TransGroups
    | PrimGroups
    | PerfectGroups
    | BklcCodes
    | ReflexivePolytopes
    | LmfdbTables
    | CustomPkg of string

  type config = {
    dataDir : string option,
    budget : MathBudget.t
  }

  val maxNestingDepth : int = 256

  val defaultConfig : config = {
    dataDir = NONE,
    budget = MathBudget.default
  }

  fun packageName (pkg : package) : string =
    case pkg of
      EllData => "elldata"
    | SeaData => "seadata"
    | GalData => "galdata"
    | GalPol => "galpol"
    | NfListData => "nflistdata"
    | NfTables => "nftables"
    | ConwayPolys => "conway"
    | SmallGroups => "smallgrp"
    | TransGroups => "transgrp"
    | PrimGroups => "primgrp"
    | PerfectGroups => "perfgrp"
    | BklcCodes => "bklc"
    | ReflexivePolytopes => "polytopes"
    | LmfdbTables => "lmfdb"
    | CustomPkg name => name

  fun nonEmptyEnv (name : string) : string option =
    case OS.Process.getEnv name of
      SOME s => if String.size s > 0 then SOME s else NONE
    | NONE => NONE

  fun resolveDataDir (cfg : config) : string option =
    case #dataDir cfg of
      SOME d => if String.size d > 0 then SOME d else NONE
    | NONE =>
        (case nonEmptyEnv "RUNE_MATH_DATA" of
           SOME d => SOME d
         | NONE => nonEmptyEnv "PARI_DATADIR")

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

  fun validatePkg (oper : string, pkg : package) : unit =
    case pkg of
      CustomPkg name => validateRelPath (oper, name)
    | _ => ()

  fun hasPackage (cfg : config, pkg : package) : bool =
    let
      val validPkg =
        (validatePkg ("MathData.hasPackage", pkg); true)
        handle MathError.Error _ => false
    in
      if not validPkg then false
      else
        case resolveDataDir cfg of
          NONE => false
        | SOME root =>
            let
              val p = OS.Path.concat (root, packageName pkg)
            in
              OS.FileSys.isDir p handle OS.SysErr _ => false
            end
    end

  datatype tok =
      TInt of IntInf.int
    | TStr of string
    | TIdent of string
    | TLBracket
    | TRBracket
    | TLParen
    | TRParen
    | TComma
    | TPlus
    | TMinus
    | TMul
    | TDiv
    | TPow
    | TSemi
    | TEof

  fun pow10 (k : int) : IntInf.int =
    let
      fun go (base, e, acc) =
        if e <= 0 then acc
        else
          let val acc' = if e mod 2 = 1 then IntInf.* (acc, base) else acc
          in
            if e = 1 then acc'
            else go (IntInf.* (base, base), e div 2, acc')
          end
    in
      go (IntInf.fromInt 10, k, IntInf.fromInt 1)
    end

  fun tokenize (text : string) : tok list =
    let
      val n = String.size text
      fun ch i = String.sub (text, i)
      fun failMsg msg = MathError.raiseError (MathError.Domain, "MathData.parseDatum", msg)

      fun skipLineComment i =
        if i >= n then i
        else if ch i = #"\n" then i + 1
        else skipLineComment (i + 1)

      fun skipBlockComment i =
        if i + 1 >= n then failMsg "unterminated /* ... */ comment"
        else if ch i = #"*" andalso ch (i + 1) = #"/" then i + 2
        else skipBlockComment (i + 1)

      (* Sub-quadratic divide-and-conquer decimal integer parser *)
      fun parseDigits (start : int, len : int) : IntInf.int =
        if len <= 9 then
          let
            fun loop (i, stop, acc) =
              if i >= stop then IntInf.fromInt acc
              else loop (i + 1, stop, acc * 10 + (Char.ord (ch i) - Char.ord #"0"))
          in
            loop (start, start + len, 0)
          end
        else
          let
            val mid = len div 2
            val loLen = len - mid
            val hi = parseDigits (start, mid)
            val lo = parseDigits (start + mid, loLen)
          in
            IntInf.+ (IntInf.* (hi, pow10 loLen), lo)
          end

      fun scanInt (start : int) : IntInf.int * int =
        let
          fun findEnd i =
            if i < n andalso Char.isDigit (ch i) then findEnd (i + 1)
            else i
          val stop = findEnd start
        in
          (parseDigits (start, stop - start), stop)
        end

      fun scanIdent (i, acc) =
        if i < n andalso (Char.isAlphaNum (ch i) orelse ch i = #"_") then
          scanIdent (i + 1, ch i :: acc)
        else (String.implode (List.rev acc), i)

      fun scanStr (i, acc) =
        if i >= n then failMsg "unterminated string literal"
        else
          case ch i of
            #"\"" => (String.implode (List.rev acc), i + 1)
          | #"\\" =>
              if i + 1 >= n then failMsg "unterminated string escape"
              else
                let
                  val esc =
                    case ch (i + 1) of
                      #"n" => #"\n"
                    | #"t" => #"\t"
                    | #"r" => #"\r"
                    | c => c
                in
                  scanStr (i + 2, esc :: acc)
                end
          | c => scanStr (i + 1, c :: acc)

      fun go (i, acc) =
        if i >= n then List.rev (TEof :: acc)
        else
          let
            val c = ch i
          in
            if Char.isSpace c then go (i + 1, acc)
            else if c = #"#" then
              go (skipLineComment (i + 1), acc)
            else if c = #"\\" andalso i + 1 < n andalso ch (i + 1) = #"\\" then
              go (skipLineComment (i + 2), acc)
            else if c = #"/" andalso i + 1 < n andalso ch (i + 1) = #"*" then
              go (skipBlockComment (i + 2), acc)
            else if Char.isDigit c then
              let val (v, i') = scanInt i
              in go (i', TInt v :: acc) end
            else if Char.isAlpha c orelse c = #"_" then
              let val (id, i') = scanIdent (i, [])
              in go (i', TIdent id :: acc) end
            else
              case c of
                #"\"" =>
                  let val (s, i') = scanStr (i + 1, [])
                  in go (i', TStr s :: acc) end
              | #"[" => go (i + 1, TLBracket :: acc)
              | #"]" => go (i + 1, TRBracket :: acc)
              | #"(" => go (i + 1, TLParen :: acc)
              | #")" => go (i + 1, TRParen :: acc)
              | #"," => go (i + 1, TComma :: acc)
              | #"+" => go (i + 1, TPlus :: acc)
              | #"-" => go (i + 1, TMinus :: acc)
              | #"*" => go (i + 1, TMul :: acc)
              | #"/" => go (i + 1, TDiv :: acc)
              | #"^" => go (i + 1, TPow :: acc)
              | #";" => go (i + 1, TSemi :: acc)
              | _ => failMsg ("unexpected character '" ^ Char.toString c ^ "'")
          end
    in
      go (0, [])
    end

  fun parseExpr (toks0 : tok list) : datum =
    let
      fun failSyntax msg = MathError.raiseError (MathError.Domain, "MathData.parseDatum", msg)
      fun checkDepth depth =
        if depth > maxNestingDepth then
          MathError.raiseError
            (MathError.Budget, "MathData.parseDatum",
             "nesting depth exceeds limit " ^ Int.toString maxNestingDepth)
        else ()

      fun negateDatum d =
        case d of
          DInt n => DInt (IntInf.~ n)
        | DRat r => DRat (Rational.~ r)
        | DNeg x => x
        | _ => DNeg d

      fun divDatum (a, b) =
        case (a, b) of
          (DInt n, DInt d) =>
            if d = IntInf.fromInt 0 then
              MathError.raiseError (MathError.DivByZero, "MathData.parseDatum", "division by zero in literal")
            else DRat (Rational.make (n, d))
        | (DRat r, DInt d) =>
            if d = IntInf.fromInt 0 then
              MathError.raiseError (MathError.DivByZero, "MathData.parseDatum", "division by zero in literal")
            else DRat (Rational./ (r, Rational.fromIntInf d))
        | (DInt n, DRat r) =>
            if Rational.isZero r then
              MathError.raiseError (MathError.DivByZero, "MathData.parseDatum", "division by zero in literal")
            else DRat (Rational./ (Rational.fromIntInf n, r))
        | (DRat r1, DRat r2) =>
            if Rational.isZero r2 then
              MathError.raiseError (MathError.DivByZero, "MathData.parseDatum", "division by zero in literal")
            else DRat (Rational./ (r1, r2))
        | (_, DInt d) =>
            if d = IntInf.fromInt 0 then
              MathError.raiseError (MathError.DivByZero, "MathData.parseDatum", "division by zero in literal")
            else DMul (a, DRat (Rational.make (IntInf.fromInt 1, d)))
        | _ => DMul (a, DPow (b, ~1))

      fun parseSignedInt (depth, ts) =
        let
          val () = checkDepth depth
        in
          case ts of
            TMinus :: TInt k :: rest =>
              ((IntInf.toInt (IntInf.~ k), rest)
               handle Overflow => failSyntax "exponent out of int range")
          | TPlus :: TInt k :: rest =>
              ((IntInf.toInt k, rest)
               handle Overflow => failSyntax "exponent out of int range")
          | TInt k :: rest =>
              ((IntInf.toInt k, rest)
               handle Overflow => failSyntax "exponent out of int range")
          | TLParen :: rest =>
              let
                val (e, rest1) = parseSignedInt (depth + 1, rest)
              in
                case rest1 of
                  TRParen :: rest2 => (e, rest2)
                | _ => failSyntax "expected ')' after exponent"
              end
          | _ => failSyntax "expected integer exponent after '^'"
        end

      fun parseAdd (depth, ts) =
        let
          val () = checkDepth depth
          val (lhs, rest) = parseMul (depth, ts)
          fun loop (acc, ts1) =
            case ts1 of
              TPlus :: r1 =>
                let val (rhs, r2) = parseMul (depth, r1)
                in loop (DAdd (acc, rhs), r2) end
            | TMinus :: r1 =>
                let val (rhs, r2) = parseMul (depth, r1)
                in loop (DSub (acc, rhs), r2) end
            | _ => (acc, ts1)
        in
          loop (lhs, rest)
        end

      and parseMul (depth, ts) =
        let
          val (lhs, rest) = parseUnary (depth, ts)
          fun loop (acc, ts1) =
            case ts1 of
              TMul :: r1 =>
                let val (rhs, r2) = parseUnary (depth, r1)
                in loop (DMul (acc, rhs), r2) end
            | TDiv :: r1 =>
                let val (rhs, r2) = parseUnary (depth, r1)
                in loop (divDatum (acc, rhs), r2) end
            | _ => (acc, ts1)
        in
          loop (lhs, rest)
        end

      and parseUnary (depth, ts) =
        case ts of
          TMinus :: r1 =>
            let
              val () = checkDepth (depth + 1)
              val (d, r2) = parseUnary (depth + 1, r1)
            in
              (negateDatum d, r2)
            end
        | TPlus :: r1 =>
            let
              val () = checkDepth (depth + 1)
            in
              parseUnary (depth + 1, r1)
            end
        | _ => parsePow (depth, ts)

      and parsePow (depth, ts) =
        let
          val (base, rest) = parseAtom (depth, ts)
        in
          case rest of
            TPow :: r1 =>
              let val (exp, r2) = parseSignedInt (depth + 1, r1)
              in (DPow (base, exp), r2) end
          | _ => (base, rest)
        end

      and parseAtom (depth, ts) =
        let
          val () = checkDepth (depth + 1)
        in
          case ts of
            TInt k :: rest => (DInt k, rest)
          | TStr s :: rest => (DStr s, rest)
          | TLParen :: rest =>
              let
                val (d, r1) = parseAdd (depth + 1, rest)
              in
                case r1 of
                  TRParen :: r2 => (d, r2)
                | _ => failSyntax "expected ')'"
              end
          | TLBracket :: TRBracket :: rest =>
              (DVec (Vector.fromList []), rest)
          | TLBracket :: rest =>
              let
                fun items (ts1, acc) =
                  let
                    val (d, r1) = parseAdd (depth + 1, ts1)
                  in
                    case r1 of
                      TComma :: r2 => items (r2, d :: acc)
                    | TRBracket :: r2 => (Vector.fromList (List.rev (d :: acc)), r2)
                    | _ => failSyntax "expected ',' or ']' in vector literal"
                  end
                val (v, rFinal) = items (rest, [])
              in
                (DVec v, rFinal)
              end
          | TIdent "Vecsmall" :: TLParen :: TLBracket :: TRBracket :: TRParen :: rest =>
              (DVecSmall (Vector.fromList []), rest)
          | TIdent "Vecsmall" :: TLParen :: TLBracket :: rest =>
              let
                fun toSmallInt d =
                  case d of
                    DInt k =>
                      (IntInf.toInt k handle Overflow => failSyntax "Vecsmall entry out of int range")
                  | _ => failSyntax "Vecsmall expects integer entries"
                fun items (ts1, acc) =
                  let
                    val (d, r1) = parseAdd (depth + 1, ts1)
                    val k = toSmallInt d
                  in
                    case r1 of
                      TComma :: r2 => items (r2, k :: acc)
                    | TRBracket :: TRParen :: r2 =>
                        (Vector.fromList (List.rev (k :: acc)), r2)
                    | _ => failSyntax "expected ',' or '])' in Vecsmall"
                  end
                val (v, rFinal) = items (rest, [])
              in
                (DVecSmall v, rFinal)
              end
          | TIdent name :: rest => (DVar name, rest)
          | _ => failSyntax "unexpected token in GP datum"
        end

      fun stripTrailingSemi [TSemi, TEof] = [TEof]
        | stripTrailingSemi ts = ts

      val (res, remToks) = parseAdd (0, toks0)
    in
      case stripTrailingSemi remToks of
        [TEof] => res
      | _ => failSyntax "unexpected trailing tokens after GP datum"
    end

  fun parseDatum (bdg : MathBudget.t, text : string) : datum =
    let
      val () = MathBudget.checkDataBytes (bdg, "MathData.parseDatum", String.size text)
      val toks = tokenize text
    in
      case toks of
        [TEof] => MathError.raiseError (MathError.Domain, "MathData.parseDatum", "empty GP datum")
      | _ => parseExpr toks
    end

  fun parseTsvLines (bdg : MathBudget.t, text : string) : string vector list =
    let
      val () = MathBudget.checkDataBytes (bdg, "MathData.parseTsvLines", String.size text)
      val lines = String.fields (fn c => c = #"\n") text
      fun stripTrailingCr (s : string) : string =
        let
          val n = String.size s
        in
          if n > 0 andalso String.sub (s, n - 1) = #"\r" then
            String.substring (s, 0, n - 1)
          else s
        end
      fun isBlank (s : string) : bool =
        let
          val n = String.size s
          fun go i =
            if i >= n then true
            else if Char.isSpace (String.sub (s, i)) then go (i + 1)
            else false
        in
          go 0
        end
      fun isComment (s : string) : bool =
        let
          val n = String.size s
          fun go i =
            if i >= n then false
            else
              let val c = String.sub (s, i)
              in
                if c = #" " then go (i + 1)
                else c = #"#"
              end
        in
          go 0
        end
      fun step (rawLine : string, acc : string vector list) : string vector list =
        let
          val line = stripTrailingCr rawLine
        in
          if isBlank line orelse isComment line then acc
          else Vector.fromList (String.fields (fn c => c = #"\t") line) :: acc
        end
    in
      List.rev (List.foldl step [] lines)
    end

  fun packageFilePath (cfg : config, pkg : package, relPath : string, oper : string) : string =
    let
      val () = validatePkg (oper, pkg)
      val () = validateRelPath (oper, relPath)
    in
      case resolveDataDir cfg of
        NONE =>
          MathError.raiseError
            (MathError.DataMissing, oper,
             "no math data directory configured (set dataDir, RUNE_MATH_DATA, or PARI_DATADIR)")
      | SOME root =>
          let
            val pkgDir = OS.Path.concat (root, packageName pkg)
            val full = OS.Path.concat (pkgDir, relPath)
            val existsDir = OS.FileSys.isDir pkgDir handle OS.SysErr _ => false
          in
            if not existsDir then
              MathError.raiseError
                (MathError.DataMissing, oper,
                 "package directory '" ^ packageName pkg ^ "' not found in '" ^ root ^ "'")
            else full
          end
    end

  fun isReadableRegularFile (path : string) : bool =
    let
      val isDir = OS.FileSys.isDir path handle OS.SysErr _ => false
    in
      not isDir
      andalso (OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false)
    end

  fun readBoundedGzBytes (maxB : int, oper : string, gzPath : string) : Word8Vector.vector =
    let
      val maxInf = IntInf.fromInt maxB
      val src =
        ByteSource.fromFile gzPath
        handle IO.Io {name, ...} =>
          MathError.raiseError (MathError.DataMissing, oper, "cannot read '" ^ name ^ "'")
        | OS.SysErr (msg, _) =>
          MathError.raiseError (MathError.DataMissing, oper, "cannot read '" ^ gzPath ^ "': " ^ msg)
      fun cleanup () = (ByteSource.close src handle _ => ())
      val compressed =
        let
          val sz = ByteSource.size src
        in
          if IntInf.> (sz, maxInf) then
            (cleanup ();
             MathError.raiseError
               (MathError.Budget, oper,
                "compressed data file '" ^ gzPath ^ "' exceeds budget of " ^ IntInf.toString maxInf ^ " bytes"))
          else
            let
              val szInt =
                IntInf.toInt sz
                handle Overflow =>
                  (cleanup ();
                   MathError.raiseError
                     (MathError.Budget, oper,
                      "compressed data file '" ^ gzPath ^ "' exceeds budget of " ^ IntInf.toString maxInf ^ " bytes"))
              val bytes =
                ByteSource.readExact (src, IntInf.fromInt 0, szInt)
                handle IO.Io {name, ...} =>
                  MathError.raiseError (MathError.DataMissing, oper, "cannot read '" ^ name ^ "'")
                | OS.SysErr (msg, _) =>
                  MathError.raiseError (MathError.DataMissing, oper, "cannot read '" ^ gzPath ^ "': " ^ msg)
            in
              cleanup ();
              bytes
            end
        end
        handle e => (cleanup (); raise e)
    in
      Gzip.decompressWith (SOME maxInf) compressed
      handle Deflate.CompressError {code = "OUTPUT-LIMIT", message, ...} =>
        MathError.raiseError
          (MathError.Budget, oper,
           "decompressed data file '" ^ gzPath ^ "' exceeds budget of " ^ IntInf.toString maxInf ^ " bytes: " ^ message)
      | Deflate.CompressError {message, ...} =>
        MathError.raiseError
          (MathError.Domain, oper,
           "corrupt gzip data file '" ^ gzPath ^ "': " ^ message)
    end

  fun readPackageBytesWithOper (cfg : config, pkg : package, relPath : string, oper : string)
      : Word8Vector.vector =
    let
      val maxB = #maxDataBytes (#budget cfg)
      val () =
        if maxB < 0 then
          MathError.raiseError (MathError.Budget, oper, "negative maxDataBytes budget")
        else ()
      val plainPath = packageFilePath (cfg, pkg, relPath, oper)
    in
      if isReadableRegularFile plainPath then
        if String.isSuffix ".gz" plainPath then
          readBoundedGzBytes (maxB, oper, plainPath)
        else
          FileIo.readBytesBounded (IntInf.fromInt maxB, plainPath)
          handle FileIo.FileTooLarge {limit, ...} =>
            MathError.raiseError
              (MathError.Budget, oper,
               "data file '" ^ plainPath ^ "' exceeds budget of " ^ IntInf.toString limit ^ " bytes")
          | OS.SysErr (msg, _) =>
              MathError.raiseError (MathError.DataMissing, oper, "cannot read '" ^ plainPath ^ "': " ^ msg)
          | IO.Io {name, ...} =>
              MathError.raiseError (MathError.DataMissing, oper, "cannot read '" ^ name ^ "'")
      else if not (String.isSuffix ".gz" plainPath) andalso isReadableRegularFile (plainPath ^ ".gz") then
        readBoundedGzBytes (maxB, oper, plainPath ^ ".gz")
      else
        MathError.raiseError
          (MathError.DataMissing, oper,
           "data file '" ^ plainPath ^ "' (or '.gz') not found")
    end

  fun readPackageTextWithOper (cfg : config, pkg : package, relPath : string, oper : string) : string =
    let
      val maxB = #maxDataBytes (#budget cfg)
      val () =
        if maxB < 0 then
          MathError.raiseError (MathError.Budget, oper, "negative maxDataBytes budget")
        else ()
      val plainPath = packageFilePath (cfg, pkg, relPath, oper)
    in
      if isReadableRegularFile plainPath then
        if String.isSuffix ".gz" plainPath then
          Byte.bytesToString (readBoundedGzBytes (maxB, oper, plainPath))
        else
          FileIo.readTextBounded (IntInf.fromInt maxB, plainPath)
          handle FileIo.FileTooLarge {limit, ...} =>
            MathError.raiseError
              (MathError.Budget, oper,
               "data file '" ^ plainPath ^ "' exceeds budget of " ^ IntInf.toString limit ^ " bytes")
          | OS.SysErr (msg, _) =>
              MathError.raiseError (MathError.DataMissing, oper, "cannot read '" ^ plainPath ^ "': " ^ msg)
          | IO.Io {name, ...} =>
              MathError.raiseError (MathError.DataMissing, oper, "cannot read '" ^ name ^ "'")
      else if not (String.isSuffix ".gz" plainPath) andalso isReadableRegularFile (plainPath ^ ".gz") then
        Byte.bytesToString (readBoundedGzBytes (maxB, oper, plainPath ^ ".gz"))
      else
        MathError.raiseError
          (MathError.DataMissing, oper,
           "data file '" ^ plainPath ^ "' (or '.gz') not found")
    end

  fun readPackageText (cfg : config, pkg : package, relPath : string) : string =
    readPackageTextWithOper (cfg, pkg, relPath, "MathData.readPackageText")

  fun readPackageBytes (cfg : config, pkg : package, relPath : string) : Word8Vector.vector =
    readPackageBytesWithOper (cfg, pkg, relPath, "MathData.readPackageBytes")

  fun loadPackageFile (cfg : config, pkg : package, relPath : string) : datum =
    let
      val text = readPackageTextWithOper (cfg, pkg, relPath, "MathData.loadPackageFile")
    in
      parseDatum (#budget cfg, text)
    end

  fun loadPackageLines (cfg : config, pkg : package, relPath : string) : datum list =
    let
      val text = readPackageTextWithOper (cfg, pkg, relPath, "MathData.loadPackageLines")
      val lines = String.fields (fn c => c = #"\n") text
      fun parseLine (line : string, acc : datum list) : datum list =
        let
          val trimmed =
            let
              val n = String.size line
              fun stripEnd i =
                if i <= 0 then ""
                else
                  let val c = String.sub (line, i - 1)
                  in if Char.isSpace c then stripEnd (i - 1) else String.substring (line, 0, i) end
            in
              stripEnd n
            end
          val toks = tokenize trimmed
        in
          case toks of
            [TEof] => acc
          | _ => parseExpr toks :: acc
        end
    in
      List.rev (List.foldl parseLine [] lines)
    end
end
