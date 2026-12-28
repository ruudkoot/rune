(* OGC WKT 1.2, ISO 13249-3, and PostGIS EWKT parser and pretty-printer (docs/plans/lib/gis.md, M3).

   Implements: WKT *)
structure Wkt :> WKT =
struct
  structure G = GeoGeom

  type parse_options = {
    limits : GisLimits.limits,
    arcSegments : int,
    arcTolerance : real option
  }

  type write_options = {
    precision : int,
    ewkt : bool,
    prettyWidth : int option
  }

  val defaultParseOptions : parse_options = {
    limits = GisLimits.defaults,
    arcSegments = 16,
    arcTolerance = NONE
  }

  val defaultWriteOptions : write_options = {
    precision = 15,
    ewkt = true,
    prettyWidth = NONE
  }

  datatype token =
      TokWord of string
    | TokNum of string
    | TokLParen
    | TokRParen
    | TokComma
    | TokSemi
    | TokEq
    | TokEof

  type state = {
    src : string,
    len : int,
    pos : int ref,
    limits : GisLimits.limits,
    arcSegments : int,
    arcTolerance : real option,
    coords : int ref,
    rings : int ref,
    parts : int ref
  }

  fun failWkt (st : state, msg) =
    GisError.failDetail (GisError.InvalidWkt, msg, "at byte " ^ Int.toString (!(#pos st)))

  fun bumpCoords (st : state, n) =
    let
      val cur = !(#coords st)
      val cap = #maxCoords (#limits st)
    in
      if n < 0 then
        GisLimits.checkCoords (#limits st, n)
      else if n > cap - cur then
        GisError.failDetail (GisError.LimitExceeded,
          "maxCoords limit exceeded",
          IntInf.toString (IntInf.+ (IntInf.fromInt cur, IntInf.fromInt n)) ^ " > " ^ Int.toString cap)
      else
        (GisLimits.checkCoords (#limits st, cur + n);
         #coords st := cur + n)
    end

  fun bumpRings (st : state, n) =
    let
      val cur = !(#rings st)
      val cap = #maxRings (#limits st)
    in
      if n < 0 then
        GisLimits.checkRings (#limits st, n)
      else if n > cap - cur then
        GisError.failDetail (GisError.LimitExceeded,
          "maxRings limit exceeded",
          IntInf.toString (IntInf.+ (IntInf.fromInt cur, IntInf.fromInt n)) ^ " > " ^ Int.toString cap)
      else
        (GisLimits.checkRings (#limits st, cur + n);
         #rings st := cur + n)
    end

  fun bumpParts (st : state, n) =
    let
      val cur = !(#parts st)
      val cap = #maxParts (#limits st)
    in
      if n < 0 then
        GisLimits.checkParts (#limits st, n)
      else if n > cap - cur then
        GisError.failDetail (GisError.LimitExceeded,
          "maxParts limit exceeded",
          IntInf.toString (IntInf.+ (IntInf.fromInt cur, IntInf.fromInt n)) ^ " > " ^ Int.toString cap)
      else
        (GisLimits.checkParts (#limits st, cur + n);
         #parts st := cur + n)
    end

  fun skipWs (st : state) =
    let
      val src = #src st
      val len = #len st
      val p = #pos st
      fun loop i =
        if i < len andalso Ascii.isSpace (String.sub (src, i)) then loop (i + 1)
        else p := i
    in
      loop (!p)
    end

  fun isWordStart c = Ascii.isAlpha c orelse c = #"_"
  fun isWordCont c = Ascii.isAlphaNum c orelse c = #"_"

  fun scanNumber (st : state, start : int) : token =
    let
      val src = #src st
      val len = #len st
      fun scanDigits i =
        if i < len andalso Ascii.isDigit (String.sub (src, i)) then scanDigits (i + 1)
        else i
      val i0 =
        let val c = String.sub (src, start)
        in if c = #"+" orelse c = #"-" then start + 1 else start end
      val _ =
        if i0 < len andalso isWordStart (String.sub (src, i0)) then
          failWkt (st, "non-finite or malformed numeric literal")
        else ()
      val i1 = scanDigits i0
      val hasIntDigits = i1 > i0
      val i2 =
        if i1 < len andalso String.sub (src, i1) = #"." then
          let val j = scanDigits (i1 + 1)
          in
            if not hasIntDigits andalso j = i1 + 1 then
              failWkt (st, "malformed numeric literal")
            else j
          end
        else
          if not hasIntDigits then failWkt (st, "malformed numeric literal")
          else i1
      val i3 =
        if i2 < len andalso (String.sub (src, i2) = #"e" orelse String.sub (src, i2) = #"E") then
          let
            val e0 = i2 + 1
            val e1 =
              if e0 < len andalso (String.sub (src, e0) = #"+" orelse String.sub (src, e0) = #"-") then
                e0 + 1
              else e0
            val e2 = scanDigits e1
          in
            if e2 = e1 then failWkt (st, "malformed exponent in numeric literal")
            else e2
          end
        else i2
      val _ =
        if i3 < len andalso isWordStart (String.sub (src, i3)) then
          failWkt (st, "trailing characters in numeric literal")
        else ()
    in
      #pos st := i3;
      TokNum (String.substring (src, start, i3 - start))
    end

  fun nextToken (st : state) : token =
    let
      val _ = skipWs st
      val p = !(#pos st)
      val len = #len st
    in
      if p >= len then TokEof
      else
        let
          val c = String.sub (#src st, p)
        in
          case c of
            #"(" => (#pos st := p + 1; TokLParen)
          | #")" => (#pos st := p + 1; TokRParen)
          | #"," => (#pos st := p + 1; TokComma)
          | #";" => (#pos st := p + 1; TokSemi)
          | #"=" => (#pos st := p + 1; TokEq)
          | _ =>
              if Ascii.isDigit c orelse c = #"+" orelse c = #"-" orelse c = #"." then
                scanNumber (st, p)
              else if isWordStart c then
                let
                  fun loop i =
                    if i < len andalso isWordCont (String.sub (#src st, i)) then loop (i + 1)
                    else i
                  val endPos = loop (p + 1)
                  val w = Ascii.toUpper (String.substring (#src st, p, endPos - p))
                in
                  #pos st := endPos;
                  if w = "NAN" orelse w = "INF" orelse w = "INFINITY" then
                    failWkt (st, "non-finite numeric token " ^ w ^ " is disallowed in WKT")
                  else
                    TokWord w
                end
              else
                failWkt (st, "unexpected character '" ^ Char.toString c ^ "'")
        end
    end

  fun peekToken (st : state) : token =
    let
      val saved = !(#pos st)
      val tok = nextToken st
    in
      #pos st := saved;
      tok
    end

  fun normalizeRealLiteral (s : string) : string =
    let
      val n = String.size s
      fun loop (i, acc) =
        if i >= n then String.implode (List.rev acc)
        else
          let
            val c = String.sub (s, i)
          in
            if i = 0 andalso c = #"+" then loop (i + 1, acc)
            else if c = #"-" then loop (i + 1, #"~" :: acc)
            else if c = #"." then
              if i + 1 < n andalso Ascii.isDigit (String.sub (s, i + 1)) then
                loop (i + 1, #"." :: acc)
              else
                loop (i + 1, #"0" :: #"." :: acc)
            else loop (i + 1, c :: acc)
          end
    in
      loop (0, [])
    end

  fun parseReal (st : state, s : string) : real =
    let
      val smlStr = normalizeRealLiteral s
    in
      case Real.scan Substring.getc (Substring.full smlStr) of
        SOME (r, rest) =>
          if Substring.isEmpty rest andalso Real.isFinite r then r
          else failWkt (st, "non-finite or malformed numeric literal: " ^ s)
      | NONE => failWkt (st, "invalid number: " ^ s)
    end

  fun expectLParen st =
    case nextToken st of
      TokLParen => ()
    | _ => failWkt (st, "expected '('")

  fun expectRParen st =
    case nextToken st of
      TokRParen => ()
    | _ => failWkt (st, "expected ')'")

  fun expectCommaOrRParen st =
    case nextToken st of
      TokComma => true
    | TokRParen => false
    | _ => failWkt (st, "expected ',' or ')'")

  fun splitTypeAndDim (kw : string) : string * G.dim option =
    let
      val n = String.size kw
      fun ends s = n > String.size s andalso String.isSuffix s kw
    in
      if ends "ZM" then (String.substring (kw, 0, n - 2), SOME G.XYZM)
      else if ends "Z" then (String.substring (kw, 0, n - 1), SOME G.XYZ)
      else if ends "M" then (String.substring (kw, 0, n - 1), SOME G.XYM)
      else (kw, NONE)
    end

  fun parseOptionalDim (st : state, preDim : G.dim option) : G.dim option =
    case preDim of
      SOME d => SOME d
    | NONE =>
        (case peekToken st of
           TokWord "Z" => (ignore (nextToken st); SOME G.XYZ)
         | TokWord "M" => (ignore (nextToken st); SOME G.XYM)
         | TokWord "ZM" => (ignore (nextToken st); SOME G.XYZM)
         | _ => NONE)

  fun joinDim (d1, d2) =
    case (G.hasZ d1 orelse G.hasZ d2, G.hasM d1 orelse G.hasM d2) of
      (false, false) => G.XY
    | (true, false) => G.XYZ
    | (false, true) => G.XYM
    | (true, true) => G.XYZM

  fun parseCoord (st : state, dimHint : G.dim option) : G.coord * G.dim =
    let
      fun readNum () =
        case nextToken st of
          TokNum s => parseReal (st, s)
        | _ => failWkt (st, "expected numeric coordinate")
      val x = readNum ()
      val y = readNum ()
      fun readMore acc =
        case peekToken st of
          TokNum s =>
            if List.length acc >= 2 then
              failWkt (st, "too many ordinates in coordinate")
            else
              (ignore (nextToken st); readMore (parseReal (st, s) :: acc))
        | _ => List.rev acc
      val extra = readMore []
      val _ = bumpCoords (st, 1)
    in
      case (dimHint, extra) of
        (NONE, []) => (G.xy (x, y), G.XY)
      | (NONE, [z]) => (G.xyz (x, y, z), G.XYZ)
      | (NONE, [z, m]) => (G.xyzm (x, y, z, m), G.XYZM)
      | (SOME G.XY, []) => (G.xy (x, y), G.XY)
      | (SOME G.XYZ, [z]) => (G.xyz (x, y, z), G.XYZ)
      | (SOME G.XYM, [m]) => (G.xym (x, y, m), G.XYM)
      | (SOME G.XYZM, [z, m]) => (G.xyzm (x, y, z, m), G.XYZM)
      | _ => failWkt (st, "coordinate dimensionality mismatch")
    end

  fun parseCoordSeq (st : state, dimHint : G.dim option) : G.coord vector * G.dim =
    let
      val (c0, d0) = parseCoord (st, dimHint)
      val effectiveHint =
        case dimHint of
          SOME d => SOME d
        | NONE => SOME d0
      fun loop (acc, dAcc) =
        case peekToken st of
          TokComma =>
            let
              val _ = ignore (nextToken st)
              val (c, d) = parseCoord (st, effectiveHint)
            in
              loop (c :: acc, joinDim (dAcc, d))
            end
        | _ => (Vector.fromList (List.rev acc), dAcc)
    in
      loop ([c0], d0)
    end

  fun parseParenCoordSeq (st : state, depth : int, dimHint : G.dim option) : G.coord vector * G.dim =
    let
      val _ = GisLimits.checkDepth (#limits st, depth)
      val _ = expectLParen st
      val res = parseCoordSeq (st, dimHint)
      val _ = expectRParen st
    in
      res
    end

  fun stitchCurveParts (parts : G.coord vector list) : G.coord vector =
    let
      fun appendPart (v, acc) =
        let
          val n = Vector.length v
          fun pushFrom i a =
            if i >= n then a
            else pushFrom (i + 1) (Vector.sub (v, i) :: a)
        in
          case (acc, n) of
            (_, 0) => acc
          | ([], _) => pushFrom 0 acc
          | (prev :: _, _) =>
              if G.coordApproxEqual 1.0e~12 (prev, Vector.sub (v, 0)) then
                pushFrom 1 acc
              else
                pushFrom 0 acc
        end
    in
      Vector.fromList (List.rev (List.foldl appendPart [] parts))
    end

  fun linearizeCircularPts (st : state, pts : G.coord vector) : G.coord vector =
    let
      val n = Vector.length pts
    in
      if n < 3 orelse (n - 1) mod 2 <> 0 then
        failWkt (st, "CIRCULARSTRING requires 2k + 1 >= 3 points")
      else
        let
          val numArcs = (n - 1) div 2
          fun build i acc =
            if i >= numArcs then stitchCurveParts (List.rev acc)
            else
              let
                val arc = G.linearizeArc {
                  p0 = Vector.sub (pts, 2 * i),
                  p1 = Vector.sub (pts, 2 * i + 1),
                  p2 = Vector.sub (pts, 2 * i + 2),
                  segmentsPerQuadrant = #arcSegments st,
                  tolerance = #arcTolerance st
                }
                val added = Int.max (0, Vector.length arc - (if i = 0 then 3 else 2))
                val _ = if added > 0 then bumpCoords (st, added) else ()
              in
                build (i + 1) (arc :: acc)
              end
        in
          build 0 []
        end
    end

  fun closeRingIfNeeded (st : state, ring : G.coord vector) : G.coord vector =
    let
      val n = Vector.length ring
    in
      if n < 2 then ring
      else if G.coordApproxEqual 1.0e~12 (Vector.sub (ring, 0), Vector.sub (ring, n - 1)) then ring
      else
        (bumpCoords (st, 1);
         Vector.tabulate (n + 1, fn i => if i < n then Vector.sub (ring, i) else Vector.sub (ring, 0)))
    end

  fun parsePointBody (st : state, depth : int, dimHint : G.dim option) : G.geom * G.dim =
    case peekToken st of
      TokWord "EMPTY" =>
        (ignore (nextToken st);
         (G.Point NONE, Option.getOpt (dimHint, G.XY)))
    | TokLParen =>
        let
          val _ = GisLimits.checkDepth (#limits st, depth)
          val _ = expectLParen st
          val (c, d) = parseCoord (st, dimHint)
          val _ = expectRParen st
        in
          (G.Point (SOME c), d)
        end
    | _ => failWkt (st, "expected '(' or EMPTY after POINT")

  fun parseLineBody (st : state, depth : int, dimHint : G.dim option) : G.geom * G.dim =
    case peekToken st of
      TokWord "EMPTY" =>
        (ignore (nextToken st);
         (G.LineString (Vector.fromList []), Option.getOpt (dimHint, G.XY)))
    | TokLParen =>
        let
          val (cs, d) = parseParenCoordSeq (st, depth, dimHint)
        in
          (G.LineString cs, d)
        end
    | _ => failWkt (st, "expected '(' or EMPTY after LINESTRING")

  fun parseCircularBody (st : state, depth : int, dimHint : G.dim option) : G.coord vector * G.dim =
    case peekToken st of
      TokWord "EMPTY" =>
        (ignore (nextToken st);
         (Vector.fromList [], Option.getOpt (dimHint, G.XY)))
    | TokLParen =>
        let
          val (cs, d) = parseParenCoordSeq (st, depth, dimHint)
        in
          (linearizeCircularPts (st, cs), d)
        end
    | _ => failWkt (st, "expected '(' or EMPTY after CIRCULARSTRING")

  fun parseCompoundCurveBody (st : state, depth : int, dimHint : G.dim option) : G.coord vector * G.dim =
    case peekToken st of
      TokWord "EMPTY" =>
        (ignore (nextToken st);
         (Vector.fromList [], Option.getOpt (dimHint, G.XY)))
    | TokLParen =>
        let
          val _ = GisLimits.checkDepth (#limits st, depth)
          val _ = expectLParen st
          fun parseElem curDim =
            case peekToken st of
              TokLParen => parseParenCoordSeq (st, depth + 1, curDim)
            | TokWord kw =>
                let
                  val _ = ignore (nextToken st)
                  val (base, subDimPre) = splitTypeAndDim kw
                  val subDim = parseOptionalDim (st, subDimPre)
                  val hint = case subDim of SOME _ => subDim | NONE => curDim
                in
                  case base of
                    "LINESTRING" => parseParenCoordSeq (st, depth + 1, hint)
                  | "CIRCULARSTRING" => parseCircularBody (st, depth + 1, hint)
                  | _ => failWkt (st, "unexpected curve element " ^ base ^ " in COMPOUNDCURVE")
                end
            | _ => failWkt (st, "expected curve element in COMPOUNDCURVE")
          fun loop (acc, dAcc, lockedDim) =
            let
              val _ = bumpParts (st, 1)
              val (cs, d) = parseElem lockedDim
              val nd = joinDim (dAcc, d)
              val nextLocked =
                case lockedDim of
                  SOME _ => lockedDim
                | NONE => if Vector.length cs > 0 then SOME d else NONE
            in
              if expectCommaOrRParen st then loop (cs :: acc, nd, nextLocked)
              else (stitchCurveParts (List.rev (cs :: acc)), nd)
            end
        in
          loop ([], Option.getOpt (dimHint, G.XY), dimHint)
        end
    | _ => failWkt (st, "expected '(' or EMPTY after COMPOUNDCURVE")

  fun parsePolygonRings (st : state, depth : int, dimHint : G.dim option)
      : ({exterior : G.coord vector, holes : G.coord vector vector} option * G.dim) =
    case peekToken st of
      TokWord "EMPTY" =>
        (ignore (nextToken st); (NONE, Option.getOpt (dimHint, G.XY)))
    | TokLParen =>
        let
          val _ = GisLimits.checkDepth (#limits st, depth)
          val _ = expectLParen st
          fun loop (acc, dAcc, first) =
            let
              val _ = bumpRings (st, 1)
              val (ring, d) = parseParenCoordSeq (st, depth + 1, if first then dimHint else SOME dAcc)
              val nd = joinDim (dAcc, d)
            in
              if expectCommaOrRParen st then loop (ring :: acc, nd, false)
              else
                let
                  val rings = List.rev (ring :: acc)
                in
                  (SOME {exterior = hd rings, holes = Vector.fromList (tl rings)}, nd)
                end
            end
        in
          loop ([], Option.getOpt (dimHint, G.XY), true)
        end
    | _ => failWkt (st, "expected '(' or EMPTY after POLYGON")

  fun parseCurvePolygonBody (st : state, depth : int, dimHint : G.dim option)
      : ({exterior : G.coord vector, holes : G.coord vector vector} option * G.dim) =
    case peekToken st of
      TokWord "EMPTY" =>
        (ignore (nextToken st); (NONE, Option.getOpt (dimHint, G.XY)))
    | TokLParen =>
        let
          val _ = GisLimits.checkDepth (#limits st, depth)
          val _ = expectLParen st
          fun parseRing curDim =
            case peekToken st of
              TokLParen => parseParenCoordSeq (st, depth + 1, curDim)
            | TokWord kw =>
                let
                  val _ = ignore (nextToken st)
                  val (base, subDimPre) = splitTypeAndDim kw
                  val subDim = parseOptionalDim (st, subDimPre)
                  val hint = case subDim of SOME _ => subDim | NONE => curDim
                in
                  case base of
                    "LINESTRING" => parseParenCoordSeq (st, depth + 1, hint)
                  | "CIRCULARSTRING" => parseCircularBody (st, depth + 1, hint)
                  | "COMPOUNDCURVE" => parseCompoundCurveBody (st, depth + 1, hint)
                  | _ => failWkt (st, "unexpected ring type " ^ base ^ " in CURVEPOLYGON")
                end
            | _ => failWkt (st, "expected ring in CURVEPOLYGON")
          fun loop (acc, dAcc, lockedDim) =
            let
              val _ = bumpRings (st, 1)
              val (ring, d) = parseRing lockedDim
              val closed = closeRingIfNeeded (st, ring)
              val nd = joinDim (dAcc, d)
              val nextLocked =
                case lockedDim of
                  SOME _ => lockedDim
                | NONE => if Vector.length ring > 0 then SOME d else NONE
            in
              if expectCommaOrRParen st then loop (closed :: acc, nd, nextLocked)
              else
                let
                  val rings = List.rev (closed :: acc)
                in
                  (SOME {exterior = hd rings, holes = Vector.fromList (tl rings)}, nd)
                end
            end
        in
          loop ([], Option.getOpt (dimHint, G.XY), dimHint)
        end
    | _ => failWkt (st, "expected '(' or EMPTY after CURVEPOLYGON")

  fun parseMultiPointBody (st : state, depth : int, dimHint : G.dim option) : G.geom * G.dim =
    case peekToken st of
      TokWord "EMPTY" =>
        (ignore (nextToken st);
         (G.MultiPoint (Vector.fromList []), Option.getOpt (dimHint, G.XY)))
    | TokLParen =>
        let
          val _ = GisLimits.checkDepth (#limits st, depth)
          val _ = expectLParen st
        in
          case peekToken st of
            TokNum _ =>
              let
                val (cs, d) = parseCoordSeq (st, dimHint)
                val _ = bumpParts (st, Vector.length cs)
                val _ = expectRParen st
              in
                (G.MultiPoint cs, d)
              end
          | _ =>
              let
                fun loop (acc, dAcc, lockedDim) =
                  let
                    val _ = bumpParts (st, 1)
                    val (cOpt, d) =
                      case peekToken st of
                        TokWord "EMPTY" =>
                          (ignore (nextToken st); (NONE, Option.getOpt (lockedDim, G.XY)))
                      | TokLParen =>
                          let
                            val _ = GisLimits.checkDepth (#limits st, depth + 1)
                            val _ = expectLParen st
                            val (c, cd) = parseCoord (st, lockedDim)
                            val _ = expectRParen st
                          in
                            (SOME c, cd)
                          end
                      | _ => failWkt (st, "expected '(coord)' or EMPTY in MULTIPOINT")
                    val nd = joinDim (dAcc, d)
                    val (acc1, nextLocked) =
                      case cOpt of
                        NONE => (acc, lockedDim)
                      | SOME c =>
                          (c :: acc, case lockedDim of SOME _ => lockedDim | NONE => SOME d)
                  in
                    if expectCommaOrRParen st then loop (acc1, nd, nextLocked)
                    else (G.MultiPoint (Vector.fromList (List.rev acc1)), nd)
                  end
              in
                loop ([], Option.getOpt (dimHint, G.XY), dimHint)
              end
        end
    | _ => failWkt (st, "expected '(' or EMPTY after MULTIPOINT")

  fun parseMultiLineBody (st : state, depth : int, dimHint : G.dim option) : G.geom * G.dim =
    case peekToken st of
      TokWord "EMPTY" =>
        (ignore (nextToken st);
         (G.MultiLineString (Vector.fromList []), Option.getOpt (dimHint, G.XY)))
    | TokLParen =>
        let
          val _ = GisLimits.checkDepth (#limits st, depth)
          val _ = expectLParen st
          fun loop (acc, dAcc, lockedDim) =
            let
              val _ = bumpParts (st, 1)
              val (cs, d) =
                case peekToken st of
                  TokWord "EMPTY" =>
                    (ignore (nextToken st); (Vector.fromList [], Option.getOpt (lockedDim, G.XY)))
                | _ => parseParenCoordSeq (st, depth + 1, lockedDim)
              val nd = joinDim (dAcc, d)
              val nextLocked =
                case lockedDim of
                  SOME _ => lockedDim
                | NONE => if Vector.length cs > 0 then SOME d else NONE
            in
              if expectCommaOrRParen st then loop (cs :: acc, nd, nextLocked)
              else (G.MultiLineString (Vector.fromList (List.rev (cs :: acc))), nd)
            end
        in
          loop ([], Option.getOpt (dimHint, G.XY), dimHint)
        end
    | _ => failWkt (st, "expected '(' or EMPTY after MULTILINESTRING")

  fun parseMultiPolygonBody (st : state, depth : int, dimHint : G.dim option) : G.geom * G.dim =
    case peekToken st of
      TokWord "EMPTY" =>
        (ignore (nextToken st);
         (G.MultiPolygon (Vector.fromList []), Option.getOpt (dimHint, G.XY)))
    | TokLParen =>
        let
          val _ = GisLimits.checkDepth (#limits st, depth)
          val _ = expectLParen st
          fun loop (acc, dAcc, lockedDim) =
            let
              val _ = bumpParts (st, 1)
              val (pOpt, d) = parsePolygonRings (st, depth + 1, lockedDim)
              val nd = joinDim (dAcc, d)
              val (acc1, nextLocked) =
                case pOpt of
                  NONE => (acc, lockedDim)
                | SOME p =>
                    (p :: acc, case lockedDim of SOME _ => lockedDim | NONE => SOME d)
            in
              if expectCommaOrRParen st then loop (acc1, nd, nextLocked)
              else (G.MultiPolygon (Vector.fromList (List.rev acc1)), nd)
            end
        in
          loop ([], Option.getOpt (dimHint, G.XY), dimHint)
        end
    | _ => failWkt (st, "expected '(' or EMPTY after MULTIPOLYGON")

  fun parseMultiCurveBody (st : state, depth : int, dimHint : G.dim option) : G.geom * G.dim =
    case peekToken st of
      TokWord "EMPTY" =>
        (ignore (nextToken st);
         (G.MultiLineString (Vector.fromList []), Option.getOpt (dimHint, G.XY)))
    | TokLParen =>
        let
          val _ = GisLimits.checkDepth (#limits st, depth)
          val _ = expectLParen st
          fun parseElem curDim =
            case peekToken st of
              TokLParen => parseParenCoordSeq (st, depth + 1, curDim)
            | TokWord kw =>
                let
                  val _ = ignore (nextToken st)
                  val (base, subDimPre) = splitTypeAndDim kw
                  val subDim = parseOptionalDim (st, subDimPre)
                  val hint = case subDim of SOME _ => subDim | NONE => curDim
                in
                  case base of
                    "LINESTRING" =>
                      (case parseLineBody (st, depth + 1, hint) of
                         (G.LineString cs, d) => (cs, d)
                       | _ => failWkt (st, "invalid LINESTRING in MULTICURVE"))
                  | "CIRCULARSTRING" => parseCircularBody (st, depth + 1, hint)
                  | "COMPOUNDCURVE" => parseCompoundCurveBody (st, depth + 1, hint)
                  | _ => failWkt (st, "unexpected element " ^ base ^ " in MULTICURVE")
                end
            | _ => failWkt (st, "expected curve in MULTICURVE")
          fun loop (acc, dAcc, lockedDim) =
            let
              val _ = bumpParts (st, 1)
              val (cs, d) = parseElem lockedDim
              val nd = joinDim (dAcc, d)
              val nextLocked =
                case lockedDim of
                  SOME _ => lockedDim
                | NONE => if Vector.length cs > 0 then SOME d else NONE
            in
              if expectCommaOrRParen st then loop (cs :: acc, nd, nextLocked)
              else (G.MultiLineString (Vector.fromList (List.rev (cs :: acc))), nd)
            end
        in
          loop ([], Option.getOpt (dimHint, G.XY), dimHint)
        end
    | _ => failWkt (st, "expected '(' or EMPTY after MULTICURVE")

  fun parseMultiSurfaceBody (st : state, depth : int, dimHint : G.dim option) : G.geom * G.dim =
    case peekToken st of
      TokWord "EMPTY" =>
        (ignore (nextToken st);
         (G.MultiPolygon (Vector.fromList []), Option.getOpt (dimHint, G.XY)))
    | TokLParen =>
        let
          val _ = GisLimits.checkDepth (#limits st, depth)
          val _ = expectLParen st
          fun parseElem curDim =
            case peekToken st of
              TokLParen => parsePolygonRings (st, depth + 1, curDim)
            | TokWord kw =>
                let
                  val _ = ignore (nextToken st)
                  val (base, subDimPre) = splitTypeAndDim kw
                  val subDim = parseOptionalDim (st, subDimPre)
                  val hint = case subDim of SOME _ => subDim | NONE => curDim
                in
                  case base of
                    "POLYGON" => parsePolygonRings (st, depth + 1, hint)
                  | "CURVEPOLYGON" => parseCurvePolygonBody (st, depth + 1, hint)
                  | _ => failWkt (st, "unexpected element " ^ base ^ " in MULTISURFACE")
                end
            | _ => failWkt (st, "expected surface in MULTISURFACE")
          fun loop (acc, dAcc, lockedDim) =
            let
              val _ = bumpParts (st, 1)
              val (pOpt, d) = parseElem lockedDim
              val nd = joinDim (dAcc, d)
              val (acc1, nextLocked) =
                case pOpt of
                  NONE => (acc, lockedDim)
                | SOME p =>
                    (p :: acc, case lockedDim of SOME _ => lockedDim | NONE => SOME d)
            in
              if expectCommaOrRParen st then loop (acc1, nd, nextLocked)
              else (G.MultiPolygon (Vector.fromList (List.rev acc1)), nd)
            end
        in
          loop ([], Option.getOpt (dimHint, G.XY), dimHint)
        end
    | _ => failWkt (st, "expected '(' or EMPTY after MULTISURFACE")

  fun parseGeom (st : state, depth : int) : G.geom * G.dim =
    let
      val _ = GisLimits.checkDepth (#limits st, depth)
      val kw =
        case nextToken st of
          TokWord w => w
        | _ => failWkt (st, "expected WKT geometry type keyword")
      val (base, preDim) = splitTypeAndDim kw
      val dimHint = parseOptionalDim (st, preDim)
    in
      case base of
        "POINT" => parsePointBody (st, depth + 1, dimHint)
      | "LINESTRING" => parseLineBody (st, depth + 1, dimHint)
      | "POLYGON" =>
          let val (pOpt, d) = parsePolygonRings (st, depth + 1, dimHint)
          in (G.Polygon pOpt, d) end
      | "MULTIPOINT" => parseMultiPointBody (st, depth + 1, dimHint)
      | "MULTILINESTRING" => parseMultiLineBody (st, depth + 1, dimHint)
      | "MULTIPOLYGON" => parseMultiPolygonBody (st, depth + 1, dimHint)
      | "CIRCULARSTRING" =>
          let val (cs, d) = parseCircularBody (st, depth + 1, dimHint)
          in (G.LineString cs, d) end
      | "COMPOUNDCURVE" =>
          let val (cs, d) = parseCompoundCurveBody (st, depth + 1, dimHint)
          in (G.LineString cs, d) end
      | "CURVEPOLYGON" =>
          let val (pOpt, d) = parseCurvePolygonBody (st, depth + 1, dimHint)
          in (G.Polygon pOpt, d) end
      | "MULTICURVE" => parseMultiCurveBody (st, depth + 1, dimHint)
      | "MULTISURFACE" => parseMultiSurfaceBody (st, depth + 1, dimHint)
      | "GEOMETRYCOLLECTION" =>
          (case peekToken st of
             TokWord "EMPTY" =>
               (ignore (nextToken st);
                (G.GeometryCollection (Vector.fromList []), Option.getOpt (dimHint, G.XY)))
           | TokLParen =>
               let
                 val _ = GisLimits.checkDepth (#limits st, depth + 1)
                 val _ = expectLParen st
                 fun loop (acc, dAcc) =
                   let
                     val _ = bumpParts (st, 1)
                     val (g, d) = parseGeom (st, depth + 1)
                     val nd = joinDim (dAcc, d)
                   in
                     if expectCommaOrRParen st then loop (g :: acc, nd)
                     else (G.GeometryCollection (Vector.fromList (List.rev (g :: acc))), nd)
                   end
               in
                 loop ([], Option.getOpt (dimHint, G.XY))
               end
           | _ => failWkt (st, "expected '(' or EMPTY after GEOMETRYCOLLECTION"))
      | _ => failWkt (st, "unknown WKT geometry type: " ^ kw)
    end

  fun parseSridInt (st : state, s : string) : int =
    let
      val n = String.size s
      val start =
        if n > 0 andalso (String.sub (s, 0) = #"-" orelse String.sub (s, 0) = #"+") then 1 else 0
      fun allDigits i =
        if i >= n then i > start
        else Ascii.isDigit (String.sub (s, i)) andalso allDigits (i + 1)
      val _ =
        if allDigits start then ()
        else failWkt (st, "invalid SRID integer: " ^ s)
      val smlStr =
        if String.sub (s, 0) = #"-" then
          "~" ^ String.extract (s, 1, NONE)
        else if String.sub (s, 0) = #"+" then
          String.extract (s, 1, NONE)
        else s
    in
      (case Int.scan StringCvt.DEC Substring.getc (Substring.full smlStr) of
         SOME (v, rest) =>
           if Substring.isEmpty rest then v
           else failWkt (st, "invalid SRID integer: " ^ s)
       | NONE => failWkt (st, "invalid SRID integer: " ^ s))
      handle Overflow => failWkt (st, "SRID integer out of range: " ^ s)
    end

  fun fromStringWith (opts : parse_options) (s : string) : G.t =
    let
      val _ = GisLimits.validate (#limits opts)
      val len = String.size s
      val _ = GisLimits.checkInputBytes (#limits opts, IntInf.fromInt len)
      val st : state = {
        src = s,
        len = len,
        pos = ref 0,
        limits = #limits opts,
        arcSegments = Int.max (1, #arcSegments opts),
        arcTolerance = #arcTolerance opts,
        coords = ref 0,
        rings = ref 0,
        parts = ref 0
      }
      val srid =
        case peekToken st of
          TokWord "SRID" =>
            (ignore (nextToken st);
             (case nextToken st of
                TokEq => ()
              | _ => failWkt (st, "expected '=' after SRID"));
             let
               val n =
                 case nextToken st of
                   TokNum ns => parseSridInt (st, ns)
                 | _ => failWkt (st, "expected integer after SRID=")
               val _ =
                 case nextToken st of
                   TokSemi => ()
                 | _ => failWkt (st, "expected ';' after SRID value")
             in
               SOME n
             end)
        | _ => NONE
      val (geom, dim) = parseGeom (st, 1)
    in
      case nextToken st of
        TokEof => {srid = srid, dim = dim, geom = geom}
      | _ => failWkt (st, "unexpected trailing token after WKT geometry")
    end

  fun fromString s = fromStringWith defaultParseOptions s

  fun sanitizeSmlReal (s : string) : string =
    let
      val chars = String.explode s
      val conv =
        List.map (fn #"~" => #"-" | #"E" => #"e" | c => c) chars
      val out = String.implode conv
    in
      if out = "-0" orelse out = "-0.0" then "0"
      else if String.isSuffix ".0" out then String.substring (out, 0, String.size out - 2)
      else out
    end

  fun fmtReal (prec : int) (x : real) : string =
    if not (Real.isFinite x) then
      GisError.fail (GisError.InvalidGeometry, "cannot format non-finite coordinate in WKT")
    else if Real.== (x, 0.0) then "0"
    else
      let
        val p = Int.max (1, Int.min (17, prec))
      in
        sanitizeSmlReal (Real.fmt (StringCvt.GEN (SOME p)) x)
      end

  fun fmtCoord (prec : int) (d : G.dim) (c : G.coord) : string =
    let
      val xs = fmtReal prec (#x c)
      val ys = fmtReal prec (#y c)
      val zPart =
        if G.hasZ d then
          [" " ^ fmtReal prec (Option.getOpt (#z c, 0.0))]
        else []
      val mPart =
        if G.hasM d then
          [" " ^ fmtReal prec (Option.getOpt (#m c, 0.0))]
        else []
    in
      String.concat ([xs, " ", ys] @ zPart @ mPart)
    end

  fun dimSuffix G.XY = ""
    | dimSuffix G.XYZ = " Z"
    | dimSuffix G.XYM = " M"
    | dimSuffix G.XYZM = " ZM"

  fun docCoordList (prec : int) (d : G.dim) (cs : G.coord vector) : unit Pretty.doc =
    Pretty.sequence {opening = "(", closing = ")", separator = ","}
      (Vector.foldr (fn (c, acc) => Pretty.text (fmtCoord prec d c) :: acc) [] cs)

  fun docRings (prec : int) (d : G.dim) ({exterior, holes} : {exterior : G.coord vector, holes : G.coord vector vector})
      : unit Pretty.doc =
    let
      val allRings = exterior :: Vector.foldr (op ::) [] holes
    in
      Pretty.sequence {opening = "(", closing = ")", separator = ","}
        (List.map (docCoordList prec d) allRings)
    end

  fun docGeom (prec : int) (d : G.dim) (g : G.geom) : unit Pretty.doc =
    let
      val ds = dimSuffix d
      fun head kw = Pretty.text (kw ^ ds ^ " ")
    in
      case g of
        G.Point NONE => Pretty.concat [head "POINT", Pretty.text "EMPTY"]
      | G.Point (SOME c) =>
          Pretty.concat [head "POINT", Pretty.text ("(" ^ fmtCoord prec d c ^ ")")]
      | G.LineString cs =>
          if Vector.length cs = 0 then Pretty.concat [head "LINESTRING", Pretty.text "EMPTY"]
          else Pretty.concat [head "LINESTRING", docCoordList prec d cs]
      | G.Polygon NONE => Pretty.concat [head "POLYGON", Pretty.text "EMPTY"]
      | G.Polygon (SOME p) =>
          if Vector.length (#exterior p) = 0 then Pretty.concat [head "POLYGON", Pretty.text "EMPTY"]
          else Pretty.concat [head "POLYGON", docRings prec d p]
      | G.MultiPoint cs =>
          if Vector.length cs = 0 then Pretty.concat [head "MULTIPOINT", Pretty.text "EMPTY"]
          else
            Pretty.concat [
              head "MULTIPOINT",
              Pretty.sequence {opening = "(", closing = ")", separator = ","}
                (Vector.foldr (fn (c, acc) =>
                  Pretty.text ("(" ^ fmtCoord prec d c ^ ")") :: acc) [] cs)
            ]
      | G.MultiLineString ls =>
          if Vector.length ls = 0 then Pretty.concat [head "MULTILINESTRING", Pretty.text "EMPTY"]
          else
            Pretty.concat [
              head "MULTILINESTRING",
              Pretty.sequence {opening = "(", closing = ")", separator = ","}
                (Vector.foldr (fn (cs, acc) =>
                  (if Vector.length cs = 0 then Pretty.text "EMPTY" else docCoordList prec d cs) :: acc) [] ls)
            ]
      | G.MultiPolygon ps =>
          if Vector.length ps = 0 then Pretty.concat [head "MULTIPOLYGON", Pretty.text "EMPTY"]
          else
            Pretty.concat [
              head "MULTIPOLYGON",
              Pretty.sequence {opening = "(", closing = ")", separator = ","}
                (Vector.foldr (fn (p, acc) =>
                  (if Vector.length (#exterior p) = 0 then Pretty.text "EMPTY" else docRings prec d p) :: acc) [] ps)
            ]
      | G.GeometryCollection gs =>
          if Vector.length gs = 0 then Pretty.concat [head "GEOMETRYCOLLECTION", Pretty.text "EMPTY"]
          else
            Pretty.concat [
              head "GEOMETRYCOLLECTION",
              Pretty.sequence {opening = "(", closing = ")", separator = ","}
                (Vector.foldr (fn (sub, acc) => docGeom prec d sub :: acc) [] gs)
            ]
    end

  fun toDoc (opts : write_options) (g : G.t) : unit Pretty.doc =
    let
      val prec = #precision opts
      val _ =
        if prec < 1 orelse prec > 17 then
          GisError.failDetail (GisError.InvalidConfig,
            "WKT precision must be in 1..17", Int.toString prec)
        else ()
      val body = docGeom prec (#dim g) (#geom g)
    in
      case (#ewkt opts, #srid g) of
        (true, SOME s) =>
          let
            val sStr = String.map (fn #"~" => #"-" | c => c) (Int.toString s)
          in
            Pretty.concat [Pretty.text ("SRID=" ^ sStr ^ ";"), body]
          end
      | _ => body
    end

  fun toStringWith (opts : write_options) (g : G.t) : string =
    let
      val doc = toDoc opts g
    in
      case #prettyWidth opts of
        NONE => Pretty.flat doc
      | SOME w => Pretty.render w doc
    end

  fun toString g = toStringWith defaultWriteOptions g

  fun toPretty width g = Pretty.render width (toDoc defaultWriteOptions g)
end
