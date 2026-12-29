(* Pure Standard ML '97 glTF 2.0 Metallic-Roughness PBR software rasterizer
   and deterministic BVH ray tracer rendering directly to `Image.t`. *)

(* Implements: MESH_RENDER *)
structure MeshRender :> MESH_RENDER =
struct
  (* ---- Public types ---- *)

  datatype tonemap =
      TonemapAces
    | TonemapAgx
    | TonemapReinhard
    | TonemapLinear

  datatype render_mode =
      RenderPbr
    | RenderNormals
    | RenderUvChecker
    | RenderMatCap
    | RenderDepth
    | RenderWireframe

  type raster_config = {
    width : int,
    height : int,
    supersample : int,
    camera : Geom3d.camera,
    background : Color.t option,
    skyColor : Color.t,
    groundColor : Color.t,
    envIntensity : real,
    mode : render_mode,
    tonemap : tonemap,
    exposure : real,
    hdrOutput : bool,
    backfaceCull : bool
  }

  type raytrace_config = {
    width : int,
    height : int,
    samplesPerPixel : int,
    maxBounces : int,
    aoSamples : int,
    aoRadius : real,
    softShadowRadius : real,
    camera : Geom3d.camera,
    background : Color.t,
    skyColor : Color.t,
    groundColor : Color.t,
    envIntensity : real,
    tonemap : tonemap,
    exposure : real,
    hdrOutput : bool,
    seed : Word64.word
  }

  (* ---- Defaults ---- *)

  fun defaultRasterConfig (cam : Geom3d.camera) : raster_config = {
    width = 512,
    height = 512,
    supersample = 2,
    camera = cam,
    background = NONE,
    skyColor = Color.white,
    groundColor = Color.fromRgb8 (64, 68, 76),
    envIntensity = 1.0,
    mode = RenderPbr,
    tonemap = TonemapAces,
    exposure = 1.0,
    hdrOutput = false,
    backfaceCull = true
  }

  fun defaultRaytraceConfig (cam : Geom3d.camera) : raytrace_config = {
    width = 512,
    height = 512,
    samplesPerPixel = 4,
    maxBounces = 3,
    aoSamples = 8,
    aoRadius = 0.5,
    softShadowRadius = 0.05,
    camera = cam,
    background = Color.fromRgb8 (245, 247, 250),
    skyColor = Color.white,
    groundColor = Color.fromRgb8 (64, 68, 76),
    envIntensity = 1.0,
    tonemap = TonemapAces,
    exposure = 1.0,
    hdrOutput = false,
    seed = 0w1
  }

  (* ---- Scalar, vector, and color math ---- *)

  type rgb = real * real * real
  type rgba = real * real * real * real

  val invPi : real = 1.0 / Math.pi
  val twoPi : real = 2.0 * Math.pi
  val ln2Inv : real = 1.0 / Math.ln 2.0

  fun clamp (lo : real, hi : real) (x : real) : real =
    if not (Real.isFinite x) then lo
    else if x <= lo then lo
    else if x >= hi then hi
    else x

  fun clamp01 (x : real) : real = clamp (0.0, 1.0) x

  fun safeNonNeg (x : real) : real =
    if Real.isFinite x andalso x > 0.0 then x else 0.0

  fun safeRgb ((r, g, b) : rgb) : rgb =
    (safeNonNeg r, safeNonNeg g, safeNonNeg b)

  fun safeIor (ior : real) : real =
    if Real.isFinite ior then Real.max (1.0, ior) else 1.5

  fun safeNormalize3 (v : Geom3d.vec3, fallback : Geom3d.vec3) : Geom3d.vec3 =
    let val ns = Geom3d.normSq3 v
    in
      if Real.isFinite ns andalso ns > 1.0e~18 then Geom3d.normalize3 v
      else fallback
    end

  fun isFinitePt3 (p : Geom3d.point3) : bool =
    Real.isFinite (#x p) andalso Real.isFinite (#y p) andalso Real.isFinite (#z p)

  fun isFiniteVec3 (v : Geom3d.vec3) : bool =
    Real.isFinite (#dx v) andalso Real.isFinite (#dy v) andalso Real.isFinite (#dz v)

  fun isFiniteMat4 (m : Geom3d.mat4) : bool =
    Vector.all Real.isFinite (Geom3d.toCols4 m)

  fun clampInt (lo : int, hi : int, x : int) : int =
    if x < lo then lo else if x > hi then hi else x

  fun mix (a : real, b : real, t : real) : real =
    a + (b - a) * t

  fun mix3 ((r0, g0, b0) : rgb, (r1, g1, b1) : rgb, t : real) : rgb =
    (mix (r0, r1, t), mix (g0, g1, t), mix (b0, b1, t))

  fun scale3 (s : real, (r, g, b) : rgb) : rgb =
    (s * r, s * g, s * b)

  fun add3c ((r0, g0, b0) : rgb, (r1, g1, b1) : rgb) : rgb =
    (r0 + r1, g0 + g1, b0 + b1)

  fun mul3 ((r0, g0, b0) : rgb, (r1, g1, b1) : rgb) : rgb =
    (r0 * r1, g0 * g1, b0 * b1)

  fun max3 ((r, g, b) : rgb) : real =
    Real.max (r, Real.max (g, b))

  fun smoothstep (edge0 : real, edge1 : real, x : real) : real =
    let val t = clamp01 ((x - edge0) / Real.max (1.0e~12, edge1 - edge0))
    in t * t * (3.0 - 2.0 * t) end

  fun pow5 (x : real) : real =
    let val x2 = x * x
    in x2 * x2 * x end

  fun srgbCompToLinear (c : real) : real =
    let val x = clamp01 c
    in
      if x <= 0.04045 then x / 12.92
      else Math.pow ((x + 0.055) / 1.055, 2.4)
    end

  fun linearCompToSrgb (c : real) : real =
    let val x = clamp01 c
    in
      if x <= 0.0031308 then 12.92 * x
      else 1.055 * Math.pow (x, 1.0 / 2.4) - 0.055
    end

  fun colorToLinearRgb (c : Color.t) : rgba =
    let val {r, g, b, a} = Color.toLinearRgb c
    in (Real.max (0.0, r), Real.max (0.0, g), Real.max (0.0, b), clamp01 a) end

  fun colorToSrgb (c : Color.t) : rgba =
    let val {r, g, b, a} = Color.toSrgb c
    in (clamp01 r, clamp01 g, clamp01 b, clamp01 a) end

  fun tonemapAgxLinear (r0 : real, g0 : real, b0 : real) : rgb =
    let
      val r = Real.max (0.0, r0)
      val g = Real.max (0.0, g0)
      val b = Real.max (0.0, b0)
      val ri = 0.842479062253094 * r + 0.0784335999999992 * g + 0.0792237451477643 * b
      val gi = 0.0423282422610123 * r + 0.878468636469772 * g + 0.0791661274605434 * b
      val bi = 0.0423756549057051 * r + 0.0784336 * g + 0.879142973793104 * b
      val minEv = ~12.473931188
      val invRange = 1.0 / (4.026068812 - minEv)
      fun curve v =
        if v <= 0.0 then 0.0
        else
          let
            val lv = Math.ln (Real.max (1.0e~10, v)) * ln2Inv
            val x = clamp01 ((lv - minEv) * invRange)
            val x2 = x * x
            val x4 = x2 * x2
            val y =
              15.5 * x4 * x2
              - 40.14 * x4 * x
              + 31.96 * x4
              - 6.868 * x2 * x
              + 0.4298 * x2
              + 0.1191 * x
              - 0.00232
          in
            clamp01 y
          end
      val rc = curve ri
      val gc = curve gi
      val bc = curve bi
      val ro = clamp01 (1.19687900512017 * rc - 0.0980208811401368 * gc - 0.0990297440797205 * bc)
      val go = clamp01 (~0.0528968517574562 * rc + 1.15190312990417 * gc - 0.0989611768448433 * bc)
      val bo = clamp01 (~0.0529716355144438 * rc - 0.0980434501171241 * gc + 1.15107367264116 * bc)
    in
      (Math.pow (ro, 2.2), Math.pow (go, 2.2), Math.pow (bo, 2.2))
    end

  fun applyTonemap (tm : tonemap, exposure : real) ((r, g, b) : rgb) : rgb =
    let
      val expSafe = safeNonNeg exposure
      fun prep (c : real) : real =
        if Real.isNan c orelse c <= 0.0 then 0.0
        else if not (Real.isFinite c) then Real.posInf
        else c * expSafe
      val er = prep r
      val eg = prep g
      val eb = prep b
    in
      case tm of
        TonemapLinear =>
          let fun f x = if not (Real.isFinite x) then (if Real.isNan x orelse x <= 0.0 then 0.0 else 1.0) else clamp01 x
          in (f er, f eg, f eb) end
      | TonemapReinhard =>
          let fun f x = if not (Real.isFinite x) then (if Real.isNan x orelse x <= 0.0 then 0.0 else 1.0) else clamp01 (x / (1.0 + x))
          in (f er, f eg, f eb) end
      | TonemapAces =>
          let
            fun aces x =
              if not (Real.isFinite x) then
                if Real.isNan x orelse x <= 0.0 then 0.0 else 1.0
              else
                let val num = x * (2.51 * x + 0.03)
                    val den = x * (2.43 * x + 0.59) + 0.14
                in
                  if Real.isFinite num andalso Real.isFinite den andalso den > 0.0 then
                    clamp01 (num / den)
                  else 1.0
                end
          in
            (aces er, aces eg, aces eb)
          end
      | TonemapAgx =>
          let fun cap x = if Real.isFinite x then x else if Real.isNan x orelse x <= 0.0 then 0.0 else 1.0e12
          in tonemapAgxLinear (cap er, cap eg, cap eb) end
    end

  fun buildBasis (n : Geom3d.vec3) : Geom3d.vec3 * Geom3d.vec3 =
    let
      val nx = #dx n
      val ny = #dy n
      val nz = #dz n
    in
      if nz < ~0.9999999 then
        (Geom3d.vec3 (0.0, ~1.0, 0.0), Geom3d.vec3 (~1.0, 0.0, 0.0))
      else
        let
          val a = 1.0 / (1.0 + nz)
          val b = ~nx * ny * a
          val t = Geom3d.normalize3 (Geom3d.vec3 (1.0 - nx * nx * a, b, ~nx))
          val bt = Geom3d.normalize3 (Geom3d.vec3 (b, 1.0 - ny * ny * a, ~ny))
        in
          (t, bt)
        end
    end

  fun vreflect (i : Geom3d.vec3, n : Geom3d.vec3) : Geom3d.vec3 =
    Geom3d.subVec3 (i, Geom3d.scale3 (2.0 * Geom3d.dot3 (i, n), n))

  (* ---- Validation ---- *)

  val maxRenderDim : int = 16384
  val maxRenderPixels : IntInf.int = 16777216 (* 4096 x 4096 *)
  val maxRenderSamples : IntInf.int = 33554432

  fun checkFiniteReal (what : string, x : real) : unit =
    if Real.isFinite x then ()
    else MeshError.fail (MeshError.InvalidAttribute, "RENDER_NONFINITE",
      what ^ " must be finite")

  fun validateCamera (cam : Geom3d.camera) : Geom3d.mat4 * Geom3d.mat4 =
    if not (isFinitePt3 (#eye cam) andalso isFinitePt3 (#target cam) andalso isFiniteVec3 (#up cam)) then
      MeshError.fail (MeshError.InvalidAttribute, "RENDER_CAMERA",
        "camera eye, target, and up must be finite")
    else
      let
        val viewM = Geom3d.viewMatrix cam
        val vpM = Geom3d.viewProjMatrix cam
      in
        if isFiniteMat4 viewM andalso isFiniteMat4 vpM then (viewM, vpM)
        else MeshError.fail (MeshError.InvalidAttribute, "RENDER_CAMERA",
          "camera produced non-finite view/projection matrix")
      end
      handle Domain =>
        MeshError.fail (MeshError.InvalidAttribute, "RENDER_CAMERA",
          "invalid camera projection parameters")

  fun validateRasterConfig (cfg : raster_config) : Geom3d.mat4 * Geom3d.mat4 =
    let
      val w = #width cfg
      val h = #height cfg
      val ss = #supersample cfg
      val ssEff = if ss <= 1 then 1 else if ss = 2 then 2 else 4
      val pixCount = IntInf.* (IntInf.fromInt w, IntInf.fromInt h)
      val sampleCount = IntInf.* (pixCount, IntInf.fromInt ssEff)
    in
      if w <= 0 orelse h <= 0 then
        MeshError.fail (MeshError.InvalidAttribute, "RENDER_DIM",
          "rasterize width and height must be positive")
      else if w > maxRenderDim orelse h > maxRenderDim
              orelse IntInf.> (pixCount, maxRenderPixels)
              orelse IntInf.> (sampleCount, maxRenderSamples) then
        MeshError.fail (MeshError.InvalidAttribute, "RENDER_LIMIT",
          "rasterize dimensions exceed memory safety limits")
      else ();
      if ss < 1 then
        MeshError.fail (MeshError.InvalidAttribute, "RENDER_SUPERSAMPLE",
          "supersample must be >= 1")
      else ();
      checkFiniteReal ("envIntensity", #envIntensity cfg);
      checkFiniteReal ("exposure", #exposure cfg);
      validateCamera (#camera cfg)
    end

  fun validateRaytraceConfig (cfg : raytrace_config) : Geom3d.mat4 * Geom3d.mat4 =
    let
      val w = #width cfg
      val h = #height cfg
      val pixCount = IntInf.* (IntInf.fromInt w, IntInf.fromInt h)
    in
      if w <= 0 orelse h <= 0 then
        MeshError.fail (MeshError.InvalidAttribute, "RENDER_DIM",
          "raytrace width and height must be positive")
      else if w > maxRenderDim orelse h > maxRenderDim
              orelse IntInf.> (pixCount, maxRenderPixels) then
        MeshError.fail (MeshError.InvalidAttribute, "RENDER_LIMIT",
          "raytrace dimensions exceed memory safety limits")
      else ();
      if #samplesPerPixel cfg < 1 then
        MeshError.fail (MeshError.InvalidAttribute, "RENDER_SPP",
          "samplesPerPixel must be >= 1")
      else ();
      if #maxBounces cfg < 0 then
        MeshError.fail (MeshError.InvalidAttribute, "RENDER_BOUNCES",
          "maxBounces must be >= 0")
      else ();
      if #aoSamples cfg < 0 then
        MeshError.fail (MeshError.InvalidAttribute, "RENDER_AO_SAMPLES",
          "aoSamples must be >= 0")
      else ();
      checkFiniteReal ("aoRadius", #aoRadius cfg);
      checkFiniteReal ("softShadowRadius", #softShadowRadius cfg);
      checkFiniteReal ("envIntensity", #envIntensity cfg);
      checkFiniteReal ("exposure", #exposure cfg);
      validateCamera (#camera cfg)
    end

  (* ---- Image unpacking & mipmap pyramid cache ---- *)

  type mip_level = {
    w : int,
    h : int,
    data : RealVector.vector
  }

  type tex_cache = {
    colorMips : mip_level vector,
    rawMips : mip_level vector
  }

  fun isSrgbImage (img : Image.t) : bool =
    case Image.colorSpace img of
      Image.SRgb => true
    | Image.SGray => true
    | Image.DisplayP3 => true
    | Image.AdobeRgb1998 => true
    | Image.ProPhotoRgb => true
    | Image.Rec709 => true
    | Image.Rec2020 => true
    | Image.GrayGamma _ => true
    | Image.CustomRgbChromaticities _ => true
    | _ => false

  fun unpackBaseLevel (img : Image.t, linearize : bool) : mip_level =
    let
      val w = Image.width img
      val h = Image.height img
      val arr = RealArray.array (4 * w * h, 0.0)
      fun loopY y =
        if y >= h then ()
        else
          let
            fun loopX x =
              if x >= w then ()
              else
                let
                  val (c0, c1, c2, c3) = Image.getChannelsF64 (img, x, y)
                  fun cleanC v = if Real.isFinite v then v else 0.0
                  val (r, g, b) =
                    if linearize then
                      (srgbCompToLinear c0, srgbCompToLinear c1, srgbCompToLinear c2)
                    else (cleanC c0, cleanC c1, cleanC c2)
                  val base = 4 * (y * w + x)
                in
                  RealArray.update (arr, base, r);
                  RealArray.update (arr, base + 1, g);
                  RealArray.update (arr, base + 2, b);
                  RealArray.update (arr, base + 3, clamp01 c3);
                  loopX (x + 1)
                end
          in
            loopX 0;
            loopY (y + 1)
          end
      val () = loopY 0
    in
      {w = w, h = h, data = RealArray.vector arr}
    end

  fun downsampleLevel (src : mip_level) : mip_level =
    let
      val sw = #w src
      val sh = #h src
      val sd = #data src
      val dw = Int.max (1, sw div 2)
      val dh = Int.max (1, sh div 2)
      val arr = RealArray.array (4 * dw * dh, 0.0)
      fun loopY y =
        if y >= dh then ()
        else
          let
            val sy0 = Int.min (sh - 1, 2 * y)
            val sy1 = Int.min (sh - 1, 2 * y + 1)
            fun loopX x =
              if x >= dw then ()
              else
                let
                  val sx0 = Int.min (sw - 1, 2 * x)
                  val sx1 = Int.min (sw - 1, 2 * x + 1)
                  val i00 = 4 * (sy0 * sw + sx0)
                  val i10 = 4 * (sy0 * sw + sx1)
                  val i01 = 4 * (sy1 * sw + sx0)
                  val i11 = 4 * (sy1 * sw + sx1)
                  val db = 4 * (y * dw + x)
                  fun avg k =
                    0.25 * (RealVector.sub (sd, i00 + k)
                            + RealVector.sub (sd, i10 + k)
                            + RealVector.sub (sd, i01 + k)
                            + RealVector.sub (sd, i11 + k))
                in
                  RealArray.update (arr, db, avg 0);
                  RealArray.update (arr, db + 1, avg 1);
                  RealArray.update (arr, db + 2, avg 2);
                  RealArray.update (arr, db + 3, avg 3);
                  loopX (x + 1)
                end
          in
            loopX 0;
            loopY (y + 1)
          end
      val () = loopY 0
    in
      {w = dw, h = dh, data = RealArray.vector arr}
    end

  fun buildMips (lvl0 : mip_level) : mip_level vector =
    let
      fun lp (cur : mip_level, acc) =
        if #w cur <= 1 andalso #h cur <= 1 then Vector.fromList (List.rev (cur :: acc))
        else lp (downsampleLevel cur, cur :: acc)
    in
      lp (lvl0, [])
    end

  fun makeImageCache (images : Image.t option vector) : tex_cache option array =
    Array.array (Vector.length images, NONE)

  fun getTexMips (images : Image.t option vector,
                  cache : tex_cache option array,
                  imgIdx : int,
                  isColor : bool) : mip_level vector option =
    if imgIdx < 0 orelse imgIdx >= Vector.length images then NONE
    else
      let
        val entry =
          case Array.sub (cache, imgIdx) of
            SOME e => SOME e
          | NONE =>
              (case Vector.sub (images, imgIdx) of
                 NONE => NONE
               | SOME img =>
                   if Image.width img <= 0 orelse Image.height img <= 0 then NONE
                   else
                     let
                       val raw0 = unpackBaseLevel (img, false)
                       val rawMips = buildMips raw0
                       val colorMips =
                         if isSrgbImage img then buildMips (unpackBaseLevel (img, true))
                         else rawMips
                       val e = {colorMips = colorMips, rawMips = rawMips}
                     in
                       Array.update (cache, imgIdx, SOME e);
                       SOME e
                     end)
      in
        case entry of
          NONE => NONE
        | SOME e => SOME (if isColor then #colorMips e else #rawMips e)
      end

  fun wrapCoord (mode : MeshScene.wrap_mode, x : real) : real =
    if not (Real.isFinite x) then 0.0
    else
      case mode of
        MeshScene.WrapClampToEdge => clamp01 x
      | MeshScene.WrapRepeat =>
          let
            val f = x - Real.realFloor x
          in
            if not (Real.isFinite f) orelse f < 0.0 then 0.0
            else if f >= 1.0 then 1.0 - 1.0e~12
            else f
          end
      | MeshScene.WrapMirroredRepeat =>
          let
            val half = 0.5 * x
            val p = 2.0 * (half - Real.realFloor half)
            val f = if p <= 1.0 then p else 2.0 - p
          in
            clamp01 f
          end

  fun wrapTexel (mode : MeshScene.wrap_mode, idx : int, size : int) : int =
    if size <= 1 then 0
    else
      case mode of
        MeshScene.WrapClampToEdge => clampInt (0, size - 1, idx)
      | MeshScene.WrapRepeat => Int.mod (idx, size)
      | MeshScene.WrapMirroredRepeat =>
          let
            val period = 2 * size
            val m = Int.mod (idx, period)
          in
            if m < size then m else period - 1 - m
          end

  fun fetchTexel (lvl : mip_level, x : int, y : int) : rgba =
    let
      val base = 4 * (y * #w lvl + x)
      val d = #data lvl
    in
      (RealVector.sub (d, base),
       RealVector.sub (d, base + 1),
       RealVector.sub (d, base + 2),
       RealVector.sub (d, base + 3))
    end

  fun sampleLevelNearest (lvl : mip_level, wrapS : MeshScene.wrap_mode, wrapT : MeshScene.wrap_mode,
                          u : real, v : real) : rgba =
    let
      val w = #w lvl
      val h = #h lvl
      val uw = wrapCoord (wrapS, u)
      val vw = wrapCoord (wrapT, v)
      val ix = wrapTexel (wrapS, Real.floor (uw * Real.fromInt w), w)
      val iy = wrapTexel (wrapT, Real.floor (vw * Real.fromInt h), h)
    in
      fetchTexel (lvl, ix, iy)
    end

  fun sampleLevelBilinear (lvl : mip_level, wrapS : MeshScene.wrap_mode, wrapT : MeshScene.wrap_mode,
                           u : real, v : real) : rgba =
    let
      val w = #w lvl
      val h = #h lvl
      val uw = wrapCoord (wrapS, u)
      val vw = wrapCoord (wrapT, v)
      val fx = uw * Real.fromInt w - 0.5
      val fy = vw * Real.fromInt h - 0.5
      val x0f = Real.floor fx
      val y0f = Real.floor fy
      val tx = fx - Real.fromInt x0f
      val ty = fy - Real.fromInt y0f
      val x0 = wrapTexel (wrapS, x0f, w)
      val x1 = wrapTexel (wrapS, x0f + 1, w)
      val y0 = wrapTexel (wrapT, y0f, h)
      val y1 = wrapTexel (wrapT, y0f + 1, h)
      val (r00, g00, b00, a00) = fetchTexel (lvl, x0, y0)
      val (r10, g10, b10, a10) = fetchTexel (lvl, x1, y0)
      val (r01, g01, b01, a01) = fetchTexel (lvl, x0, y1)
      val (r11, g11, b11, a11) = fetchTexel (lvl, x1, y1)
      val omt = 1.0 - tx
      val oms = 1.0 - ty
      val w00 = omt * oms
      val w10 = tx * oms
      val w01 = omt * ty
      val w11 = tx * ty
    in
      (w00 * r00 + w10 * r10 + w01 * r01 + w11 * r11,
       w00 * g00 + w10 * g10 + w01 * g01 + w11 * g11,
       w00 * b00 + w10 * b10 + w01 * b01 + w11 * b11,
       w00 * a00 + w10 * a10 + w01 * a01 + w11 * a11)
    end

  fun resolveTexSlot (texturesOpt : MeshScene.texture_slot vector option,
                      samplersOpt : MeshScene.sampler vector option,
                      texIndex : int) : (int * MeshScene.sampler) option =
    case texturesOpt of
      NONE => SOME (texIndex, MeshScene.defaultSampler)
    | SOME textures =>
        if Vector.length textures = 0 then SOME (texIndex, MeshScene.defaultSampler)
        else if texIndex < 0 orelse texIndex >= Vector.length textures then NONE
        else
          let
            val slot = Vector.sub (textures, texIndex)
            val samp =
              case (#samplerIndex slot, samplersOpt) of
                (SOME si, SOME samplers) =>
                  if si >= 0 andalso si < Vector.length samplers then Vector.sub (samplers, si)
                  else MeshScene.defaultSampler
              | _ => MeshScene.defaultSampler
          in
            SOME (#imageIndex slot, samp)
          end

  fun transformUv (ti : MeshScene.texture_info,
                   uv0 : real * real,
                   uv1 : real * real) : real * real =
    let
      val tc =
        case #transform ti of
          SOME xf => Option.getOpt (#texCoord xf, #texCoord ti)
        | NONE => #texCoord ti
      val (u, v) = if tc = 1 then uv1 else uv0
    in
      case #transform ti of
        NONE => (u, v)
      | SOME xf =>
          let
            val (ox, oy) = #offset xf
            val r = #rotationRad xf
            val (sx, sy) = #scale xf
            val c = Math.cos r
            val s = Math.sin r
            val su = sx * u
            val sv = sy * v
            val u' = ox + c * su + s * sv
            val v' = oy - s * su + c * sv
          in
            (if Real.isFinite u' then u' else 0.0,
             if Real.isFinite v' then v' else 0.0)
          end
    end

  fun sampleTexture (images : Image.t option vector,
                     cache : tex_cache option array,
                     texturesOpt : MeshScene.texture_slot vector option,
                     samplersOpt : MeshScene.sampler vector option,
                     ti : MeshScene.texture_info,
                     uv0 : real * real,
                     uv1 : real * real,
                     duvDx : real * real,
                     duvDy : real * real,
                     isColor : bool) : rgba option =
    case resolveTexSlot (texturesOpt, samplersOpt, #textureIndex ti) of
      NONE => NONE
    | SOME (imgIdx, samp) =>
        (case getTexMips (images, cache, imgIdx, isColor) of
           NONE => NONE
         | SOME mips =>
             let
               val nMips = Vector.length mips
               val lvl0 = Vector.sub (mips, 0)
               val (u, v) = transformUv (ti, uv0, uv1)
               val ws = #wrapS samp
               val wt = #wrapT samp
               val (dudx, dvdx) = duvDx
               val (dudy, dvdy) = duvDy
               val (sx, sy) =
                 case #transform ti of
                   SOME xf => #scale xf
                 | NONE => (1.0, 1.0)
               val fw = Real.fromInt (#w lvl0) * Real.abs sx
               val fh = Real.fromInt (#h lvl0) * Real.abs sy
               val d1 = (dudx * fw) * (dudx * fw) + (dvdx * fh) * (dvdx * fh)
               val d2 = (dudy * fw) * (dudy * fw) + (dvdy * fh) * (dvdy * fh)
               val rho2 = Real.max (d1, d2)
               val lod =
                 if not (Real.isFinite rho2) orelse rho2 <= 1.0 then 0.0
                 else clamp (0.0, Real.fromInt (nMips - 1)) (0.5 * Math.ln rho2 * ln2Inv)
               fun sampleLvl (k, nearest) =
                 let val l = Vector.sub (mips, clampInt (0, nMips - 1, k))
                 in
                   if nearest then sampleLevelNearest (l, ws, wt, u, v)
                   else sampleLevelBilinear (l, ws, wt, u, v)
                 end
             in
               if lod <= 0.0001 then
                 let
                   val nearest =
                     case #magFilter samp of
                       SOME MeshScene.FilterNearest => true
                     | _ => false
                 in
                   SOME (sampleLvl (0, nearest))
                 end
               else
                 let
                   val minF = Option.getOpt (#minFilter samp, MeshScene.FilterLinearMipmapLinear)
                 in
                   SOME (case minF of
                     MeshScene.FilterNearest => sampleLvl (0, true)
                   | MeshScene.FilterLinear => sampleLvl (0, false)
                   | MeshScene.FilterNearestMipmapNearest =>
                       sampleLvl (Real.round lod, true)
                   | MeshScene.FilterLinearMipmapNearest =>
                       sampleLvl (Real.round lod, false)
                   | MeshScene.FilterNearestMipmapLinear =>
                       let
                         val l0 = Real.floor lod
                         val l1 = Int.min (nMips - 1, l0 + 1)
                         val f = lod - Real.fromInt l0
                         val (r0, g0, b0, a0) = sampleLvl (l0, true)
                         val (r1, g1, b1, a1) = sampleLvl (l1, true)
                       in
                         (mix (r0, r1, f), mix (g0, g1, f), mix (b0, b1, f), mix (a0, a1, f))
                       end
                   | MeshScene.FilterLinearMipmapLinear =>
                       let
                         val l0 = Real.floor lod
                         val l1 = Int.min (nMips - 1, l0 + 1)
                         val f = lod - Real.fromInt l0
                         val (r0, g0, b0, a0) = sampleLvl (l0, false)
                         val (r1, g1, b1, a1) = sampleLvl (l1, false)
                       in
                         (mix (r0, r1, f), mix (g0, g1, f), mix (b0, b1, f), mix (a0, a1, f))
                       end)
                 end
             end)

  (* ---- Scene light extraction ---- *)

  datatype scene_light =
      SLDirectional of {dirToLight : Geom3d.vec3, color : rgb, intensity : real}
    | SLPoint of {pos : Geom3d.point3, color : rgb, intensity : real, range : real option}
    | SLSpot of {
        pos : Geom3d.point3,
        forward : Geom3d.vec3,
        color : rgb,
        intensity : real,
        range : real option,
        innerCos : real,
        outerCos : real
      }

  fun extractSceneLights (sc : MeshScene.scene, pose : MeshScene.pose) : scene_light list =
    let
      val nodes = #nodes sc
      val lights = #lights sc
      val nLights = Vector.length lights
      val worlds = #worldTransforms pose
      val nWorlds = Vector.length worlds
      val nNodes = Vector.length nodes
      fun loop (u, acc) =
        if u >= nNodes then List.rev acc
        else
          let
            val node = Vector.sub (nodes, u)
            val acc' =
              case #lightIndex node of
                NONE => acc
              | SOME li =>
                  if li < 0 orelse li >= nLights then acc
                  else
                    let
                      val wm = if u < nWorlds then Vector.sub (worlds, u) else Geom3d.identity4
                      val pos = Geom3d.transformPoint4 (wm, Geom3d.origin3)
                      val fwdRaw = Geom3d.transformVec4 (wm, Geom3d.vec3 (0.0, 0.0, ~1.0))
                      val fwd = safeNormalize3 (fwdRaw, Geom3d.vec3 (0.0, 0.0, ~1.0))
                    in
                      case Vector.sub (lights, li) of
                        MeshScene.LightDirectional {color, intensity, ...} =>
                          SLDirectional {
                            dirToLight = Geom3d.negVec3 fwd,
                            color = safeRgb color,
                            intensity = safeNonNeg intensity
                          } :: acc
                      | MeshScene.LightPoint {color, intensity, range, ...} =>
                          SLPoint {
                            pos = pos,
                            color = safeRgb color,
                            intensity = safeNonNeg intensity,
                            range = range
                          } :: acc
                      | MeshScene.LightSpot {color, intensity, range, innerConeRad, outerConeRad, ...} =>
                          let
                            val ic = Math.cos (clamp (0.0, 0.5 * Math.pi) innerConeRad)
                            val oc = Math.cos (clamp (0.0, 0.5 * Math.pi) outerConeRad)
                          in
                            SLSpot {
                              pos = pos,
                              forward = fwd,
                              color = safeRgb color,
                              intensity = safeNonNeg intensity,
                              range = range,
                              innerCos = Real.max (ic, oc + 1.0e~4),
                              outerCos = oc
                            } :: acc
                          end
                    end
          in
            loop (u + 1, acc')
          end
    in
      loop (0, [])
    end

  (* ---- glTF 2.0 Metallic-Roughness GGX PBR BRDF ---- *)

  fun dGgx (nDotH : real, alpha : real) : real =
    let
      val a2 = alpha * alpha
      val f = (nDotH * nDotH) * (a2 - 1.0) + 1.0
    in
      a2 / Real.max (1.0e~16, Math.pi * f * f)
    end

  fun vSmithGgxCorrelated (nDotL : real, nDotV : real, alpha : real) : real =
    let
      val a2 = alpha * alpha
      val ggxv = nDotL * Math.sqrt (nDotV * nDotV * (1.0 - a2) + a2)
      val ggxl = nDotV * Math.sqrt (nDotL * nDotL * (1.0 - a2) + a2)
    in
      0.5 / Real.max (1.0e~12, ggxv + ggxl)
    end

  fun fSchlick3 ((f0r, f0g, f0b) : rgb, f90 : real, vDotH : real) : rgb =
    let val f = pow5 (clamp01 (1.0 - vDotH))
    in
      (f0r + (f90 - f0r) * f,
       f0g + (f90 - f0g) * f,
       f0b + (f90 - f0b) * f)
    end

  fun dCharlie (sheenRough : real, nDotH : real) : real =
    let
      val r = Real.max (0.01, clamp01 sheenRough)
      val invR = 1.0 / (r * r)
      val sin2 = Real.max (0.0, 1.0 - nDotH * nDotH)
    in
      (2.0 + invR) * Math.pow (sin2, 0.5 * invR) / twoPi
    end

  fun vNeubelt (nDotL : real, nDotV : real) : real =
    1.0 / Real.max (1.0e~6, 4.0 * (nDotL + nDotV - nDotL * nDotV))

  fun envBrdfApprox (nDotV : real, roughness : real) : real * real =
    let
      val r = clamp01 roughness
      val rx = ~1.0 * r + 1.0
      val ry = ~0.0275 * r + 0.0425
      val rz = ~0.572 * r + 1.04
      val rw = 0.022 * r - 0.04
      val a004 = Real.min (rx * rx, Math.exp (~9.28 * nDotV * Math.ln 2.0)) * rx + ry
      val scale0 = Real.max (0.0, ~1.04 * a004 + rz)
      val bias0 = Real.max (0.0, 1.04 * a004 + rw)
      val sum = scale0 + bias0
    in
      if sum > 1.0 then (scale0 / sum, bias0 / sum)
      else (scale0, bias0)
    end

  fun sheenAlbedoScale (nDotV : real, sheenRough : real) : real =
    let
      val r = clamp01 sheenRough
      val e0 = 0.15 + 0.35 * (1.0 - r)
    in
      clamp01 (e0 * (0.25 + 0.75 * pow5 (1.0 - nDotV)))
    end

  fun evalEnvDir (sky : rgb, ground : rgb, envIntensity : real, dir : Geom3d.vec3) : rgb =
    let val t = clamp01 (0.5 * #dy dir + 0.5)
    in scale3 (Real.max (0.0, envIntensity), mix3 (ground, sky, t)) end

  fun evalEnvDiffuseIrr (sky : rgb, ground : rgb, envIntensity : real, n : Geom3d.vec3) : rgb =
    let val t = clamp01 (0.5 + #dy n / 3.0)
    in scale3 (Real.max (0.0, envIntensity), mix3 (ground, sky, t)) end

  fun rangeAttenuation (dist : real, rangeOpt : real option) : real =
    if not (Real.isFinite dist) orelse dist < 0.0 then 0.0
    else
      let
        val d2 = dist * dist
        val invDist2 = if Real.isFinite d2 then 1.0 / Real.max (1.0e~4, d2) else 0.0
      in
        case rangeOpt of
          NONE => invDist2
        | SOME r =>
            if not (Real.isFinite r) orelse r <= 0.0 then invDist2
            else
              let
                val ratio = dist / r
                val r2 = ratio * ratio
                val r4 = r2 * r2
                val f = if Real.isFinite r4 then Real.max (0.0, Real.min (1.0, 1.0 - r4)) else 0.0
              in
                invDist2 * f * f
              end
      end

  fun lightContribution (lgt : scene_light, p : Geom3d.point3)
      : (Geom3d.vec3 * rgb * real) option =
    case lgt of
      SLDirectional {dirToLight, color, intensity} =>
        if intensity <= 0.0 orelse not (Real.isFinite intensity) then NONE
        else SOME (dirToLight, scale3 (intensity, color), Real.posInf)
    | SLPoint {pos, color, intensity, range} =>
        if intensity <= 0.0 orelse not (Real.isFinite intensity) then NONE
        else
          let
            val dVec = Geom3d.diff3 (pos, p)
            val dist = Geom3d.norm3 dVec
          in
            if not (Real.isFinite dist) then NONE
            else
              let
                val dir = if dist <= 1.0e~12 then Geom3d.unitY else Geom3d.scale3 (1.0 / dist, dVec)
                val att = rangeAttenuation (dist, range)
              in
                if att <= 0.0 then NONE
                else SOME (dir, scale3 (intensity * att, color), dist)
              end
          end
    | SLSpot {pos, forward, color, intensity, range, innerCos, outerCos} =>
        if intensity <= 0.0 orelse not (Real.isFinite intensity) then NONE
        else
          let
            val dVec = Geom3d.diff3 (pos, p)
            val dist = Geom3d.norm3 dVec
          in
            if not (Real.isFinite dist) then NONE
            else
              let
                val dir = if dist <= 1.0e~12 then Geom3d.unitY else Geom3d.scale3 (1.0 / dist, dVec)
                val cd = Geom3d.dot3 (Geom3d.negVec3 dir, forward)
                val angAtt = clamp01 ((cd - outerCos) / Real.max (1.0e~4, innerCos - outerCos))
                val att = rangeAttenuation (dist, range) * angAtt * angAtt
              in
                if att <= 0.0 then NONE
                else SOME (dir, scale3 (intensity * att, color), dist)
              end
          end

  fun evalBrdfLobe (mat : MeshScene.pbr_material,
                    baseColor : rgb,
                    metallic : real,
                    roughness : real,
                    n : Geom3d.vec3,
                    v : Geom3d.vec3,
                    l : Geom3d.vec3) : rgb =
    let
      val nDotL = Geom3d.dot3 (n, l)
      val nDotV = Real.max (1.0e~4, Geom3d.dot3 (n, v))
    in
      if not (Real.isFinite nDotL) orelse nDotL <= 0.0 then (0.0, 0.0, 0.0)
      else
        let
          val h = safeNormalize3 (Geom3d.addVec3 (l, v), n)
          val nDotH = Real.max (0.0, Geom3d.dot3 (n, h))
          val vDotH = Real.max (0.0, Geom3d.dot3 (v, h))
          val alphaR = Real.max (1.0e~4, roughness * roughness)
          val ior = safeIor (#ior mat)
          val f0DielectricScalar =
            let val t = (ior - 1.0) / (ior + 1.0)
            in t * t end
          val specFactor = clamp01 (#specularFactor mat)
          val (sr, sg, sb) = #specularColorFactor mat
          val dielectricF0 = (
            clamp01 (f0DielectricScalar * specFactor * clamp01 sr),
            clamp01 (f0DielectricScalar * specFactor * clamp01 sg),
            clamp01 (f0DielectricScalar * specFactor * clamp01 sb)
          )
          val f0 = mix3 (dielectricF0, baseColor, metallic)
          val f90 = mix (specFactor, 1.0, metallic)
          val cDiff = scale3 ((1.0 - metallic) * (1.0 - clamp01 (#transmissionFactor mat)), baseColor)
          val f = fSchlick3 (f0, f90, vDotH)
          val d = dGgx (nDotH, alphaR)
          val vis = vSmithGgxCorrelated (nDotL, nDotV, alphaR)
          val spec = scale3 (d * vis, f)
          val diff = scale3 (invPi, mul3 ((1.0 - #1 f, 1.0 - #2 f, 1.0 - #3 f), cDiff))
          val baseLobe = scale3 (nDotL, add3c (diff, spec))
          val cf = clamp01 (#clearcoatFactor mat)
          val afterClearcoat =
            if cf <= 0.0 then baseLobe
            else
              let
                val ccR = clamp01 (#clearcoatRoughnessFactor mat)
                val ccAlpha = Real.max (1.0e~4, ccR * ccR)
                val fCc = cf * (0.04 + 0.96 * pow5 (clamp01 (1.0 - vDotH)))
                val dCc = dGgx (nDotH, ccAlpha)
                val vCc = vSmithGgxCorrelated (nDotL, nDotV, ccAlpha)
                val ccSpec = fCc * dCc * vCc * nDotL
              in
                add3c (scale3 (1.0 - fCc, baseLobe), (ccSpec, ccSpec, ccSpec))
              end
          val (shr, shg, shb) = #sheenColorFactor mat
          val sheenCol = (clamp01 shr, clamp01 shg, clamp01 shb)
          val sheenMax = max3 sheenCol
        in
          if sheenMax <= 0.0 then afterClearcoat
          else
            let
              val shR = clamp01 (#sheenRoughnessFactor mat)
              val dSh = dCharlie (shR, nDotH)
              val vSh = vNeubelt (nDotL, nDotV)
              val shScale = clamp01 (1.0 - sheenMax * Real.max (sheenAlbedoScale (nDotV, shR), sheenAlbedoScale (nDotL, shR)))
              val shLobe = scale3 (dSh * vSh * nDotL, sheenCol)
            in
              add3c (scale3 (shScale, afterClearcoat), shLobe)
            end
        end
    end

  fun evalIblLobe (mat : MeshScene.pbr_material,
                   baseColor : rgb,
                   metallic : real,
                   roughness : real,
                   ao : real,
                   n : Geom3d.vec3,
                   v : Geom3d.vec3,
                   sky : rgb,
                   ground : rgb,
                   envIntensity : real,
                   includeSpec : bool) : rgb =
    let
      val nDotV = Real.max (1.0e~4, Geom3d.dot3 (n, v))
      val ior = safeIor (#ior mat)
      val f0DielectricScalar =
        let val t = (ior - 1.0) / (ior + 1.0)
        in t * t end
      val specFactor = clamp01 (#specularFactor mat)
      val (sr, sg, sb) = #specularColorFactor mat
      val dielectricF0 = (
        clamp01 (f0DielectricScalar * specFactor * clamp01 sr),
        clamp01 (f0DielectricScalar * specFactor * clamp01 sg),
        clamp01 (f0DielectricScalar * specFactor * clamp01 sb)
      )
      val f0 = mix3 (dielectricF0, baseColor, metallic)
      val f90 = mix (specFactor, 1.0, metallic)
      val (brdfScale, brdfBias) = envBrdfApprox (nDotV, roughness)
      val fEnv = (
        clamp01 (#1 f0 * brdfScale + f90 * brdfBias),
        clamp01 (#2 f0 * brdfScale + f90 * brdfBias),
        clamp01 (#3 f0 * brdfScale + f90 * brdfBias)
      )
      val cDiff = scale3 ((1.0 - metallic) * (1.0 - clamp01 (#transmissionFactor mat)), baseColor)
      val irr = evalEnvDiffuseIrr (sky, ground, envIntensity, n)
      val kd = (1.0 - #1 fEnv, 1.0 - #2 fEnv, 1.0 - #3 fEnv)
      val iblDiff = scale3 (ao, mul3 (mul3 (kd, cDiff), irr))
      val refl = safeNormalize3 (vreflect (Geom3d.negVec3 v, n), n)
      val specDir = safeNormalize3 (Geom3d.addVec3 (
        Geom3d.scale3 (1.0 - roughness * roughness, refl),
        Geom3d.scale3 (roughness * roughness, n)), n)
      val envSpec = evalEnvDir (sky, ground, envIntensity, specDir)
      val iblSpec =
        if includeSpec then scale3 (ao, mul3 (fEnv, envSpec))
        else (0.0, 0.0, 0.0)
      val iblBase = add3c (iblDiff, iblSpec)
      val cf = clamp01 (#clearcoatFactor mat)
      val afterClearcoat =
        if cf <= 0.0 then iblBase
        else
          let
            val ccR = clamp01 (#clearcoatRoughnessFactor mat)
            val (ccS, ccB) = envBrdfApprox (nDotV, ccR)
            val fCc = clamp01 (cf * (0.04 * ccS + ccB))
            val ccDir = safeNormalize3 (Geom3d.addVec3 (
              Geom3d.scale3 (1.0 - ccR * ccR, refl),
              Geom3d.scale3 (ccR * ccR, n)), n)
            val ccEnv = evalEnvDir (sky, ground, envIntensity, ccDir)
            val ccSpec = if includeSpec then scale3 (fCc * ao, ccEnv) else (0.0, 0.0, 0.0)
          in
            add3c (scale3 (1.0 - fCc, iblBase), ccSpec)
          end
      val (shr, shg, shb) = #sheenColorFactor mat
      val sheenCol = (clamp01 shr, clamp01 shg, clamp01 shb)
      val sheenMax = max3 sheenCol
    in
      if sheenMax <= 0.0 then afterClearcoat
      else
        let
          val shR = clamp01 (#sheenRoughnessFactor mat)
          val shE = sheenAlbedoScale (nDotV, shR)
          val shAtten = clamp01 (1.0 - sheenMax * shE)
          val shIbl = scale3 (shE * ao, mul3 (sheenCol, irr))
        in
          add3c (scale3 (shAtten, afterClearcoat), shIbl)
        end
    end

  (* ---- Material parameter evaluation ---- *)

  fun evalMaterialAt (mat : MeshScene.pbr_material,
                      vCol : rgba,
                      uv0 : real * real,
                      uv1 : real * real,
                      duvDx : real * real,
                      duvDy : real * real,
                      images : Image.t option vector,
                      cache : tex_cache option array,
                      texturesOpt : MeshScene.texture_slot vector option,
                      samplersOpt : MeshScene.sampler vector option) =
    let
      val (bcfR, bcfG, bcfB, bcfA) = #baseColorFactor mat
      val (vcR, vcG, vcB, vcA) = vCol
      val (texR, texG, texB, texA) =
        case #baseColorTexture mat of
          NONE => (1.0, 1.0, 1.0, 1.0)
        | SOME ti =>
            Option.getOpt (
              sampleTexture (images, cache, texturesOpt, samplersOpt, ti, uv0, uv1, duvDx, duvDy, true),
              (1.0, 1.0, 1.0, 1.0))
      val baseRgb = (
        clamp01 (bcfR * vcR * texR),
        clamp01 (bcfG * vcG * texG),
        clamp01 (bcfB * vcB * texB)
      )
      val alpha = clamp01 (bcfA * vcA * texA)
      val (mrG, mrB) =
        case #metallicRoughnessTexture mat of
          NONE => (1.0, 1.0)
        | SOME ti =>
            (case sampleTexture (images, cache, texturesOpt, samplersOpt, ti, uv0, uv1, duvDx, duvDy, false) of
               NONE => (1.0, 1.0)
             | SOME (_, g, b, _) => (g, b))
      val metallic = clamp01 (#metallicFactor mat * mrB)
      val roughness = clamp01 (#roughnessFactor mat * mrG)
      val ao =
        case #occlusionTexture mat of
          NONE => 1.0
        | SOME ti =>
            (case sampleTexture (images, cache, texturesOpt, samplersOpt, ti, uv0, uv1, duvDx, duvDy, false) of
               NONE => 1.0
             | SOME (r, _, _, _) => clamp01 (1.0 + clamp01 (#scale ti) * (r - 1.0)))
      val (efR, efG, efB) = safeRgb (#emissiveFactor mat)
      val (etR, etG, etB) =
        case #emissiveTexture mat of
          NONE => (1.0, 1.0, 1.0)
        | SOME ti =>
            (case sampleTexture (images, cache, texturesOpt, samplersOpt, ti, uv0, uv1, duvDx, duvDy, true) of
               NONE => (1.0, 1.0, 1.0)
             | SOME (r, g, b, _) => safeRgb (r, g, b))
      val es = safeNonNeg (#emissiveStrength mat)
      val emissive = (
        safeNonNeg (efR * etR * es),
        safeNonNeg (efG * etG * es),
        safeNonNeg (efB * etB * es)
      )
    in
      {
        baseColor = baseRgb,
        alpha = alpha,
        metallic = metallic,
        roughness = roughness,
        ao = ao,
        emissive = emissive
      }
    end

  fun applyNormalMap (mat : MeshScene.pbr_material,
                      nBase : Geom3d.vec3,
                      tanOpt : (Geom3d.vec3 * real) option,
                      cotanBasisOpt : (Geom3d.vec3 * Geom3d.vec3) option,
                      uv0 : real * real,
                      uv1 : real * real,
                      duvDx : real * real,
                      duvDy : real * real,
                      images : Image.t option vector,
                      cache : tex_cache option array,
                      texturesOpt : MeshScene.texture_slot vector option,
                      samplersOpt : MeshScene.sampler vector option) : Geom3d.vec3 =
    case #normalTexture mat of
      NONE => nBase
    | SOME ti =>
        (case sampleTexture (images, cache, texturesOpt, samplersOpt, ti, uv0, uv1, duvDx, duvDy, false) of
           NONE => nBase
         | SOME (r, g, b, _) =>
             let
               val sc = if Real.isFinite (#scale ti) then #scale ti else 1.0
               val tx = (2.0 * r - 1.0) * sc
               val ty = (2.0 * g - 1.0) * sc
               val tz = 2.0 * b - 1.0
               val tn = safeNormalize3 (Geom3d.vec3 (tx, ty, tz), Geom3d.vec3 (0.0, 0.0, 1.0))
               val (tVec, bVec) =
                 case tanOpt of
                   SOME (tRaw, sign) =>
                     let
                       val ortho = Geom3d.subVec3 (tRaw, Geom3d.scale3 (Geom3d.dot3 (nBase, tRaw), nBase))
                       val oNs = Geom3d.normSq3 ortho
                     in
                       if Real.isFinite oNs andalso oNs > 1.0e~18 then
                         let
                           val tUnit = Geom3d.normalize3 ortho
                           val bUnit = Geom3d.scale3 (if sign < 0.0 then ~1.0 else 1.0,
                             Geom3d.cross3 (nBase, tUnit))
                         in
                           (tUnit, bUnit)
                         end
                       else
                         (case cotanBasisOpt of
                            SOME (ct, cb) => (ct, cb)
                          | NONE => buildBasis nBase)
                     end
                 | NONE =>
                     (case cotanBasisOpt of
                        SOME (ct, cb) => (ct, cb)
                      | NONE => buildBasis nBase)
               val nw = Geom3d.addVec3 (
                 Geom3d.scale3 (#dx tn, tVec),
                 Geom3d.addVec3 (
                   Geom3d.scale3 (#dy tn, bVec),
                   Geom3d.scale3 (#dz tn, nBase)))
             in
               safeNormalize3 (nw, nBase)
             end)

  (* ---- Screen-space cotangent tangent basis fallback ---- *)

  fun cotangentFrameFromDerivs (n : Geom3d.vec3,
                                dpdx : Geom3d.vec3, dpdy : Geom3d.vec3,
                                duvdx : real * real, duvdy : real * real)
      : (Geom3d.vec3 * Geom3d.vec3) option =
    let
      val (dudx, dvdx) = duvdx
      val (dudy, dvdy) = duvdy
      val dp2perp = Geom3d.cross3 (dpdy, n)
      val dp1perp = Geom3d.cross3 (n, dpdx)
      val t = Geom3d.addVec3 (Geom3d.scale3 (dudx, dp2perp), Geom3d.scale3 (dudy, dp1perp))
      val b = Geom3d.addVec3 (Geom3d.scale3 (dvdx, dp2perp), Geom3d.scale3 (dvdy, dp1perp))
      val maxSq = Real.max (Geom3d.normSq3 t, Geom3d.normSq3 b)
    in
      if maxSq <= 1.0e~20 orelse not (Real.isFinite maxSq) then NONE
      else
        let
          val invMax = 1.0 / Math.sqrt maxSq
        in
          SOME (Geom3d.scale3 (invMax, t), Geom3d.scale3 (invMax, b))
        end
    end

  (* ---- Output Image.t encoding ---- *)

  fun resolveRasterBuffer (width : int,
                           height : int,
                           ssCount : int,
                           colorBuf : RealArray.array,
                           background : Color.t option,
                           tm : tonemap,
                           exposure : real,
                           hdrOutput : bool,
                           isDiagnostic : bool) : Image.t =
    let
      val invSS = 1.0 / Real.fromInt ssCount
      val bgLinOpt = Option.map colorToLinearRgb background
      val bgSrgbOpt = Option.map colorToSrgb background
      val lay = if hdrOutput then Image.Float32x4 else Image.Rgba8
      val cs = if hdrOutput then Image.LinearSRgb else Image.SRgb
      val alphaMode = Image.Unassociated
    in
      Image.Buffer.withBuffer {
        width = width,
        height = height,
        layout = lay,
        colorSpace = cs,
        alpha = alphaMode
      } (fn buf =>
        let
          fun loopY y =
            if y >= height then ()
            else
              let
                fun loopX x =
                  if x >= width then ()
                  else
                    let
                      val baseSample = (y * width + x) * ssCount
                      fun sumSamples (s, sr, sg, sb, sa) =
                        if s >= ssCount then (sr * invSS, sg * invSS, sb * invSS, sa * invSS)
                        else
                          let val off = 4 * (baseSample + s)
                          in
                            sumSamples (s + 1,
                              sr + RealArray.sub (colorBuf, off),
                              sg + RealArray.sub (colorBuf, off + 1),
                              sb + RealArray.sub (colorBuf, off + 2),
                              sa + RealArray.sub (colorBuf, off + 3))
                          end
                      val (pr, pg, pb, pa) = sumSamples (0, 0.0, 0.0, 0.0, 0.0)
                      val fgA = clamp01 pa
                      val (fgR, fgG, fgB) =
                        if fgA > 1.0e~9 then (pr / fgA, pg / fgA, pb / fgA)
                        else (0.0, 0.0, 0.0)
                    in
                      if hdrOutput then
                        let
                          val (hr, hg, hb) =
                            if isDiagnostic then (fgR, fgG, fgB)
                            else (Real.max (0.0, fgR * exposure),
                                  Real.max (0.0, fgG * exposure),
                                  Real.max (0.0, fgB * exposure))
                          val (outR, outG, outB, outA) =
                            case bgLinOpt of
                              NONE => (hr, hg, hb, fgA)
                            | SOME (br, bg, bb, ba) =>
                                let
                                  val oma = 1.0 - fgA
                                  val outA = fgA + ba * oma
                                  val premR = hr * fgA + br * ba * oma
                                  val premG = hg * fgA + bg * ba * oma
                                  val premB = hb * fgA + bb * ba * oma
                                in
                                  if outA > 1.0e~9 then
                                    (premR / outA, premG / outA, premB / outA, outA)
                                  else (0.0, 0.0, 0.0, 0.0)
                                end
                        in
                          Image.Buffer.setChannelsF64 (buf, x, y, (outR, outG, outB, outA))
                        end
                      else
                        let
                          val (sr, sg, sb) =
                            if isDiagnostic then (clamp01 fgR, clamp01 fgG, clamp01 fgB)
                            else
                              let val (tr, tg, tb) = applyTonemap (tm, exposure) (fgR, fgG, fgB)
                              in (linearCompToSrgb tr, linearCompToSrgb tg, linearCompToSrgb tb) end
                          val (outR, outG, outB, outA) =
                            case bgSrgbOpt of
                              NONE => (sr, sg, sb, fgA)
                            | SOME (br, bg, bb, ba) =>
                                let
                                  val oma = 1.0 - fgA
                                  val outA = fgA + ba * oma
                                  val premR = sr * fgA + br * ba * oma
                                  val premG = sg * fgA + bg * ba * oma
                                  val premB = sb * fgA + bb * ba * oma
                                in
                                  if outA > 1.0e~9 then
                                    (premR / outA, premG / outA, premB / outA, outA)
                                  else (0.0, 0.0, 0.0, 0.0)
                                end
                        in
                          Image.Buffer.setChannelsF64 (buf, x, y, (outR, outG, outB, outA))
                        end;
                      loopX (x + 1)
                    end
              in
                loopX 0;
                loopY (y + 1)
              end
        in
          loopY 0
        end)
    end

  (* ---- 4D homogeneous near-plane clipping & rasterizer ---- *)

  type rast_vert = {
    clip : real * real * real * real,
    worldPos : Geom3d.point3,
    eyeZ : real,
    normal : Geom3d.vec3,
    tangent : (Geom3d.vec3 * real) option,
    uv0 : real * real,
    uv1 : real * real,
    color : rgba
  }

  fun lerpRastVert (a : rast_vert, b : rast_vert, t : real) : rast_vert =
    let
      val (x0, y0, z0, w0) = #clip a
      val (x1, y1, z1, w1) = #clip b
      val (u0a, v0a) = #uv0 a
      val (u0b, v0b) = #uv0 b
      val (u1a, v1a) = #uv1 a
      val (u1b, v1b) = #uv1 b
      val (r0, g0, b0, a0) = #color a
      val (r1, g1, b1, a1) = #color b
      val s = 1.0 - t
      val nRaw = Geom3d.addVec3 (Geom3d.scale3 (s, #normal a), Geom3d.scale3 (t, #normal b))
      val n = if Geom3d.normSq3 nRaw <= 1.0e~24 then #normal a else Geom3d.normalize3 nRaw
      val tanOpt =
        case (#tangent a, #tangent b) of
          (SOME (ta, sgn), SOME (tb, _)) =>
            let
              val tr = Geom3d.addVec3 (Geom3d.scale3 (s, ta), Geom3d.scale3 (t, tb))
            in
              SOME (if Geom3d.normSq3 tr <= 1.0e~24 then ta else Geom3d.normalize3 tr, sgn)
            end
        | _ => NONE
    in
      {
        clip = (s * x0 + t * x1, s * y0 + t * y1, s * z0 + t * z1, s * w0 + t * w1),
        worldPos = Geom3d.lerp3 (#worldPos a, #worldPos b, t),
        eyeZ = s * #eyeZ a + t * #eyeZ b,
        normal = n,
        tangent = tanOpt,
        uv0 = (s * u0a + t * u0b, s * v0a + t * v0b),
        uv1 = (s * u1a + t * u1b, s * v1a + t * v1b),
        color = (s * r0 + t * r1, s * g0 + t * g1, s * b0 + t * b1, s * a0 + t * a1)
      }
    end

  fun clipPolyPlane4 (eval : real * real * real * real -> real)
                     (poly : rast_vert list) : rast_vert list =
    case poly of
      [] => []
    | _ =>
        let
          val lastV = List.last poly
          fun step (_, [], acc) = List.rev acc
            | step (prev, cur :: rest, acc) =
                let
                  val da = eval (#clip prev)
                  val db = eval (#clip cur)
                  val inA = da >= 0.0
                  val inB = db >= 0.0
                  val acc' =
                    if inA andalso inB then cur :: acc
                    else if inA andalso not inB then
                      let val t = if Real.abs (da - db) <= 1.0e~18 then 0.0 else da / (da - db)
                      in lerpRastVert (prev, cur, clamp01 t) :: acc end
                    else if not inA andalso inB then
                      let val t = if Real.abs (da - db) <= 1.0e~18 then 1.0 else da / (da - db)
                      in cur :: lerpRastVert (prev, cur, clamp01 t) :: acc end
                    else acc
                in
                  step (cur, rest, acc')
                end
        in
          step (lastV, poly, [])
        end

  fun clipTriangleNear (v0 : rast_vert, v1 : rast_vert, v2 : rast_vert)
      : (rast_vert * rast_vert * rast_vert) list =
    let
      val (x0, y0, z0, w0) = #clip v0
      val (x1, y1, z1, w1) = #clip v1
      val (x2, y2, z2, w2) = #clip v2
    in
      (* Quick trivial frustum rejection before clipping *)
      if (x0 < ~w0 andalso x1 < ~w1 andalso x2 < ~w2)
         orelse (x0 > w0 andalso x1 > w1 andalso x2 > w2)
         orelse (y0 < ~w0 andalso y1 < ~w1 andalso y2 < ~w2)
         orelse (y0 > w0 andalso y1 > w1 andalso y2 > w2)
         orelse (z0 > w0 andalso z1 > w1 andalso z2 > w2)
         orelse (z0 < ~w0 andalso z1 < ~w1 andalso z2 < ~w2) then
        []
      else if (w0 >= 1.0e~6 andalso w0 + z0 >= 0.0)
              andalso (w1 >= 1.0e~6 andalso w1 + z1 >= 0.0)
              andalso (w2 >= 1.0e~6 andalso w2 + z2 >= 0.0) then
        [(v0, v1, v2)]
      else
        let
          val p1 = clipPolyPlane4 (fn (_, _, _, w) => w - 1.0e~6) [v0, v1, v2]
          val p2 = clipPolyPlane4 (fn (_, _, z, w) => w + z) p1
        in
          case p2 of
            a :: b :: c :: rest =>
              let
                fun fan (prev, [], acc) = List.rev acc
                  | fan (prev, cur :: tl, acc) = fan (cur, tl, (a, prev, cur) :: acc)
              in
                fan (c, rest, [(a, b, c)])
              end
          | _ => []
        end
    end

  fun cameraNearFar (cam : Geom3d.camera) : real * real =
    case #projection cam of
      Geom3d.Perspective {near, far, ...} => (near, far)
    | Geom3d.Orthographic {near, far, ...} => (near, far)
    | Geom3d.Isometric {near, far, ...} => (near, far)

  fun supersampleOffsets (ss : int) : (real * real) vector =
    if ss <= 1 then Vector.fromList [(0.5, 0.5)]
    else if ss = 2 then Vector.fromList [(0.25, 0.75), (0.75, 0.25)]
    else Vector.fromList [(0.375, 0.125), (0.875, 0.375), (0.125, 0.625), (0.625, 0.875)]

  fun rasterizeDraws (cfg : raster_config,
                      draws : (Mesh.t * MeshScene.pbr_material vector) list,
                      lights : scene_light list,
                      images : Image.t option vector,
                      texturesOpt : MeshScene.texture_slot vector option,
                      samplersOpt : MeshScene.sampler vector option) : Image.t =
    let
      val (viewMat, vpMat) = validateRasterConfig cfg
      val width = #width cfg
      val height = #height cfg
      val fW = Real.fromInt width
      val fH = Real.fromInt height
      val ssOffsets = supersampleOffsets (#supersample cfg)
      val ssCount = Vector.length ssOffsets
      val totalSamples = width * height * ssCount
      val depthBuf = RealArray.array (totalSamples, Real.posInf)
      val colorBuf = RealArray.array (4 * totalSamples, 0.0)
      val texCache = makeImageCache images
      val cam = #camera cfg
      val (camNear, camFar) = cameraNearFar cam
      val invDepthSpan = 1.0 / Real.max (1.0e~6, camFar - camNear)
      val sky = let val (r, g, b, _) = colorToLinearRgb (#skyColor cfg) in (r, g, b) end
      val ground = let val (r, g, b, _) = colorToLinearRgb (#groundColor cfg) in (r, g, b) end
      val envI = Real.max (0.0, #envIntensity cfg)
      val eyePos = #eye cam
      val isDiag =
        case #mode cfg of
          RenderNormals => true
        | RenderUvChecker => true
        | RenderMatCap => true
        | RenderDepth => true
        | _ => false

      type tri_item = {
        v0 : rast_vert,
        v1 : rast_vert,
        v2 : rast_vert,
        mat : MeshScene.pbr_material,
        sortDepth : real
      }

      fun buildTriItems (m : Mesh.t, mats : MeshScene.pbr_material vector,
                         opaqueAcc : tri_item list, blendAcc : tri_item list)
          : tri_item list * tri_item list =
        let
          val nV = Mesh.vertexCount m
          val nT = Mesh.triangleCount m
        in
          if nT = 0 orelse nV = 0 then (opaqueAcc, blendAcc)
          else
            let
              val mNorm =
                case Mesh.normals m of
                  SOME _ => m
                | NONE => Mesh.computeVertexNormals Mesh.AngleWeighted m
              val pos = Mesh.positions mNorm
              val idxs = Mesh.indices mNorm
              val ns = valOf (Mesh.normals mNorm)
              val tanOpt = Mesh.tangents mNorm
              val uv0Opt = Mesh.texcoords0 mNorm
              val uv1Opt = Mesh.texcoords1 mNorm
              val colOpt = Mesh.colors mNorm
              val matIdsOpt = Mesh.materialIds mNorm
              val nMats = Vector.length mats

              fun makeVert v : rast_vert =
                let
                  val p = {
                    x = RealVector.sub (pos, 3 * v),
                    y = RealVector.sub (pos, 3 * v + 1),
                    z = RealVector.sub (pos, 3 * v + 2)
                  }
                  val pe = Geom3d.transformPoint4 (viewMat, p)
                  val n = Geom3d.normalize3 {
                    dx = RealVector.sub (ns, 3 * v),
                    dy = RealVector.sub (ns, 3 * v + 1),
                    dz = RealVector.sub (ns, 3 * v + 2)
                  }
                  val t =
                    case tanOpt of
                      NONE => NONE
                    | SOME ts =>
                        SOME (Geom3d.normalize3 {
                          dx = RealVector.sub (ts, 4 * v),
                          dy = RealVector.sub (ts, 4 * v + 1),
                          dz = RealVector.sub (ts, 4 * v + 2)
                        }, RealVector.sub (ts, 4 * v + 3))
                  val uv0 =
                    case uv0Opt of
                      NONE => (0.0, 0.0)
                    | SOME uvs => (RealVector.sub (uvs, 2 * v), RealVector.sub (uvs, 2 * v + 1))
                  val uv1 =
                    case uv1Opt of
                      NONE => uv0
                    | SOME uvs => (RealVector.sub (uvs, 2 * v), RealVector.sub (uvs, 2 * v + 1))
                  val col =
                    case colOpt of
                      NONE => (1.0, 1.0, 1.0, 1.0)
                    | SOME cs =>
                        (RealVector.sub (cs, 4 * v), RealVector.sub (cs, 4 * v + 1),
                         RealVector.sub (cs, 4 * v + 2), RealVector.sub (cs, 4 * v + 3))
                in
                  {
                    clip = Geom3d.transformHomogeneous4 (vpMat, p),
                    worldPos = p,
                    eyeZ = ~(#z pe),
                    normal = n,
                    tangent = t,
                    uv0 = uv0,
                    uv1 = uv1,
                    color = col
                  }
                end

              val verts = Vector.tabulate (nV, makeVert)

              fun isFiniteRastVert (rv : rast_vert) : bool =
                let val (cx, cy, cz, cw) = #clip rv
                in
                  Real.isFinite cx andalso Real.isFinite cy
                  andalso Real.isFinite cz andalso Real.isFinite cw
                  andalso isFinitePt3 (#worldPos rv)
                  andalso Real.isFinite (#eyeZ rv)
                end

              fun loopT (t, opq, bld) =
                if t >= nT then (opq, bld)
                else
                  let
                    val i0 = Vector.sub (idxs, 3 * t)
                    val i1 = Vector.sub (idxs, 3 * t + 1)
                    val i2 = Vector.sub (idxs, 3 * t + 2)
                    val v0 = Vector.sub (verts, i0)
                    val v1 = Vector.sub (verts, i1)
                    val v2 = Vector.sub (verts, i2)
                  in
                    if not (isFiniteRastVert v0 andalso isFiniteRastVert v1 andalso isFiniteRastVert v2) then
                      loopT (t + 1, opq, bld)
                    else
                      let
                        val matId =
                          case matIdsOpt of
                            NONE => 0
                          | SOME mids => Vector.sub (mids, t)
                        val mat =
                          if matId >= 0 andalso matId < nMats then Vector.sub (mats, matId)
                          else if nMats > 0 then Vector.sub (mats, 0)
                          else MeshScene.defaultMaterial
                        val avgZ = (#eyeZ v0 + #eyeZ v1 + #eyeZ v2) / 3.0
                        val sortZ = if Real.isFinite avgZ then avgZ else 0.0
                        val item : tri_item = {v0 = v0, v1 = v1, v2 = v2, mat = mat, sortDepth = sortZ}
                      in
                        case #alphaMode mat of
                          MeshScene.AlphaBlend => loopT (t + 1, opq, item :: bld)
                        | _ => loopT (t + 1, item :: opq, bld)
                      end
                  end
            in
              loopT (0, opaqueAcc, blendAcc)
            end
        end

      val (opaqueTris, blendTrisRaw) =
        List.foldl (fn ((m, mats), (opq, bld)) => buildTriItems (m, mats, opq, bld)) ([], []) draws
      val blendTris =
        ListSort.sort (fn (a : tri_item, b : tri_item) =>
          Real.compare (#sortDepth b, #sortDepth a)) blendTrisRaw

      fun rasterTri (isBlend : bool) ({v0, v1, v2, mat, ...} : tri_item) : unit =
        let
          val clipped = clipTriangleNear (v0, v1, v2)
          fun drawClipped (a : rast_vert, b : rast_vert, c : rast_vert) : unit =
            let
              val (xa, ya, za, wa) = #clip a
              val (xb, yb, zb, wb) = #clip b
              val (xc, yc, zc, wc) = #clip c
              val invWa = 1.0 / wa
              val invWb = 1.0 / wb
              val invWc = 1.0 / wc
              val sxa = (xa * invWa + 1.0) * 0.5 * fW
              val sya = (1.0 - ya * invWa) * 0.5 * fH
              val ndcZa = za * invWa
              val sxb = (xb * invWb + 1.0) * 0.5 * fW
              val syb = (1.0 - yb * invWb) * 0.5 * fH
              val ndcZb = zb * invWb
              val sxc = (xc * invWc + 1.0) * 0.5 * fW
              val syc = (1.0 - yc * invWc) * 0.5 * fH
              val ndcZc = zc * invWc
              (* In top-down screen space, CCW front-facing triangles have det2D < 0. *)
              val det2D = (sxb - sxa) * (syc - sya) - (syb - sya) * (sxc - sxa)
            in
              if not (Real.isFinite sxa andalso Real.isFinite sya
                      andalso Real.isFinite sxb andalso Real.isFinite syb
                      andalso Real.isFinite sxc andalso Real.isFinite syc
                      andalso Real.isFinite det2D)
                 orelse Real.abs det2D <= 1.0e~12 then ()
              else
                let
                  val frontFace = det2D < 0.0
                in
                  if #backfaceCull cfg andalso not (#doubleSided mat) andalso not frontFace then ()
                  else
                    let
                      val rawMinX = clamp (~1.0, fW + 1.0) (Real.min (sxa, Real.min (sxb, sxc)))
                      val rawMaxX = clamp (~1.0, fW + 1.0) (Real.max (sxa, Real.max (sxb, sxc)))
                      val rawMinY = clamp (~1.0, fH + 1.0) (Real.min (sya, Real.min (syb, syc)))
                      val rawMaxY = clamp (~1.0, fH + 1.0) (Real.max (sya, Real.max (syb, syc)))
                      val minX = clampInt (0, width - 1, Real.floor rawMinX)
                      val maxX = clampInt (0, width - 1, Real.ceil rawMaxX - 1)
                      val minY = clampInt (0, height - 1, Real.floor rawMinY)
                      val maxY = clampInt (0, height - 1, Real.ceil rawMaxY - 1)
                    in
                      if minX > maxX orelse minY > maxY then ()
                      else
                        let
                          val sgn = if frontFace then ~1.0 else 1.0
                          (* Edge coefficients E(x, y) = A*x + B*y + C positive inside triangle *)
                          val a0 = sgn * (syb - syc) val b0 = sgn * (sxc - sxb) val c0 = sgn * (sxb * syc - sxc * syb)
                          val a1 = sgn * (syc - sya) val b1 = sgn * (sxa - sxc) val c1 = sgn * (sxc * sya - sxa * syc)
                          val a2 = sgn * (sya - syb) val b2 = sgn * (sxb - sxa) val c2 = sgn * (sxa * syb - sxb * sya)
                          val invArea = 1.0 / Real.abs det2D
                          val tl0 = a0 > 0.0 orelse (Real.== (a0, 0.0) andalso b0 > 0.0)
                          val tl1 = a1 > 0.0 orelse (Real.== (a1, 0.0) andalso b1 > 0.0)
                          val tl2 = a2 > 0.0 orelse (Real.== (a2, 0.0) andalso b2 > 0.0)
                          val invLen0 = 1.0 / Real.max (1.0e~12, Math.sqrt (a0 * a0 + b0 * b0))
                          val invLen1 = 1.0 / Real.max (1.0e~12, Math.sqrt (a1 * a1 + b1 * b1))
                          val invLen2 = 1.0 / Real.max (1.0e~12, Math.sqrt (a2 * a2 + b2 * b2))
                          val dInvWdx = (a0 * invWa + a1 * invWb + a2 * invWc) * invArea
                          val dInvWdy = (b0 * invWa + b1 * invWb + b2 * invWc) * invArea
                          val (u0a, v0a) = #uv0 a val (u0b, v0b) = #uv0 b val (u0c, v0c) = #uv0 c
                          val du0Wdx = (a0 * u0a * invWa + a1 * u0b * invWb + a2 * u0c * invWc) * invArea
                          val du0Wdy = (b0 * u0a * invWa + b1 * u0b * invWb + b2 * u0c * invWc) * invArea
                          val dv0Wdx = (a0 * v0a * invWa + a1 * v0b * invWb + a2 * v0c * invWc) * invArea
                          val dv0Wdy = (b0 * v0a * invWa + b1 * v0b * invWb + b2 * v0c * invWc) * invArea
                          val pa = #worldPos a val pb = #worldPos b val pc = #worldPos c
                          val dPxWdx = (a0 * #x pa * invWa + a1 * #x pb * invWb + a2 * #x pc * invWc) * invArea
                          val dPyWdx = (a0 * #y pa * invWa + a1 * #y pb * invWb + a2 * #y pc * invWc) * invArea
                          val dPzWdx = (a0 * #z pa * invWa + a1 * #z pb * invWb + a2 * #z pc * invWc) * invArea
                          val dPxWdy = (b0 * #x pa * invWa + b1 * #x pb * invWb + b2 * #x pc * invWc) * invArea
                          val dPyWdy = (b0 * #y pa * invWa + b1 * #y pb * invWb + b2 * #y pc * invWc) * invArea
                          val dPzWdy = (b0 * #z pa * invWa + b1 * #z pb * invWb + b2 * #z pc * invWc) * invArea
                          val (u1a, v1a) = #uv1 a val (u1b, v1b) = #uv1 b val (u1c, v1c) = #uv1 c
                          val (r0a, g0a, b0a, a0a) = #color a
                          val (r0b, g0b, b0b, a0b) = #color b
                          val (r0c, g0c, b0c, a0c) = #color c
                          val nFlip = if frontFace then 1.0 else ~1.0

                          fun shadeSample (sx : real, sy : real, sIdx : int,
                                           e0 : real, e1 : real, e2 : real) : unit =
                            let
                              val l0 = e0 * invArea
                              val l1 = e1 * invArea
                              val l2 = e2 * invArea
                              val ndcZ = l0 * ndcZa + l1 * ndcZb + l2 * ndcZc
                            in
                              if not (Real.isFinite ndcZ)
                                 orelse ndcZ < ~1.0 - 1.0e~6 orelse ndcZ > 1.0 + 1.0e~6 then ()
                              else if ndcZ >= RealArray.sub (depthBuf, sIdx) then ()
                              else
                                let
                                  val invW = l0 * invWa + l1 * invWb + l2 * invWc
                                  val w = 1.0 / Real.max (1.0e~12, invW)
                                  val w0 = l0 * invWa * w
                                  val w1 = l1 * invWb * w
                                  val w2 = l2 * invWc * w
                                  val px = w0 * #x pa + w1 * #x pb + w2 * #x pc
                                  val py = w0 * #y pa + w1 * #y pb + w2 * #y pc
                                  val pz = w0 * #z pa + w1 * #z pb + w2 * #z pc
                                  val worldP = Geom3d.pt3 (px, py, pz)
                                  val u0 = w0 * u0a + w1 * u0b + w2 * u0c
                                  val v0' = w0 * v0a + w1 * v0b + w2 * v0c
                                  val uv0 = (u0, v0')
                                  val uv1 = (w0 * u1a + w1 * u1b + w2 * u1c, w0 * v1a + w1 * v1b + w2 * v1c)
                                  val du0dx = (du0Wdx - u0 * dInvWdx) * w
                                  val du0dy = (du0Wdy - u0 * dInvWdy) * w
                                  val dv0dx = (dv0Wdx - v0' * dInvWdx) * w
                                  val dv0dy = (dv0Wdy - v0' * dInvWdy) * w
                                  val dpdx = Geom3d.vec3 (
                                    (dPxWdx - px * dInvWdx) * w,
                                    (dPyWdx - py * dInvWdx) * w,
                                    (dPzWdx - pz * dInvWdx) * w)
                                  val dpdy = Geom3d.vec3 (
                                    (dPxWdy - px * dInvWdy) * w,
                                    (dPyWdy - py * dInvWdy) * w,
                                    (dPzWdy - pz * dInvWdy) * w)
                                  val vCol = (
                                    w0 * r0a + w1 * r0b + w2 * r0c,
                                    w0 * g0a + w1 * g0b + w2 * g0c,
                                    w0 * b0a + w1 * b0b + w2 * b0c,
                                    w0 * a0a + w1 * a0b + w2 * a0c
                                  )
                                  val matVals = evalMaterialAt (
                                    mat, vCol, uv0, uv1, (du0dx, dv0dx), (du0dy, dv0dy),
                                    images, texCache, texturesOpt, samplersOpt)
                                  val alpha =
                                    case #alphaMode mat of
                                      MeshScene.AlphaOpaque => 1.0
                                    | MeshScene.AlphaMask cutoff =>
                                        if #alpha matVals < cutoff then ~1.0 else 1.0
                                    | MeshScene.AlphaBlend => #alpha matVals
                                in
                                  if alpha < 0.0 orelse (isBlend andalso alpha <= 0.0) then ()
                                  else
                                    let
                                      val nBase = safeNormalize3 (Geom3d.vec3 (
                                        nFlip * (w0 * #dx (#normal a) + w1 * #dx (#normal b) + w2 * #dx (#normal c)),
                                        nFlip * (w0 * #dy (#normal a) + w1 * #dy (#normal b) + w2 * #dy (#normal c)),
                                        nFlip * (w0 * #dz (#normal a) + w1 * #dz (#normal b) + w2 * #dz (#normal c))
                                      ), Geom3d.unitY)
                                      val tanOpt =
                                        case (#tangent a, #tangent b, #tangent c) of
                                          (SOME (ta, sgn), SOME (tb, _), SOME (tc, _)) =>
                                            let
                                              val tv = Geom3d.vec3 (
                                                w0 * #dx ta + w1 * #dx tb + w2 * #dx tc,
                                                w0 * #dy ta + w1 * #dy tb + w2 * #dy tc,
                                                w0 * #dz ta + w1 * #dz tb + w2 * #dz tc)
                                              val tNs = Geom3d.normSq3 tv
                                            in
                                              if not (Real.isFinite tNs) orelse tNs <= 1.0e~18 then NONE
                                              else SOME (Geom3d.normalize3 tv, sgn * nFlip)
                                            end
                                        | _ => NONE
                                      val cotanOpt = cotangentFrameFromDerivs (
                                        nBase, dpdx, dpdy, (du0dx, dv0dx), (du0dy, dv0dy))
                                      val nShading = applyNormalMap (
                                        mat, nBase, tanOpt, cotanOpt, uv0, uv1,
                                        (du0dx, dv0dx), (du0dy, dv0dy),
                                        images, texCache, texturesOpt, samplersOpt)
                                      val vDir =
                                        case #projection cam of
                                          Geom3d.Perspective _ => safeNormalize3 (Geom3d.diff3 (eyePos, worldP), Geom3d.unitZ)
                                        | _ => safeNormalize3 (Geom3d.diff3 (eyePos, #target cam), Geom3d.unitZ)
                                      val (outR, outG, outB) =
                                        case #mode cfg of
                                          RenderNormals =>
                                            (0.5 * #dx nShading + 0.5,
                                             0.5 * #dy nShading + 0.5,
                                             0.5 * #dz nShading + 0.5)
                                        | RenderUvChecker =>
                                            let
                                              val uS = if Real.isFinite u0 then u0 * 16.0 else 0.0
                                              val vS = if Real.isFinite v0' then v0' * 16.0 else 0.0
                                              val uOdd = Real.isFinite uS andalso (uS - 2.0 * Real.realFloor (0.5 * uS)) >= 1.0
                                              val vOdd = Real.isFinite vS andalso (vS - 2.0 * Real.realFloor (0.5 * vS)) >= 1.0
                                              val odd = (uOdd <> vOdd)
                                              val uTint = if Real.isFinite u0 then clamp01 (u0 - Real.realFloor u0) else 0.0
                                              val vTint = if Real.isFinite v0' then clamp01 (v0' - Real.realFloor v0') else 0.0
                                            in
                                              if odd then (0.18 + 0.25 * uTint, 0.20 + 0.25 * vTint, 0.26)
                                              else (0.78 + 0.20 * uTint, 0.78 + 0.20 * vTint, 0.76)
                                            end
                                        | RenderMatCap =>
                                            let
                                              val nView = safeNormalize3 (Geom3d.transformVec4 (viewMat, nShading), Geom3d.unitZ)
                                              val nx = #dx nView
                                              val ny = #dy nView
                                              val spec = Math.pow (Real.max (0.0, Geom3d.dot3 (nView, Geom3d.normalize3 (Geom3d.vec3 (0.35, 0.55, 0.75)))), 28.0)
                                              val rim = Math.pow (Real.max (0.0, 1.0 - Real.max (0.0, #dz nView)), 2.5)
                                              val baseL = 0.22 + 0.55 * clamp01 (0.5 * ny + 0.5) + 0.12 * nx
                                            in
                                              (clamp01 (0.85 * baseL + 0.65 * spec + 0.18 * rim),
                                               clamp01 (0.48 * baseL + 0.62 * spec + 0.20 * rim),
                                               clamp01 (0.38 * baseL + 0.58 * spec + 0.24 * rim))
                                            end
                                        | RenderDepth =>
                                            let
                                              val ez = w0 * #eyeZ a + w1 * #eyeZ b + w2 * #eyeZ c
                                              val d = 1.0 - clamp01 ((ez - camNear) * invDepthSpan)
                                            in
                                              (d, d, d)
                                            end
                                        | _ =>
                                            let
                                              val shaded =
                                                if #unlit mat then #baseColor matVals
                                                else
                                                  let
                                                    val ibl = evalIblLobe (
                                                      mat, #baseColor matVals, #metallic matVals,
                                                      #roughness matVals, #ao matVals,
                                                      nShading, vDir, sky, ground, envI, true)
                                                    val direct = List.foldl (fn (lgt, acc) =>
                                                      case lightContribution (lgt, worldP) of
                                                        NONE => acc
                                                      | SOME (lDir, lRad, _) =>
                                                          let
                                                            val brdf = evalBrdfLobe (
                                                              mat, #baseColor matVals, #metallic matVals,
                                                              #roughness matVals, nShading, vDir, lDir)
                                                          in
                                                            add3c (acc, mul3 (brdf, lRad))
                                                          end)
                                                      (0.0, 0.0, 0.0) lights
                                                  in
                                                    add3c (add3c (ibl, direct), #emissive matVals)
                                                  end
                                            in
                                              case #mode cfg of
                                                RenderWireframe =>
                                                  let
                                                    val dPx = Real.min (Real.abs e0 * invLen0,
                                                      Real.min (Real.abs e1 * invLen1, Real.abs e2 * invLen2))
                                                    val wire = 1.0 - smoothstep (0.0, 1.25, dPx)
                                                  in
                                                    mix3 (shaded, (0.04, 0.05, 0.07), wire)
                                                  end
                                              | _ => shaded
                                            end
                                      val cOff = 4 * sIdx
                                    in
                                      if isBlend then
                                        let
                                          val oma = 1.0 - alpha
                                          val dstR = RealArray.sub (colorBuf, cOff)
                                          val dstG = RealArray.sub (colorBuf, cOff + 1)
                                          val dstB = RealArray.sub (colorBuf, cOff + 2)
                                          val dstA = RealArray.sub (colorBuf, cOff + 3)
                                        in
                                          RealArray.update (colorBuf, cOff, outR * alpha + dstR * oma);
                                          RealArray.update (colorBuf, cOff + 1, outG * alpha + dstG * oma);
                                          RealArray.update (colorBuf, cOff + 2, outB * alpha + dstB * oma);
                                          RealArray.update (colorBuf, cOff + 3, alpha + dstA * oma)
                                        end
                                      else
                                        (RealArray.update (depthBuf, sIdx, ndcZ);
                                         RealArray.update (colorBuf, cOff, outR);
                                         RealArray.update (colorBuf, cOff + 1, outG);
                                         RealArray.update (colorBuf, cOff + 2, outB);
                                         RealArray.update (colorBuf, cOff + 3, 1.0))
                                    end
                                end
                            end

                          fun loopY py =
                            if py > maxY then ()
                            else
                              let
                                val rowBase = py * width
                                fun loopX px =
                                  if px > maxX then ()
                                  else
                                    let
                                      val pixBase = (rowBase + px) * ssCount
                                      fun loopS s =
                                        if s >= ssCount then ()
                                        else
                                          let
                                            val (ox, oy) = Vector.sub (ssOffsets, s)
                                            val sx = Real.fromInt px + ox
                                            val sy = Real.fromInt py + oy
                                            val e0 = a0 * sx + b0 * sy + c0
                                            val e1 = a1 * sx + b1 * sy + c1
                                            val e2 = a2 * sx + b2 * sy + c2
                                            val pass0 = e0 > 0.0 orelse (tl0 andalso e0 >= 0.0)
                                            val pass1 = e1 > 0.0 orelse (tl1 andalso e1 >= 0.0)
                                            val pass2 = e2 > 0.0 orelse (tl2 andalso e2 >= 0.0)
                                          in
                                            if pass0 andalso pass1 andalso pass2 then
                                              shadeSample (sx, sy, pixBase + s, e0, e1, e2)
                                            else ();
                                            loopS (s + 1)
                                          end
                                    in
                                      loopS 0;
                                      loopX (px + 1)
                                    end
                              in
                                loopX minX;
                                loopY (py + 1)
                              end
                        in
                          loopY minY
                        end
                    end
                end
            end
        in
          List.app drawClipped clipped
        end

      val () = List.app (rasterTri false) opaqueTris
      val () = List.app (rasterTri true) blendTris
    in
      resolveRasterBuffer (width, height, ssCount, colorBuf, #background cfg,
        #tonemap cfg, #exposure cfg, #hdrOutput cfg, isDiag)
    end

  fun rasterizeMesh (cfg : raster_config)
                    ({mesh, material, images} : {
                      mesh : Mesh.t,
                      material : MeshScene.pbr_material,
                      images : Image.t option vector
                    }) : Image.t =
    rasterizeDraws (cfg, [(mesh, Vector.fromList [material])], [], images, NONE, NONE)

  fun collectSceneDraws (sc : MeshScene.scene, pose : MeshScene.pose)
      : (Mesh.t * MeshScene.pbr_material vector) list =
    let
      val mats = #materials sc
      val nodes = #nodes sc
      val nNodes = Vector.length nodes
      val meshes = #meshes sc
      val nMeshes = Vector.length meshes
      val skins = #skins sc
      val nSkins = Vector.length skins
      val worlds = #worldTransforms pose
      val nWorlds = Vector.length worlds
      val poseMorphs = #morphWeights pose
      val nMorphs = Vector.length poseMorphs
      val visited = Array.array (nNodes, false)
      fun visit (u, acc) =
        if u < 0 orelse u >= nNodes orelse Array.sub (visited, u) then acc
        else
          let
            val () = Array.update (visited, u, true)
            val node = Vector.sub (nodes, u)
            val acc1 =
              case #meshIndex node of
                NONE => acc
              | SOME mi =>
                  if mi < 0 orelse mi >= nMeshes then acc
                  else
                    let
                      val baseM = Vector.sub (meshes, mi)
                      val mw = if u < nMorphs then Vector.sub (poseMorphs, u) else #morphWeights node
                    in
                      case #skinIndex node of
                        SOME si =>
                          if si >= 0 andalso si < nSkins then
                            let
                              val sk = Vector.sub (skins, si)
                              val posed = MeshScene.evaluateSkin {
                                mesh = baseM, skin = SOME sk, pose = pose, morphWeights = mw
                              }
                            in
                              case #instanceTransforms node of
                                NONE => (posed, mats) :: acc
                              | SOME insts =>
                                  Vector.foldl (fn (im, a) => (Mesh.transform (im, posed), mats) :: a) acc insts
                            end
                          else acc
                      | NONE =>
                          let
                            val morphed =
                              case mw of
                                NONE => baseM
                              | SOME _ =>
                                  MeshScene.evaluateSkin {
                                    mesh = baseM, skin = NONE, pose = pose, morphWeights = mw
                                  }
                            val wm = if u < nWorlds then Vector.sub (worlds, u) else Geom3d.identity4
                          in
                            case #instanceTransforms node of
                              NONE => (Mesh.transform (wm, morphed), mats) :: acc
                            | SOME insts =>
                                Vector.foldl (fn (im, a) =>
                                  (Mesh.transform (Geom3d.mul4 (wm, im), morphed), mats) :: a) acc insts
                          end
                    end
            val children = #children node
            val nC = Vector.length children
            fun lp (k, a) =
              if k >= nC then a
              else lp (k + 1, visit (Vector.sub (children, k), a))
          in
            lp (0, acc1)
          end
      val revDraws = Vector.foldl (fn (r, acc) => visit (r, acc)) [] (#roots sc)
    in
      List.rev revDraws
    end

  fun rasterizeScene (cfg : raster_config)
                     ({scene, pose, images} : {
                       scene : MeshScene.scene,
                       pose : MeshScene.pose,
                       images : Image.t option vector
                     }) : Image.t =
    let
      val draws = collectSceneDraws (scene, pose)
      val lights = extractSceneLights (scene, pose)
    in
      rasterizeDraws (cfg, draws, lights, images, SOME (#textures scene), SOME (#samplers scene))
    end

  (* ---- Deterministic BVH ray tracer ---- *)

  type rt_instance = {
    bvh : MeshBvh.t,
    localToWorld : Geom3d.mat4,
    worldToLocal : Geom3d.mat4,
    normalMat : Geom3d.mat4,
    flipSign : bool,
    mats : MeshScene.pbr_material vector
  }

  type rt_hit = {
    inst : rt_instance,
    bvhHit : MeshBvh.ray_hit,
    worldPoint : Geom3d.point3,
    worldGeomNormal : Geom3d.vec3,
    worldShadingNormal : Geom3d.vec3,
    frontFace : bool,
    mat : MeshScene.pbr_material
  }

  fun triTangentFrame (m : Mesh.t, triIdx : int, w : real, u : real, v : real,
                       nWorld : Geom3d.vec3, inst : rt_instance)
      : (Geom3d.vec3 * real) option * (Geom3d.vec3 * Geom3d.vec3) option =
    let
      val (i0, i1, i2) = Mesh.triangleIndices (m, triIdx)
      val flipSgn = if #flipSign inst then ~1.0 else 1.0
      val tanOpt =
        case Mesh.tangents m of
          NONE => NONE
        | SOME ts =>
            let
              val tx = w * RealVector.sub (ts, 4 * i0) + u * RealVector.sub (ts, 4 * i1) + v * RealVector.sub (ts, 4 * i2)
              val ty = w * RealVector.sub (ts, 4 * i0 + 1) + u * RealVector.sub (ts, 4 * i1 + 1) + v * RealVector.sub (ts, 4 * i2 + 1)
              val tz = w * RealVector.sub (ts, 4 * i0 + 2) + u * RealVector.sub (ts, 4 * i1 + 2) + v * RealVector.sub (ts, 4 * i2 + 2)
              val sgn = RealVector.sub (ts, 4 * i0 + 3) * flipSgn
              val tW = Geom3d.transformVec4 (#localToWorld inst, Geom3d.vec3 (tx, ty, tz))
            in
              if Geom3d.normSq3 tW <= 1.0e~18 then NONE
              else SOME (Geom3d.normalize3 tW, sgn)
            end
      val cotanOpt =
        case Mesh.texcoords0 m of
          NONE => NONE
        | SOME uvs =>
            let
              val (p0, p1, p2) = Mesh.trianglePositions (m, triIdx)
              val wp0 = Geom3d.transformPoint4 (#localToWorld inst, p0)
              val wp1 = Geom3d.transformPoint4 (#localToWorld inst, p1)
              val wp2 = Geom3d.transformPoint4 (#localToWorld inst, p2)
              val e1 = Geom3d.diff3 (wp1, wp0)
              val e2 = Geom3d.diff3 (wp2, wp0)
              val du1 = RealVector.sub (uvs, 2 * i1) - RealVector.sub (uvs, 2 * i0)
              val dv1 = RealVector.sub (uvs, 2 * i1 + 1) - RealVector.sub (uvs, 2 * i0 + 1)
              val du2 = RealVector.sub (uvs, 2 * i2) - RealVector.sub (uvs, 2 * i0)
              val dv2 = RealVector.sub (uvs, 2 * i2 + 1) - RealVector.sub (uvs, 2 * i0 + 1)
              val det = du1 * dv2 - du2 * dv1
            in
              if Real.abs det <= 1.0e~18 orelse not (Real.isFinite det) then NONE
              else
                let
                  val invD = 1.0 / det
                  val tRaw = Geom3d.scale3 (invD,
                    Geom3d.subVec3 (Geom3d.scale3 (dv2, e1), Geom3d.scale3 (dv1, e2)))
                  val bRaw = Geom3d.scale3 (invD,
                    Geom3d.subVec3 (Geom3d.scale3 (du1, e2), Geom3d.scale3 (du2, e1)))
                  val tOrtho = Geom3d.subVec3 (tRaw, Geom3d.scale3 (Geom3d.dot3 (nWorld, tRaw), nWorld))
                in
                  if Geom3d.normSq3 tOrtho <= 1.0e~18 then NONE
                  else
                    let
                      val tUnit = Geom3d.normalize3 tOrtho
                      val sgn = if Geom3d.dot3 (Geom3d.cross3 (nWorld, tUnit), bRaw) < 0.0 then ~1.0 else 1.0
                      val bUnit = Geom3d.scale3 (sgn, Geom3d.cross3 (nWorld, tUnit))
                    in
                      SOME (tUnit, bUnit)
                    end
                end
            end
    in
      (tanOpt, cotanOpt)
    end

  fun triVertexAttrs (m : Mesh.t, triIdx : int, w : real, u : real, v : real) =
    let
      val (i0, i1, i2) = Mesh.triangleIndices (m, triIdx)
      val uv0 =
        case Mesh.texcoords0 m of
          NONE => (0.0, 0.0)
        | SOME uvs =>
            (w * RealVector.sub (uvs, 2 * i0) + u * RealVector.sub (uvs, 2 * i1) + v * RealVector.sub (uvs, 2 * i2),
             w * RealVector.sub (uvs, 2 * i0 + 1) + u * RealVector.sub (uvs, 2 * i1 + 1) + v * RealVector.sub (uvs, 2 * i2 + 1))
      val uv1 =
        case Mesh.texcoords1 m of
          NONE => uv0
        | SOME uvs =>
            (w * RealVector.sub (uvs, 2 * i0) + u * RealVector.sub (uvs, 2 * i1) + v * RealVector.sub (uvs, 2 * i2),
             w * RealVector.sub (uvs, 2 * i0 + 1) + u * RealVector.sub (uvs, 2 * i1 + 1) + v * RealVector.sub (uvs, 2 * i2 + 1))
      val col =
        case Mesh.colors m of
          NONE => (1.0, 1.0, 1.0, 1.0)
        | SOME cs =>
            (w * RealVector.sub (cs, 4 * i0) + u * RealVector.sub (cs, 4 * i1) + v * RealVector.sub (cs, 4 * i2),
             w * RealVector.sub (cs, 4 * i0 + 1) + u * RealVector.sub (cs, 4 * i1 + 1) + v * RealVector.sub (cs, 4 * i2 + 1),
             w * RealVector.sub (cs, 4 * i0 + 2) + u * RealVector.sub (cs, 4 * i1 + 2) + v * RealVector.sub (cs, 4 * i2 + 2),
             w * RealVector.sub (cs, 4 * i0 + 3) + u * RealVector.sub (cs, 4 * i1 + 3) + v * RealVector.sub (cs, 4 * i2 + 3))
    in
      (uv0, uv1, col)
    end

  fun hitMaterial (mats : MeshScene.pbr_material vector, m : Mesh.t, triIdx : int) : MeshScene.pbr_material =
    let val nM = Vector.length mats
    in
      case Mesh.materialIds m of
        NONE => if nM > 0 then Vector.sub (mats, 0) else MeshScene.defaultMaterial
      | SOME mids =>
          let val mid = Vector.sub (mids, triIdx)
          in
            if mid >= 0 andalso mid < nM then Vector.sub (mats, mid)
            else if nM > 0 then Vector.sub (mats, 0)
            else MeshScene.defaultMaterial
          end
    end

  fun sceneRayCast (instances : rt_instance list, ray : Geom3d.ray3, tMin : real, tMax : real)
      : rt_hit option =
    let
      fun loop ([], _, best) = best
        | loop (inst :: rest, bt, best) =
            let
              val localRay : Geom3d.ray3 = {
                origin = Geom3d.transformPoint4 (#worldToLocal inst, #origin ray),
                dir = Geom3d.transformVec4 (#worldToLocal inst, #dir ray)
              }
            in
              case MeshBvh.rayCast {
                     ray = localRay, tMin = tMin, tMax = bt, cullBackface = false
                   } (#bvh inst) of
                NONE => loop (rest, bt, best)
              | SOME bh =>
                  let
                    val t = #t bh
                  in
                    if t < bt then
                      let
                        val m = MeshBvh.mesh (#bvh inst)
                        val mat = hitMaterial (#mats inst, m, #triIndex bh)
                        val gnRaw = Geom3d.transformVec4 (#normalMat inst, #geometricNormal bh)
                        val snRaw = Geom3d.transformVec4 (#normalMat inst, #shadingNormal bh)
                        val gn = safeNormalize3 (gnRaw, Geom3d.unitY)
                        val sn = safeNormalize3 (snRaw, gn)
                        val wp = Geom3d.add3 (#origin ray, Geom3d.scale3 (t, #dir ray))
                        val ff = Geom3d.dot3 (#dir ray, gn) < 0.0
                        val h : rt_hit = {
                          inst = inst,
                          bvhHit = bh,
                          worldPoint = wp,
                          worldGeomNormal = gn,
                          worldShadingNormal = sn,
                          frontFace = ff,
                          mat = mat
                        }
                      in
                        loop (rest, t, SOME h)
                      end
                    else loop (rest, bt, best)
                  end
            end
    in
      loop (instances, tMax, NONE)
    end

  fun sceneRayAnyHit (instances : rt_instance list, ray : Geom3d.ray3, tMin : real, tMax : real) : bool =
    let
      fun loop [] = false
        | loop (inst :: rest) =
            let
              val localRay : Geom3d.ray3 = {
                origin = Geom3d.transformPoint4 (#worldToLocal inst, #origin ray),
                dir = Geom3d.transformVec4 (#worldToLocal inst, #dir ray)
              }
            in
              if MeshBvh.rayAnyHit {
                   ray = localRay, tMin = tMin, tMax = tMax, cullBackface = false
                 } (#bvh inst) then true
              else loop rest
            end
    in
      loop instances
    end

  (* Heitz (2018) GGX VNDF importance sampling returning half-vector H in world space. *)
  fun sampleGgxVndf (vLocal : Geom3d.vec3, alpha : real, u1 : real, u2 : real) : Geom3d.vec3 =
    let
      val vh = Geom3d.normalize3 (Geom3d.vec3 (alpha * #dx vLocal, alpha * #dy vLocal, #dz vLocal))
      val lensq = #dx vh * #dx vh + #dy vh * #dy vh
      val t1 =
        if lensq > 1.0e~12 then
          let val invL = 1.0 / Math.sqrt lensq
          in Geom3d.vec3 (~(#dy vh) * invL, #dx vh * invL, 0.0) end
        else Geom3d.unitX
      val t2 = Geom3d.cross3 (vh, t1)
      val r = Math.sqrt (clamp01 u1)
      val phi = twoPi * u2
      val p1 = r * Math.cos phi
      val p2Raw = r * Math.sin phi
      val s = 0.5 * (1.0 + #dz vh)
      val p2 = (1.0 - s) * Math.sqrt (Real.max (0.0, 1.0 - p1 * p1)) + s * p2Raw
      val pz = Math.sqrt (Real.max (0.0, 1.0 - p1 * p1 - p2 * p2))
      val nh = Geom3d.addVec3 (
        Geom3d.scale3 (p1, t1),
        Geom3d.addVec3 (Geom3d.scale3 (p2, t2), Geom3d.scale3 (pz, vh)))
    in
      Geom3d.normalize3 (Geom3d.vec3 (alpha * #dx nh, alpha * #dy nh, Real.max (1.0e~6, #dz nh)))
    end

  fun g1Ggx (nDotX : real, alpha : real) : real =
    let val a2 = alpha * alpha
    in 2.0 * nDotX / Real.max (1.0e~12, nDotX + Math.sqrt (a2 + (1.0 - a2) * nDotX * nDotX)) end

  fun rayTraceWithInstances (cfg : raytrace_config,
                             instances : rt_instance list,
                             lights : scene_light list,
                             images : Image.t option vector,
                             texturesOpt : MeshScene.texture_slot vector option,
                             samplersOpt : MeshScene.sampler vector option) : Image.t =
    let
      val (_, vpMat) = validateRaytraceConfig cfg
      val width = #width cfg
      val height = #height cfg
      val fW = Real.fromInt width
      val fH = Real.fromInt height
      val spp = #samplesPerPixel cfg
      val maxBounces = Int.min (#maxBounces cfg, 64)
      val aoSamples = #aoSamples cfg
      val aoRadius = Real.max (0.0, #aoRadius cfg)
      val shadowRadius = Real.max (0.0, #softShadowRadius cfg)
      val invVpOpt = Geom3d.invert4 vpMat
      val sky = let val (r, g, b, _) = colorToLinearRgb (#skyColor cfg) in (r, g, b) end
      val ground = let val (r, g, b, _) = colorToLinearRgb (#groundColor cfg) in (r, g, b) end
      val envI = Real.max (0.0, #envIntensity cfg)
      val bgLin = colorToLinearRgb (#background cfg)
      val bgSrgb = colorToSrgb (#background cfg)
      val texCache = makeImageCache images
      val exposure = #exposure cfg
      val hdrOutput = #hdrOutput cfg
      val tm = #tonemap cfg
      val lay = if hdrOutput then Image.Float32x4 else Image.Rgba8
      val cs = if hdrOutput then Image.LinearSRgb else Image.SRgb

      fun primaryRay (sx : real, sy : real) : Geom3d.ray3 option =
        case invVpOpt of
          NONE => NONE
        | SOME invVp =>
            let
              val ndcX = 2.0 * sx / fW - 1.0
              val ndcY = 1.0 - 2.0 * sy / fH
              val (nx, ny, nz, nw) = Geom3d.transformHomogeneous4 (invVp, Geom3d.pt3 (ndcX, ndcY, ~1.0))
              val (fx, fy, fz, fw) = Geom3d.transformHomogeneous4 (invVp, Geom3d.pt3 (ndcX, ndcY, 1.0))
            in
              if Real.abs nw <= 1.0e~12 orelse Real.abs fw <= 1.0e~12 then NONE
              else
                let
                  val pNear = Geom3d.pt3 (nx / nw, ny / nw, nz / nw)
                  val pFar = Geom3d.pt3 (fx / fw, fy / fw, fz / fw)
                  val d = Geom3d.diff3 (pFar, pNear)
                  val len = Geom3d.norm3 d
                in
                  if len <= 1.0e~12 then NONE
                  else SOME {origin = pNear, dir = Geom3d.scale3 (1.0 / len, d)}
                end
            end

      fun traceRay (ray : Geom3d.ray3, bounce : int, rng : Random.gen, depthTrans : int)
          : (rgba * bool * Random.gen) =
        case sceneRayCast (instances, ray, 1.0e~5, Real.posInf) of
          NONE =>
            if bounce = 0 then ((#1 bgLin, #2 bgLin, #3 bgLin, #4 bgLin), false, rng)
            else
              let val (er, eg, eb) = evalEnvDir (sky, ground, envI, #dir ray)
              in ((er, eg, eb, 1.0), true, rng) end
        | SOME hit =>
            let
              val m = MeshBvh.mesh (#bvh (#inst hit))
              val bh = #bvhHit hit
              val mat = #mat hit
              val u = #u bh
              val v = #v bh
              val w = 1.0 - u - v
              val (uv0, uv1, vCol) = triVertexAttrs (m, #triIndex bh, w, u, v)
              val matVals = evalMaterialAt (
                mat, vCol, uv0, uv1, (0.0, 0.0), (0.0, 0.0),
                images, texCache, texturesOpt, samplersOpt)
              val alphaOpt =
                case #alphaMode mat of
                  MeshScene.AlphaOpaque => SOME 1.0
                | MeshScene.AlphaMask cutoff =>
                    if #alpha matVals < cutoff then NONE else SOME 1.0
                | MeshScene.AlphaBlend => SOME (#alpha matVals)
            in
              case alphaOpt of
                NONE =>
                  if depthTrans >= 16 then
                    if bounce = 0 then ((#1 bgLin, #2 bgLin, #3 bgLin, #4 bgLin), false, rng)
                    else
                      let val (er, eg, eb) = evalEnvDir (sky, ground, envI, #dir ray)
                      in ((er, eg, eb, 1.0), true, rng) end
                  else
                    let
                      val wp = #worldPoint hit
                      val stepBias =
                        Real.max (1.0e~5,
                          1.0e~7 * Real.max (Real.abs (#x wp), Real.max (Real.abs (#y wp), Real.abs (#z wp))))
                      val nextOrig = Geom3d.add3 (wp, Geom3d.scale3 (stepBias, #dir ray))
                    in
                      traceRay ({origin = nextOrig, dir = #dir ray}, bounce, rng, depthTrans + 1)
                    end
              | SOME alpha =>
                  let
                    val wp = #worldPoint hit
                    val nFlip = if #frontFace hit then 1.0 else ~1.0
                    val gn = Geom3d.scale3 (nFlip, #worldGeomNormal hit)
                    val snBase = Geom3d.scale3 (nFlip, #worldShadingNormal hit)
                    val (tanOpt, cotanOpt) = triTangentFrame (m, #triIndex bh, w, u, v, snBase, #inst hit)
                    val n = applyNormalMap (
                      mat, snBase, tanOpt, cotanOpt, uv0, uv1, (0.0, 0.0), (0.0, 0.0),
                      images, texCache, texturesOpt, samplersOpt)
                    val n = if Geom3d.dot3 (n, gn) < 0.0 then snBase else n
                    val vDir = Geom3d.negVec3 (#dir ray)
                    val (tAxis, bAxis) = buildBasis n
                    val rayBias =
                      Real.max (1.0e~4,
                        1.0e~7 * Real.max (Real.abs (#x wp), Real.max (Real.abs (#y wp), Real.abs (#z wp))))
                    val epsOrig = Geom3d.add3 (wp, Geom3d.scale3 (rayBias, gn))
                    val (radHit, rng1) =
                      if #unlit mat then (#baseColor matVals, rng)
                      else
                        let
                          (* Ambient occlusion *)
                          val (aoFactor, rngAo) =
                            if bounce > 0 orelse aoSamples <= 0 orelse aoRadius <= 0.0 then (1.0, rng)
                            else
                              let
                                fun sampleAo (k, occ, g) =
                                  if k >= aoSamples then (1.0 - Real.fromInt occ / Real.fromInt aoSamples, g)
                                  else
                                    let
                                      val (r1, g1) = Random.real g
                                      val (r2, g2) = Random.real g1
                                      val rad = Math.sqrt r1
                                      val phi = twoPi * r2
                                      val lx = rad * Math.cos phi
                                      val ly = rad * Math.sin phi
                                      val lz = Math.sqrt (Real.max (0.0, 1.0 - r1))
                                      val dir = Geom3d.normalize3 (Geom3d.addVec3 (
                                        Geom3d.scale3 (lx, tAxis),
                                        Geom3d.addVec3 (Geom3d.scale3 (ly, bAxis), Geom3d.scale3 (lz, n))))
                                      val hitAny = sceneRayAnyHit (instances, {origin = epsOrig, dir = dir}, 1.0e~5, aoRadius)
                                    in
                                      sampleAo (k + 1, if hitAny then occ + 1 else occ, g2)
                                    end
                              in
                                sampleAo (0, 0, rng)
                              end

                          (* Direct punctual lights + soft shadow rays *)
                          val (directRad, rngLit) =
                            List.foldl (fn (lgt, (acc, g)) =>
                              case lightContribution (lgt, wp) of
                                NONE => (acc, g)
                              | SOME (lDir, lRad, lDist) =>
                                  let
                                    val nDotL = Geom3d.dot3 (n, lDir)
                                  in
                                    if nDotL <= 0.0 then (acc, g)
                                    else
                                      let
                                        val (shadowDir, shadowMaxT, g') =
                                          if shadowRadius <= 0.0 then (lDir, lDist, g)
                                          else
                                            let
                                              val (u1, g1) = Random.real g
                                              val (u2, g2) = Random.real g1
                                              val (lt, lb) = buildBasis lDir
                                              val jr = shadowRadius * Math.sqrt u1
                                              val jphi = twoPi * u2
                                              val offset = Geom3d.addVec3 (
                                                Geom3d.scale3 (jr * Math.cos jphi, lt),
                                                Geom3d.scale3 (jr * Math.sin jphi, lb))
                                              val sDir =
                                                if Real.isFinite lDist then
                                                  let val tgt = Geom3d.add3 (wp, Geom3d.addVec3 (Geom3d.scale3 (lDist, lDir), offset))
                                                  in Geom3d.normalize3 (Geom3d.diff3 (tgt, wp)) end
                                                else Geom3d.normalize3 (Geom3d.addVec3 (lDir, offset))
                                            in
                                              (sDir, lDist, g2)
                                            end
                                        val occluded =
                                          if Geom3d.dot3 (gn, shadowDir) <= 0.0 then true
                                          else sceneRayAnyHit (instances, {origin = epsOrig, dir = shadowDir}, 1.0e~5, shadowMaxT - 1.0e~4)
                                      in
                                        if occluded then (acc, g')
                                        else
                                          let
                                            val brdf = evalBrdfLobe (
                                              mat, #baseColor matVals, #metallic matVals,
                                              #roughness matVals, n, vDir, lDir)
                                          in
                                            (add3c (acc, mul3 (brdf, lRad)), g')
                                          end
                                      end
                                  end)
                              ((0.0, 0.0, 0.0), rngAo) lights

                          val traceRefl = bounce < maxBounces
                          val (radLitAndIbl, rngRefl) =
                            if not traceRefl then
                              let
                                val ibl = evalIblLobe (
                                  mat, #baseColor matVals, #metallic matVals,
                                  #roughness matVals, #ao matVals * aoFactor,
                                  n, vDir, sky, ground, envI, true)
                              in
                                (add3c (ibl, directRad), rngLit)
                              end
                            else
                              let
                                val (u1, g1) = Random.real rngLit
                                val (u2, g2) = Random.real g1
                                val rough = #roughness matVals
                                val alphaR = Real.max (1.0e~4, rough * rough)
                                val vLocal = Geom3d.vec3 (
                                  Geom3d.dot3 (vDir, tAxis),
                                  Geom3d.dot3 (vDir, bAxis),
                                  Real.max (1.0e~4, Geom3d.dot3 (vDir, n)))
                                val hLocal = sampleGgxVndf (vLocal, alphaR, u1, u2)
                                val hWorld = Geom3d.normalize3 (Geom3d.addVec3 (
                                  Geom3d.scale3 (#dx hLocal, tAxis),
                                  Geom3d.addVec3 (Geom3d.scale3 (#dy hLocal, bAxis), Geom3d.scale3 (#dz hLocal, n))))
                                val lRefl = Geom3d.normalize3 (vreflect (Geom3d.negVec3 vDir, hWorld))
                                val nDotL = Geom3d.dot3 (n, lRefl)
                                val (fReflEff, reflRgb, g3) =
                                  if nDotL <= 0.0 then ((0.0, 0.0, 0.0), (0.0, 0.0, 0.0), g2)
                                  else
                                    let
                                      val vDotH = Real.max (0.0, Geom3d.dot3 (vDir, hWorld))
                                      val ior = safeIor (#ior mat)
                                      val f0DielectricScalar =
                                        let val t = (ior - 1.0) / (ior + 1.0)
                                        in t * t end
                                      val specFactor = clamp01 (#specularFactor mat)
                                      val (sr, sg, sb) = #specularColorFactor mat
                                      val dielectricF0 = (
                                        clamp01 (f0DielectricScalar * specFactor * clamp01 sr),
                                        clamp01 (f0DielectricScalar * specFactor * clamp01 sg),
                                        clamp01 (f0DielectricScalar * specFactor * clamp01 sb)
                                      )
                                      val f0 = mix3 (dielectricF0, #baseColor matVals, #metallic matVals)
                                      val f90 = mix (specFactor, 1.0, #metallic matVals)
                                      val fresnel = fSchlick3 (f0, f90, vDotH)
                                      val g1Val = clamp01 (g1Ggx (nDotL, alphaR))
                                      val fEff = (
                                        clamp01 (#1 fresnel * g1Val),
                                        clamp01 (#2 fresnel * g1Val),
                                        clamp01 (#3 fresnel * g1Val)
                                      )
                                      val ((rr, rg, rb, _), _, gNext) =
                                        traceRay ({origin = epsOrig, dir = lRefl}, bounce + 1, g2, 0)
                                    in
                                      (fEff, (rr, rg, rb), gNext)
                                    end
                                val effAo = #ao matVals * aoFactor
                                val cDiff = scale3 (
                                  (1.0 - #metallic matVals) * (1.0 - clamp01 (#transmissionFactor mat)),
                                  #baseColor matVals)
                                val irr = evalEnvDiffuseIrr (sky, ground, envI, n)
                                val kd = (1.0 - #1 fReflEff, 1.0 - #2 fReflEff, 1.0 - #3 fReflEff)
                                val iblDiff = scale3 (effAo, mul3 (mul3 (kd, cDiff), irr))
                                val iblSpec = scale3 (effAo, mul3 (fReflEff, reflRgb))
                                val iblBase = add3c (iblDiff, iblSpec)
                                val nDotV = Real.max (1.0e~4, Geom3d.dot3 (n, vDir))
                                val cf = clamp01 (#clearcoatFactor mat)
                                val afterClearcoat =
                                  if cf <= 0.0 then iblBase
                                  else
                                    let
                                      val ccR = clamp01 (#clearcoatRoughnessFactor mat)
                                      val (ccS, ccB) = envBrdfApprox (nDotV, ccR)
                                      val fCc = clamp01 (cf * (0.04 * ccS + ccB))
                                      val reflDir = Geom3d.normalize3 (vreflect (Geom3d.negVec3 vDir, n))
                                      val ccDir = Geom3d.normalize3 (Geom3d.addVec3 (
                                        Geom3d.scale3 (1.0 - ccR * ccR, reflDir),
                                        Geom3d.scale3 (ccR * ccR, n)))
                                      val ccEnv = evalEnvDir (sky, ground, envI, ccDir)
                                      val ccSpec = scale3 (fCc * effAo, ccEnv)
                                    in
                                      add3c (scale3 (1.0 - fCc, iblBase), ccSpec)
                                    end
                                val (shr, shg, shb) = #sheenColorFactor mat
                                val sheenCol = (clamp01 shr, clamp01 shg, clamp01 shb)
                                val sheenMax = max3 sheenCol
                                val totalIbl =
                                  if sheenMax <= 0.0 then afterClearcoat
                                  else
                                    let
                                      val shR = clamp01 (#sheenRoughnessFactor mat)
                                      val shE = sheenAlbedoScale (nDotV, shR)
                                      val shAtten = clamp01 (1.0 - sheenMax * shE)
                                      val shIbl = scale3 (shE * effAo, mul3 (sheenCol, irr))
                                    in
                                      add3c (scale3 (shAtten, afterClearcoat), shIbl)
                                    end
                              in
                                (add3c (totalIbl, directRad), g3)
                              end
                        in
                          (add3c (radLitAndIbl, #emissive matVals), rngRefl)
                        end
                  in
                    if alpha >= 1.0 - 1.0e~6 orelse depthTrans >= 16 then
                      ((#1 radHit, #2 radHit, #3 radHit, 1.0), true, rng1)
                    else
                      let
                        val nextOrig = Geom3d.add3 (wp, Geom3d.scale3 (rayBias, #dir ray))
                        val ((br, bg, bb, ba), hitBehind, rng2) =
                          traceRay ({origin = nextOrig, dir = #dir ray}, bounce, rng1, depthTrans + 1)
                        val oma = 1.0 - alpha
                        val outA = alpha + ba * oma
                        val pr = #1 radHit * alpha + br * ba * oma
                        val pg = #2 radHit * alpha + bg * ba * oma
                        val pb = #3 radHit * alpha + bb * ba * oma
                      in
                        if outA > 1.0e~9 then
                          ((pr / outA, pg / outA, pb / outA, outA), true orelse hitBehind, rng2)
                        else ((0.0, 0.0, 0.0, 0.0), hitBehind, rng2)
                      end
                  end
            end

      val invSpp = 1.0 / Real.fromInt spp
      val baseSeed = #seed cfg
    in
      Image.Buffer.withBuffer {
        width = width,
        height = height,
        layout = lay,
        colorSpace = cs,
        alpha = Image.Unassociated
      } (fn buf =>
        let
          fun loopY py =
            if py >= height then ()
            else
              let
                fun loopX px =
                  if px >= width then ()
                  else
                    let
                      val pixSeed = Random.hash (baseSeed + Word64.fromInt (py * width + px + 1))
                      val initRng = Random.fromSeed pixSeed
                      fun loopS (s, sr, sg, sb, sa, hitAny, g) =
                        if s >= spp then (sr * invSpp, sg * invSpp, sb * invSpp, sa * invSpp, hitAny)
                        else
                          let
                            val (jx, jy, g1) =
                              if spp = 1 then (0.5, 0.5, g)
                              else
                                let
                                  val (rx, gA) = Random.real g
                                  val (ry, gB) = Random.real gA
                                in
                                  (rx, ry, gB)
                                end
                            val sx = Real.fromInt px + jx
                            val sy = Real.fromInt py + jy
                          in
                            case primaryRay (sx, sy) of
                              NONE => loopS (s + 1, sr, sg, sb, sa, hitAny, g1)
                            | SOME r =>
                                let
                                  val ((cr, cg, cb, ca), didHit, g2) = traceRay (r, 0, g1, 0)
                                in
                                  loopS (s + 1, sr + cr * ca, sg + cg * ca, sb + cb * ca, sa + ca,
                                         hitAny orelse didHit, g2)
                                end
                          end
                      val (pr, pg, pb, pa, hitAny) = loopS (0, 0.0, 0.0, 0.0, 0.0, false, initRng)
                    in
                      if not hitAny then
                        if hdrOutput then
                          Image.Buffer.setChannelsF64 (buf, px, py, bgLin)
                        else
                          Image.Buffer.setChannelsF64 (buf, px, py, bgSrgb)
                      else
                        let
                          val outA = clamp01 pa
                          val (fgR, fgG, fgB) =
                            if outA > 1.0e~9 then (pr / outA, pg / outA, pb / outA)
                            else (0.0, 0.0, 0.0)
                        in
                          if hdrOutput then
                            Image.Buffer.setChannelsF64 (buf, px, py, (
                              Real.max (0.0, fgR * exposure),
                              Real.max (0.0, fgG * exposure),
                              Real.max (0.0, fgB * exposure),
                              outA))
                          else
                            let
                              val (tr, tg, tb) = applyTonemap (tm, exposure) (fgR, fgG, fgB)
                              val (sr, sg, sb) = (linearCompToSrgb tr, linearCompToSrgb tg, linearCompToSrgb tb)
                              val (br, bg, bb, ba) = bgSrgb
                              val oma = 1.0 - outA
                              val totA = outA + ba * oma
                            in
                              if totA > 1.0e~9 then
                                Image.Buffer.setChannelsF64 (buf, px, py, (
                                  (sr * outA + br * ba * oma) / totA,
                                  (sg * outA + bg * ba * oma) / totA,
                                  (sb * outA + bb * ba * oma) / totA,
                                  totA))
                              else
                                Image.Buffer.setChannelsF64 (buf, px, py, (0.0, 0.0, 0.0, 0.0))
                            end
                        end;
                      loopX (px + 1)
                    end
              in
                loopX 0;
                loopY (py + 1)
              end
        in
          loopY 0
        end)
    end

  fun rayTraceMesh (cfg : raytrace_config)
                   ({bvh, material, images} : {
                     bvh : MeshBvh.t,
                     material : MeshScene.pbr_material,
                     images : Image.t option vector
                   }) : Image.t =
    let
      val inst : rt_instance = {
        bvh = bvh,
        localToWorld = Geom3d.identity4,
        worldToLocal = Geom3d.identity4,
        normalMat = Geom3d.identity4,
        flipSign = false,
        mats = Vector.fromList [material]
      }
    in
      rayTraceWithInstances (cfg, [inst], [], images, NONE, NONE)
    end

  fun makeRtInstance (bvh : MeshBvh.t, localToWorld : Geom3d.mat4, mats : MeshScene.pbr_material vector)
      : rt_instance option =
    if Mesh.triangleCount (MeshBvh.mesh bvh) = 0 then NONE
    else
      case Geom3d.invert4 localToWorld of
        NONE => NONE
      | SOME w2l =>
          let
            val nMat = Option.getOpt (Geom3d.normalMatrix4 localToWorld, localToWorld)
            val flip = Geom3d.det4 localToWorld < 0.0
          in
            SOME {
              bvh = bvh,
              localToWorld = localToWorld,
              worldToLocal = w2l,
              normalMat = nMat,
              flipSign = flip,
              mats = mats
            }
          end

  fun rayTraceScene (cfg : raytrace_config)
                    ({scene, pose, images} : {
                      scene : MeshScene.scene,
                      pose : MeshScene.pose,
                      images : Image.t option vector
                    }) : Image.t =
    let
      val mats = #materials scene
      val nodes = #nodes scene
      val nNodes = Vector.length nodes
      val meshes = #meshes scene
      val nMeshes = Vector.length meshes
      val skins = #skins scene
      val nSkins = Vector.length skins
      val worlds = #worldTransforms pose
      val nWorlds = Vector.length worlds
      val poseMorphs = #morphWeights pose
      val nMorphs = Vector.length poseMorphs
      val baseBvhCache : MeshBvh.t option array = Array.array (nMeshes, NONE)

      fun getBaseBvh mi =
        case Array.sub (baseBvhCache, mi) of
          SOME b => b
        | NONE =>
            let val b = MeshBvh.build MeshBvh.defaultMode (Vector.sub (meshes, mi))
            in Array.update (baseBvhCache, mi, SOME b); b end

      val visited = Array.array (nNodes, false)
      fun collect (u, acc) =
        if u < 0 orelse u >= nNodes orelse Array.sub (visited, u) then acc
        else
          let
            val () = Array.update (visited, u, true)
            val node = Vector.sub (nodes, u)
            val acc1 =
              case #meshIndex node of
                NONE => acc
              | SOME mi =>
                  if mi < 0 orelse mi >= nMeshes then acc
                  else
                    let
                      val baseM = Vector.sub (meshes, mi)
                      val mw = if u < nMorphs then Vector.sub (poseMorphs, u) else #morphWeights node
                    in
                      case #skinIndex node of
                        SOME si =>
                          if si >= 0 andalso si < nSkins then
                            let
                              val sk = Vector.sub (skins, si)
                              val posed = MeshScene.evaluateSkin {
                                mesh = baseM, skin = SOME sk, pose = pose, morphWeights = mw
                              }
                              val bvh = MeshBvh.build MeshBvh.defaultMode posed
                            in
                              case #instanceTransforms node of
                                NONE =>
                                  (case makeRtInstance (bvh, Geom3d.identity4, mats) of
                                     SOME inst => inst :: acc
                                   | NONE => acc)
                              | SOME insts =>
                                  Vector.foldl (fn (im, a) =>
                                    case makeRtInstance (bvh, im, mats) of
                                      SOME inst => inst :: a
                                    | NONE => a) acc insts
                            end
                          else acc
                      | NONE =>
                          let
                            val bvh =
                              case mw of
                                NONE => getBaseBvh mi
                              | SOME _ =>
                                  MeshBvh.build MeshBvh.defaultMode (
                                    MeshScene.evaluateSkin {
                                      mesh = baseM, skin = NONE, pose = pose, morphWeights = mw
                                    })
                            val wm = if u < nWorlds then Vector.sub (worlds, u) else Geom3d.identity4
                          in
                            case #instanceTransforms node of
                              NONE =>
                                (case makeRtInstance (bvh, wm, mats) of
                                   SOME inst => inst :: acc
                                 | NONE => acc)
                            | SOME insts =>
                                Vector.foldl (fn (im, a) =>
                                  case makeRtInstance (bvh, Geom3d.mul4 (wm, im), mats) of
                                    SOME inst => inst :: a
                                  | NONE => a) acc insts
                          end
                    end
            val children = #children node
            val nC = Vector.length children
            fun lp (k, a) =
              if k >= nC then a
              else lp (k + 1, collect (Vector.sub (children, k), a))
          in
            lp (0, acc1)
          end
      val instances = List.rev (Vector.foldl (fn (r, acc) => collect (r, acc)) [] (#roots scene))
      val lights = extractSceneLights (scene, pose)
    in
      rayTraceWithInstances (cfg, instances, lights, images, SOME (#textures scene), SOME (#samplers scene))
    end

  (* ---- Turntable and animation sequence rendering ---- *)

  fun withCamera (cfg : raster_config, cam : Geom3d.camera) : raster_config = {
    width = #width cfg,
    height = #height cfg,
    supersample = #supersample cfg,
    camera = cam,
    background = #background cfg,
    skyColor = #skyColor cfg,
    groundColor = #groundColor cfg,
    envIntensity = #envIntensity cfg,
    mode = #mode cfg,
    tonemap = #tonemap cfg,
    exposure = #exposure cfg,
    hdrOutput = #hdrOutput cfg,
    backfaceCull = #backfaceCull cfg
  }

  fun renderTurntable ({baseConfig, frames, elevationDeg, margin} : {
                         baseConfig : raster_config,
                         frames : int,
                         elevationDeg : real,
                         margin : real
                       })
                      ({scene, pose, images} : {
                         scene : MeshScene.scene,
                         pose : MeshScene.pose,
                         images : Image.t option vector
                       }) : Image.t list =
    let
      val _ = validateRasterConfig baseConfig
      val () =
        if frames < 0 then
          MeshError.fail (MeshError.InvalidAttribute, "RENDER_FRAMES",
            "frames must be non-negative")
        else ()
      val () = checkFiniteReal ("elevationDeg", elevationDeg)
      val () = checkFiniteReal ("margin", margin)
    in
      if frames = 0 then []
      else
        let
          val bbox = MeshScene.bounds pose scene
          val aspect = Real.fromInt (#width baseConfig) / Real.fromInt (#height baseConfig)
          val fovOpt =
            case #projection (#camera baseConfig) of
              Geom3d.Perspective {fovYRad, ...} => SOME fovYRad
            | _ => NONE
          val draws = collectSceneDraws (scene, pose)
          val lights = extractSceneLights (scene, pose)
          val texturesOpt = SOME (#textures scene)
          val samplersOpt = SOME (#samplers scene)
        in
          List.tabulate (frames, fn k =>
            let
              val az = 360.0 * Real.fromInt k / Real.fromInt frames
              val cam = MeshDraw.autoOrbitCamera {
                azimuthDeg = az,
                elevationDeg = elevationDeg,
                aspect = aspect,
                fovYRad = fovOpt,
                margin = margin
              } bbox
            in
              rasterizeDraws (withCamera (baseConfig, cam), draws, lights, images, texturesOpt, samplersOpt)
            end)
        end
    end

  fun renderAnimation ({baseConfig, animIndex, startSec, endSec, frames} : {
                         baseConfig : raster_config,
                         animIndex : int,
                         startSec : real,
                         endSec : real,
                         frames : int
                       })
                      ({scene, images} : {
                         scene : MeshScene.scene,
                         images : Image.t option vector
                       }) : Image.t list =
    let
      val _ = validateRasterConfig baseConfig
      val () =
        if frames < 0 then
          MeshError.fail (MeshError.InvalidAttribute, "RENDER_FRAMES",
            "frames must be non-negative")
        else ()
      val () = checkFiniteReal ("startSec", startSec)
      val () = checkFiniteReal ("endSec", endSec)
    in
      if frames = 0 then []
      else
        List.tabulate (frames, fn k =>
          let
            val t =
              if frames = 1 then startSec
              else startSec + (endSec - startSec) * Real.fromInt k / Real.fromInt (frames - 1)
            val pose = MeshScene.evaluateAnimation {
              animIndex = animIndex, timeSec = t, loop = false
            } scene
          in
            rasterizeScene baseConfig {scene = scene, pose = pose, images = images}
          end)
    end
end
