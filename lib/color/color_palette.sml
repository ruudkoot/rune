(* Perceptual color interpolation, piecewise multi-stop ramps, and scientific
   palettes (docs/plans/lib/svg.md, M2). *)

(* Implements: COLOR_PALETTE *)
structure ColorPalette : COLOR_PALETTE =
struct
  datatype interp_space =
      InterpOklab
    | InterpOklch
    | InterpLinearRgb
    | InterpSrgb

  fun clamp01 x =
    if Real.isNan x orelse x <= 0.0 then 0.0
    else if x >= 1.0 then 1.0
    else x

  fun lerp (a : real, b : real, u : real) : real = a + (b - a) * u

  fun normHue h =
    if not (Real.isFinite h) then 0.0
    else
      let
        val r = Real.rem (h, 360.0)
        val r1 = if r < 0.0 then r + 360.0 else r
      in
        if r1 >= 360.0 orelse r1 <= 0.0 then 0.0 else r1
      end

  fun mix space t (c1, c2) =
    let
      val u = clamp01 t
    in
      if u <= 0.0 then c1
      else if u >= 1.0 then c2
      else
        case space of
          InterpSrgb =>
            let
              val s1 = Color.toSrgb c1
              val s2 = Color.toSrgb c2
            in
              Color.fromSrgb {
                r = lerp (#r s1, #r s2, u),
                g = lerp (#g s1, #g s2, u),
                b = lerp (#b s1, #b s2, u),
                a = lerp (#a s1, #a s2, u)
              }
            end
        | InterpLinearRgb =>
            let
              val l1 = Color.toLinearRgb c1
              val l2 = Color.toLinearRgb c2
            in
              Color.fromLinearRgb {
                r = lerp (#r l1, #r l2, u),
                g = lerp (#g l1, #g l2, u),
                b = lerp (#b l1, #b l2, u),
                a = lerp (#a l1, #a l2, u)
              }
            end
        | InterpOklab =>
            let
              val o1 = Color.toOklab c1
              val o2 = Color.toOklab c2
            in
              Color.fromOklab {
                l = lerp (#l o1, #l o2, u),
                a = lerp (#a o1, #a o2, u),
                b = lerp (#b o1, #b o2, u),
                alpha = lerp (#alpha o1, #alpha o2, u)
              }
            end
        | InterpOklch =>
            let
              val o1 = Color.toOklch c1
              val o2 = Color.toOklch c2
              val ach1 = #c o1 < 1e~6
              val ach2 = #c o2 < 1e~6
              val h =
                if ach1 andalso ach2 then 0.0
                else if ach1 then #h o2
                else if ach2 then #h o1
                else
                  let
                    val d0 = #h o2 - #h o1
                    val d =
                      if d0 > 180.0 then d0 - 360.0
                      else if d0 < ~180.0 then d0 + 360.0
                      else d0
                  in
                    normHue (#h o1 + d * u)
                  end
            in
              Color.fromOklch {
                l = lerp (#l o1, #l o2, u),
                c = lerp (#c o1, #c o2, u),
                h = h,
                a = lerp (#a o1, #a o2, u)
              }
            end
    end

  fun segmentFraction (ta : real, tb : real, t : real) : real =
    let val span = tb - ta
    in
      if Real.isFinite span then (t - ta) / span
      else (0.5 * t - 0.5 * ta) / (0.5 * tb - 0.5 * ta)
    end

  (* Stable sort by finite stop position ascending. Non-finite stops are dropped
     when at least one finite stop exists so comparator transitivity holds. *)
  fun sortStops (stops : (real * Color.t) list) : (real * Color.t) list =
    let
      val finite = List.filter (fn (pos, _) => Real.isFinite pos) stops
    in
      case finite of
        [] =>
          (case stops of
             [] => []
           | (_, c) :: _ => [(0.0, c)])
      | _ =>
          ListSort.sort
            (fn ((tx : real, _), (ty : real, _)) =>
               if tx < ty then LESS else if tx > ty then GREATER else EQUAL)
            finite
    end

  fun evalSorted (space : interp_space) (sorted : (real * Color.t) list) (t : real) : Color.t =
    case sorted of
      [] => Color.black
    | [(_, c)] => c
    | (t0, c0) :: _ =>
        if Real.isNan t orelse t <= t0 then c0
        else
          let
            fun walk [(_, cn)] = cn
              | walk ((ta, ca) :: (rest as ((tb, cb) :: _))) =
                  if t <= tb then
                    if tb <= ta then cb
                    else mix space (segmentFraction (ta, tb, t)) (ca, cb)
                  else walk rest
              | walk [] = c0
          in
            walk sorted
          end

  fun ramp space stops t = evalSorted space (sortStops stops) t

  fun sample space stops n =
    if n <= 0 then []
    else
      let val sorted = sortStops stops
      in
        if n = 1 then [evalSorted space sorted 0.5]
        else
          case sorted of
            [] => List.tabulate (n, fn _ => Color.black)
          | [(_, c)] => List.tabulate (n, fn _ => c)
          | (t0, c0) :: _ =>
              let
                val denom = Real.fromInt (n - 1)
                fun advance (_, []) = []
                  | advance (_, cur as [_]) = cur
                  | advance (t, cur as (_ :: (rest as ((tb, _) :: _)))) =
                      if t > tb then advance (t, rest) else cur
                fun evalAt (t, cur) =
                  if t <= t0 then c0
                  else
                    case cur of
                      [] => c0
                    | [(_, cn)] => cn
                    | (ta, ca) :: (tb, cb) :: _ =>
                        if tb <= ta then cb
                        else mix space (segmentFraction (ta, tb, t)) (ca, cb)
                fun go (i, cur, acc) =
                  if i >= n then List.rev acc
                  else
                    let
                      val t = Real.fromInt i / denom
                      val cur' = if t <= t0 then cur else advance (t, cur)
                      val col = evalAt (t, cur')
                    in
                      go (i + 1, cur', col :: acc)
                    end
              in
                go (0, sorted, [])
              end
      end

  fun rgb (r, g, b) = Color.fromSrgb {r = r, g = g, b = b, a = 1.0}

  (* Okabe & Ito (2002/2008) Color Universal Design 8-color palette. *)
  val okabeIto : Color.t vector = Vector.fromList [
    Color.fromRgb8 (230, 159,   0), (* #e69f00 orange *)
    Color.fromRgb8 ( 86, 180, 233), (* #56b4e9 sky blue *)
    Color.fromRgb8 (  0, 158, 115), (* #009e73 bluish green *)
    Color.fromRgb8 (240, 228,  66), (* #f0e442 yellow *)
    Color.fromRgb8 (  0, 114, 178), (* #0072b2 blue *)
    Color.fromRgb8 (213,  94,   0), (* #d55e00 vermilion *)
    Color.fromRgb8 (204, 121, 167), (* #cc79a7 reddish purple *)
    Color.fromRgb8 (  0,   0,   0)  (* #000000 black *)
  ]

  (* Tableau 10 categorical palette (Maureen Stone 2016). *)
  val tableau10 : Color.t vector = Vector.fromList [
    Color.fromRgb8 ( 78, 121, 167), (* #4e79a7 blue *)
    Color.fromRgb8 (242, 142,  43), (* #f28e2b orange *)
    Color.fromRgb8 (225,  87,  89), (* #e15759 red *)
    Color.fromRgb8 (118, 183, 178), (* #76b7b2 teal *)
    Color.fromRgb8 ( 89, 161,  79), (* #59a14f green *)
    Color.fromRgb8 (237, 201,  72), (* #edc948 yellow *)
    Color.fromRgb8 (176, 122, 161), (* #b07aa1 purple *)
    Color.fromRgb8 (255, 157, 167), (* #ff9da7 pink *)
    Color.fromRgb8 (156, 117,  95), (* #9c755f brown *)
    Color.fromRgb8 (186, 176, 172)  (* #bab0ac gray *)
  ]

  (* Viridis (van der Walt & Smith 2015), 11 normalized stops. *)
  val viridis : (real * Color.t) list = [
    (0.0, rgb (0.267004, 0.004874, 0.329415)),
    (0.1, rgb (0.282623, 0.140926, 0.457517)),
    (0.2, rgb (0.253935, 0.265254, 0.529983)),
    (0.3, rgb (0.206756, 0.371758, 0.553117)),
    (0.4, rgb (0.163625, 0.471133, 0.558148)),
    (0.5, rgb (0.127568, 0.566949, 0.550556)),
    (0.6, rgb (0.134692, 0.658636, 0.517649)),
    (0.7, rgb (0.266941, 0.748751, 0.440573)),
    (0.8, rgb (0.477504, 0.821444, 0.318195)),
    (0.9, rgb (0.741388, 0.873449, 0.149561)),
    (1.0, rgb (0.993248, 0.906157, 0.143936))
  ]

  (* Cividis (Nunez et al. 2018), 11 normalized stops. *)
  val cividis : (real * Color.t) list = [
    (0.0, rgb (0.000000, 0.135112, 0.304751)),
    (0.1, rgb (0.032110, 0.201199, 0.440785)),
    (0.2, rgb (0.208926, 0.272546, 0.424809)),
    (0.3, rgb (0.309601, 0.340399, 0.424790)),
    (0.4, rgb (0.401418, 0.411790, 0.440708)),
    (0.5, rgb (0.488697, 0.485318, 0.471008)),
    (0.6, rgb (0.582087, 0.558670, 0.468118)),
    (0.7, rgb (0.683950, 0.638793, 0.444251)),
    (0.8, rgb (0.785965, 0.720438, 0.399613)),
    (0.9, rgb (0.896818, 0.811030, 0.320982)),
    (1.0, rgb (0.995737, 0.909344, 0.217772))
  ]

  (* Magma (van der Walt & Smith 2015), 11 normalized stops. *)
  val magma : (real * Color.t) list = [
    (0.0, rgb (0.001462, 0.000466, 0.013866)),
    (0.1, rgb (0.078815, 0.054184, 0.211667)),
    (0.2, rgb (0.232077, 0.059889, 0.437695)),
    (0.3, rgb (0.390384, 0.100379, 0.501864)),
    (0.4, rgb (0.550287, 0.161158, 0.505719)),
    (0.5, rgb (0.716387, 0.214982, 0.475290)),
    (0.6, rgb (0.868793, 0.287728, 0.409303)),
    (0.7, rgb (0.967671, 0.439703, 0.359810)),
    (0.8, rgb (0.994738, 0.624350, 0.427397)),
    (0.9, rgb (0.995680, 0.812706, 0.572645)),
    (1.0, rgb (0.987053, 0.991438, 0.749504))
  ]

  (* Plasma (van der Walt & Smith 2015), 11 normalized stops. *)
  val plasma : (real * Color.t) list = [
    (0.0, rgb (0.050383, 0.029803, 0.527975)),
    (0.1, rgb (0.254627, 0.013882, 0.615419)),
    (0.2, rgb (0.417642, 0.000564, 0.658390)),
    (0.3, rgb (0.562738, 0.051545, 0.641509)),
    (0.4, rgb (0.692840, 0.165141, 0.564522)),
    (0.5, rgb (0.798216, 0.280197, 0.469538)),
    (0.6, rgb (0.881443, 0.392529, 0.383229)),
    (0.7, rgb (0.949217, 0.517763, 0.295662)),
    (0.8, rgb (0.988260, 0.652325, 0.211364)),
    (0.9, rgb (0.988648, 0.809579, 0.145357)),
    (1.0, rgb (0.940015, 0.975158, 0.131326))
  ]

  (* Cool-Warm diverging colormap (Moreland 2009), 11 normalized stops. *)
  val coolwarm : (real * Color.t) list = [
    (0.0, rgb (0.229806, 0.298718, 0.753683)),
    (0.1, rgb (0.348323, 0.465711, 0.888346)),
    (0.2, rgb (0.483854, 0.622050, 0.974808)),
    (0.3, rgb (0.619318, 0.744121, 0.998931)),
    (0.4, rgb (0.753611, 0.830233, 0.960871)),
    (0.5, rgb (0.867428, 0.864377, 0.862602)),
    (0.6, rgb (0.947345, 0.794696, 0.716991)),
    (0.7, rgb (0.968500, 0.673977, 0.556649)),
    (0.8, rgb (0.931831, 0.519086, 0.406480)),
    (0.9, rgb (0.839365, 0.321856, 0.264924)),
    (1.0, rgb (0.705673, 0.015556, 0.150233))
  ]
end
