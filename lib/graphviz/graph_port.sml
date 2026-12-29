(* First-class port model supporting ELK/yFiles port sides, ordering and
   ratio constraints, border offsets, and Graphviz compass point resolution.

   Implements: GRAPH_PORT *)
structure GraphPort :> GRAPH_PORT =
struct
  structure G = Geom2d

  type port_id = string

  datatype port_side =
      PortNorth
    | PortSouth
    | PortEast
    | PortWest
    | PortFree

  datatype port_constraint =
      PortsFree
    | PortsFixedSide
    | PortsFixedOrder
    | PortsFixedRatio
    | PortsFixedPos

  datatype compass =
      CompassN
    | CompassNE
    | CompassE
    | CompassSE
    | CompassS
    | CompassSW
    | CompassW
    | CompassNW
    | CompassC

  type port_spec = {
    id : port_id,
    side : port_side,
    order : int,
    ratio : real option,
    borderOffsetPt : real,
    localOffset : G.vec option,
    size : G.size
  }

  fun defaultSpec (id : port_id) : port_spec = {
    id = id,
    side = PortFree,
    order = 0,
    ratio = NONE,
    borderOffsetPt = 0.0,
    localOffset = NONE,
    size = {width = 0.0, height = 0.0}
  }

  fun asciiLower (s : string) : string =
    String.map Char.toLower s

  fun parseCompass (s : string) : compass option =
    case asciiLower s of
      "n" => SOME CompassN
    | "ne" => SOME CompassNE
    | "e" => SOME CompassE
    | "se" => SOME CompassSE
    | "s" => SOME CompassS
    | "sw" => SOME CompassSW
    | "w" => SOME CompassW
    | "nw" => SOME CompassNW
    | "c" => SOME CompassC
    | "_" => SOME CompassC
    | _ => NONE

  fun compassToString (c : compass) : string =
    case c of
      CompassN => "n"
    | CompassNE => "ne"
    | CompassE => "e"
    | CompassSE => "se"
    | CompassS => "s"
    | CompassSW => "sw"
    | CompassW => "w"
    | CompassNW => "nw"
    | CompassC => "c"

  fun compassSide (c : compass) : port_side =
    case c of
      CompassN => PortNorth
    | CompassNE => PortNorth
    | CompassE => PortEast
    | CompassSE => PortSouth
    | CompassS => PortSouth
    | CompassSW => PortSouth
    | CompassW => PortWest
    | CompassNW => PortNorth
    | CompassC => PortFree

  fun compassDir (c : compass) : G.vec =
    case c of
      CompassN => G.vec (0.0, ~1.0)
    | CompassNE => G.vec (1.0, ~1.0)
    | CompassE => G.vec (1.0, 0.0)
    | CompassSE => G.vec (1.0, 1.0)
    | CompassS => G.vec (0.0, 1.0)
    | CompassSW => G.vec (~1.0, 1.0)
    | CompassW => G.vec (~1.0, 0.0)
    | CompassNW => G.vec (~1.0, ~1.0)
    | CompassC => G.zeroVec

  fun sideNormal (side : port_side) : G.vec =
    case side of
      PortNorth => G.vec (0.0, ~1.0)
    | PortSouth => G.vec (0.0, 1.0)
    | PortEast => G.vec (1.0, 0.0)
    | PortWest => G.vec (~1.0, 0.0)
    | PortFree => G.zeroVec

  fun finiteOr (def : real, x : real) : real =
    if Real.isFinite x then x else def

  fun normBox (b : G.box) : G.box =
    let
      val ax = finiteOr (0.0, #minX b)
      val bx = finiteOr (0.0, #maxX b)
      val ay = finiteOr (0.0, #minY b)
      val by = finiteOr (0.0, #maxY b)
    in
      {
        minX = Real.min (ax, bx),
        minY = Real.min (ay, by),
        maxX = Real.max (ax, bx),
        maxY = Real.max (ay, by)
      }
    end

  fun resolveCompassBox (rawBox : G.box, c : compass) : G.point =
    let
      val b = normBox rawBox
      val cx = 0.5 * #minX b + 0.5 * #maxX b
      val cy = 0.5 * #minY b + 0.5 * #maxY b
    in
      case c of
        CompassN => G.pt (cx, #minY b)
      | CompassNE => G.pt (#maxX b, #minY b)
      | CompassE => G.pt (#maxX b, cy)
      | CompassSE => G.pt (#maxX b, #maxY b)
      | CompassS => G.pt (cx, #maxY b)
      | CompassSW => G.pt (#minX b, #maxY b)
      | CompassW => G.pt (#minX b, cy)
      | CompassNW => G.pt (#minX b, #minY b)
      | CompassC => G.pt (cx, cy)
    end

  fun resolveCompassShape (shape : GraphShape.t, rawBox : G.box, c : compass) : G.point =
    let
      val b = normBox rawBox
      val center = G.boxCenter b
    in
      case c of
        CompassC => center
      | _ =>
          let
            val dir = compassDir c
          in
            case GraphShape.clipRay {shape = shape, box = b, origin = center, dir = dir} of
              SOME p => p
            | NONE => resolveCompassBox (b, c)
          end
    end

  fun clamp01 (r : real) : real =
    if not (Real.isFinite r) then 0.5
    else if r < 0.0 then 0.0
    else if r > 1.0 then 1.0
    else r

  fun borderPointForSide (b : G.box, side : port_side, ratio : real) : G.point =
    let
      val r = clamp01 ratio
      val w = #maxX b - #minX b
      val h = #maxY b - #minY b
    in
      case side of
        PortNorth => G.pt (#minX b + r * w, #minY b)
      | PortSouth => G.pt (#minX b + r * w, #maxY b)
      | PortWest => G.pt (#minX b, #minY b + r * h)
      | PortEast => G.pt (#maxX b, #minY b + r * h)
      | PortFree => G.boxCenter b
    end

  fun resolvePortBox (rawBox : G.box, spec : port_spec) : G.point =
    let
      val b = normBox rawBox
    in
      case #localOffset spec of
        SOME v =>
          let
            val dx = finiteOr (0.0, #dx v)
            val dy = finiteOr (0.0, #dy v)
          in
            G.addVec (G.boxCenter b, G.vec (dx, dy))
          end
      | NONE =>
          let
            val r = getOpt (#ratio spec, 0.5)
            val basePt = borderPointForSide (b, #side spec, r)
            val off = finiteOr (0.0, #borderOffsetPt spec)
            val nrm = sideNormal (#side spec)
          in
            G.addVec (basePt, G.scaleVec (off, nrm))
          end
    end

  fun resolvePortShape (shape : GraphShape.t, rawBox : G.box, spec : port_spec) : G.point =
    let
      val b = normBox rawBox
    in
      case #localOffset spec of
        SOME _ => resolvePortBox (b, spec)
      | NONE =>
          if #side spec = PortFree then G.boxCenter b
          else
            let
              val r = getOpt (#ratio spec, 0.5)
              val pBox = borderPointForSide (b, #side spec, r)
              val nrm = sideNormal (#side spec)
              val off = finiteOr (0.0, #borderOffsetPt spec)
              val w = #maxX b - #minX b
              val h = #maxY b - #minY b
              val margin = 10.0 + Real.max (w, h)
              val probeOrigin = G.addVec (pBox, G.scaleVec (margin, nrm))
              val inwardDir = G.negVec nrm
              fun centerFallback () =
                let
                  val ctr = G.boxCenter b
                  val d = G.subPt (pBox, ctr)
                  val m = Real.max (Real.abs (#dx d), Real.abs (#dy d))
                in
                  if Real.isFinite m andalso m > 1.0e~9 then
                    getOpt (GraphShape.clipRay {shape = shape, box = b, origin = ctr, dir = d}, pBox)
                  else pBox
                end
              val shapePt =
                if G.isFinitePoint probeOrigin then
                  (case GraphShape.clipRay {shape = shape, box = b, origin = probeOrigin, dir = inwardDir} of
                     SOME p =>
                       (* Only accept inward hit if it falls within box span; fallback to center ray otherwise. *)
                       if G.containsPoint (G.padBox 1.0 b, p) then p
                       else centerFallback ()
                   | NONE => centerFallback ())
                else centerFallback ()
            in
              G.addVec (shapePt, G.scaleVec (off, nrm))
            end
    end

  fun assignSideSpecs (side : port_side, specs : port_spec list) : port_spec list =
    let
      fun indexList (_, [], acc) = List.rev acc
        | indexList (i, sp :: rest, acc) = indexList (i + 1, rest, (i, sp) :: acc)
      val indexed = indexList (0, specs, [])
      val sorted = ListSort.sort (fn ((i1, s1 : port_spec), (i2, s2 : port_spec)) =>
        case Int.compare (#order s1, #order s2) of
          EQUAL =>
            (case String.compare (#id s1, #id s2) of
               EQUAL => Int.compare (i1, i2)
             | ord => ord)
        | ord => ord) indexed
      val n = List.length sorted
      fun build (_, [], acc) = List.rev acc
        | build (i, (_, sp : port_spec) :: rest, acc) =
            let
              val ratioVal =
                case #ratio sp of
                  SOME r => r
                | NONE => Real.fromInt (i + 1) / Real.fromInt (n + 1)
              val sp' : port_spec = {
                id = #id sp,
                side = if #side sp = PortFree then side else #side sp,
                order = #order sp,
                ratio = SOME ratioVal,
                borderOffsetPt = #borderOffsetPt sp,
                localOffset = #localOffset sp,
                size = #size sp
              }
            in
              build (i + 1, rest, sp' :: acc)
            end
    in
      build (0, sorted, [])
    end

  fun distributeSidePorts (box : G.box, side : port_side, specs : port_spec list)
      : (port_id * G.point) list =
    List.map (fn sp => (#id sp, resolvePortBox (box, sp))) (assignSideSpecs (side, specs))

  fun distributeSidePortsShape (shape : GraphShape.t, box : G.box, side : port_side, specs : port_spec list)
      : (port_id * G.point) list =
    List.map (fn sp => (#id sp, resolvePortShape (shape, box, sp))) (assignSideSpecs (side, specs))
end
