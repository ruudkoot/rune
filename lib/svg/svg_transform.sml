(* W3C SVG 1.1 and CSS Transforms 1 transform list parsing, serialization, and
   2D affine matrix composition (docs/plans/lib/svg.md, M6). *)

(* Implements: SVG_TRANSFORM *)
structure SvgTransform : SVG_TRANSFORM =
struct
  datatype transform =
      Matrix of Geom2d.matrix
    | Translate of real * real option
    | Scale of real * real option
    | Rotate of {angleDeg : real, center : (real * real) option}
    | SkewX of real
    | SkewY of real

  type t = transform list

  exception TransformError of {offset : int, message : string}

  (* ---- Internal ASCII scanners ---- *)

  val degPerRad = 180.0 / Math.pi

  fun isWsp (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\f"

  val isDigit = Ascii.isDigit
  val isAlpha = Ascii.isAlpha
  val toLowerAscii = Ascii.toLower

  fun skipWsp (s : string, i : int) : int =
    let
      val len = String.size s
      fun go k =
        if k < len andalso isWsp (String.sub (s, k)) then go (k + 1)
        else k
    in
      go i
    end

  fun skipDigits (s : string, i : int) : int =
    let
      val len = String.size s
      fun go k =
        if k < len andalso isDigit (String.sub (s, k)) then go (k + 1)
        else k
    in
      go i
    end

  fun skipIdent (s : string, i : int) : int =
    let
      val len = String.size s
      fun go k =
        if k < len andalso isAlpha (String.sub (s, k)) then go (k + 1)
        else k
    in
      go i
    end

  fun skipUnit (s : string, i : int) : int =
    let
      val len = String.size s
      fun go k =
        if k < len andalso (isAlpha (String.sub (s, k)) orelse isDigit (String.sub (s, k))) then
          go (k + 1)
        else k
    in
      if i < len andalso isAlpha (String.sub (s, i)) then go (i + 1)
      else i
    end

  (* Scans [+-]?([0-9]+(\.[0-9]+)?|[0-9]+\.|\.[0-9]+)([eE][+-]?[0-9]+)? followed by an
     optional immediately adjacent unit suffix (ASCII letters or '%'). *)
  fun scanNumWithUnit (s : string, i : int) : real * string * int * int =
    let
      val len = String.size s
    in
      if i >= len then
        raise TransformError {offset = i, message = "unexpected end of input while reading number"}
      else
        let
          val c0 = String.sub (s, i)
          val (neg, i1) =
            if c0 = #"-" then (true, i + 1)
            else if c0 = #"+" then (false, i + 1)
            else (false, i)
          val intStart = i1
          val intEnd = skipDigits (s, intStart)
          val intLen = intEnd - intStart
          val (fracStart, fracEnd) =
            if intEnd < len andalso String.sub (s, intEnd) = #"." then
              let val fs = intEnd + 1
              in (fs, skipDigits (s, fs)) end
            else
              (intEnd, intEnd)
          val fracLen = fracEnd - fracStart
        in
          if intLen = 0 andalso fracLen = 0 then
            raise TransformError {offset = i, message = "expected numeric argument in transform"}
          else
            let
              val (hasExp, expNeg, expStart, expEnd, numEnd) =
                if fracEnd < len
                   andalso (String.sub (s, fracEnd) = #"e"
                            orelse String.sub (s, fracEnd) = #"E") then
                  let
                    val e1 = fracEnd + 1
                    val (eNeg, e2) =
                      if e1 < len andalso String.sub (s, e1) = #"-" then (true, e1 + 1)
                      else if e1 < len andalso String.sub (s, e1) = #"+" then (false, e1 + 1)
                      else (false, e1)
                    val e3 = skipDigits (s, e2)
                  in
                    if e3 > e2 then (true, eNeg, e2, e3, e3)
                    else (false, false, fracEnd, fracEnd, fracEnd)
                  end
                else
                  (false, false, fracEnd, fracEnd, fracEnd)
              val intPart =
                if intLen > 0 then String.substring (s, intStart, intLen)
                else "0"
              val fracPart =
                if fracLen > 0 then "." ^ String.substring (s, fracStart, fracLen)
                else ""
              val expPart =
                if hasExp then
                  "e" ^ (if expNeg then "~" else "")
                  ^ String.substring (s, expStart, expEnd - expStart)
                else ""
              val smlStr = (if neg then "~" else "") ^ intPart ^ fracPart ^ expPart
              val v =
                case Real.fromString smlStr of
                  SOME r =>
                    if Real.isFinite r then r
                    else raise TransformError {offset = i, message = "non-finite number in transform"}
                | NONE =>
                    raise TransformError {offset = i, message = "invalid number in transform"}
              val (unitStr, endPos) =
                if numEnd < len andalso String.sub (s, numEnd) = #"%" then
                  ("%", numEnd + 1)
                else
                  let val uEnd = skipUnit (s, numEnd)
                  in (toLowerAscii (String.substring (s, numEnd, uEnd - numEnd)), uEnd) end
            in
              (v, unitStr, numEnd, endPos)
            end
        end
    end

  fun parseArgList (s : string, openParenIdx : int) : (real * string * int) list * int =
    let
      val len = String.size s
      val start = skipWsp (s, openParenIdx + 1)

      fun loop (i : int, first : bool, acc : (real * string * int) list) =
        let val i1 = skipWsp (s, i)
        in
          if i1 >= len then
            raise TransformError {offset = i1, message = "unterminated transform argument list: expected ')'"}
          else if String.sub (s, i1) = #")" then
            (List.rev acc, i1 + 1)
          else
            let
              val (i2, sawComma) =
                if not first andalso String.sub (s, i1) = #"," then
                  (skipWsp (s, i1 + 1), true)
                else
                  (i1, false)
            in
              if i2 >= len then
                raise TransformError {offset = i2, message = "unexpected end of transform argument list"}
              else if String.sub (s, i2) = #")" then
                if sawComma then
                  raise TransformError {offset = i1, message = "trailing comma in transform argument list"}
                else
                  (List.rev acc, i2 + 1)
              else
                let val (v, unitStr, uOff, nextPos) = scanNumWithUnit (s, i2)
                in loop (nextPos, false, (v, unitStr, uOff) :: acc) end
            end
        end
    in
      loop (start, true, [])
    end

  fun requireUnitless (fnName : string) ((v, u, off) : real * string * int) : real =
    if u = "" then v
    else
      raise TransformError {
        offset = off,
        message = "unexpected unit '" ^ u ^ "' in " ^ fnName ^ "()"
      }

  fun requireLengthPx (fnName : string) ((v, u, off) : real * string * int) : real =
    if u = "" orelse u = "px" then v
    else
      raise TransformError {
        offset = off,
        message = "unsupported length unit '" ^ u ^ "' in " ^ fnName ^ "()"
      }

  fun requireAngleDeg (fnName : string) ((v, u, off) : real * string * int) : real =
    let
      val deg =
        case u of
          "" => v
        | "deg" => v
        | "grad" => v * 0.9
        | "rad" => v * degPerRad
        | "turn" => v * 360.0
        | _ =>
            raise TransformError {
              offset = off,
              message = "unsupported angle unit '" ^ u ^ "' in " ^ fnName ^ "()"
            }
    in
      if Real.isFinite deg then deg
      else
        raise TransformError {
          offset = off,
          message = "non-finite angle in " ^ fnName ^ "()"
        }
    end

  fun buildTransform (fnName : string, fnOff : int, args : (real * string * int) list) : transform =
    case toLowerAscii fnName of
      "matrix" =>
        (case args of
           [a, b, c, d, e, f] =>
             Matrix {
               a = requireUnitless "matrix" a,
               b = requireUnitless "matrix" b,
               c = requireUnitless "matrix" c,
               d = requireUnitless "matrix" d,
               e = requireUnitless "matrix" e,
               f = requireUnitless "matrix" f
             }
         | _ =>
             raise TransformError {
               offset = fnOff,
               message = "matrix() expects 6 arguments, got " ^ Int.toString (List.length args)
             })
    | "translate" =>
        (case args of
           [tx] => Translate (requireLengthPx "translate" tx, NONE)
         | [tx, ty] =>
             Translate (requireLengthPx "translate" tx, SOME (requireLengthPx "translate" ty))
         | _ =>
             raise TransformError {
               offset = fnOff,
               message = "translate() expects 1 or 2 arguments, got " ^ Int.toString (List.length args)
             })
    | "scale" =>
        (case args of
           [sx] => Scale (requireUnitless "scale" sx, NONE)
         | [sx, sy] =>
             Scale (requireUnitless "scale" sx, SOME (requireUnitless "scale" sy))
         | _ =>
             raise TransformError {
               offset = fnOff,
               message = "scale() expects 1 or 2 arguments, got " ^ Int.toString (List.length args)
             })
    | "rotate" =>
        (case args of
           [a] => Rotate {angleDeg = requireAngleDeg "rotate" a, center = NONE}
         | [a, cx, cy] =>
             Rotate {
               angleDeg = requireAngleDeg "rotate" a,
               center = SOME (requireLengthPx "rotate" cx, requireLengthPx "rotate" cy)
             }
         | _ =>
             raise TransformError {
               offset = fnOff,
               message = "rotate() expects 1 or 3 arguments, got " ^ Int.toString (List.length args)
             })
    | "skewx" =>
        (case args of
           [a] => SkewX (requireAngleDeg "skewX" a)
         | _ =>
             raise TransformError {
               offset = fnOff,
               message = "skewX() expects 1 argument, got " ^ Int.toString (List.length args)
             })
    | "skewy" =>
        (case args of
           [a] => SkewY (requireAngleDeg "skewY" a)
         | _ =>
             raise TransformError {
               offset = fnOff,
               message = "skewY() expects 1 argument, got " ^ Int.toString (List.length args)
             })
    | _ =>
        raise TransformError {
          offset = fnOff,
          message = "unknown transform function '" ^ fnName ^ "'"
        }

  fun parse (s : string) : t =
    let
      val len = String.size s
      fun loop (i : int, first : bool, acc : t) : t =
        let val i1 = skipWsp (s, i)
        in
          if i1 >= len then List.rev acc
          else
            let
              val (i2, sawComma) =
                if not first andalso String.sub (s, i1) = #"," then
                  (skipWsp (s, i1 + 1), true)
                else
                  (i1, false)
            in
              if i2 >= len then
                if sawComma then
                  raise TransformError {offset = i1, message = "trailing comma in transform list"}
                else
                  List.rev acc
              else
                let val nameEnd = skipIdent (s, i2)
                in
                  if nameEnd = i2 then
                    raise TransformError {
                      offset = i2,
                      message = "expected transform function name, found '"
                                ^ String.str (String.sub (s, i2)) ^ "'"
                    }
                  else
                    let
                      val fnName = String.substring (s, i2, nameEnd - i2)
                      val parenPos = skipWsp (s, nameEnd)
                    in
                      if parenPos >= len orelse String.sub (s, parenPos) <> #"(" then
                        raise TransformError {
                          offset = parenPos,
                          message = "expected '(' after transform function '" ^ fnName ^ "'"
                        }
                      else
                        let
                          val (args, afterParen) = parseArgList (s, parenPos)
                          val tr = buildTransform (fnName, i2, args)
                        in
                          loop (afterParen, false, tr :: acc)
                        end
                    end
                end
            end
        end
    in
      loop (0, true, [])
    end

  (* ---- Serialization ---- *)

  fun fmtOne (f : real -> string) (tr : transform) : string =
    case tr of
      Matrix {a, b, c, d, e, f = fv} =>
        "matrix(" ^ f a ^ " " ^ f b ^ " " ^ f c ^ " " ^ f d ^ " " ^ f e ^ " " ^ f fv ^ ")"
    | Translate (tx, NONE) => "translate(" ^ f tx ^ ")"
    | Translate (tx, SOME ty) => "translate(" ^ f tx ^ " " ^ f ty ^ ")"
    | Scale (sx, NONE) => "scale(" ^ f sx ^ ")"
    | Scale (sx, SOME sy) => "scale(" ^ f sx ^ " " ^ f sy ^ ")"
    | Rotate {angleDeg, center = NONE} => "rotate(" ^ f angleDeg ^ ")"
    | Rotate {angleDeg, center = SOME (cx, cy)} =>
        "rotate(" ^ f angleDeg ^ " " ^ f cx ^ " " ^ f cy ^ ")"
    | SkewX deg => "skewX(" ^ f deg ^ ")"
    | SkewY deg => "skewY(" ^ f deg ^ ")"

  fun toStringWith (prec : int) (ts : t) : string =
    String.concatWith " " (List.map (fmtOne (SvgNum.formatWith prec)) ts)

  fun toString (ts : t) : string =
    toStringWith SvgNum.defaultPrecision ts

  (* ---- Left-to-right matrix composition (W3C SVG 1.1 section 7.6) ---- *)

  fun oneToMatrix (tr : transform) : Geom2d.matrix =
    case tr of
      Matrix m => m
    | Translate (tx, NONE) => Geom2d.translate (tx, 0.0)
    | Translate (tx, SOME ty) => Geom2d.translate (tx, ty)
    | Scale (sx, NONE) => Geom2d.scale (sx, sx)
    | Scale (sx, SOME sy) => Geom2d.scale (sx, sy)
    | Rotate {angleDeg, center = NONE} => Geom2d.rotateDeg angleDeg
    | Rotate {angleDeg, center = SOME (cx, cy)} => Geom2d.rotateAroundDeg (angleDeg, cx, cy)
    | SkewX deg => Geom2d.skewXDeg deg
    | SkewY deg => Geom2d.skewYDeg deg

  fun toMatrix (ts : t) : Geom2d.matrix =
    List.foldl (fn (tr, acc) => Geom2d.mul (acc, oneToMatrix tr)) Geom2d.identity ts
end
