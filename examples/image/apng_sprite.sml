(* Standalone example: Procedural mutable Image.Buffer animation generating
   6 48x48 plasma/bouncing-orb frames, compact dirty-rect-trimmed APNG
   encoding, decoding, coalescing, and pixel-exact reconstruction checks. *)
structure ImageApngSpriteExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("apng_sprite failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun clampByte (x : int) : Word8.word =
    if x <= 0 then 0w0
    else if x >= 255 then 0w255
    else Word8.fromInt x

  (* Static plasma backdrop (48x48) so only the bouncing orb changes between frames,
     allowing APNG dirty-rect trimming to isolate the moving sprite region. *)
  fun backdropAt (x : int, y : int) : int * int * int =
    let
      val fx = Real.fromInt x * 0.16
      val fy = Real.fromInt y * 0.16
      val v1 = Math.sin fx + Math.cos fy
      val v2 = Math.sin ((fx + fy) * 0.7)
      val p = 0.5 + 0.25 * (v1 * 0.5 + v2 * 0.5)
      val r = Real.round (24.0 + 38.0 * p)
      val g = Real.round (36.0 + 62.0 * (1.0 - p))
      val b = Real.round (64.0 + 96.0 * p)
    in
      (r, g, b)
    end

  fun renderFrame (frameIdx : int) : Image.t =
    let
      val w = 48
      val h = 48
      val buf = Image.Buffer.create {
        width = w,
        height = h,
        layout = Image.Rgba8,
        colorSpace = Image.SRgb,
        alpha = Image.Unassociated
      }
      (* Bouncing orb center along a smooth deterministic arc *)
      val t = Real.fromInt frameIdx / 5.0
      val cx = 13.0 + 22.0 * t
      val cy = 32.0 - 16.0 * Math.sin (3.141592653589793 * t)
      val radius = 6.5

      fun row y =
        if y >= h then ()
        else
          let
            fun col x =
              if x >= w then ()
              else
                let
                  val (br, bg, bb) = backdropAt (x, y)
                  val dx = Real.fromInt x - cx
                  val dy = Real.fromInt y - cy
                  val dist = Math.sqrt (dx * dx + dy * dy)
                  val rgba =
                    if dist <= radius then
                      let
                        val norm = dist / radius
                        val core = 1.0 - norm * norm
                        (* Specular offset toward top-left of orb *)
                        val sx = dx + 2.2
                        val sy = dy + 2.2
                        val spec = Real.max (0.0, 1.0 - Math.sqrt (sx * sx + sy * sy) / 4.0)
                        val orbR = Real.round (220.0 * core + 255.0 * spec * 0.5)
                        val orbG = Real.round (140.0 * core + 245.0 * spec * 0.6)
                        val orbB = Real.round (40.0 * core + 220.0 * spec * 0.5)
                        val blend = if norm < 0.75 then 1.0 else (1.0 - norm) / 0.25
                        val r = Real.round (Real.fromInt br * (1.0 - blend) + Real.fromInt orbR * blend)
                        val g = Real.round (Real.fromInt bg * (1.0 - blend) + Real.fromInt orbG * blend)
                        val b = Real.round (Real.fromInt bb * (1.0 - blend) + Real.fromInt orbB * blend)
                      in
                        (clampByte r, clampByte g, clampByte b, 0w255)
                      end
                    else
                      (clampByte br, clampByte bg, clampByte bb, 0w255)
                in
                  Image.Buffer.setRgba8 (buf, x, y, rgba);
                  col (x + 1)
                end
          in
            col 0;
            row (y + 1)
          end
      val () = row 0
    in
      Image.Buffer.snapshot buf
    end

  fun main () =
    let
      val numFrames = 6
      val frames = Vector.tabulate (numFrames, fn i => {
        delayNum = 1,
        delayDen = 12,
        image = renderFrame i
      })

      (* Encode both dirty-rect-trimmed and full-frame APNG for savings comparison. *)
      val trimmedBytes = Png.encodeAnimation Png.defaultEncodeOptions {
        numPlays = 0,
        trimSubRects = true,
        frames = frames
      }
      val fullBytes = Png.encodeAnimation Png.defaultEncodeOptions {
        numPlays = 0,
        trimSubRects = false,
        frames = frames
      }

      val doc = Png.decodeDocument trimmedBytes
      val anim =
        case #animation doc of
          SOME a => a
        | NONE => raise Fail "decoded APNG missing animation payload"
      val () = need (#numPlays anim = 0, "expected infinite loop numPlays=0")
      val () = need (#defaultIsFirstFrame anim, "expected IDAT to be first frame")
      val () = need (Vector.length (#frames anim) = numFrames, "unexpected decoded APNG frame count")

      val coalesced = Png.coalesceAnimation doc
      val () = need (Vector.length coalesced = numFrames, "unexpected coalesced frame count")

      val expectedDelayMs = 1000.0 / 12.0
      val totalTrimmedPixels = ref 0
      val totalFullPixels = numFrames * 48 * 48

      fun checkFrame i =
        if i >= numFrames then ()
        else
          let
            val orig = #image (Vector.sub (frames, i))
            val {control, ...} = Vector.sub (#frames anim, i)
            val {delayMs, image = recon} = Vector.sub (coalesced, i)
            val diff = ImageConvert.maxChannelDiff (orig, recon)
          in
            need (diff = 0, "frame " ^ Int.toString i ^ " reconstruction diff=" ^ Int.toString diff);
            need (Real.abs (delayMs - expectedDelayMs) < 1.0e~3, "frame delay mismatch");
            if i > 0 then
              need (#width control < 48 orelse #height control < 48,
                    "frame " ^ Int.toString i ^ " was not trimmed to a smaller dirty sub-rect")
            else ();
            totalTrimmedPixels := !totalTrimmedPixels + (#width control * #height control);
            checkFrame (i + 1)
          end
      val () = checkFrame 0

      val trimmedLen = Word8Vector.length trimmedBytes
      val fullLen = Word8Vector.length fullBytes
      val () = need (trimmedLen < fullLen, "trimmed APNG should be smaller than full-frame APNG")
      val byteSavingsPct =
        100.0 * Real.fromInt (fullLen - trimmedLen) / Real.fromInt fullLen
      val pixelSavingsPct =
        100.0 * Real.fromInt (totalFullPixels - !totalTrimmedPixels) / Real.fromInt totalFullPixels
    in
      print "APNG Sprite Animation Example\n";
      print ("  canvas: 48x48 frames=" ^ Int.toString numFrames ^
             " numPlays=" ^ Int.toString (#numPlays anim) ^
             " delay=" ^ fmt2 expectedDelayMs ^ " ms\n");
      Vector.appi (fn (i, {control, ...}) =>
        print ("  frame[" ^ Int.toString i ^ "]: subrect=" ^
               Int.toString (#width control) ^ "x" ^ Int.toString (#height control) ^
               "@" ^ Int.toString (#xOffset control) ^ "," ^ Int.toString (#yOffset control) ^
               " maxChannelDiff=0\n"))
        (#frames anim);
      print ("  apng-bytes: trimmed=" ^ Int.toString trimmedLen ^
             " full=" ^ Int.toString fullLen ^
             " savings=" ^ fmt2 byteSavingsPct ^ "%\n");
      print ("  encoded-pixels: trimmed=" ^ Int.toString (!totalTrimmedPixels) ^
             " full=" ^ Int.toString totalFullPixels ^
             " reduction=" ^ fmt2 pixelSavingsPct ^ "%\n")
    end
end

val () = ImageApngSpriteExample.main ()
