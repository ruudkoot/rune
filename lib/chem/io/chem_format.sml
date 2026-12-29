(* Unified chemical format detection, transparent decompression, molecule
   dispatch, and Wadler-Lindig `Pretty.doc` structural formatters.

   Implements: CHEM_FORMAT *)
structure ChemFormat :> CHEM_FORMAT =
struct
  datatype format =
      Smiles
    | CxSmiles
    | Selfies
    | Inchi
    | MolV2000
    | MolV3000
    | Sdf
    | Mol2
    | Xyz
    | ExtXyz
    | Cml
    | CommonChemJson
    | Pdb
    | Mmcif
    | Cif
    | Poscar
    | Cube
    | Molden
    | OrcaLog
    | GaussianLog
    | Psi4Log

  (* ---- String, Path, and Formatting Helpers ---- *)

  fun trim (s : string) : string = Ascii.trim s

  fun lower (s : string) : string = Ascii.toLower s

  fun stripUtf8Bom (s : string) : string =
    if String.size s >= 3
       andalso Char.ord (String.sub (s, 0)) = 239
       andalso Char.ord (String.sub (s, 1)) = 187
       andalso Char.ord (String.sub (s, 2)) = 191
    then String.substring (s, 3, String.size s - 3)
    else s

  fun splitLines (s0 : string) : string list =
    let
      val s = stripUtf8Bom s0
      val n = String.size s
      fun go (i, start, acc) =
        if i >= n then
          if start >= n then List.rev acc
          else List.rev (String.substring (s, start, n - start) :: acc)
        else
          let val c = String.sub (s, i)
          in
            if c = #"\n" then
              go (i + 1, i + 1, String.substring (s, start, i - start) :: acc)
            else if c = #"\r" then
              let
                val line = String.substring (s, start, i - start)
                val nextI = if i + 1 < n andalso String.sub (s, i + 1) = #"\n" then i + 2 else i + 1
              in
                go (nextI, nextI, line :: acc)
              end
            else go (i + 1, start, acc)
          end
    in
      go (0, 0, [])
    end

  fun splitFields (s : string) : string list =
    let
      val n = String.size s
      fun skipWs i = if i < n andalso Ascii.isSpace (String.sub (s, i)) then skipWs (i + 1) else i
      fun takeTok i = if i < n andalso not (Ascii.isSpace (String.sub (s, i))) then takeTok (i + 1) else i
      fun go (i, acc) =
        let val i0 = skipWs i
        in
          if i0 >= n then List.rev acc
          else
            let val i1 = takeTok i0
            in go (i1, String.substring (s, i0, i1 - i0) :: acc)
            end
        end
    in
      go (0, [])
    end

  fun smlMinusToAscii (s : string) : string =
    String.map (fn c => if c = #"~" then #"-" else c) s

  fun fmtFixed (dec : int) (x : real) : string =
    let
      val y = if not (Real.isFinite x) then 0.0
              else if Real.abs x < 0.5 * Math.pow (10.0, Real.fromInt (~dec)) then 0.0
              else x
    in
      smlMinusToAscii (Real.fmt (StringCvt.FIX (SOME dec)) y)
    end

  fun padDisplayRight (width : int, s : string) : string =
    let val w = DisplayWidth.columns s
    in
      if w >= width then s
      else s ^ String.implode (List.tabulate (width - w, fn _ => #" "))
    end

  fun sanitizeDisplayText (s : string) : string =
    let
      val clean =
        String.translate (fn c =>
          if c = #"\n" orelse c = #"\r" orelse c = #"\t" then " "
          else String.str c) s
    in
      if Utf8.isValid clean then clean
      else Utf8.implode (Utf8.explode clean)
    end

  (* ---- Format Names ---- *)

  fun formatName (fmt : format) : string =
    case fmt of
      Smiles => "smiles"
    | CxSmiles => "cxsmiles"
    | Selfies => "selfies"
    | Inchi => "inchi"
    | MolV2000 => "mol"
    | MolV3000 => "mol3000"
    | Sdf => "sdf"
    | Mol2 => "mol2"
    | Xyz => "xyz"
    | ExtXyz => "extxyz"
    | Cml => "cml"
    | CommonChemJson => "json"
    | Pdb => "pdb"
    | Mmcif => "mmcif"
    | Cif => "cif"
    | Poscar => "poscar"
    | Cube => "cube"
    | Molden => "molden"
    | OrcaLog => "orca"
    | GaussianLog => "gaussian"
    | Psi4Log => "psi4"

  fun formatFromName (s : string) : format option =
    case lower (trim s) of
      "smiles" => SOME Smiles
    | "smi" => SOME Smiles
    | "cxsmiles" => SOME CxSmiles
    | "cxsmi" => SOME CxSmiles
    | "selfies" => SOME Selfies
    | "inchi" => SOME Inchi
    | "mol" => SOME MolV2000
    | "molv2000" => SOME MolV2000
    | "v2000" => SOME MolV2000
    | "mdl" => SOME MolV2000
    | "mol3000" => SOME MolV3000
    | "molv3000" => SOME MolV3000
    | "v3000" => SOME MolV3000
    | "sdf" => SOME Sdf
    | "sd" => SOME Sdf
    | "mol2" => SOME Mol2
    | "xyz" => SOME Xyz
    | "extxyz" => SOME ExtXyz
    | "exyz" => SOME ExtXyz
    | "cml" => SOME Cml
    | "json" => SOME CommonChemJson
    | "commonchem" => SOME CommonChemJson
    | "commonchemjson" => SOME CommonChemJson
    | "pdb" => SOME Pdb
    | "ent" => SOME Pdb
    | "mmcif" => SOME Mmcif
    | "cifx" => SOME Mmcif
    | "cif" => SOME Cif
    | "poscar" => SOME Poscar
    | "contcar" => SOME Poscar
    | "vasp" => SOME Poscar
    | "cube" => SOME Cube
    | "cub" => SOME Cube
    | "molden" => SOME Molden
    | "molf" => SOME Molden
    | "orca" => SOME OrcaLog
    | "orcalog" => SOME OrcaLog
    | "gaussian" => SOME GaussianLog
    | "gaussianlog" => SOME GaussianLog
    | "g09" => SOME GaussianLog
    | "g16" => SOME GaussianLog
    | "psi4" => SOME Psi4Log
    | "psi4log" => SOME Psi4Log
    | _ => NONE

  (* ---- Filename & Content Detection ---- *)

  fun stripCompressionExt (path : string) : string =
    let
      val lp = lower path
      fun strip suf =
        if String.isSuffix suf lp then
          SOME (String.substring (path, 0, String.size path - String.size suf))
        else NONE
    in
      case strip ".gz" of
        SOME p => stripCompressionExt p
      | NONE =>
          (case strip ".bz2" of
             SOME p => stripCompressionExt p
           | NONE =>
               (case strip ".xz" of
                  SOME p => stripCompressionExt p
                | NONE =>
                    (case strip ".zst" of
                       SOME p => stripCompressionExt p
                     | NONE => path)))
    end

  fun basenameAndExt (path : string) : string * string option =
    let
      val clean = stripCompressionExt path
      val n = String.size clean
      fun lastSlash i =
        if i < 0 then ~1
        else if String.sub (clean, i) = #"/" orelse String.sub (clean, i) = #"\\" then i
        else lastSlash (i - 1)
      val slashIdx = lastSlash (n - 1)
      val base = String.extract (clean, slashIdx + 1, NONE)
      val bn = String.size base
      fun lastDot i =
        if i < 0 then ~1
        else if String.sub (base, i) = #"." then i
        else lastDot (i - 1)
      val dotIdx = lastDot (bn - 1)
    in
      if dotIdx > 0 then
        (lower base, SOME (lower (String.extract (base, dotIdx + 1, NONE))))
      else
        (lower base, NONE)
    end

  fun formatFromFilename (path : string) : format option =
    let
      val (base, extOpt) = basenameAndExt path
    in
      if String.isPrefix "poscar" base orelse String.isPrefix "contcar" base then
        SOME Poscar
      else
        case extOpt of
          NONE => NONE
        | SOME ext => formatFromName ext
    end

  fun parseAsciiInt (s : string) : int option =
    let
      val t = trim s
      val n = String.size t
      fun isDig c = c >= #"0" andalso c <= #"9"
      fun allDigs i =
        if i >= n then true
        else isDig (String.sub (t, i)) andalso allDigs (i + 1)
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
              val clean = if isNeg then "~" ^ digits else digits
            in
              (Int.fromString clean) handle Overflow => NONE
            end
        end
    end

  fun parseAsciiReal (s : string) : real option =
    let
      val t = trim s
      val n = String.size t
      fun isDig c = c >= #"0" andalso c <= #"9"
      fun scanDigs i = if i < n andalso isDig (String.sub (t, i)) then scanDigs (i + 1) else i
      val i0 =
        if n > 0 andalso (String.sub (t, 0) = #"+" orelse String.sub (t, 0) = #"-") then 1
        else 0
      val i1 = scanDigs i0
      val hasInt = i1 > i0
      val (hasDot, dotPos, i2, hasFrac) =
        if i1 < n andalso String.sub (t, i1) = #"." then
          let val j = scanDigs (i1 + 1)
          in (true, i1, j, j > i1 + 1)
          end
        else (false, ~1, i1, false)
      val (valid, expPos) =
        if not (hasInt orelse hasFrac) then (false, ~1)
        else if i2 = n then (true, ~1)
        else
          let val ec = String.sub (t, i2)
          in
            if ec <> #"e" andalso ec <> #"E" andalso ec <> #"d" andalso ec <> #"D" then (false, ~1)
            else
              let
                val e0 = i2 + 1
                val e1 =
                  if e0 < n andalso (String.sub (t, e0) = #"+" orelse String.sub (t, e0) = #"-") then
                    e0 + 1
                  else e0
                val e2 = scanDigs e1
              in
                (e2 > e1 andalso e2 = n, i2)
              end
          end
    in
      if not valid then NONE
      else
        let
          val buf = CharBuf.new (n + 2)
          fun emit i =
            if i >= n then ()
            else
              let val c = String.sub (t, i)
              in
                if i = 0 andalso c = #"+" then emit (i + 1)
                else if i = 0 andalso c = #"-" then (CharBuf.pushChar (buf, #"~"); emit (i + 1))
                else if hasDot andalso not hasFrac andalso i = dotPos then
                  (CharBuf.pushChar (buf, #"."); CharBuf.pushChar (buf, #"0"); emit (i + 1))
                else if i = expPos then
                  (CharBuf.pushChar (buf, #"e"); emit (i + 1))
                else if expPos >= 0 andalso i = expPos + 1 andalso c = #"+" then
                  emit (i + 1)
                else if expPos >= 0 andalso i = expPos + 1 andalso c = #"-" then
                  (CharBuf.pushChar (buf, #"~"); emit (i + 1))
                else
                  (CharBuf.pushChar (buf, c); emit (i + 1))
              end
          val () = emit 0
        in
          (case Real.fromString (CharBuf.toString buf) of
             SOME r => if Real.isFinite r then SOME r else NONE
           | NONE => NONE)
          handle Overflow => NONE
        end
    end

  fun looksLikeCube (ls : string list) : bool =
    case ls of
      _ :: _ :: l3 :: l4 :: l5 :: l6 :: _ =>
        let
          fun isInt3Reals (line : string, posInt : bool) : bool =
            case splitFields line of
              [a, b, c, d] =>
                (case (parseAsciiInt a, parseAsciiReal b, parseAsciiReal c, parseAsciiReal d) of
                   (SOME iv, SOME _, SOME _, SOME _) =>
                     if posInt then iv > 0 else true
                 | _ => false)
            | _ => false
        in
          isInt3Reals (l3, false) andalso
          isInt3Reals (l4, true) andalso
          isInt3Reals (l5, true) andalso
          isInt3Reals (l6, true)
        end
    | _ => false

  fun looksLikePoscar (ls : string list) : bool =
    case ls of
      _ :: scaleLine :: v1 :: v2 :: v3 :: rest =>
        let
          fun isReal1 line =
            case splitFields line of
              [a] => Option.isSome (parseAsciiReal a)
            | _ => false
          fun isReal3 line =
            case splitFields line of
              [a, b, c] =>
                Option.isSome (parseAsciiReal a) andalso
                Option.isSome (parseAsciiReal b) andalso
                Option.isSome (parseAsciiReal c)
            | _ => false
          fun hasMode [] = false
            | hasMode (l :: lns) =
                let val t = lower (trim l)
                in
                  String.isPrefix "direct" t orelse
                  String.isPrefix "cartesian" t orelse
                  String.isPrefix "selective" t orelse
                  hasMode lns
                end
        in
          isReal1 scaleLine andalso isReal3 v1 andalso isReal3 v2 andalso isReal3 v3
          andalso hasMode rest
        end
    | _ => false

  fun looksLikeXyz (ls : string list) : format option =
    case ls of
      cntLine :: commentLine :: rest =>
        (case parseAsciiInt cntLine of
           SOME n =>
             if n < 0 then NONE
             else if n = 0 then
               if String.isSubstring "Lattice=" commentLine then SOME ExtXyz
               else SOME Xyz
             else
               (case rest of
                  atomLine :: _ =>
                    (case splitFields atomLine of
                       _ :: xs :: ys :: zs :: _ =>
                         if Option.isSome (parseAsciiReal xs) andalso
                            Option.isSome (parseAsciiReal ys) andalso
                            Option.isSome (parseAsciiReal zs) then
                           if String.isSubstring "Lattice=" commentLine then SOME ExtXyz
                           else SOME Xyz
                         else NONE
                     | _ => NONE)
                | [] => NONE)
         | NONE => NONE)
    | _ => NONE

  fun looksLikePdb (ls : string list) : bool =
    List.exists (fn line =>
      String.isPrefix "HEADER    " line orelse
      String.isPrefix "ATOM  " line orelse
      String.isPrefix "HETATM" line orelse
      String.isPrefix "CRYST1" line orelse
      String.isPrefix "MODEL " line orelse
      String.isPrefix "COMPND" line) ls

  fun looksLikeSdf (content : string) : bool =
    String.isSubstring "\n$$$$" content orelse
    String.isSubstring "\r$$$$" content orelse
    String.isPrefix "$$$$" (trim content) orelse
    (String.isSubstring "M  END" content
     andalso (String.isSubstring "> <" content orelse String.isSubstring ">  <" content))

  fun looksLikeSelfies (s : string) : bool =
    let
      val n = String.size s
      fun walk (i, count, inBracket) =
        if i >= n then not inBracket andalso count >= 1
        else
          let val c = String.sub (s, i)
          in
            if not inBracket then
              if c = #"[" then walk (i + 1, count, true)
              else false
            else
              if c = #"]" then walk (i + 1, count + 1, false)
              else if c = #"[" then false
              else walk (i + 1, count, true)
          end
    in
      n >= 3 andalso String.sub (s, 0) = #"[" andalso walk (0, 0, false) andalso
      (String.isSubstring "[Branch" s orelse
       String.isSubstring "[Ring" s orelse
       String.isSubstring "][" s)
    end

  fun looksLikeCxSmiles (s : string) : bool =
    let
      val n = String.size s
      fun countBars (i, c) =
        if i >= n then c
        else if String.sub (s, i) = #"|" then countBars (i + 1, c + 1)
        else countBars (i + 1, c)
    in
      String.isSubstring " |" s andalso countBars (0, 0) >= 2
    end

  fun detectFormat {filename : string option, content : string} : format option =
    let
      val contentNoBom = stripUtf8Bom content
      val t = trim contentNoBom
      val fileFmt =
        case filename of
          SOME p => formatFromFilename p
        | NONE => NONE
    in
      if t = "" then fileFmt
      else
        let
          val ls = splitLines contentNoBom
          val lt = lower t
          val hasCifTags =
            String.isSubstring "_cell_length_" lt orelse
            String.isSubstring "_atom_site" lt orelse
            String.isSubstring "_symmetry_" lt orelse
            String.isSubstring "_space_group_" lt orelse
            String.isPrefix "data_" lt orelse
            String.isSubstring "\ndata_" lt orelse
            String.isSubstring "\rdata_" lt
        in
          if String.isPrefix "InChI=1S/" t orelse String.isPrefix "InChI=1/" t then
            SOME Inchi
          else if String.isSubstring "@<TRIPOS>MOLECULE" contentNoBom then
            SOME Mol2
          else if String.isPrefix "<" t andalso
                  (String.isSubstring "<molecule" lt orelse String.isSubstring "<cml" lt) then
            SOME Cml
          else if String.isPrefix "{" t andalso
                  (String.isSubstring "\"commonchem\"" lt orelse
                   (String.isSubstring "\"molecules\"" lt andalso String.isSubstring "\"atoms\"" lt)) then
            SOME CommonChemJson
          else if String.isSubstring "[Molden Format]" contentNoBom orelse
                  String.isSubstring "[molden format]" lt then
            SOME Molden
          else if String.isSubstring "O   R   C   A" contentNoBom orelse
                  String.isSubstring "ORCA TERMINATED NORMALLY" contentNoBom then
            SOME OrcaLog
          else if String.isSubstring "Entering Gaussian System" contentNoBom orelse
                  String.isSubstring "Normal termination of Gaussian" contentNoBom orelse
                  String.isSubstring "SCF Done:" contentNoBom then
            SOME GaussianLog
          else if String.isSubstring "Psi4:" contentNoBom orelse
                  String.isSubstring "Psi4 exiting successfully" contentNoBom orelse
                  String.isSubstring "@DF-RHF Final Energy:" contentNoBom orelse
                  String.isSubstring "@RHF Final Energy:" contentNoBom then
            SOME Psi4Log
          else if looksLikeSdf contentNoBom then
            SOME Sdf
          else if String.isSubstring "M  V30 BEGIN CTAB" contentNoBom orelse
                  (String.isSubstring "V3000" contentNoBom andalso String.isSubstring "M  END" contentNoBom) then
            SOME MolV3000
          else if String.isSubstring "V2000" contentNoBom orelse
                  (String.isSubstring "M  END" contentNoBom andalso List.length ls >= 4) then
            SOME MolV2000
          else if hasCifTags then
            if String.isSubstring "_atom_site." lt orelse
               String.isSubstring "_entry.id" lt orelse
               String.isSubstring "_struct_conf" lt orelse
               String.isSubstring "_struct_sheet_range" lt then
              SOME Mmcif
            else if fileFmt = SOME Mmcif then SOME Mmcif
            else SOME Cif
          else if looksLikePdb ls then
            SOME Pdb
          else if looksLikeCube ls then
            SOME Cube
          else if looksLikePoscar ls then
            SOME Poscar
          else
            case looksLikeXyz ls of
              SOME xf =>
                (case fileFmt of
                   SOME ExtXyz => SOME ExtXyz
                 | _ => SOME xf)
            | NONE =>
                (case fileFmt of
                   SOME f => SOME f
                 | NONE =>
                     if List.length ls <= 1 then
                       if looksLikeCxSmiles t then SOME CxSmiles
                       else if looksLikeSelfies t then SOME Selfies
                       else if not (CharVector.exists Ascii.isSpace t) then SOME Smiles
                       else NONE
                     else NONE)
        end
    end

  (* ---- Decompression ---- *)

  fun mapCompressError (ex : exn) : 'a =
    case ex of
      Deflate.CompressError {code, message, ...} =>
        if code = "OUTPUT-LIMIT" orelse code = "ZSTD-WINDOW-LIMIT" orelse code = "LZMA-DICT-LIMIT" then
          ChemError.fail (ChemError.LimitExceeded, code, message)
        else
          ChemError.fail (ChemError.Format, code, message)
    | FileIo.FileTooLarge {path, limit} =>
        ChemError.fail (ChemError.LimitExceeded, "FMT-FILE-LIMIT",
          "file '" ^ path ^ "' exceeds byte limit " ^ IntInf.toString limit)
    | IO.Io {name, function, ...} =>
        ChemError.fail (ChemError.Format, "FMT-IO",
          "I/O error in " ^ function ^ " for " ^ name)
    | _ => raise ex

  fun decompressBytes (lim : ChemLimits.limits) (bytes : Word8Vector.vector) : Word8Vector.vector =
    let
      val () = ChemLimits.validate lim
      val rawLen = IntInf.fromInt (Word8Vector.length bytes)
      val () =
        if IntInf.> (rawLen, #maxInputBytes lim) then
          ChemError.fail (ChemError.LimitExceeded, "FMT-INPUT-LIMIT",
            "input byte length exceeds maxInputBytes")
        else if IntInf.< (#maxDecompressedBytes lim, IntInf.fromInt 0) then
          ChemError.fail (ChemError.LimitExceeded, "FMT-DECOMP-LIMIT",
            "negative maxDecompressedBytes")
        else ()
      val maxDecompPos = IntInf.max (IntInf.fromInt 0, #maxDecompressedBytes lim)
      val maxOut = SOME maxDecompPos
      val maxZstdWin = IntInf.min (maxDecompPos, Zstd.defaultMaxWindowBytes)
      val maxXzDict =
        case #maxDictSize Xz.defaultDecodeOptions of
          NONE =>
            let val maxI = IntInf.fromInt (Option.getOpt (Int.maxInt, 1073741823))
            in SOME (IntInf.toInt (IntInf.min (maxDecompPos, maxI)))
            end
        | SOME d => SOME (IntInf.toInt (IntInf.min (maxDecompPos, IntInf.fromInt d)))
    in
      if Gzip.isGzip bytes then
        (Gzip.decompressWith maxOut bytes handle ex => mapCompressError ex)
      else if Bzip2.isBzip2 bytes then
        (Bzip2.decompressWith maxOut bytes handle ex => mapCompressError ex)
      else if Xz.isXz bytes then
        (Xz.decompressWith {
           maxOutput = maxOut,
           maxDictSize = maxXzDict,
           verifyCheck = true,
           concatenated = true
         } bytes handle ex => mapCompressError ex)
      else if Zstd.isZstd bytes then
        (Zstd.decompressWith {
           maxOutput = maxOut,
           maxWindowBytes = SOME maxZstdWin,
           multiFrame = true
         } bytes handle ex => mapCompressError ex)
      else
        if IntInf.> (rawLen, #maxDecompressedBytes lim) then
          ChemError.fail (ChemError.LimitExceeded, "FMT-DECOMP-LIMIT",
            "payload exceeds maxDecompressedBytes")
        else bytes
    end

  fun decompressIfNeeded (lim : ChemLimits.limits) (s : string) : string =
    Byte.bytesToString (decompressBytes lim (Byte.stringToBytes s))

  (* ---- Molecule Conversion Helpers ---- *)

  fun parseBioCharge (s : string) : int =
    let val t = trim s
    in
      if t = "" then 0
      else if t = "+" then 1
      else if t = "-" then ~1
      else
        let val n = String.size t
        in
          if n >= 2 andalso (String.sub (t, n - 1) = #"+" orelse String.sub (t, n - 1) = #"-") then
            (case parseAsciiInt (String.substring (t, 0, n - 1)) of
               SOME mag =>
                 if mag >= 0 then (if String.sub (t, n - 1) = #"-" then ~mag else mag)
                 else 0
             | NONE => 0)
          else Option.getOpt (parseAsciiInt t, 0)
        end
    end

  fun bioToChemMol (lim : ChemLimits.limits) (st : ChemBio.structure_bio) : ChemMol.t =
    if Vector.length (#models st) = 0 then
      ChemMol.withTitle (ChemMol.empty, #title st)
    else
      let
        val m0 = Vector.sub (#models st, 0)
        val chosenByKey : ChemBio.bio_atom StringMap.map ref = ref StringMap.empty
        val () =
          Vector.app (fn ch =>
            Vector.app (fn res =>
              Vector.app (fn at =>
                let
                  val nm = trim (#name at)
                  val al = trim (#altLoc at)
                in
                  if nm = "" then ()
                  else
                    let
                      val key = #id ch ^ "\000" ^ Int.toString (#seqId res) ^ "\000" ^ #iCode res ^ "\000" ^ nm
                    in
                      case StringMap.find (!chosenByKey, key) of
                        NONE => chosenByKey := StringMap.insert (!chosenByKey, key, at)
                      | SOME prev =>
                          let val prevAl = trim (#altLoc prev)
                          in
                            if (prevAl <> "" andalso prevAl <> "A") andalso (al = "" orelse al = "A") then
                              chosenByKey := StringMap.insert (!chosenByKey, key, at)
                            else ()
                          end
                    end
                end) (#atoms res)) (#residues ch)) (#chains m0)

        val emittedKeys : unit StringMap.map ref = ref StringMap.empty
        val chosenAtomsRev = ref ([] : ChemBio.bio_atom list)
        val totalCnt = ref 0
        val () =
          Vector.app (fn ch =>
            Vector.app (fn res =>
              Vector.app (fn at =>
                let
                  val nm = trim (#name at)
                  fun pushChosen atom =
                    (totalCnt := !totalCnt + 1;
                     if !totalCnt > #maxAtoms lim then
                       ChemError.fail (ChemError.LimitExceeded, "FMT-BIO-ATOMS",
                         "macromolecular atom count exceeds maxAtoms")
                     else ();
                     chosenAtomsRev := atom :: !chosenAtomsRev)
                in
                  if nm = "" then pushChosen at
                  else
                    let
                      val key = #id ch ^ "\000" ^ Int.toString (#seqId res) ^ "\000" ^ #iCode res ^ "\000" ^ nm
                    in
                      if StringMap.member (!emittedKeys, key) then ()
                      else
                        case StringMap.find (!chosenByKey, key) of
                          SOME chosen =>
                            (emittedKeys := StringMap.insert (!emittedKeys, key, ());
                             pushChosen chosen)
                        | NONE => ()
                    end
                end) (#atoms res)) (#residues ch)) (#chains m0)

        val chosenAtoms = List.rev (!chosenAtomsRev)
        val bld = ChemMol.Builder.new ()
        val () = ChemMol.Builder.setTitle (bld, if #title st <> "" then #title st else #id st)
        val serialMap : int IntMap.map ref = ref IntMap.empty
        val coordsRev = ref ([] : Geom3d.point3 list)
        val () =
          List.app (fn at =>
            let
              val zNum =
                if #atomicNum at > 0 andalso #atomicNum at <= ChemElement.maxAtomicNum then
                  #atomicNum at
                else
                  case ChemElement.bySymbol (#element at) of
                    SOME el => #atomicNum el
                  | NONE => 0
              val did = ChemMol.Builder.addAtom (bld, {
                atomicNum = zNum,
                formalCharge = parseBioCharge (#charge at),
                isotope = NONE,
                explicitH = 0,
                implicitH = 0,
                radicals = 0,
                aromatic = false,
                hybridization = ChemMol.HybUnspecified,
                stereo = ChemMol.AtomStereoNone,
                cip = NONE,
                atomMap = NONE,
                props = [("pdb_atom_name", #name at)]
              })
            in
              serialMap := IntMap.insert (!serialMap, #serial at, did);
              coordsRev := #pos at :: !coordsRev
            end) chosenAtoms
        val () =
          if not (List.null chosenAtoms) then
            ChemMol.Builder.setConformer (bld, {
              id = 0,
              is3d = true,
              coords = Vector.fromList (List.rev (!coordsRev))
            })
          else ()
        val conectAdded = ref 0
        val bondPairs : unit StringMap.map ref = ref StringMap.empty
        val () =
          List.app (fn (s1, s2) =>
            case (IntMap.find (!serialMap, s1), IntMap.find (!serialMap, s2)) of
              (SOME d1, SOME d2) =>
                if d1 <> d2 then
                  let
                    val u = Int.min (d1, d2)
                    val v = Int.max (d1, d2)
                    val bKey = Int.toString u ^ ":" ^ Int.toString v
                  in
                    if StringMap.member (!bondPairs, bKey) then ()
                    else if !conectAdded >= #maxBonds lim then
                      ChemError.fail (ChemError.LimitExceeded, "FMT-BIO-BONDS",
                        "macromolecular CONECT count exceeds maxBonds")
                    else
                      (bondPairs := StringMap.insert (!bondPairs, bKey, ());
                       conectAdded := !conectAdded + 1;
                       ignore (ChemMol.Builder.addBond (bld, {
                         src = u,
                         dst = v,
                         order = ChemMol.Single,
                         aromatic = false,
                         conjugated = false,
                         stereo = ChemMol.BondStereoNone,
                         cip = NONE,
                         dir = ChemMol.DirNone,
                         stereoAtoms = NONE
                       })))
                  end
                else ()
            | _ => ()) (#conect st)
        val rawMol = ChemMol.Builder.freeze bld
        val bonded =
          if !conectAdded = 0 andalso ChemMol.atomCount rawMol > 1 then
            ChemMolFile.perceiveBonds lim rawMol
          else rawMol
      in
        ChemPerceive.sanitize {
          aromaticity = ChemMol.AromaticityRdkit,
          assignCip = true,
          kekulizeCheck = true,
          limits = lim
        } bonded
        handle ChemError.Error _ => bonded
      end

  fun atomsAndCoordsToMol (lim : ChemLimits.limits, title : string,
                           zs : int vector, pts : Geom3d.point3 vector,
                           bohrToAng : real) : ChemMol.t =
    let
      val n = Vector.length zs
      val () =
        if n > #maxAtoms lim then
          ChemError.fail (ChemError.LimitExceeded, "FMT-QC-ATOMS",
            "atom count exceeds maxAtoms")
        else if Vector.length pts <> n then
          ChemError.fail (ChemError.Format, "FMT-QC-COORDS",
            "coordinate vector length mismatch")
        else ()
      val bld = ChemMol.Builder.new ()
      val () = ChemMol.Builder.setTitle (bld, title)
      val coords = Vector.tabulate (n, fn i =>
        let
          val z = Vector.sub (zs, i)
          val p = Vector.sub (pts, i)
          val _ = ChemMol.Builder.addAtom (bld, {
            atomicNum = if z >= 0 andalso z <= ChemElement.maxAtomicNum then z else 0,
            formalCharge = 0,
            isotope = NONE,
            explicitH = 0,
            implicitH = 0,
            radicals = 0,
            aromatic = false,
            hybridization = ChemMol.HybUnspecified,
            stereo = ChemMol.AtomStereoNone,
            cip = NONE,
            atomMap = NONE,
            props = []
          })
        in
          Geom3d.pt3 (#x p * bohrToAng, #y p * bohrToAng, #z p * bohrToAng)
        end)
      val () =
        if n > 0 then
          ChemMol.Builder.setConformer (bld, {id = 0, is3d = true, coords = coords})
        else ()
      val raw = ChemMol.Builder.freeze bld
    in
      if n > 1 then ChemMolFile.perceiveBonds lim raw else raw
    end

  fun checkMolLimits (lim : ChemLimits.limits, mol : ChemMol.t) : ChemMol.t =
    if ChemMol.atomCount mol > #maxAtoms lim then
      ChemError.fail (ChemError.LimitExceeded, "FMT-MAX-ATOMS",
        "molecule atom count exceeds maxAtoms")
    else if ChemMol.bondCount mol > #maxBonds lim then
      ChemError.fail (ChemError.LimitExceeded, "FMT-MAX-BONDS",
        "molecule bond count exceeds maxBonds")
    else mol

  (* ---- Molecule Read & Write Dispatch ---- *)

  fun readMolText (lim : ChemLimits.limits, filename : string option, text : string) : ChemMol.t =
    let
      val () = ChemLimits.validate lim
      val maxTextBytes = IntInf.max (#maxInputBytes lim, #maxDecompressedBytes lim)
      val () =
        if IntInf.> (IntInf.fromInt (String.size text), maxTextBytes) then
          ChemError.fail (ChemError.LimitExceeded, "FMT-INPUT-LIMIT",
            "input byte length exceeds limit")
        else ()
      val bohrToAng = ChemQuantum.bohrToAng
    in
      case detectFormat {filename = filename, content = text} of
        NONE =>
          ChemError.fail (ChemError.Format, "FMT-DETECT",
            "unable to detect chemical file format")
      | SOME Smiles => ChemSmiles.parseWith lim (trim (stripUtf8Bom text))
      | SOME CxSmiles => checkMolLimits (lim, ChemSmiles.parseCxSmiles (trim (stripUtf8Bom text)))
      | SOME Selfies => checkMolLimits (lim, ChemSmiles.fromSelfies (trim (stripUtf8Bom text)))
      | SOME Inchi => checkMolLimits (lim, ChemInchi.parse (trim (stripUtf8Bom text)))
      | SOME MolV2000 => ChemMolFile.parseMolWith lim text
      | SOME MolV3000 => ChemMolFile.parseMolWith lim text
      | SOME Sdf =>
          (case ChemMolFile.parseSdfWith lim text of
             m :: _ => m
           | [] => ChemError.fail (ChemError.Format, "FMT-EMPTY-SDF",
                     "SDF input contains no molecule records"))
      | SOME Mol2 => ChemMolFile.parseMol2With lim text
      | SOME Xyz => ChemMolFile.parseXyzWith lim text
      | SOME ExtXyz => ChemMolFile.parseXyzWith lim text
      | SOME Cml => ChemMolFile.parseCmlWith lim text
      | SOME CommonChemJson => ChemMolFile.parseCommonChemJsonWith lim text
      | SOME Cif => ChemCrystal.toChemMol lim (ChemCrystalIo.parseCifWith lim text)
      | SOME Poscar => ChemCrystal.toChemMol lim (ChemCrystalIo.parsePoscar text)
      | SOME Pdb => bioToChemMol lim (ChemBio.parsePdbWith lim text)
      | SOME Mmcif => bioToChemMol lim (ChemBio.parseMmcifWith lim text)
      | SOME Cube =>
          let val g = ChemQuantumIo.parseCubeWith lim text
          in atomsAndCoordsToMol (lim, #title g, #atomicNums g, #coords g, bohrToAng)
          end
      | SOME Molden =>
          let
            val doc = ChemQuantumIo.parseMoldenWith lim text
            val zs = Vector.map #atomicNum (#atoms doc)
            val pts = Vector.map #pos (#atoms doc)
          in
            atomsAndCoordsToMol (lim, "Molden", zs, pts, bohrToAng)
          end
      | SOME OrcaLog =>
          let val qc = ChemQuantumIo.parseOrcaLogWith lim text
          in atomsAndCoordsToMol (lim, "ORCA", #atomicNums qc, #coords qc, 1.0)
          end
      | SOME GaussianLog =>
          let val qc = ChemQuantumIo.parseGaussianLogWith lim text
          in atomsAndCoordsToMol (lim, "Gaussian", #atomicNums qc, #coords qc, 1.0)
          end
      | SOME Psi4Log =>
          let val qc = ChemQuantumIo.parsePsi4LogWith lim text
          in atomsAndCoordsToMol (lim, "Psi4", #atomicNums qc, #coords qc, 1.0)
          end
    end

  fun readMol (lim : ChemLimits.limits) {filename : string option, content : string} : ChemMol.t =
    let
      val text = decompressIfNeeded lim content
    in
      readMolText (lim, filename, text)
    end

  fun readMolFile (lim : ChemLimits.limits) (path : string) : ChemMol.t =
    let
      val () = ChemLimits.validate lim
      val raw = FileIo.readBytesBounded (#maxInputBytes lim, path)
        handle ex => mapCompressError ex
      val decomp = decompressBytes lim raw
      val text = Byte.bytesToString decomp
    in
      readMolText (lim, SOME path, text)
    end

  fun molToBio (mol : ChemMol.t) : ChemBio.structure_bio =
    let
      val n = ChemMol.atomCount mol
      val coordsOpt =
        case List.find (fn c => #is3d c) (ChemMol.conformers mol) of
          SOME c => SOME (#coords c)
        | NONE =>
            (case ChemMol.conformers mol of
               c :: _ => SOME (#coords c)
             | [] => NONE)
      val bioAtoms = Vector.tabulate (n, fn i =>
        let
          val at = ChemMol.atom (mol, i)
          val sym = ChemElement.symbol (#atomicNum at)
          val pos =
            case coordsOpt of
              SOME cs => Vector.sub (cs, i)
            | NONE => Geom3d.origin3
          val chgStr =
            if #formalCharge at = 0 then ""
            else if #formalCharge at > 0 then Int.toString (#formalCharge at) ^ "+"
            else Int.toString (~(#formalCharge at)) ^ "-"
        in
          {
            serial = i + 1,
            name = sym ^ Int.toString (i + 1),
            altLoc = "",
            atomicNum = #atomicNum at,
            element = sym,
            pos = pos,
            occupancy = 1.0,
            bFactor = 0.0,
            charge = chgStr,
            isHet = true
          }
        end)
      val res : ChemBio.residue = {
        name = "MOL",
        seqId = 1,
        iCode = "",
        isHet = true,
        secStruct = ChemBio.Coil,
        atoms = bioAtoms
      }
      val ch : ChemBio.chain = {
        id = "A",
        residues = if n = 0 then Vector.fromList [] else Vector.fromList [res]
      }
      val mdl : ChemBio.model = {
        id = 1,
        chains = if n = 0 then Vector.fromList [] else Vector.fromList [ch]
      }
      val m = ChemMol.bondCount mol
      val conects = List.tabulate (m, fn b =>
        let val bd = ChemMol.bond (mol, b)
        in (#src bd + 1, #dst bd + 1)
        end)
    in
      {
        id = "MOL",
        title = ChemMol.title mol,
        models = if n = 0 then Vector.fromList [] else Vector.fromList [mdl],
        spaceGroup = NONE,
        unitCell = NONE,
        conect = conects
      }
    end

  fun molToCrystal (mol : ChemMol.t) : ChemCrystal.crystal =
    let
      val n = ChemMol.atomCount mol
      val coordsOpt =
        case List.find (fn c => #is3d c) (ChemMol.conformers mol) of
          SOME c => SOME (#coords c)
        | NONE =>
            (case ChemMol.conformers mol of
               c :: _ => SOME (#coords c)
             | [] => NONE)
      val pts =
        case coordsOpt of
          SOME cs => cs
        | NONE => Vector.tabulate (n, fn _ => Geom3d.origin3)
      val (minX, minY, minZ, maxX, maxY, maxZ) =
        if n = 0 then (0.0, 0.0, 0.0, 10.0, 10.0, 10.0)
        else
          let
            val p0 = Vector.sub (pts, 0)
            fun lp (i, x0, y0, z0, x1, y1, z1) =
              if i >= n then (x0, y0, z0, x1, y1, z1)
              else
                let val p = Vector.sub (pts, i)
                in
                  lp (i + 1,
                      Real.min (x0, #x p), Real.min (y0, #y p), Real.min (z0, #z p),
                      Real.max (x1, #x p), Real.max (y1, #y p), Real.max (z1, #z p))
                end
          in
            lp (1, #x p0, #y p0, #z p0, #x p0, #y p0, #z p0)
          end
      val lx = Real.max (10.0, (maxX - minX) + 5.0)
      val ly = Real.max (10.0, (maxY - minY) + 5.0)
      val lz = Real.max (10.0, (maxZ - minZ) + 5.0)
      val cell = ChemCrystal.fromCellParams {
        a = lx, b = ly, c = lz,
        alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0,
        periodic = (true, true, true)
      }
      val sites = Vector.tabulate (n, fn i =>
        let
          val at = ChemMol.atom (mol, i)
          val sym = ChemElement.symbol (#atomicNum at)
          val p = Vector.sub (pts, i)
          val shifted = Geom3d.pt3 (#x p - minX + 2.5, #y p - minY + 2.5, #z p - minZ + 2.5)
          val fr = ChemCrystal.cartToFrac cell shifted
        in
          {
            atomicNum = #atomicNum at,
            label = sym ^ Int.toString (i + 1),
            frac = fr,
            occupancy = 1.0,
            charge = Real.fromInt (#formalCharge at)
          }
        end)
    in
      {
        title = if ChemMol.title mol <> "" then ChemMol.title mol else "MOL",
        cell = cell,
        spaceGroup = SOME "P1",
        hallNumber = SOME 1,
        sites = sites
      }
    end

  fun writeMol (fmt : format) (mol : ChemMol.t) : string =
    case fmt of
      Smiles => ChemSmiles.toCanonicalSmiles mol
    | CxSmiles => ChemSmiles.toCxSmiles mol
    | Selfies => ChemSmiles.toSelfies mol
    | Inchi => #inchi (ChemInchi.toInchi mol)
    | MolV2000 => ChemMolFile.toMolV2000 mol
    | MolV3000 => ChemMolFile.toMolV3000 mol
    | Sdf => ChemMolFile.toSdf [mol]
    | Mol2 => ChemMolFile.toMol2 mol
    | Xyz => ChemMolFile.toXyz mol
    | ExtXyz => ChemMolFile.toXyz mol
    | Cml => ChemMolFile.toCml mol
    | CommonChemJson => ChemMolFile.toCommonChemJson mol
    | Pdb => ChemBio.toPdb (molToBio mol)
    | Mmcif => ChemBio.toMmcif (molToBio mol)
    | Cif => ChemCrystalIo.toCif (molToCrystal mol)
    | Poscar => ChemCrystalIo.toPoscar {direct = true} (molToCrystal mol)
    | Cube =>
        ChemError.fail (ChemError.Unsupported, "FMT-WRITE-CUBE",
          "cannot write Cube volumetric grid from ChemMol.t alone")
    | Molden =>
        ChemError.fail (ChemError.Unsupported, "FMT-WRITE-MOLDEN",
          "cannot write Molden GTO basis from ChemMol.t alone")
    | OrcaLog =>
        ChemError.fail (ChemError.Unsupported, "FMT-WRITE-ORCA",
          "cannot write ORCA log from ChemMol.t")
    | GaussianLog =>
        ChemError.fail (ChemError.Unsupported, "FMT-WRITE-GAUSSIAN",
          "cannot write Gaussian log from ChemMol.t")
    | Psi4Log =>
        ChemError.fail (ChemError.Unsupported, "FMT-WRITE-PSI4",
          "cannot write Psi4 log from ChemMol.t")

  fun writeMolFile (fmt : format) (path : string) (mol : ChemMol.t) : unit =
    let
      val text = writeMol fmt mol
      val raw = Byte.stringToBytes text
      val lp = lower path
    in
      (let
         val payload =
           if String.isSuffix ".gz" lp then Gzip.compress Deflate.Default raw
           else if String.isSuffix ".bz2" lp then Bzip2.compress Bzip2.defaultBlockSize raw
           else if String.isSuffix ".xz" lp then Xz.compress Xz.defaultEncodeOptions raw
           else if String.isSuffix ".zst" lp then Zstd.compress Deflate.Default raw
           else raw
       in
         FileIo.writeBytesAtomic (path, payload)
       end)
      handle ex => mapCompressError ex
    end

  (* ---- Wadler-Lindig Pretty.doc Formatters ---- *)

  fun joinLines ([] : 'a Pretty.doc list) : 'a Pretty.doc = Pretty.empty
    | joinLines [d] = d
    | joinLines (d :: ds) = Pretty.concat [d, Pretty.hardline, joinLines ds]

  fun molFormulaCounts (mol : ChemMol.t) : ChemElement.formula_counts =
    let
      val n = ChemMol.atomCount mol
      val counts = Array.array (ChemElement.maxAtomicNum + 1, 0)
      fun addCount (z, c) =
        if z >= 0 andalso z <= ChemElement.maxAtomicNum andalso c > 0 then
          Array.update (counts, z, Array.sub (counts, z) + c)
        else ()
      fun walk i =
        if i >= n then ()
        else
          let
            val at = ChemMol.atom (mol, i)
            val z = #atomicNum at
          in
            addCount (z, 1);
            if z <> 1 then addCount (1, #explicitH at + #implicitH at) else ();
            walk (i + 1)
          end
      val () = walk 0
      fun collect (z, acc) =
        if z > ChemElement.maxAtomicNum then List.rev acc
        else
          let val c = Array.sub (counts, z)
          in
            if c > 0 then collect (z + 1, (z, c) :: acc)
            else collect (z + 1, acc)
          end
    in
      collect (0, [])
    end

  fun molChargeSum (mol : ChemMol.t) : int =
    let
      val n = ChemMol.atomCount mol
      fun lp (i, acc) =
        if i >= n then acc
        else lp (i + 1, acc + #formalCharge (ChemMol.atom (mol, i)))
    in
      lp (0, 0)
    end

  fun hybStr (h : ChemMol.hybridization) : string =
    case h of
      ChemMol.S => "s"
    | ChemMol.Sp => "sp"
    | ChemMol.Sp2 => "sp2"
    | ChemMol.Sp3 => "sp3"
    | ChemMol.Sp3d => "sp3d"
    | ChemMol.Sp3d2 => "sp3d2"
    | ChemMol.HybUnspecified => "?"

  fun cipStr (c : ChemMol.cip_label) : string =
    case c of
      ChemMol.CipR => "R"
    | ChemMol.CipS => "S"
    | ChemMol.CipLowerR => "r"
    | ChemMol.CipLowerS => "s"
    | ChemMol.CipE => "E"
    | ChemMol.CipZ => "Z"

  fun sanitizeStr (st : ChemMol.sanitize_state) : string =
    case st of
      ChemMol.Unsanitized => "unsanitized"
    | ChemMol.Sanitized ChemMol.AromaticityRdkit => "sanitized(rdkit)"
    | ChemMol.Sanitized ChemMol.AromaticityOpenSmiles => "sanitized(opensmiles)"
    | ChemMol.Sanitized ChemMol.AromaticityMdl => "sanitized(mdl)"

  fun molToDoc {ascii : bool, maxAtoms : int} (mol : ChemMol.t) : unit Pretty.doc =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val sep = if ascii then " | " else " \194\183 "
      val bullet = if ascii then "* " else "\226\148\156\226\148\128 "
      val tailBullet = if ascii then "` " else "\226\148\148\226\148\128 "
      val fCounts = molFormulaCounts mol
      val formula =
        if List.null fCounts then "(empty)"
        else
          let
            val base = ChemElement.hillFormula fCounts
            val chg = molChargeSum mol
          in
            if chg = 0 then base
            else if chg = 1 then base ^ "+"
            else if chg = ~1 then base ^ "-"
            else if chg > 1 then base ^ "+" ^ Int.toString chg
            else base ^ "-" ^ Int.toString (~chg)
          end
      val avgMw = ChemElement.averageMass fCounts
      val t = sanitizeDisplayText (ChemMol.title mol)
      val titlePart = if t = "" then "" else " \"" ^ t ^ "\""
      val smiOpt =
        if n > 0 andalso n <= 200 then
          SOME (ChemSmiles.toCanonicalSmiles mol) handle ChemError.Error _ => NONE
        else NONE
      val header =
        Pretty.text (
          "Mol" ^ titlePart ^ ": " ^ formula
          ^ sep ^ "MW=" ^ fmtFixed 2 avgMw
          ^ sep ^ Int.toString n ^ " atoms"
          ^ sep ^ Int.toString m ^ " bonds"
          ^ sep ^ Int.toString (List.length (ChemMol.conformers mol)) ^ " confs"
          ^ sep ^ sanitizeStr (ChemMol.sanitizeState mol))
      val smiLine =
        case smiOpt of
          SOME sm => [Pretty.text ("SMILES: " ^ sanitizeDisplayText sm)]
        | NONE => []
      val limit = Int.max (0, maxAtoms)
      val showN = Int.min (n, limit)
      fun fmtAtomLine i =
        let
          val at = ChemMol.atom (mol, i)
          val sym = ChemElement.symbol (#atomicNum at)
          val chg = #formalCharge at
          val chgS =
            if chg = 0 then ""
            else if chg > 0 then "+" ^ Int.toString chg
            else "-" ^ Int.toString (~chg)
          val aromS = if #aromatic at then " arom" else ""
          val cipS =
            case #cip at of
              SOME c => " (" ^ cipStr c ^ ")"
            | NONE => ""
          val hCnt = ChemMol.totalHydrogens (mol, i)
          val prefix = if i = showN - 1 andalso showN = n then tailBullet else bullet
        in
          Pretty.text (
            prefix ^ padDisplayRight (4, Int.toString i)
            ^ " " ^ padDisplayRight (4, sym ^ chgS)
            ^ " hyb=" ^ hybStr (#hybridization at)
            ^ " H=" ^ Int.toString hCnt
            ^ aromS ^ cipS)
        end
      val atomLines =
        if showN = 0 then []
        else
          let
            val rows = List.tabulate (showN, fmtAtomLine)
          in
            if n > showN then
              rows @ [Pretty.text (tailBullet ^ "... (" ^ Int.toString (n - showN) ^ " more atoms)")]
            else rows
          end
      val allLines = header :: smiLine @ atomLines
    in
      Pretty.group (joinLines allLines)
    end

  fun reactionToDoc {ascii : bool, maxAtoms : int} (rxn : ChemReaction.reaction) : unit Pretty.doc =
    let
      val rs = ChemReaction.reactants rxn
      val ags = ChemReaction.agents rxn
      val ps = ChemReaction.products rxn
      val arrow = if ascii then "->" else "\226\134\146"
      val sep = if ascii then " | " else " \194\183 "
      val t = sanitizeDisplayText (ChemReaction.title rxn)
      val titlePart = if t = "" then "" else " \"" ^ t ^ "\""
      val header =
        Pretty.text (
          "Reaction" ^ titlePart ^ ": "
          ^ Int.toString (List.length rs) ^ " reactants " ^ arrow ^ " "
          ^ Int.toString (List.length ps) ^ " products"
          ^ (if List.null ags then "" else sep ^ Int.toString (List.length ags) ^ " agents"))
      val smirksLine =
        Pretty.text ("SMIRKS: " ^ sanitizeDisplayText (ChemReactionIo.toSmirks rxn))
      fun fmtSection (label : string, mols : ChemMol.t list) : unit Pretty.doc list =
        if List.null mols then []
        else
          [Pretty.text (label ^ ":"),
           Pretty.nest 2 (joinLines (List.map (molToDoc {ascii = ascii, maxAtoms = maxAtoms}) mols))]
      val sections =
        header :: smirksLine
        :: fmtSection ("Reactants", rs)
        @ fmtSection ("Agents", ags)
        @ fmtSection ("Products", ps)
    in
      Pretty.group (joinLines sections)
    end

  fun bioToDoc {ascii : bool, maxChains : int} (st : ChemBio.structure_bio) : unit Pretty.doc =
    let
      val sep = if ascii then " | " else " \194\183 "
      val bullet = if ascii then "* " else "\226\148\156\226\148\128 "
      val tailBullet = if ascii then "` " else "\226\148\148\226\148\128 "
      val nModels = Vector.length (#models st)
      val idStr = sanitizeDisplayText (#id st)
      val titleStr = sanitizeDisplayText (#title st)
      val header =
        Pretty.text (
          "Structure " ^ (if idStr = "" then "(untitled)" else idStr)
          ^ (if titleStr = "" then "" else ": " ^ titleStr)
          ^ sep ^ Int.toString nModels ^ " model(s)"
          ^ sep ^ Int.toString (List.length (#conect st)) ^ " CONECT(s)")
      val cellLines =
        case (#spaceGroup st, #unitCell st) of
          (NONE, NONE) => []
        | (sgOpt, ucOpt) =>
            let
              val sgPart = case sgOpt of SOME s => "SG=" ^ sanitizeDisplayText s | NONE => ""
              val ucPart =
                case ucOpt of
                  SOME {a, b, c, alpha, beta, gamma} =>
                    "cell=(" ^ fmtFixed 2 a ^ ", " ^ fmtFixed 2 b ^ ", " ^ fmtFixed 2 c
                    ^ "; " ^ fmtFixed 1 alpha ^ ", " ^ fmtFixed 1 beta ^ ", " ^ fmtFixed 1 gamma ^ ")"
                | NONE => ""
              val txt =
                if sgPart <> "" andalso ucPart <> "" then sgPart ^ sep ^ ucPart
                else sgPart ^ ucPart
            in
              [Pretty.text txt]
            end
      val chainLines =
        if nModels = 0 then []
        else
          let
            val m0 = Vector.sub (#models st, 0)
            val nCh = Vector.length (#chains m0)
            val limit = Int.max (0, maxChains)
            val showN = Int.min (nCh, limit)
            val fastaList = ChemBio.fasta st
            fun fastaFor cid =
              case List.find (fn (c, _) => c = cid) fastaList of
                SOME (_, seq) =>
                  if String.size seq > 32 then String.substring (seq, 0, 32) ^ "..."
                  else seq
              | NONE => ""
            fun fmtChain i =
              let
                val ch = Vector.sub (#chains m0, i)
                val nRes = Vector.length (#residues ch)
                val nAt = Vector.foldl (fn (r, acc) => acc + Vector.length (#atoms r)) 0 (#residues ch)
                val seq = fastaFor (#id ch)
                val prefix = if i = showN - 1 andalso showN = nCh then tailBullet else bullet
              in
                Pretty.text (
                  prefix ^ "Chain " ^ (if #id ch = "" then "_" else #id ch)
                  ^ ": " ^ Int.toString nRes ^ " residues, " ^ Int.toString nAt ^ " atoms"
                  ^ (if seq = "" then "" else " [" ^ seq ^ "]"))
              end
            val rows = List.tabulate (showN, fmtChain)
          in
            if nCh > showN then
              rows @ [Pretty.text (tailBullet ^ "... (" ^ Int.toString (nCh - showN) ^ " more chains)")]
            else rows
          end
    in
      Pretty.group (joinLines (header :: cellLines @ chainLines))
    end

  fun crystalToDoc {ascii : bool, maxSites : int} (cryst : ChemCrystal.crystal) : unit Pretty.doc =
    let
      val sep = if ascii then " | " else " \194\183 "
      val deg = if ascii then " deg" else "\194\176"
      val bullet = if ascii then "* " else "\226\148\156\226\148\128 "
      val tailBullet = if ascii then "` " else "\226\148\148\226\148\128 "
      val cell = #cell cryst
      val params = ChemCrystal.toCellParams cell
      val vol = ChemCrystal.cellVolume cell
      val nSites = Vector.length (#sites cryst)
      val t = sanitizeDisplayText (#title cryst)
      val sgStr =
        case #spaceGroup cryst of
          SOME s => sanitizeDisplayText s
        | NONE => "P1?"
      val (pa, pb, pc) = #periodic cell
      fun bStr b = if b then "T" else "F"
      val header =
        Pretty.text (
          "Crystal" ^ (if t = "" then "" else " \"" ^ t ^ "\"")
          ^ sep ^ "SG=" ^ sgStr
          ^ sep ^ Int.toString nSites ^ " sites"
          ^ sep ^ "pbc=(" ^ bStr pa ^ "," ^ bStr pb ^ "," ^ bStr pc ^ ")")
      val cellLine =
        Pretty.text (
          "Cell: a=" ^ fmtFixed 3 (#a params)
          ^ " b=" ^ fmtFixed 3 (#b params)
          ^ " c=" ^ fmtFixed 3 (#c params)
          ^ " alpha=" ^ fmtFixed 1 (#alphaDeg params) ^ deg
          ^ " beta=" ^ fmtFixed 1 (#betaDeg params) ^ deg
          ^ " gamma=" ^ fmtFixed 1 (#gammaDeg params) ^ deg
          ^ sep ^ "V=" ^ fmtFixed 2 vol)
      val limit = Int.max (0, maxSites)
      val showN = Int.min (nSites, limit)
      fun fmtSite i =
        let
          val st = Vector.sub (#sites cryst, i)
          val sym = ChemElement.symbol (#atomicNum st)
          val (u, v, w) = #frac st
          val lbl = if #label st = "" then sym else sanitizeDisplayText (#label st)
          val prefix = if i = showN - 1 andalso showN = nSites then tailBullet else bullet
        in
          Pretty.text (
            prefix ^ padDisplayRight (6, lbl)
            ^ " " ^ padDisplayRight (3, sym)
            ^ " frac=(" ^ fmtFixed 4 u ^ ", " ^ fmtFixed 4 v ^ ", " ^ fmtFixed 4 w ^ ")"
            ^ " occ=" ^ fmtFixed 2 (#occupancy st))
        end
      val siteLines =
        if showN = 0 then []
        else
          let val rows = List.tabulate (showN, fmtSite)
          in
            if nSites > showN then
              rows @ [Pretty.text (tailBullet ^ "... (" ^ Int.toString (nSites - showN) ^ " more sites)")]
            else rows
          end
    in
      Pretty.group (joinLines (header :: cellLine :: siteLines))
    end

  fun qcToDoc {ascii : bool} (qc : ChemQuantumIo.qc_result) : unit Pretty.doc =
    let
      val sep = if ascii then " | " else " \194\183 "
      val nAtoms = Vector.length (#atomicNums qc)
      val status = if #converged qc then "converged" else "not converged"
      val header =
        Pretty.text (
          sanitizeDisplayText (#program qc) ^ " QC (" ^ status ^ ")"
          ^ sep ^ Int.toString nAtoms ^ " atoms"
          ^ sep ^ Int.toString (#basisCount qc) ^ " basis funcs")
      val scfLines =
        case List.rev (#scfEnergies qc) of
          e :: _ =>
            [Pretty.text (
               "Final SCF energy: " ^ fmtFixed 6 e ^ " Eh ("
               ^ Int.toString (List.length (#scfEnergies qc)) ^ " cycle(s))")]
        | [] => []
      val moLines =
        let val nMo = Vector.length (#moEnergies qc)
        in
          if nMo = 0 then []
          else
            case #homoIndex qc of
              SOME hi =>
                if hi >= 0 andalso hi < nMo then
                  let
                    val homoE = Vector.sub (#moEnergies qc, hi)
                    val lumoStr =
                      if hi + 1 < nMo then
                        ", LUMO=" ^ fmtFixed 4 (Vector.sub (#moEnergies qc, hi + 1)) ^ " Eh"
                      else ""
                  in
                    [Pretty.text ("MOs (" ^ Int.toString nMo ^ "): HOMO[" ^ Int.toString hi ^ "]=" ^ fmtFixed 4 homoE ^ " Eh" ^ lumoStr)]
                  end
                else [Pretty.text ("MOs: " ^ Int.toString nMo)]
            | NONE => [Pretty.text ("MOs: " ^ Int.toString nMo)]
        end
      val dipLines =
        case #dipole qc of
          SOME d =>
            let val mag = Geom3d.norm3 d
            in
              [Pretty.text (
                 "Dipole: " ^ fmtFixed 3 mag ^ " D ("
                 ^ fmtFixed 3 (#dx d) ^ ", " ^ fmtFixed 3 (#dy d) ^ ", " ^ fmtFixed 3 (#dz d) ^ ")")]
            end
        | NONE => []
      val vibLines =
        let val nv = Vector.length (#vibFreqs qc)
        in
          if nv = 0 then []
          else
            [Pretty.text (
               "Vibrational modes: " ^ Int.toString nv
               ^ " (lowest " ^ fmtFixed 1 (Vector.sub (#vibFreqs qc, 0)) ^ " cm^-1)")]
        end
    in
      Pretty.group (joinLines (header :: scfLines @ moLines @ dipLines @ vibLines))
    end
end
