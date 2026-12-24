(* Complete Gorski et al. (2005) HEALPix spherical pixelization (`RING` and
   `NESTED` up to `Nside = 2^29` in exact 64-bit integer arithmetic), region
   queries, bilinear interpolation, FITS HEALPix map I/O, and pure-SML
   Spherical Harmonic Transforms (`map2alm`, `alm2map`, `anafast`, `smoothMap`,
   `synfast`).

   Implements: HEALPIX *)
structure Healpix :> HEALPIX =
struct
  datatype ordering = Ring | Nested

  type pix = Word64.word
  type uniq = Word64.word

  datatype grade_mode =
      GradeMean
    | GradeSum

  type fits_map = {
    ordering : ordering,
    nside : Int64.int,
    coordsys : string option,
    columns : (string * real vector) list
  }

  type alm = {
    lmax : int,
    data : Complex.t vector
  }

  val unseen : real = ~1.6375e30
  val maxOrder : int = 29

  val pi = AstroConst.pi
  val twoPi = AstroConst.twoPi
  val halfPi = 0.5 * pi
  val twoOverThree = 2.0 / 3.0
  val invHalfPi = 2.0 / pi

  (* ---- Error Helpers ---- *)

  fun fail (code, ctx, msg) =
    raise AstroError.AstroError {
      code = code,
      context = ctx,
      message = msg
    }

  fun invalidArg (ctx, msg) = fail (AstroError.InvalidArgument, ctx, msg)
  fun outOfRange (ctx, msg) = fail (AstroError.OutOfRange, ctx, msg)
  fun formatErr (ctx, msg) = fail (AstroError.FormatError, ctx, msg)

  fun withFftError (ctx : string) (f : unit -> 'a) : 'a =
    f ()
    handle FftError.FftError {code, context = fftCtx, message} =>
      let
        val astroCode =
          case code of
            FftError.LimitExceeded => AstroError.LimitExceeded
          | _ => AstroError.InvalidArgument
        val fullMsg = if fftCtx = "" then message else fftCtx ^ ": " ^ message
      in
        fail (astroCode, ctx, fullMsg)
      end

  (* ---- 64-bit Bit-Twiddling & Resolution Helpers ---- *)

  val maxNside64 : Int64.int = Int64.fromLarge (Word64.toLargeInt (Word64.<< (0w1, 0w29))) (* 536870912 *)
  val mask32 : Word64.word = 0wx00000000FFFFFFFF
  val mask16 : Word64.word = 0wx0000FFFF0000FFFF
  val mask08 : Word64.word = 0wx00FF00FF00FF00FF
  val mask04 : Word64.word = 0wx0F0F0F0F0F0F0F0F
  val mask02 : Word64.word = 0wx3333333333333333
  val mask01 : Word64.word = 0wx5555555555555555

  fun isPowerOfTwo64 (n : Int64.int) : bool =
    if n <= 0 then false
    else
      let
        val w = Word64.fromLargeInt (Int64.toLarge n)
      in
        Word64.andb (w, Word64.- (w, 0w1)) = 0w0
      end

  fun nsideToOrder (nside : Int64.int) : int option =
    if nside < 1 orelse nside > maxNside64 orelse not (isPowerOfTwo64 nside) then NONE
    else
      let
        fun loop (p : Int64.int, k : int) =
          if p = nside then SOME k
          else loop (Int64.* (p, 2), k + 1)
      in
        loop (1, 0)
      end

  fun validateOrder (ctx : string, order : int) : int =
    if order < 0 orelse order > maxOrder then
      outOfRange (ctx, "HEALPix order must be in [0, 29]")
    else order

  fun validateNside (ctx : string, nside : Int64.int) : int * Int64.int =
    if nside <= 0 then
      invalidArg (ctx, "nside must be positive")
    else if nside > maxNside64 then
      outOfRange (ctx, "nside exceeds 2^29")
    else
      case nsideToOrder nside of
        SOME ord => (ord, nside)
      | NONE => invalidArg (ctx, "nside must be a power of two")

  fun orderToNside (order : int) : Int64.int =
    let
      val k = validateOrder ("Healpix.orderToNside", order)
    in
      Int64.fromLarge (Word64.toLargeInt (Word64.<< (0w1, Word.fromInt k)))
    end

  fun nsideToNpix (nside : Int64.int) : Word64.word =
    let
      val (_, ns) = validateNside ("Healpix.nsideToNpix", nside)
      val w = Word64.fromLargeInt (Int64.toLarge ns)
    in
      Word64.* (0w12, Word64.* (w, w))
    end

  fun npixFast (nside : Int64.int) : Word64.word =
    let
      val w = Word64.fromLargeInt (Int64.toLarge nside)
    in
      Word64.* (0w12, Word64.* (w, w))
    end

  fun nsideToPixAreaSr (nside : Int64.int) : real =
    let
      val np = nsideToNpix nside
    in
      (4.0 * pi) / Real.fromLargeInt (Word64.toLargeInt np)
    end

  fun nsideToResolutionRad (nside : Int64.int) : real =
    Math.sqrt (nsideToPixAreaSr nside)

  fun validatePix (ctx : string, nside : Int64.int, p : pix) : Word64.word =
    let
      val np = npixFast nside
    in
      if Word64.>= (p, np) then
        outOfRange (ctx, "pixel index out of bounds [0, 12*nside^2)")
      else p
    end

  (* Exact integer floor sqrt for 64-bit unsigned word < 2^62. *)
  fun isqrt64 (x : Word64.word) : Word64.word =
    if x = 0w0 then 0w0
    else
      let
        val approx =
          Word64.fromLargeInt (Real.toLargeInt IEEEReal.TO_ZERO
            (Math.sqrt (Real.fromLargeInt (Word64.toLargeInt x))))
        val g0 = if approx = 0w0 then 0w1 else approx
        fun refine g =
          let
            val q = Word64.div (x, g)
            val g' = Word64.>> (Word64.+ (g, q), 0w1)
          in
            if Word64.< (g', g) then refine g'
            else
              let
                fun stepUp s =
                  let
                    val s1 = Word64.+ (s, 0w1)
                  in
                    if Word64.<= (s1, Word64.div (x, s1)) then stepUp s1 else s
                  end
                fun stepDown s =
                  if Word64.> (s, Word64.div (x, s)) then stepDown (Word64.- (s, 0w1))
                  else s
              in
                if Word64.> (g, q) then stepDown g else stepUp g
              end
          end
      in
        refine g0
      end

  fun spreadBits (x : Word64.word) : Word64.word =
    let
      val x0 = Word64.andb (x, mask32)
      val x1 = Word64.andb (Word64.orb (x0, Word64.<< (x0, 0w16)), mask16)
      val x2 = Word64.andb (Word64.orb (x1, Word64.<< (x1, 0w8)), mask08)
      val x3 = Word64.andb (Word64.orb (x2, Word64.<< (x2, 0w4)), mask04)
      val x4 = Word64.andb (Word64.orb (x3, Word64.<< (x3, 0w2)), mask02)
    in
      Word64.andb (Word64.orb (x4, Word64.<< (x4, 0w1)), mask01)
    end

  fun compressBits (v : Word64.word) : Word64.word =
    let
      val x0 = Word64.andb (v, mask01)
      val x1 = Word64.andb (Word64.orb (x0, Word64.>> (x0, 0w1)), mask02)
      val x2 = Word64.andb (Word64.orb (x1, Word64.>> (x1, 0w2)), mask04)
      val x3 = Word64.andb (Word64.orb (x2, Word64.>> (x2, 0w4)), mask08)
      val x4 = Word64.andb (Word64.orb (x3, Word64.>> (x3, 0w8)), mask16)
    in
      Word64.andb (Word64.orb (x4, Word64.>> (x4, 0w16)), mask32)
    end

  val jrll : Int64.int vector = Vector.fromList [2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4]
  val jpll : Int64.int vector = Vector.fromList [1, 3, 5, 7, 0, 2, 4, 6, 1, 3, 5, 7]

  fun xyf2nest (order : int, ix : Int64.int, iy : Int64.int, face : int) : pix =
    let
      val wx = spreadBits (Word64.fromLargeInt (Int64.toLarge ix))
      val wy = spreadBits (Word64.fromLargeInt (Int64.toLarge iy))
      val wf = Word64.fromInt face
      val shift = Word.fromInt (2 * order)
    in
      Word64.+ (Word64.<< (wf, shift), Word64.orb (wx, Word64.<< (wy, 0w1)))
    end

  fun nest2xyf (order : int, p : pix) : Int64.int * Int64.int * int =
    let
      val shift = Word.fromInt (2 * order)
      val face = Word64.toInt (Word64.>> (p, shift))
      val mask = Word64.- (Word64.<< (0w1, shift), 0w1)
      val rem = Word64.andb (p, mask)
      val ix = Int64.fromLarge (Word64.toLargeInt (compressBits rem))
      val iy = Int64.fromLarge (Word64.toLargeInt (compressBits (Word64.>> (rem, 0w1))))
    in
      (ix, iy, face)
    end

  fun xyf2ring (nside : Int64.int, ix : Int64.int, iy : Int64.int, face : int) : pix =
    let
      val nl4 = Int64.* (4, nside)
      val jr = Int64.- (Int64.- (Int64.* (Vector.sub (jrll, face), nside), ix), iy + 1)
      val (nr, kshift, nBefore) =
        if jr < nside then
          (jr, 0 : Int64.int, Int64.* (2, Int64.* (jr, jr - 1)))
        else if jr > Int64.* (3, nside) then
          let
            val nr0 = Int64.- (nl4, jr)
            val np = Int64.fromLarge (Word64.toLargeInt (npixFast nside))
          in
            (nr0, 0, Int64.- (np, Int64.* (2, Int64.* (nr0 + 1, nr0))))
          end
        else
          let
            val ncap = Int64.* (2, Int64.* (nside, nside - 1))
            val ks = Int64.mod (jr - nside, 2)
          in
            (nside, ks, Int64.+ (ncap, Int64.* (jr - nside, nl4)))
          end
      val jpRaw = Int64.div (Int64.+ (Int64.* (Vector.sub (jpll, face), nr), Int64.+ (ix - iy, 1 + kshift)), 2)
      val jp =
        if jpRaw > nl4 then Int64.- (jpRaw, nl4)
        else if jpRaw < 1 then Int64.+ (jpRaw, nl4)
        else jpRaw
      val ringIdx = Int64.+ (nBefore, jp - 1)
    in
      Word64.fromLargeInt (Int64.toLarge ringIdx)
    end

  fun ring2xyf (nside : Int64.int, p : pix) : Int64.int * Int64.int * int =
    let
      val nsW = Word64.fromLargeInt (Int64.toLarge nside)
      val nl2 = Int64.* (2, nside)
      val nl4 = Int64.* (4, nside)
      val ncapW = Word64.* (0w2, Word64.* (nsW, Word64.- (nsW, 0w1)))
      val npixW = npixFast nside
      val (iring, iphi, kshift, nr, face) =
        if Word64.< (p, ncapW) then
          let
            val irW = Word64.>> (Word64.+ (isqrt64 (Word64.+ (Word64.<< (p, 0w1), 0w1)), 0w1), 0w1)
            val iphiW = Word64.- (Word64.+ (p, 0w1), Word64.* (0w2, Word64.* (irW, Word64.- (irW, 0w1))))
            val ir = Int64.fromLarge (Word64.toLargeInt irW)
            val ip = Int64.fromLarge (Word64.toLargeInt iphiW)
            val f = Int64.toInt (Int64.div (ip - 1, ir))
          in
            (ir, ip, 0 : Int64.int, ir, f)
          end
        else if Word64.< (p, Word64.- (npixW, ncapW)) then
          let
            val ip = Int64.fromLarge (Word64.toLargeInt (Word64.- (p, ncapW)))
            val ir = Int64.+ (Int64.div (ip, nl4), nside)
            val iph = Int64.+ (Int64.mod (ip, nl4), 1)
            val ks = Int64.mod (ir + nside, 2)
            val ire = ir - nside + 1
            val irm = nl2 + 2 - ire
            val ifm = Int64.toInt (Int64.div (iph - Int64.div (ire, 2) + nside - 1, nside))
            val ifp = Int64.toInt (Int64.div (iph - Int64.div (irm, 2) + nside - 1, nside))
            val f =
              if ifp = ifm then (ifp mod 4) + 4
              else if ifp < ifm then ifp
              else ifm + 8
          in
            (ir, iph, ks, nside, f)
          end
        else
          let
            val ipW = Word64.- (npixW, p)
            val irsW = Word64.>> (Word64.+ (isqrt64 (Word64.- (Word64.<< (ipW, 0w1), 0w1)), 0w1), 0w1)
            val iphiW = Word64.- (Word64.+ (Word64.<< (irsW, 0w2), 0w1),
                          Word64.- (ipW, Word64.* (0w2, Word64.* (irsW, Word64.- (irsW, 0w1)))))
            val irs = Int64.fromLarge (Word64.toLargeInt irsW)
            val ip = Int64.fromLarge (Word64.toLargeInt iphiW)
            val ir = Int64.- (nl4, irs)
            val f = 8 + Int64.toInt (Int64.div (ip - 1, irs))
          in
            (ir, ip, 0, irs, f)
          end
      val irt = Int64.- (ir_minus (iring, Vector.sub (jrll, face), nside), ~1)
        handle _ => Int64.+ (Int64.- (iring, Int64.* (Vector.sub (jrll, face), nside)), 1)
      val irt' = Int64.+ (Int64.- (iring, Int64.* (Vector.sub (jrll, face), nside)), 1)
      val _ = ignore irt
      val iptRaw = Int64.- (Int64.- (Int64.* (2, iphi), Int64.* (Vector.sub (jpll, face), nr)), kshift + 1)
      val ipt = if iptRaw >= nl2 then Int64.- (iptRaw, Int64.* (8, nside)) else iptRaw
      (* Note: Int64.div in SML truncates toward -infinity (floor), exact for even (ipt - irt'). *)
      val ix = Int64.div (Int64.- (ipt, irt'), 2)
      val iy = Int64.div (Int64.~ (Int64.+ (ipt, irt')), 2)
    in
      (ix, iy, face)
    end
  and ir_minus (ir, j, ns) = Int64.- (ir, Int64.* (j, ns))

  fun nest2ring (nside : Int64.int) (p : pix) : pix =
    let
      val (ord, ns) = validateNside ("Healpix.nest2ring", nside)
      val _ = validatePix ("Healpix.nest2ring", ns, p)
      val (ix, iy, face) = nest2xyf (ord, p)
    in
      xyf2ring (ns, ix, iy, face)
    end

  fun ring2nest (nside : Int64.int) (p : pix) : pix =
    let
      val (ord, ns) = validateNside ("Healpix.ring2nest", nside)
      val _ = validatePix ("Healpix.ring2nest", ns, p)
      val (ix, iy, face) = ring2xyf (ns, p)
    in
      xyf2nest (ord, ix, iy, face)
    end

  (* ---- IVOA UNIQ Encoding ---- *)

  fun toUniq (order : int, nestPix : pix) : uniq =
    let
      val k = validateOrder ("Healpix.toUniq", order)
      val np = npixFast (orderToNside k)
      val () =
        if Word64.>= (nestPix, np) then
          outOfRange ("Healpix.toUniq", "pixel index out of bounds for order")
        else ()
      val base = Word64.<< (0w4, Word.fromInt (2 * k))
    in
      Word64.+ (base, nestPix)
    end

  fun fromUniq (u : uniq) : int * pix =
    if Word64.< (u, 0w4) then
      invalidArg ("Healpix.fromUniq", "UNIQ value must be >= 4")
    else
      let
        (* Find order k in [0..29] such that 4*4^k <= u < 4*4^(k+1) *)
        fun findOrder (k, base : Word64.word) =
          if k > maxOrder then
            outOfRange ("Healpix.fromUniq", "UNIQ value exceeds order 29")
          else
            let
              val nextBase = Word64.<< (base, 0w2)
            in
              if Word64.< (u, nextBase) then
                (k, Word64.- (u, base))
              else
                findOrder (k + 1, nextBase)
            end
      in
        findOrder (0, 0w4)
      end

  (* ---- Coordinate <-> Pixel Transformations ---- *)

  fun wrap2PiReal (x : real) : real =
    let
      val r0 = Real.rem (x, twoPi)
      val r1 = if r0 < 0.0 then r0 + twoPi else r0
    in
      if r1 >= twoPi orelse Real.== (r1, 0.0) then 0.0 else r1
    end

  fun floor64 (x : real) : Int64.int =
    Int64.fromLarge (Real.toLargeInt IEEEReal.TO_NEGINF x)

  fun clamp64 (lo : Int64.int, hi : Int64.int, x : Int64.int) : Int64.int =
    if x < lo then lo else if x > hi then hi else x

  fun loc2xyf (nside : Int64.int, z : real, phi : real, sthOpt : real option) : Int64.int * Int64.int * int =
    let
      val za = Real.abs z
      val tt0 = wrap2PiReal phi * invHalfPi
      val tt1 = if tt0 >= 4.0 orelse Real.== (tt0, 0.0) then 0.0 else tt0
      val tt = if 0.5 + tt1 >= 4.5 then 0.0 else tt1
      val nsReal = Real.fromLargeInt (Int64.toLarge nside)
    in
      if za <= twoOverThree then
        let
          val temp1 = nsReal * (0.5 + tt)
          val temp2 = nsReal * z * 0.75
          val jp = Int64.max (0, floor64 (temp1 - temp2))
          val jm = Int64.max (0, floor64 (temp1 + temp2))
          val ifp = Int64.div (jp, nside)
          val ifm = Int64.div (jm, nside)
          val face =
            if ifp = ifm then Int64.toInt (Int64.mod (ifp, 4)) + 4
            else if ifp < ifm then Int64.toInt (Int64.mod (ifp, 4))
            else Int64.toInt (Int64.mod (ifm, 4)) + 8
          val ix = Int64.mod (jm, nside)
          val iy = Int64.- (nside - 1, Int64.mod (jp, nside))
        in
          (ix, iy, face)
        end
      else
        let
          val nttRaw = Real.floor tt
          val ntt = if nttRaw >= 4 then 3 else if nttRaw < 0 then 0 else nttRaw
          val tp = tt - Real.fromInt ntt
          val tmp =
            case sthOpt of
              SOME sth => nsReal * sth / Math.sqrt ((1.0 + za) / 3.0)
            | NONE => nsReal * Math.sqrt (Real.max (0.0, 3.0 * (1.0 - za)))
          val jp0 = floor64 (tp * tmp)
          val jm0 = floor64 ((1.0 - tp) * tmp)
          val jp = clamp64 (0, nside - 1, jp0)
          val jm = clamp64 (0, nside - 1, jm0)
        in
          if z >= 0.0 then
            (nside - 1 - jm, nside - 1 - jp, ntt)
          else
            (jp, jm, ntt + 8)
        end
    end

  fun ang2pix (ord : ordering, nside : Int64.int) {theta : real, phi : real} : pix =
    let
      val ctx = "Healpix.ang2pix"
      val (order, ns) = validateNside (ctx, nside)
      val () =
        if not (Real.isFinite theta) orelse not (Real.isFinite phi) then
          invalidArg (ctx, "theta and phi must be finite")
        else if theta < ~1.0e~12 orelse theta > pi + 1.0e~12 then
          outOfRange (ctx, "theta must be in [0, pi]")
        else ()
      val th = if theta < 0.0 then 0.0 else if theta > pi then pi else theta
      val z = Math.cos th
      val sthOpt = if th < 0.05 orelse th > pi - 0.05 then SOME (Math.sin th) else NONE
      val (ix, iy, face) = loc2xyf (ns, z, phi, sthOpt)
    in
      case ord of
        Nested => xyf2nest (order, ix, iy, face)
      | Ring => xyf2ring (ns, ix, iy, face)
    end

  fun pix2loc (ord : ordering, nside : Int64.int, order : int, p : pix)
      : {z : real, phi : real, sth : real} =
    let
      val ringPix =
        case ord of
          Ring => p
        | Nested =>
            let
              val (ix, iy, face) = nest2xyf (order, p)
            in
              xyf2ring (nside, ix, iy, face)
            end
      val nsW = Word64.fromLargeInt (Int64.toLarge nside)
      val nl2 = Int64.* (2, nside)
      val nl4 = Int64.* (4, nside)
      val ncapW = Word64.* (0w2, Word64.* (nsW, Word64.- (nsW, 0w1)))
      val npixW = npixFast nside
      val npixR = Real.fromLargeInt (Word64.toLargeInt npixW)
      val fact2 = 4.0 / npixR
      val fact1 = Real.fromLargeInt (Int64.toLarge nl2) * fact2
    in
      if Word64.< (ringPix, ncapW) then
        let
          val irW = Word64.>> (Word64.+ (isqrt64 (Word64.+ (Word64.<< (ringPix, 0w1), 0w1)), 0w1), 0w1)
          val iphiW = Word64.- (Word64.+ (ringPix, 0w1), Word64.* (0w2, Word64.* (irW, Word64.- (irW, 0w1))))
          val irR = Real.fromLargeInt (Word64.toLargeInt irW)
          val ipR = Real.fromLargeInt (Word64.toLargeInt iphiW)
          val ir2f = irR * irR * fact2
          val z = 1.0 - ir2f
          val sth = Math.sqrt (Real.max (0.0, ir2f * (2.0 - ir2f)))
          val phi = (ipR - 0.5) * halfPi / irR
        in
          {z = z, phi = phi, sth = sth}
        end
      else if Word64.< (ringPix, Word64.- (npixW, ncapW)) then
        let
          val ip = Int64.fromLarge (Word64.toLargeInt (Word64.- (ringPix, ncapW)))
          val iring = Int64.+ (Int64.div (ip, nl4), nside)
          val iphi = Int64.+ (Int64.mod (ip, nl4), 1)
          val fodd = if Int64.mod (iring + nside, 2) = 1 then 1.0 else 0.5
          val z = Real.fromLargeInt (Int64.toLarge (nl2 - iring)) * fact1
          val sth = Math.sqrt (Real.max (0.0, (1.0 - z) * (1.0 + z)))
          val phi = (Real.fromLargeInt (Int64.toLarge iphi) - fodd) * pi / Real.fromLargeInt (Int64.toLarge nl2)
        in
          {z = z, phi = phi, sth = sth}
        end
      else
        let
          val ipW = Word64.- (npixW, ringPix)
          val irsW = Word64.>> (Word64.+ (isqrt64 (Word64.- (Word64.<< (ipW, 0w1), 0w1)), 0w1), 0w1)
          val iphiW = Word64.- (Word64.+ (Word64.<< (irsW, 0w2), 0w1),
                        Word64.- (ipW, Word64.* (0w2, Word64.* (irsW, Word64.- (irsW, 0w1)))))
          val irR = Real.fromLargeInt (Word64.toLargeInt irsW)
          val ipR = Real.fromLargeInt (Word64.toLargeInt iphiW)
          val ir2f = irR * irR * fact2
          val z = ir2f - 1.0
          val sth = Math.sqrt (Real.max (0.0, ir2f * (2.0 - ir2f)))
          val phi = (ipR - 0.5) * halfPi / irR
        in
          {z = z, phi = phi, sth = sth}
        end
    end

  fun pix2ang (ord : ordering, nside : Int64.int) (p : pix) : {theta : real, phi : real} =
    let
      val ctx = "Healpix.pix2ang"
      val (order, ns) = validateNside (ctx, nside)
      val _ = validatePix (ctx, ns, p)
      val {z, phi, sth} = pix2loc (ord, ns, order, p)
      val theta = Math.atan2 (sth, z)
    in
      {theta = theta, phi = wrap2PiReal phi}
    end

  fun lonLat2pix (ord : ordering, nside : Int64.int)
      {lon : AstroConst.angle, lat : AstroConst.angle} : pix =
    let
      val ctx = "Healpix.lonLat2pix"
      val (order, ns) = validateNside (ctx, nside)
      val phi = AstroConst.toRad lon
      val latRaw = AstroConst.toRad lat
      val _ = if latRaw < ~halfPi - 1.0e~12 orelse latRaw > halfPi + 1.0e~12 then
                outOfRange (ctx, "latitude out of [-pi/2, pi/2]")
              else ()
      val latR = if latRaw < ~halfPi then ~halfPi else if latRaw > halfPi then halfPi else latRaw
      val z = Math.sin latR
      val sthOpt = if Real.abs latR > halfPi - 0.05 then SOME (Real.max (0.0, Math.cos latR)) else NONE
      val (ix, iy, face) = loc2xyf (ns, z, phi, sthOpt)
    in
      case ord of
        Nested => xyf2nest (order, ix, iy, face)
      | Ring => xyf2ring (ns, ix, iy, face)
    end

  fun pix2lonLat (ord : ordering, nside : Int64.int) (p : pix)
      : {lon : AstroConst.angle, lat : AstroConst.angle} =
    let
      val ctx = "Healpix.pix2lonLat"
      val (order, ns) = validateNside (ctx, nside)
      val _ = validatePix (ctx, ns, p)
      val {z, phi, sth} = pix2loc (ord, ns, order, p)
      val latR = Math.atan2 (z, sth)
    in
      {lon = AstroConst.rad (wrap2PiReal phi), lat = AstroConst.rad latR}
    end

  fun vec2pix (ord : ordering, nside : Int64.int) (v : AstroConst.vec3) : pix =
    let
      val ctx = "Healpix.vec2pix"
      val (order, ns) = validateNside (ctx, nside)
      val (u, _) = AstroConst.vecUnit v
      val z = #z u
      val phi = Math.atan2 (#y u, #x u)
      val sthOpt =
        if Real.abs z > 0.99 then SOME (Math.sqrt (#x u * #x u + #y u * #y u))
        else NONE
      val (ix, iy, face) = loc2xyf (ns, z, phi, sthOpt)
    in
      case ord of
        Nested => xyf2nest (order, ix, iy, face)
      | Ring => xyf2ring (ns, ix, iy, face)
    end

  fun pix2vec (ord : ordering, nside : Int64.int) (p : pix) : AstroConst.vec3 =
    let
      val ctx = "Healpix.pix2vec"
      val (order, ns) = validateNside (ctx, nside)
      val _ = validatePix (ctx, ns, p)
      val {z, phi, sth} = pix2loc (ord, ns, order, p)
    in
      {x = sth * Math.cos phi, y = sth * Math.sin phi, z = z}
    end

  (* ---- 8-Neighbor Lookup ---- *)

  val nbXOffset : Int64.int vector = Vector.fromList [~1, ~1, 0, 1, 1, 1, 0, ~1]
  val nbYOffset : Int64.int vector = Vector.fromList [0, 1, 1, 1, 0, ~1, ~1, ~1]

  (* Neighbor face index table [nbnum][face], -1 = NONE *)
  val nbFaceArray : int vector vector = Vector.fromList [
    Vector.fromList [ 0,  1,  2,  3,  4,  5,  6,  7,  8,  9, 10, 11], (* 0 *)
    Vector.fromList [ 4,  5,  6,  7, 11,  8,  9, 10, 11,  8,  9, 10], (* 1: x < 0 *)
    Vector.fromList [ 1,  2,  3,  0,  0,  1,  2,  3,  5,  6,  7,  4], (* 2: x >= ns *)
    Vector.fromList [~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1], (* 3 *)
    Vector.fromList [ 5,  6,  7,  4,  8,  9, 10, 11,  9, 10, 11,  8], (* 4: y < 0 *)
    Vector.fromList [ 8,  9, 10, 11, ~1, ~1, ~1, ~1, 10, 11,  8,  9], (* 5: x < 0, y < 0 (S) *)
    Vector.fromList [~1, ~1, ~1, ~1,  5,  6,  7,  4, ~1, ~1, ~1, ~1], (* 6: x >= ns, y < 0 (E) *)
    Vector.fromList [~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1], (* 7 *)
    Vector.fromList [ 3,  0,  1,  2,  3,  0,  1,  2,  4,  5,  6,  7], (* 8: y >= ns *)
    Vector.fromList [~1, ~1, ~1, ~1,  7,  4,  5,  6, ~1, ~1, ~1, ~1], (* 9: x < 0, y >= ns (W) *)
    Vector.fromList [ 2,  3,  0,  1, ~1, ~1, ~1, ~1,  0,  1,  2,  3], (* 10: x >= ns, y >= ns (N) *)
    Vector.fromList [~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1], (* 11 *)
    Vector.fromList [~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1], (* 12 *)
    Vector.fromList [~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1], (* 13 *)
    Vector.fromList [~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1], (* 14 *)
    Vector.fromList [~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1, ~1]  (* 15 *)
  ]

  (* Coordinate transform bits [nbnum][face div 4]:
     bit 0 (1): flip x, bit 1 (2): flip y, bit 2 (4): swap x and y *)
  val nbSwapArray : int vector vector = Vector.fromList [
    Vector.fromList [0, 0, 0], (* 0 *)
    Vector.fromList [0, 0, 5], (* 1 *)
    Vector.fromList [5, 0, 0], (* 2 *)
    Vector.fromList [0, 0, 0], (* 3 *)
    Vector.fromList [0, 0, 6], (* 4 *)
    Vector.fromList [0, 0, 3], (* 5 *)
    Vector.fromList [0, 0, 0], (* 6 *)
    Vector.fromList [0, 0, 0], (* 7 *)
    Vector.fromList [6, 0, 0], (* 8 *)
    Vector.fromList [0, 0, 0], (* 9 *)
    Vector.fromList [3, 0, 0], (* 10 *)
    Vector.fromList [0, 0, 0], (* 11 *)
    Vector.fromList [0, 0, 0], (* 12 *)
    Vector.fromList [0, 0, 0], (* 13 *)
    Vector.fromList [0, 0, 0], (* 14 *)
    Vector.fromList [0, 0, 0]  (* 15 *)
  ]

  fun neighbors (ord : ordering, nside : Int64.int) (p : pix) : pix option vector =
    let
      val ctx = "Healpix.neighbors"
      val (order, ns) = validateNside (ctx, nside)
      val _ = validatePix (ctx, ns, p)
      val (ix, iy, face) =
        case ord of
          Nested => nest2xyf (order, p)
        | Ring => ring2xyf (ns, p)
      val nsm1 = ns - 1
      val fgrp = face div 4
    in
      Vector.tabulate (8, fn dir =>
        let
          val x0 = Int64.+ (ix, Vector.sub (nbXOffset, dir))
          val y0 = Int64.+ (iy, Vector.sub (nbYOffset, dir))
          val (nb0, x1) =
            if x0 < 0 then (1, x0 + ns)
            else if x0 >= ns then (2, x0 - ns)
            else (0, x0)
          val (nb1, y1) =
            if y0 < 0 then (nb0 + 4, y0 + ns)
            else if y0 >= ns then (nb0 + 8, y0 - ns)
            else (nb0, y0)
          val nbFace = Vector.sub (Vector.sub (nbFaceArray, nb1), face)
        in
          if nbFace < 0 then NONE
          else
            let
              val bits = Vector.sub (Vector.sub (nbSwapArray, nb1), fgrp)
              val x2 = if bits mod 2 = 1 then nsm1 - x1 else x1
              val y2 = if (bits div 2) mod 2 = 1 then nsm1 - y1 else y1
              val (xf, yf) = if bits >= 4 then (y2, x2) else (x2, y2)
              val npix =
                case ord of
                  Nested => xyf2nest (order, xf, yf, nbFace)
                | Ring => xyf2ring (ns, xf, yf, nbFace)
            in
              SOME npix
            end
        end)
    end

  (* ---- Pixel Boundaries ---- *)

  fun uvf2vec (u : real, v : real, face : int) : AstroConst.vec3 =
    let
      val jr = Real.fromLargeInt (Int64.toLarge (Vector.sub (jrll, face))) - u - v
      val jpllR = Real.fromLargeInt (Int64.toLarge (Vector.sub (jpll, face)))
      val (z, phi, sth) =
        if jr < 1.0 then
          if jr <= 1.0e~15 then (1.0, 0.0, 0.0)
          else
            let
              val tmp = jr * jr / 3.0
              val z0 = 1.0 - tmp
              val s0 = Math.sqrt (Real.max (0.0, tmp * (2.0 - tmp)))
              val phi0 = (jpllR * jr + u - v) * (0.25 * pi) / jr
            in
              (z0, phi0, s0)
            end
        else if jr > 3.0 then
          let
            val nr = 4.0 - jr
          in
            if nr <= 1.0e~15 then (~1.0, 0.0, 0.0)
            else
              let
                val tmp = nr * nr / 3.0
                val z0 = tmp - 1.0
                val s0 = Math.sqrt (Real.max (0.0, tmp * (2.0 - tmp)))
                val phi0 = (jpllR * nr + u - v) * (0.25 * pi) / nr
              in
                (z0, phi0, s0)
              end
          end
        else
          let
            val z0 = (2.0 - jr) * twoOverThree
            val s0 = Math.sqrt (Real.max (0.0, (1.0 - z0) * (1.0 + z0)))
            val phi0 = (jpllR + u - v) * (0.25 * pi)
          in
            (z0, phi0, s0)
          end
    in
      {x = sth * Math.cos phi, y = sth * Math.sin phi, z = z}
    end

  fun boundaries (ord : ordering, nside : Int64.int) {pix = p : pix, step : int}
      : AstroConst.vec3 vector =
    let
      val ctx = "Healpix.boundaries"
      val (order, ns) = validateNside (ctx, nside)
      val _ = validatePix (ctx, ns, p)
      val () = if step < 1 then invalidArg (ctx, "step must be >= 1") else ()
      val (ix, iy, face) =
        case ord of
          Nested => nest2xyf (order, p)
        | Ring => ring2xyf (ns, p)
      val invNs = 1.0 / Real.fromLargeInt (Int64.toLarge ns)
      val x0 = Real.fromLargeInt (Int64.toLarge ix)
      val y0 = Real.fromLargeInt (Int64.toLarge iy)
      val dStep = 1.0 / Real.fromInt step
      val total = 4 * step
    in
      Vector.tabulate (total, fn k =>
        let
          val edge = k div step
          val s = Real.fromInt (k mod step) * dStep
          val (dx, dy) =
            case edge of
              0 => (1.0 - s, 1.0)  (* N -> W along y=1 *)
            | 1 => (0.0, 1.0 - s)  (* W -> S along x=0 *)
            | 2 => (s, 0.0)        (* S -> E along y=0 *)
            | _ => (1.0, s)        (* E -> N along x=1 *)
        in
          uvf2vec ((x0 + dx) * invNs, (y0 + dy) * invNs, face)
        end)
    end

  (* ---- Bilinear Interpolation ---- *)

  fun ringZ (nside : Int64.int, iring : Int64.int) : real =
    let
      val nl2 = Int64.* (2, nside)
      val nl4 = Int64.* (4, nside)
      val npixR = Real.fromLargeInt (Word64.toLargeInt (npixFast nside))
      val fact2 = 4.0 / npixR
      val fact1 = Real.fromLargeInt (Int64.toLarge nl2) * fact2
    in
      if iring < nside then
        let val r = Real.fromLargeInt (Int64.toLarge iring) in 1.0 - r * r * fact2 end
      else if iring <= Int64.* (3, nside) then
        Real.fromLargeInt (Int64.toLarge (nl2 - iring)) * fact1
      else
        let val r = Real.fromLargeInt (Int64.toLarge (nl4 - iring)) in r * r * fact2 - 1.0 end
    end

  fun ringInfo (nside : Int64.int, iring : Int64.int)
      : {startPix : Word64.word, ringPix : Int64.int, shifted : bool, z : real} =
    let
      val nl2 = Int64.* (2, nside)
      val nl4 = Int64.* (4, nside)
      val ncap = Int64.* (2, Int64.* (nside, nside - 1))
      val npixW = npixFast nside
      val npix = Int64.fromLarge (Word64.toLargeInt npixW)
      val z = ringZ (nside, iring)
    in
      if iring < nside then
        let
          val sp = Int64.* (2, Int64.* (iring, iring - 1))
        in
          {startPix = Word64.fromLargeInt (Int64.toLarge sp),
           ringPix = Int64.* (4, iring), shifted = true, z = z}
        end
      else if iring <= Int64.* (3, nside) then
        let
          val sp = Int64.+ (ncap, Int64.* (iring - nside, nl4))
          val sh = Int64.mod (iring - nside, 2) = 0
        in
          {startPix = Word64.fromLargeInt (Int64.toLarge sp),
           ringPix = nl4, shifted = sh, z = z}
        end
      else
        let
          val nr = Int64.- (nl4, iring)
          val sp = Int64.- (npix, Int64.* (2, Int64.* (nr + 1, nr)))
        in
          {startPix = Word64.fromLargeInt (Int64.toLarge sp),
           ringPix = Int64.* (4, nr), shifted = true, z = z}
        end
    end

  fun ringAbove (nside : Int64.int, z : real) : Int64.int =
    let
      val az = Real.abs z
      val nsR = Real.fromLargeInt (Int64.toLarge nside)
    in
      if az > twoOverThree then
        let
          val ir = floor64 (nsR * Math.sqrt (3.0 * (1.0 - az)))
        in
          if z > 0.0 then ir else Int64.* (4, nside) - ir - 1
        end
      else
        floor64 (nsR * (2.0 - 1.5 * z))
    end

  fun getInterpWeights (ord : ordering, nside : Int64.int) {theta : real, phi : real}
      : (pix * real) vector =
    let
      val ctx = "Healpix.getInterpWeights"
      val (order, ns) = validateNside (ctx, nside)
      val () =
        if not (Real.isFinite theta) orelse not (Real.isFinite phi) then
          invalidArg (ctx, "theta and phi must be finite")
        else if theta < ~1.0e~12 orelse theta > pi + 1.0e~12 then
          outOfRange (ctx, "theta must be in [0, pi]")
        else ()
      val th = if theta < 0.0 then 0.0 else if theta > pi then pi else theta
      val z = Math.cos th
      val ph = wrap2PiReal phi
      val nl4 = Int64.* (4, ns)
      val ir10 = ringAbove (ns, z)
      val ir1 = if ir10 < 0 then 0 else if ir10 >= nl4 then nl4 - 1 else ir10
      val ir2 = ir1 + 1
      fun convPix rp =
        case ord of
          Ring => rp
        | Nested =>
            let val (ix, iy, f) = ring2xyf (ns, rp)
            in xyf2nest (order, ix, iy, f) end

      fun interpRing (ir : Int64.int, wVert : real) =
        let
          val info = ringInfo (ns, ir)
          val nr = #ringPix info
          val nrR = Real.fromLargeInt (Int64.toLarge nr)
          val dphi = twoPi / nrR
          val shift = if #shifted info then 0.5 else 0.0
          val i1f = ph / dphi - shift
          val i1 = floor64 i1f
          val w2 = (i1f - Real.fromLargeInt (Int64.toLarge i1))
          val w1 = 1.0 - w2
          val idx1 = Int64.mod (i1, nr)
          val idx2 = Int64.mod (i1 + 1, nr)
          val sp = #startPix info
          val p1 = convPix (Word64.+ (sp, Word64.fromLargeInt (Int64.toLarge idx1)))
          val p2 = convPix (Word64.+ (sp, Word64.fromLargeInt (Int64.toLarge idx2)))
        in
          ((p1, wVert * w1), (p2, wVert * w2), #z info)
        end
    in
      if ir1 = 0 then
        (* North pole: average over the 4 pixels of ring 1 *)
        let
          val info = ringInfo (ns, 1)
          val nr = #ringPix info (* 4 *)
          val dphi = twoPi / 4.0
          val i1f = ph / dphi - 0.5
          val i1 = floor64 i1f
          val w2 = i1f - Real.fromLargeInt (Int64.toLarge i1)
          val w1 = 1.0 - w2
          val z1 = #z info
          val wPole = if z1 < 1.0 then (z - z1) / (1.0 - z1) else 1.0
          val wRing = 1.0 - wPole
          val sp = #startPix info
          val j1 = Int64.mod (i1, nr)
          val j2 = Int64.mod (i1 + 1, nr)
          val j3 = Int64.mod (i1 + 2, nr)
          val j4 = Int64.mod (i1 + 3, nr)
          val q1 = wRing * w1 + 0.25 * wPole
          val q2 = wRing * w2 + 0.25 * wPole
          val q3 = 0.25 * wPole
          val q4 = 0.25 * wPole
        in
          Vector.fromList [
            (convPix (Word64.+ (sp, Word64.fromLargeInt (Int64.toLarge j1))), q1),
            (convPix (Word64.+ (sp, Word64.fromLargeInt (Int64.toLarge j2))), q2),
            (convPix (Word64.+ (sp, Word64.fromLargeInt (Int64.toLarge j3))), q3),
            (convPix (Word64.+ (sp, Word64.fromLargeInt (Int64.toLarge j4))), q4)
          ]
        end
      else if ir2 = nl4 then
        (* South pole: average over the 4 pixels of ring 4*nside - 1 *)
        let
          val info = ringInfo (ns, nl4 - 1)
          val nr = #ringPix info (* 4 *)
          val dphi = twoPi / 4.0
          val i1f = ph / dphi - 0.5
          val i1 = floor64 i1f
          val w2 = i1f - Real.fromLargeInt (Int64.toLarge i1)
          val w1 = 1.0 - w2
          val z1 = #z info
          val wPole = if z1 > ~1.0 then (z1 - z) / (z1 + 1.0) else 1.0
          val wRing = 1.0 - wPole
          val sp = #startPix info
          val j1 = Int64.mod (i1, nr)
          val j2 = Int64.mod (i1 + 1, nr)
          val j3 = Int64.mod (i1 + 2, nr)
          val j4 = Int64.mod (i1 + 3, nr)
          val q1 = wRing * w1 + 0.25 * wPole
          val q2 = wRing * w2 + 0.25 * wPole
          val q3 = 0.25 * wPole
          val q4 = 0.25 * wPole
        in
          Vector.fromList [
            (convPix (Word64.+ (sp, Word64.fromLargeInt (Int64.toLarge j1))), q1),
            (convPix (Word64.+ (sp, Word64.fromLargeInt (Int64.toLarge j2))), q2),
            (convPix (Word64.+ (sp, Word64.fromLargeInt (Int64.toLarge j3))), q3),
            (convPix (Word64.+ (sp, Word64.fromLargeInt (Int64.toLarge j4))), q4)
          ]
        end
      else
        let
          val z1 = ringZ (ns, ir1)
          val z2 = ringZ (ns, ir2)
          val w2 = if Real.== (z1, z2) then 0.5 else (z1 - z) / (z1 - z2)
          val w1 = 1.0 - w2
          val (a1, a2, _) = interpRing (ir1, w1)
          val (b1, b2, _) = interpRing (ir2, w2)
        in
          Vector.fromList [a1, a2, b1, b2]
        end
    end

  fun isValidMapVal (v : real) : bool =
    Real.isFinite v andalso Real.abs (v - unseen) > 1.0e24

  fun interpolate (ord : ordering, nside : Int64.int, map : real vector)
      {theta : real, phi : real} : real =
    let
      val ctx = "Healpix.interpolate"
      val np = nsideToNpix nside
      val () =
        if Word64.fromInt (Vector.length map) <> np then
          invalidArg (ctx, "map length does not match 12 * nside^2")
        else ()
      val weights = getInterpWeights (ord, nside) {theta = theta, phi = phi}
      val (acc, totW) =
        Vector.foldl (fn ((p, w), (s, tw)) =>
          let
            val v = Vector.sub (map, Word64.toInt p)
          in
            if isValidMapVal v then (s + w * v, tw + w) else (s, tw)
          end) (0.0, 0.0) weights
    in
      if totW <= 0.0 then unseen else acc / totW
    end

  (* ---- Region Queries (Disc, Polygon, Strip) ---- *)

  fun angDistUnit (u : AstroConst.vec3, v : AstroConst.vec3) : real =
    let
      val dx = #x u - #x v
      val dy = #y u - #y v
      val dz = #z u - #z v
      val d2 = dx * dx + dy * dy + dz * dz
      val halfChord = 0.5 * Math.sqrt (Real.max (0.0, d2))
    in
      2.0 * Math.asin (Real.min (1.0, halfChord))
    end

  (* Minimum angular distance from unit point q to great-circle arc [a, b]. *)
  fun distToArc (q : AstroConst.vec3, a : AstroConst.vec3, b : AstroConst.vec3) : real =
    let
      val nRaw = AstroConst.vecCross (a, b)
      val nn = AstroConst.vecNorm nRaw
    in
      if nn <= 1.0e~15 then angDistUnit (q, a)
      else
        let
          val n = AstroConst.vecScale (1.0 / nn, nRaw)
          val t1 = AstroConst.vecDot (q, AstroConst.vecCross (n, a))
          val t2 = AstroConst.vecDot (q, AstroConst.vecCross (b, n))
        in
          if t1 >= 0.0 andalso t2 >= 0.0 then
            let
              val s = Real.abs (AstroConst.vecDot (q, n))
            in
              Math.asin (Real.min (1.0, s))
            end
          else
            Real.min (angDistUnit (q, a), angDistUnit (q, b))
        end
    end

  fun pixOverlapsDisc (ord : ordering, nside : Int64.int, center : AstroConst.vec3, radiusRad : real, p : pix) : bool =
    if angDistUnit (center, pix2vec (ord, nside) p) <= radiusRad then true
    else if vec2pix (ord, nside) center = p then true
    else
      let
        val corners = boundaries (ord, nside) {pix = p, step = 1}
        val c0 = Vector.sub (corners, 0)
        val c1 = Vector.sub (corners, 1)
        val c2 = Vector.sub (corners, 2)
        val c3 = Vector.sub (corners, 3)
      in
        distToArc (center, c0, c1) <= radiusRad
        orelse distToArc (center, c1, c2) <= radiusRad
        orelse distToArc (center, c2, c3) <= radiusRad
        orelse distToArc (center, c3, c0) <= radiusRad
      end

  fun queryDisc (ord : ordering, nside : Int64.int)
      {center : AstroConst.vec3, radiusRad : real, inclusive : bool} : pix vector =
    let
      val ctx = "Healpix.queryDisc"
      val (order, ns) = validateNside (ctx, nside)
      val () =
        if not (Real.isFinite radiusRad) orelse radiusRad < 0.0 then
          invalidArg (ctx, "radiusRad must be finite and >= 0")
        else ()
      val (u, _) = AstroConst.vecUnit center
      val maxPixRad = 1.65 * nsideToResolutionRad ns
      val effRad = if inclusive then radiusRad + maxPixRad else radiusRad
    in
      if radiusRad >= pi then
        let
          val np = npixFast ns
          val () =
            if Word64.> (np, Word64.fromInt Vector.maxLen) then
              fail (AstroError.LimitExceeded, ctx, "full-sky query exceeds Vector.maxLen")
            else ()
        in
          Vector.tabulate (Word64.toInt np, Word64.fromInt)
        end
      else
        let
          val thetaC = Math.atan2 (Math.sqrt (#x u * #x u + #y u * #y u), #z u)
          val phiC = wrap2PiReal (Math.atan2 (#y u, #x u))
          val thLo = Real.max (0.0, thetaC - effRad)
          val thHi = Real.min (pi, thetaC + effRad)
          val nl4 = Int64.* (4, ns)
          val irMin = Int64.max (1, ringAbove (ns, Math.cos thLo))
          val irMax = Int64.min (nl4 - 1, ringAbove (ns, Math.cos thHi) + 1)
          val z0 = #z u
          val sinTheta0 = Math.sqrt (#x u * #x u + #y u * #y u)
          val cosEff = Math.cos effRad

          fun scanRing (ir, acc) =
            if ir > irMax then acc
            else
              let
                val info = ringInfo (ns, ir)
                val zr = #z info
                val sthr = Math.sqrt (Real.max (0.0, (1.0 - zr) * (1.0 + zr)))
                val nr = #ringPix info
                val nrR = Real.fromLargeInt (Int64.toLarge nr)
                val sp = #startPix info
                val shift = if #shifted info then 0.5 else 0.0
                val dphiOpt =
                  if sthr <= 1.0e~15 orelse sinTheta0 <= 1.0e~15 then
                    if z0 * zr + sinTheta0 * sthr >= cosEff then SOME pi else NONE
                  else
                    let
                      val cosDphi = (cosEff - z0 * zr) / (sinTheta0 * sthr)
                    in
                      if cosDphi <= ~1.0 then SOME pi
                      else if cosDphi >= 1.0 then
                        (* Check if exact distance at phiC is <= effRad *)
                        if z0 * zr + sinTheta0 * sthr >= cosEff then SOME 0.0 else NONE
                      else SOME (Math.acos cosDphi)
                    end
              in
                case dphiOpt of
                  NONE => scanRing (ir + 1, acc)
                | SOME dphi =>
                    let
                      val (jLo, jHi) =
                        if dphi >= pi - 1.0e~12 then (0 : Int64.int, nr - 1)
                        else
                          let
                            val phi1 = phiC - dphi
                            val phi2 = phiC + dphi
                            val a = floor64 (phi1 * nrR / twoPi - shift)
                            val b = floor64 (phi2 * nrR / twoPi - shift) + 1
                          in
                            if b - a + 1 >= nr then (0, nr - 1) else (a, b)
                          end
                      fun collect (j, lst) =
                        if j > jHi then lst
                        else
                          let
                            val idx = Int64.mod (j, nr)
                            val rp = Word64.+ (sp, Word64.fromLargeInt (Int64.toLarge idx))
                            val p =
                              case ord of
                                Ring => rp
                              | Nested =>
                                  let val (ix, iy, f) = ring2xyf (ns, rp)
                                  in xyf2nest (order, ix, iy, f) end
                            val keep =
                              if inclusive then pixOverlapsDisc (ord, ns, u, radiusRad, p)
                              else angDistUnit (u, pix2vec (ord, ns) p) <= radiusRad
                          in
                            collect (j + 1, if keep then p :: lst else lst)
                          end
                    in
                      scanRing (ir + 1, collect (jLo, acc))
                    end
              end
          val raw = Vector.fromList (List.rev (scanRing (irMin, [])))
        in
          VectorSort.sortUnique Word64.compare raw
        end
    end

  fun queryStrip (ord : ordering, nside : Int64.int)
      {theta1 : real, theta2 : real, inclusive : bool} : pix vector =
    let
      val ctx = "Healpix.queryStrip"
      val (order, ns) = validateNside (ctx, nside)
      val () =
        if not (Real.isFinite theta1) orelse not (Real.isFinite theta2) then
          invalidArg (ctx, "theta1 and theta2 must be finite")
        else if theta1 < 0.0 orelse theta2 > pi orelse theta1 > theta2 then
          invalidArg (ctx, "require 0 <= theta1 <= theta2 <= pi")
        else ()
      val maxPixRad = if inclusive then 1.5 * nsideToResolutionRad ns else 0.0
      val th1 = Real.max (0.0, theta1 - maxPixRad)
      val th2 = Real.min (pi, theta2 + maxPixRad)
      val nl4 = Int64.* (4, ns)
      val irMin = Int64.max (1, ringAbove (ns, Math.cos th1))
      val irMax = Int64.min (nl4 - 1, ringAbove (ns, Math.cos th2) + 1)
      fun scanRing (ir, acc) =
        if ir > irMax then acc
        else
          let
            val info = ringInfo (ns, ir)
            val zr = #z info
            val thr = Math.atan2 (Math.sqrt (Real.max (0.0, (1.0 - zr) * (1.0 + zr))), zr)
            val nr = #ringPix info
            val sp = #startPix info
            val inBand =
              if not inclusive then thr >= theta1 andalso thr <= theta2
              else
                let
                  val p0 =
                    case ord of
                      Ring => sp
                    | Nested =>
                        let val (ix, iy, f) = ring2xyf (ns, sp)
                        in xyf2nest (order, ix, iy, f) end
                  val corners = boundaries (ord, ns) {pix = p0, step = 1}
                  val (minTh, maxTh) =
                    Vector.foldl (fn (c, (mn, mx)) =>
                      let
                        val tc = Math.atan2 (Math.sqrt (#x c * #x c + #y c * #y c), #z c)
                      in
                        (Real.min (mn, tc), Real.max (mx, tc))
                      end) (thr, thr) corners
                in
                  maxTh >= theta1 andalso minTh <= theta2
                end
          in
            if not inBand then scanRing (ir + 1, acc)
            else
              let
                fun addAll (j, lst) =
                  if j >= nr then lst
                  else
                    let
                      val rp = Word64.+ (sp, Word64.fromLargeInt (Int64.toLarge j))
                      val p =
                        case ord of
                          Ring => rp
                        | Nested =>
                            let val (ix, iy, f) = ring2xyf (ns, rp)
                            in xyf2nest (order, ix, iy, f) end
                    in
                      addAll (j + 1, p :: lst)
                    end
              in
                scanRing (ir + 1, addAll (0, acc))
              end
          end
      val res = Vector.fromList (List.rev (scanRing (irMin, [])))
    in
      case ord of
        Ring => res
      | Nested => VectorSort.sortUnique Word64.compare res
    end

  fun segmentsIntersectSph (a : AstroConst.vec3, b : AstroConst.vec3,
                            c : AstroConst.vec3, d : AstroConst.vec3) : bool =
    let
      val n1 = AstroConst.vecCross (a, b)
      val n2 = AstroConst.vecCross (c, d)
      val line = AstroConst.vecCross (n1, n2)
      val ln = AstroConst.vecNorm line
    in
      if ln <= 1.0e~15 then false
      else
        let
          val p = AstroConst.vecScale (1.0 / ln, line)
          fun onArc (u, v, pt) =
            let
              val nn = AstroConst.vecCross (u, v)
            in
              AstroConst.vecDot (pt, AstroConst.vecCross (nn, u)) >= ~1.0e~12
              andalso AstroConst.vecDot (pt, AstroConst.vecCross (v, nn)) >= ~1.0e~12
            end
        in
          (onArc (a, b, p) andalso onArc (c, d, p))
          orelse (onArc (a, b, AstroConst.vecScale (~1.0, p))
                  andalso onArc (c, d, AstroConst.vecScale (~1.0, p)))
        end
    end

  fun queryPolygon (ord : ordering, nside : Int64.int)
      {vertices : AstroConst.vec3 vector, inclusive : bool} : pix vector =
    let
      val ctx = "Healpix.queryPolygon"
      val (_, ns) = validateNside (ctx, nside)
      val nv = Vector.length vertices
      val () =
        if nv < 3 then invalidArg (ctx, "polygon must have at least 3 vertices")
        else ()
      val verts = Vector.map (fn v => #1 (AstroConst.vecUnit v)) vertices
      val sumV = Vector.foldl (fn (v, acc) => AstroConst.vecAdd (v, acc)) (AstroConst.vec3 (0.0, 0.0, 0.0)) verts
      val (centroid, _) = AstroConst.vecUnit sumV
        handle AstroError.AstroError _ => invalidArg (ctx, "degenerate polygon vertices")
      val edges = Vector.tabulate (nv, fn i =>
        let
          val a = Vector.sub (verts, i)
          val b = Vector.sub (verts, (i + 1) mod nv)
          val n = AstroConst.vecCross (a, b)
          val nn = AstroConst.vecNorm n
          val () = if nn <= 1.0e~14 then invalidArg (ctx, "duplicate or antipodal polygon vertices") else ()
        in
          (a, b, AstroConst.vecScale (1.0 / nn, n))
        end)
      val sign =
        if AstroConst.vecDot (#3 (Vector.sub (edges, 0)), centroid) >= 0.0 then 1.0 else ~1.0
      val inwardEdges = Vector.map (fn (a, b, n) => (a, b, AstroConst.vecScale (sign, n))) edges
      fun pointInPoly (pt : AstroConst.vec3) : bool =
        Vector.all (fn (_, _, n) => AstroConst.vecDot (pt, n) >= ~1.0e~13) inwardEdges
      val boundRad = Vector.foldl (fn (v, mx) => Real.max (mx, angDistUnit (centroid, v))) 0.0 verts
      val candidates = queryDisc (ord, nside) {center = centroid, radiusRad = boundRad, inclusive = inclusive}
      val vertPixs =
        if inclusive then Vector.map (fn v => vec2pix (ord, ns) v) verts
        else Vector.fromList []
      fun overlapsPoly (p : pix) : bool =
        if pointInPoly (pix2vec (ord, ns) p) then true
        else if Vector.exists (fn vp => vp = p) vertPixs then true
        else
          let
            val corners = boundaries (ord, ns) {pix = p, step = 1}
          in
            if Vector.exists pointInPoly corners then true
            else
              let
                val c0 = Vector.sub (corners, 0)
                val c1 = Vector.sub (corners, 1)
                val c2 = Vector.sub (corners, 2)
                val c3 = Vector.sub (corners, 3)
              in
                Vector.exists (fn (va, vb, _) =>
                  segmentsIntersectSph (va, vb, c0, c1)
                  orelse segmentsIntersectSph (va, vb, c1, c2)
                  orelse segmentsIntersectSph (va, vb, c2, c3)
                  orelse segmentsIntersectSph (va, vb, c3, c0)) inwardEdges
              end
          end
      val acc = ref []
      val () =
        Vector.app (fn p =>
          if (if inclusive then overlapsPoly p else pointInPoly (pix2vec (ord, ns) p)) then
            acc := p :: (!acc)
          else ()) candidates
      val out = Vector.fromList (List.rev (!acc))
    in
      VectorSort.sortUnique Word64.compare out
    end

  (* ---- Resolution Upgrade / Downgrade ---- *)

  fun udGrade {fromOrd, fromNside, toOrd, toNside, mode} (map : real vector) : real vector =
    let
      val ctx = "Healpix.udGrade"
      val (ordFrom, nsFrom) = validateNside (ctx, fromNside)
      val (ordTo, nsTo) = validateNside (ctx, toNside)
      val npFromW = npixFast nsFrom
      val npToW = npixFast nsTo
      val () =
        if Word64.fromInt (Vector.length map) <> npFromW then
          invalidArg (ctx, "input map length does not match 12 * fromNside^2")
        else if Word64.> (npToW, Word64.fromInt Vector.maxLen) then
          fail (AstroError.LimitExceeded, ctx, "output map exceeds Vector.maxLen")
        else ()
      val npFrom = Word64.toInt npFromW
      val npTo = Word64.toInt npToW
      fun getInNest nestIdx =
        case fromOrd of
          Nested => Vector.sub (map, nestIdx)
        | Ring =>
            let
              val (ix, iy, f) = nest2xyf (ordFrom, Word64.fromInt nestIdx)
              val rp = xyf2ring (nsFrom, ix, iy, f)
            in
              Vector.sub (map, Word64.toInt rp)
            end
    in
      if nsTo = nsFrom then
        if fromOrd = toOrd then map
        else
          Vector.tabulate (npTo, fn i =>
            let
              val srcIdx =
                case (fromOrd, toOrd) of
                  (Ring, Nested) =>
                    let val (ix, iy, f) = nest2xyf (ordTo, Word64.fromInt i)
                    in Word64.toInt (xyf2ring (nsFrom, ix, iy, f)) end
                | (Nested, Ring) =>
                    let val (ix, iy, f) = ring2xyf (nsTo, Word64.fromInt i)
                    in Word64.toInt (xyf2nest (ordFrom, ix, iy, f)) end
                | _ => i
            in
              Vector.sub (map, srcIdx)
            end)
      else if nsTo < nsFrom then
        let
          val shift = Word.fromInt (2 * (ordFrom - ordTo))
          val nSub = Word64.toInt (Word64.<< (0w1, shift))
          fun nestVal pOut =
            let
              val base = Word64.toInt (Word64.<< (Word64.fromInt pOut, shift))
              fun loop (k, sum, cnt) =
                if k >= nSub then
                  if cnt = 0 then unseen
                  else case mode of GradeMean => sum / Real.fromInt cnt | GradeSum => sum
                else
                  let
                    val v = getInNest (base + k)
                  in
                    if isValidMapVal v then loop (k + 1, sum + v, cnt + 1)
                    else loop (k + 1, sum, cnt)
                  end
            in
              loop (0, 0.0, 0)
            end
        in
          case toOrd of
            Nested => Vector.tabulate (npTo, nestVal)
          | Ring => Vector.tabulate (npTo, fn rp =>
              let val (ix, iy, f) = ring2xyf (nsTo, Word64.fromInt rp)
              in nestVal (Word64.toInt (xyf2nest (ordTo, ix, iy, f))) end)
        end
      else
        let
          val shift = Word.fromInt (2 * (ordTo - ordFrom))
          val scaleFactor = Real.fromLargeInt (Word64.toLargeInt (Word64.<< (0w1, shift)))
          val _ = npFrom
          fun nestVal pOut =
            let
              val parent = Word64.toInt (Word64.>> (Word64.fromInt pOut, shift))
              val v = getInNest parent
            in
              if not (isValidMapVal v) then unseen
              else case mode of GradeMean => v | GradeSum => v / scaleFactor
            end
        in
          case toOrd of
            Nested => Vector.tabulate (npTo, nestVal)
          | Ring => Vector.tabulate (npTo, fn rp =>
              let val (ix, iy, f) = ring2xyf (nsTo, Word64.fromInt rp)
              in nestVal (Word64.toInt (xyf2nest (ordTo, ix, iy, f))) end)
        end
    end

  (* ---- FITS HEALPix Map I/O ---- *)

  fun extractFlatNumericColumn (ctx : string, tbl : FitsTable.t, sp : FitsTable.column_spec,
                                npix : int, badData : real) : real vector =
    let
      val colName = #name sp
      val cells = FitsTable.getColumn (tbl, colName)
      val scale = getOpt (#tscale sp, 1.0)
      val zero = getOpt (#tzero sp, 0.0)
      val tnullOpt = #tnull sp
      val arr = Array.array (npix, unseen)
      val pos = ref 0
      fun emit v =
        if !pos >= npix then fail (AstroError.FormatError, ctx, "column '" ^ colName ^ "' exceeds npix")
        else (
          Array.update (arr, !pos, v);
          pos := !pos + 1
        )
      fun scaleReal v =
        if not (Real.isFinite v) orelse Real.abs (v - badData) <= 1.0e24 orelse Real.abs (v - unseen) <= 1.0e24 then
          unseen
        else zero + scale * v
      fun scaleInt (raw : Int64.int) =
        case tnullOpt of
          SOME tn => if tn = raw then unseen else zero + scale * Real.fromLargeInt (Int64.toLarge raw)
        | NONE => zero + scale * Real.fromLargeInt (Int64.toLarge raw)
      val () = Vector.app (fn cell =>
        case cell of
          FitsTable.Float32Cell v => Vector.app (fn x => emit (scaleReal x)) v
        | FitsTable.Float64Cell v => Vector.app (fn x => emit (scaleReal x)) v
        | FitsTable.Int16Cell v => Vector.app (fn x => emit (scaleInt (Int64.fromInt x))) v
        | FitsTable.Int32Cell v => Vector.app (fn x => emit (scaleInt (Int64.fromLarge (Int32.toLarge x)))) v
        | FitsTable.Int64Cell v => Vector.app (fn x => emit (scaleInt x)) v
        | FitsTable.ByteCell v => Word8Vector.app (fn x => emit (scaleInt (Int64.fromInt (Word8.toInt x)))) v
        | FitsTable.NullCell => emit unseen
        | _ => fail (AstroError.FormatError, ctx, "non-numeric column '" ^ colName ^ "' in HEALPix FITS table")) cells
      val () =
        if !pos <> npix then
          fail (AstroError.FormatError, ctx, "column '" ^ colName ^ "' element count (" ^ Int.toString (!pos) ^ ") <> npix (" ^ Int.toString npix ^ ")")
        else ()
    in
      Array.vector arr
    end

  fun readFitsMap (hdu : Fits.hdu) : fits_map =
    let
      val ctx = "Healpix.readFitsMap"
      val tbl =
        case #data hdu of
          Fits.TableData t => t
        | _ => fail (AstroError.FormatError, ctx, "HEALPix FITS HDU must be a BINTABLE")
      val hdr = #header hdu
      val () =
        case Fits.getString (hdr, "PIXTYPE") of
          SOME pt =>
            if Ascii.toUpper (Ascii.trim pt) = "HEALPIX" then ()
            else fail (AstroError.FormatError, ctx, "PIXTYPE is not HEALPIX: " ^ pt)
        | NONE => ()
      val ordStr =
        case Fits.getString (hdr, "ORDERING") of
          SOME s => Ascii.toUpper (Ascii.trim s)
        | NONE => fail (AstroError.MissingData, ctx, "missing ORDERING keyword in HEALPix FITS HDU")
      val ord =
        if ordStr = "RING" then Ring
        else if ordStr = "NESTED" then Nested
        else fail (AstroError.FormatError, ctx, "invalid HEALPix ORDERING: " ^ ordStr)
      val nside =
        case Fits.getInt64 (hdr, "NSIDE") of
          SOME ns => #2 (validateNside (ctx, ns))
        | NONE => fail (AstroError.MissingData, ctx, "missing NSIDE keyword in HEALPix FITS HDU")
      val npixW = npixFast nside
      val () =
        if Word64.> (npixW, Word64.fromInt Vector.maxLen) then
          fail (AstroError.LimitExceeded, ctx, "HEALPix map exceeds Vector.maxLen")
        else ()
      val npix = Word64.toInt npixW
      val coordsys = Fits.getString (hdr, "COORDSYS")
      val indxschm =
        case Fits.getString (hdr, "INDXSCHM") of
          SOME s => Ascii.toUpper (Ascii.trim s)
        | NONE => "IMPLICIT"
      val badData = getOpt (Fits.getReal (hdr, "BAD_DATA"), unseen)
      val specs = FitsTable.schema tbl
    in
      if indxschm = "IMPLICIT" then
        let
          val cols = List.map (fn (sp : FitsTable.column_spec) =>
            (#name sp, extractFlatNumericColumn (ctx, tbl, sp, npix, badData))) specs
        in
          {ordering = ord, nside = nside, coordsys = coordsys, columns = cols}
        end
      else if indxschm = "EXPLICIT" then
        let
          val pixCol = FitsTable.getInt64s (tbl, "PIXEL")
          val nrows = Vector.length pixCol
          val valSpecs = List.filter (fn (sp : FitsTable.column_spec) =>
            Ascii.toUpper (Ascii.trim (#name sp)) <> "PIXEL") specs
          val cols = List.map (fn (sp : FitsTable.column_spec) =>
            let
              val arr = Array.array (npix, unseen)
              val rawOpt = FitsTable.getReals (tbl, #name sp)
              fun fill r =
                if r >= nrows then ()
                else
                  (case (Vector.sub (pixCol, r), Vector.sub (rawOpt, r)) of
                     (SOME p64, SOME v) =>
                       if p64 < 0 orelse p64 >= Int64.fromInt npix then
                         outOfRange (ctx, "EXPLICIT PIXEL index out of bounds")
                       else
                         let
                           val fv = if not (Real.isFinite v) orelse Real.abs (v - badData) <= 1.0e24 then unseen else v
                         in
                           Array.update (arr, Int64.toInt p64, fv)
                         end
                   | _ => ();
                   fill (r + 1))
            in
              fill 0;
              (#name sp, Array.vector arr)
            end) valSpecs
        in
          {ordering = ord, nside = nside, coordsys = coordsys, columns = cols}
        end
      else
        fail (AstroError.UnsupportedFeature, ctx, "unsupported INDXSCHM: " ^ indxschm)
    end

  fun writeFitsMap ({ordering, nside, coordsys, columns} : fits_map) : Fits.hdu =
    let
      val ctx = "Healpix.writeFitsMap"
      val (_, ns) = validateNside (ctx, nside)
      val npixW = npixFast ns
      val () =
        if List.null columns then invalidArg (ctx, "columns must be non-empty")
        else if Word64.> (npixW, Word64.fromInt Vector.maxLen) then
          fail (AstroError.LimitExceeded, ctx, "HEALPix map exceeds Vector.maxLen")
        else ()
      val npix = Word64.toInt npixW
      val () = List.app (fn (nm, v) =>
        if Vector.length v <> npix then
          invalidArg (ctx, "column '" ^ nm ^ "' length does not match 12*nside^2")
        else ()) columns
      val rep = if npix >= 1024 andalso npix mod 1024 = 0 then 1024 else 1
      val nrows = npix div rep
      val tblCols = List.map (fn (nm, v) =>
        let
          val sp : FitsTable.column_spec = {
            name = nm,
            colType = FitsTable.ColFloat64,
            repeat = FitsTable.Fixed rep,
            tdim = NONE,
            unit = NONE,
            tscale = NONE,
            tzero = NONE,
            tnull = NONE,
            tdisp = NONE,
            comment = NONE
          }
          val cells = Vector.tabulate (nrows, fn r =>
            let
              val off = r * rep
              val cellVec = Vector.tabulate (rep, fn k => Vector.sub (v, off + k))
            in
              FitsTable.Float64Cell cellVec
            end)
        in
          {spec = sp, cells = cells} : FitsTable.column
        end) columns
      val tbl = FitsTable.fromColumns tblCols
      val ordStr = case ordering of Ring => "RING" | Nested => "NESTED"
      val hdr0 = Fits.emptyHeader
      val hdr1 = Fits.setCard (hdr0, "PIXTYPE", Fits.ValString "HEALPIX", SOME "HEALPix pixelization")
      val hdr2 = Fits.setCard (hdr1, "ORDERING", Fits.ValString ordStr, SOME "Pixel ordering scheme")
      val hdr3 = Fits.setCard (hdr2, "NSIDE", Fits.ValInt (Int64.toLarge ns), SOME "Resolution parameter")
      val hdr4 = Fits.setCard (hdr3, "INDXSCHM", Fits.ValString "IMPLICIT", SOME "Indexing: IMPLICIT or EXPLICIT")
      val hdr5 = Fits.setCard (hdr4, "FIRSTPIX", Fits.ValInt 0, SOME "First pixel index")
      val hdr6 = Fits.setCard (hdr5, "LASTPIX", Fits.ValInt (IntInf.- (Word64.toLargeInt npixW, 1)), SOME "Last pixel index")
      val hdr7 = Fits.setCard (hdr6, "BAD_DATA", Fits.ValReal unseen, SOME "Sentinel value for bad pixels")
      val hdr =
        case coordsys of
          SOME cs => Fits.setCard (hdr7, "COORDSYS", Fits.ValString cs, SOME "Coordinate frame (G/C/E)")
        | NONE => hdr7
    in
      Fits.binTableHdu (SOME "xtension", hdr, tbl)
    end

  (* ---- Spherical Harmonic Transforms (SHT) ---- *)

  fun almIndex (lmax : int, l : int, m : int) : int =
    (m * (2 * lmax + 3 - m)) div 2 + (l - m)

  fun almNumCoeffs (lmax : int) : int =
    ((lmax + 1) * (lmax + 2)) div 2

  fun almLmax (a : alm) : int = #lmax a

  fun almGet (a : alm, l : int, m : int) : Complex.t =
    let
      val lmax = #lmax a
    in
      if m < 0 orelse l < m orelse l > lmax then
        outOfRange ("Healpix.almGet", "require 0 <= m <= l <= lmax")
      else
        Vector.sub (#data a, almIndex (lmax, l, m))
    end

  fun almFromFn {lmax : int} (f : int * int -> Complex.t) : alm =
    let
      val ctx = "Healpix.almFromFn"
      val () = if lmax < 0 then invalidArg (ctx, "lmax must be >= 0") else ()
      val total = almNumCoeffs lmax
      val arr = Array.array (total, Complex.zero)
      fun loopM m =
        if m > lmax then ()
        else
          let
            fun loopL l =
              if l > lmax then ()
              else
                let
                  val z = f (l, m)
                  val z' = if m = 0 then {re = #re z, im = 0.0} else z
                in
                  Array.update (arr, almIndex (lmax, l, m), z');
                  loopL (l + 1)
                end
          in
            loopL m;
            loopM (m + 1)
          end
    in
      loopM 0;
      {lmax = lmax, data = Array.vector arr}
    end

  (* Underflow-safe scaled associated Legendre generator (HEALPix ylmgen style).
     Computes normalized Y_{l,m}(theta, 0) = lambda_{l,m}(cos theta) for l = m .. lmax
     at fixed m, storing into outY[m .. lmax].
     Scale factor: 2^300 per step so sin^m(theta) never underflows IEEE-754 double. *)
  val ylmScaleUp : real = 2.037035976334486e90    (* 2^300 *)
  val ylmScaleDn : real = 4.9090934652977266e~91  (* 2^-300 *)
  val invSqrt4Pi : real = 1.0 / Math.sqrt (4.0 * pi)

  fun precomputeYlmRec (lmax : int) : real vector * real vector =
    let
      val total = almNumCoeffs lmax
      val invD = Array.array (total, 0.0)
      val cOverD = Array.array (total, 0.0)
      fun loopM m =
        if m > lmax then ()
        else
          let
            val m2 = Real.fromInt m * Real.fromInt m
            fun loopL l =
              if l >= lmax then ()
              else
                let
                  val dl = Real.fromInt l
                  val lp1 = Real.fromInt (l + 1)
                  val d = Math.sqrt ((lp1 * lp1 - m2) / ((2.0 * dl + 1.0) * (2.0 * dl + 3.0)))
                  val c = Math.sqrt ((dl * dl - m2) / (4.0 * dl * dl - 1.0))
                  val idx = almIndex (lmax, l, m)
                in
                  Array.update (invD, idx, 1.0 / d);
                  Array.update (cOverD, idx, c / d);
                  loopL (l + 1)
                end
          in
            loopL m;
            loopM (m + 1)
          end
    in
      loopM 0;
      (Array.vector invD, Array.vector cOverD)
    end

  fun evalYlmColumn (lmax : int, invD : real vector, cOverD : real vector,
                     cth : real, sth : real, m : int,
                     diagVal : real, diagScale : int,
                     outY : real array) : real * int =
    let
      (* Advance diagonal from m-1 -> m (caller passes m=0 seed separately). *)
      val (curVal0, curScale0) =
        if m = 0 then (invSqrt4Pi, 0)
        else
          let
            val fm = Real.fromInt m
            val factor = ~(Math.sqrt ((2.0 * fm + 1.0) / (2.0 * fm))) * sth
            val v0 = diagVal * factor
          in
            if Real.!= (v0, 0.0) andalso Real.abs v0 < 1.0e~100 then
              (v0 * ylmScaleUp, diagScale + 1)
            else
              (v0, diagScale)
          end
      fun emit (l, v, sc) =
        if sc = 0 then Array.update (outY, l, v)
        else if sc = 1 then Array.update (outY, l, v * ylmScaleDn)
        else Array.update (outY, l, 0.0)
      val () = emit (m, curVal0, curScale0)
      val () =
        if m + 1 <= lmax then
          let
            val y1 = Math.sqrt (Real.fromInt (2 * m + 3)) * cth * curVal0
            val () = emit (m + 1, y1, curScale0)
            fun loopL (l, yPrev, yCurr, sc) =
              if l >= lmax then ()
              else
                let
                  val idx = almIndex (lmax, l, m)
                  val yNext0 = cth * yCurr * Vector.sub (invD, idx) - yPrev * Vector.sub (cOverD, idx)
                  val (yCurr', yNext', sc') =
                    if sc > 0 andalso Real.abs yNext0 > 1.0e100 then
                      (yCurr * ylmScaleDn, yNext0 * ylmScaleDn, sc - 1)
                    else if Real.!= (yNext0, 0.0) andalso Real.abs yNext0 < 1.0e~100 then
                      (yCurr * ylmScaleUp, yNext0 * ylmScaleUp, sc + 1)
                    else
                      (yCurr, yNext0, sc)
                in
                  emit (l + 1, yNext', sc');
                  loopL (l + 1, yCurr', yNext', sc')
                end
          in
            loopL (m + 1, curVal0, y1, curScale0)
          end
        else ()
    in
      (curVal0, curScale0)
    end

  fun map2almPass (ctx : string, nside : Int64.int, lmax : int, ringMap : real vector) : alm =
    let
      val (invD, cOverD) = precomputeYlmRec lmax
      val total = almNumCoeffs lmax
      val almRe = Array.array (total, 0.0)
      val almIm = Array.array (total, 0.0)
      val omegaPix = nsideToPixAreaSr nside
      val nl2 = Int64.toInt (Int64.* (2, nside))
      val nl4 = 2 * nl2
      val eqPlan = withFftError ctx (fn () => FftPlan.planC128 nl4)
      val eqScratch = withFftError ctx (fn () => FftPlan.allocScratch eqPlan)
      val maxRingLen = nl4
      val reN = RealArray.array (maxRingLen, 0.0)
      val imN = RealArray.array (maxRingLen, 0.0)
      val reS = RealArray.array (maxRingLen, 0.0)
      val imS = RealArray.array (maxRingLen, 0.0)
      val fPlusRe = Array.array (lmax + 1, 0.0)
      val fPlusIm = Array.array (lmax + 1, 0.0)
      val fMinusRe = Array.array (lmax + 1, 0.0)
      val fMinusIm = Array.array (lmax + 1, 0.0)
      val yCol = Array.array (lmax + 1, 0.0)

      fun clearArr (arr, len) =
        let fun lp i = if i >= len then () else (Array.update (arr, i, 0.0); lp (i + 1))
        in lp 0 end

      fun loadRing (sp : int, nr : int, reA : RealArray.array, imA : RealArray.array) =
        let
          fun lp j =
            if j >= nr then ()
            else
              let
                val v = Vector.sub (ringMap, sp + j)
              in
                RealArray.update (reA, j, if isValidMapVal v then v else 0.0);
                RealArray.update (imA, j, 0.0);
                lp (j + 1)
              end
        in
          lp 0
        end

      fun phaseShiftRing (nr : int, phi0 : real, reA : RealArray.array, imA : RealArray.array,
                          outRe : real array, outIm : real array) =
        let
          fun lp m =
            if m > lmax then ()
            else
              let
                val k = m mod nr
                val fr = RealArray.sub (reA, k)
                val fi = RealArray.sub (imA, k)
                val ang = ~(Real.fromInt m) * phi0
                val c = Math.cos ang
                val s = Math.sin ang
              in
                Array.update (outRe, m, fr * c - fi * s);
                Array.update (outIm, m, fr * s + fi * c);
                lp (m + 1)
              end
        in
          lp 0
        end

      fun processPair ir =
        if ir > nl2 then ()
        else
          let
            val irInt64 = Int64.fromInt ir
            val infoN = ringInfo (nside, irInt64)
            val nr = Int64.toInt (#ringPix infoN)
            val spN = Word64.toInt (#startPix infoN)
            val phi0 = if #shifted infoN then pi / Real.fromInt nr else 0.0
            val (pl, sc) =
              if nr = nl4 then (eqPlan, eqScratch)
              else
                withFftError ctx (fn () =>
                  let val p = FftPlan.planC128 nr
                  in (p, FftPlan.allocScratch p) end)
            val () = loadRing (spN, nr, reN, imN)
            val () =
              withFftError ctx (fn () =>
                FftPlan.execC128SplitInPlace (pl, sc)
                  {forward = true, norm = FftPlan.Unnormalized} (reN, imN))
            val isEq = (ir = nl2)
            val () =
              if isEq then
                phaseShiftRing (nr, phi0, reN, imN, fPlusRe, fPlusIm)
              else
                let
                  val infoS = ringInfo (nside, Int64.fromInt (nl4 - ir))
                  val spS = Word64.toInt (#startPix infoS)
                  val () = loadRing (spS, nr, reS, imS)
                  val () =
                    withFftError ctx (fn () =>
                      FftPlan.execC128SplitInPlace (pl, sc)
                        {forward = true, norm = FftPlan.Unnormalized} (reS, imS))
                  fun combine m =
                    if m > lmax then ()
                    else
                      let
                        val k = m mod nr
                        val ang = ~(Real.fromInt m) * phi0
                        val c = Math.cos ang
                        val s = Math.sin ang
                        val nrR = RealArray.sub (reN, k)
                        val nrI = RealArray.sub (imN, k)
                        val srR = RealArray.sub (reS, k)
                        val srI = RealArray.sub (imS, k)
                        val nPr = nrR * c - nrI * s
                        val nPi = nrR * s + nrI * c
                        val sPr = srR * c - srI * s
                        val sPi = srR * s + srI * c
                      in
                        Array.update (fPlusRe, m, nPr + sPr);
                        Array.update (fPlusIm, m, nPi + sPi);
                        Array.update (fMinusRe, m, nPr - sPr);
                        Array.update (fMinusIm, m, nPi - sPi);
                        combine (m + 1)
                      end
                in
                  combine 0
                end
            val cth = #z infoN
            val sth = Math.sqrt (Real.max (0.0, (1.0 - cth) * (1.0 + cth)))
            val () = if isEq then clearArr (fMinusRe, lmax + 1) else ()
            val () = if isEq then clearArr (fMinusIm, lmax + 1) else ()
            fun loopM (m, dv, ds) =
              if m > lmax then ()
              else
                let
                  val (dv', ds') = evalYlmColumn (lmax, invD, cOverD, cth, sth, m, dv, ds, yCol)
                  val fpr = Array.sub (fPlusRe, m)
                  val fpi = Array.sub (fPlusIm, m)
                  val fmr = Array.sub (fMinusRe, m)
                  val fmi = Array.sub (fMinusIm, m)
                  fun loopL (l, evenParity) =
                    if l > lmax then ()
                    else
                      let
                        val y = Array.sub (yCol, l) * omegaPix
                        val idx = almIndex (lmax, l, m)
                        val (fr, fi) = if evenParity then (fpr, fpi) else (fmr, fmi)
                      in
                        Array.update (almRe, idx, Array.sub (almRe, idx) + y * fr);
                        if m > 0 then
                          Array.update (almIm, idx, Array.sub (almIm, idx) + y * fi)
                        else ();
                        loopL (l + 1, not evenParity)
                      end
                in
                  loopL (m, true);
                  loopM (m + 1, dv', ds')
                end
          in
            loopM (0, 0.0, 0);
            processPair (ir + 1)
          end
      val () = processPair 1
    in
      {
        lmax = lmax,
        data = Vector.tabulate (total, fn i => {re = Array.sub (almRe, i), im = Array.sub (almIm, i)})
      }
    end

  fun alm2map ({nside : Int64.int}) (a : alm) : real vector =
    let
      val ctx = "Healpix.alm2map"
      val (_, ns) = validateNside (ctx, nside)
      val npixW = npixFast ns
      val () =
        if Word64.> (npixW, Word64.fromInt Vector.maxLen) then
          fail (AstroError.LimitExceeded, ctx, "map exceeds Vector.maxLen")
        else ()
      val npix = Word64.toInt npixW
      val outMap = Array.array (npix, 0.0)
      val lmax = #lmax a
      val data = #data a
      val (invD, cOverD) = precomputeYlmRec lmax
      val nl2 = Int64.toInt (Int64.* (2, ns))
      val nl4 = 2 * nl2
      val eqPlan = withFftError ctx (fn () => FftPlan.planC128 nl4)
      val eqScratch = withFftError ctx (fn () => FftPlan.allocScratch eqPlan)
      val reN = RealArray.array (nl4, 0.0)
      val imN = RealArray.array (nl4, 0.0)
      val reS = RealArray.array (nl4, 0.0)
      val imS = RealArray.array (nl4, 0.0)
      val yCol = Array.array (lmax + 1, 0.0)

      fun clearArr (arr : RealArray.array, len : int) =
        let fun lp i = if i >= len then () else (RealArray.update (arr, i, 0.0); lp (i + 1))
        in lp 0 end

      fun processPair ir =
        if ir > nl2 then ()
        else
          let
            val irInt64 = Int64.fromInt ir
            val infoN = ringInfo (ns, irInt64)
            val nr = Int64.toInt (#ringPix infoN)
            val spN = Word64.toInt (#startPix infoN)
            val phi0 = if #shifted infoN then pi / Real.fromInt nr else 0.0
            val (pl, sc) =
              if nr = nl4 then (eqPlan, eqScratch)
              else
                withFftError ctx (fn () =>
                  let val p = FftPlan.planC128 nr
                  in (p, FftPlan.allocScratch p) end)
            val isEq = (ir = nl2)
            val cth = #z infoN
            val sth = Math.sqrt (Real.max (0.0, (1.0 - cth) * (1.0 + cth)))
            val () = clearArr (reN, nr)
            val () = clearArr (imN, nr)
            val () = if not isEq then (clearArr (reS, nr); clearArr (imS, nr)) else ()

            fun loopM (m, dv, ds) =
              if m > lmax then ()
              else
                let
                  val (dv', ds') = evalYlmColumn (lmax, invD, cOverD, cth, sth, m, dv, ds, yCol)
                  fun loopL (l, evenParity, eRe, eIm, oRe, oIm) =
                    if l > lmax then (eRe, eIm, oRe, oIm)
                    else
                      let
                        val y = Array.sub (yCol, l)
                        val c = Vector.sub (data, almIndex (lmax, l, m))
                        val ar = y * #re c
                        val ai = y * #im c
                      in
                        if evenParity then loopL (l + 1, false, eRe + ar, eIm + ai, oRe, oIm)
                        else loopL (l + 1, true, eRe, eIm, oRe + ar, oIm + ai)
                      end
                  val (eRe, eIm, oRe, oIm) = loopL (m, true, 0.0, 0.0, 0.0, 0.0)
                  val weight = if m = 0 then 1.0 else 2.0
                  val nRe0 = weight * (eRe + oRe)
                  val nIm0 = weight * (eIm + oIm)
                  val sRe0 = weight * (eRe - oRe)
                  val sIm0 = weight * (eIm - oIm)
                  val ang = Real.fromInt m * phi0
                  val cs = Math.cos ang
                  val sn = Math.sin ang
                  val nRe = nRe0 * cs - nIm0 * sn
                  val nIm = nRe0 * sn + nIm0 * cs
                  val k = m mod nr
                in
                  RealArray.update (reN, k, RealArray.sub (reN, k) + nRe);
                  RealArray.update (imN, k, RealArray.sub (imN, k) + nIm);
                  if not isEq then
                    let
                      val sRe = sRe0 * cs - sIm0 * sn
                      val sIm = sRe0 * sn + sIm0 * cs
                    in
                      RealArray.update (reS, k, RealArray.sub (reS, k) + sRe);
                      RealArray.update (imS, k, RealArray.sub (imS, k) + sIm)
                    end
                  else ();
                  loopM (m + 1, dv', ds')
                end
            val () = loopM (0, 0.0, 0)
            val () =
              withFftError ctx (fn () =>
                FftPlan.execC128SplitInPlace (pl, sc)
                  {forward = false, norm = FftPlan.Unnormalized} (reN, imN))
            fun storeN j =
              if j >= nr then ()
              else (Array.update (outMap, spN + j, RealArray.sub (reN, j)); storeN (j + 1))
            val () = storeN 0
            val () =
              if not isEq then
                let
                  val infoS = ringInfo (ns, Int64.fromInt (nl4 - ir))
                  val spS = Word64.toInt (#startPix infoS)
                  val () =
                    withFftError ctx (fn () =>
                      FftPlan.execC128SplitInPlace (pl, sc)
                        {forward = false, norm = FftPlan.Unnormalized} (reS, imS))
                  fun storeS j =
                    if j >= nr then ()
                    else (Array.update (outMap, spS + j, RealArray.sub (reS, j)); storeS (j + 1))
                in
                  storeS 0
                end
              else ()
          in
            processPair (ir + 1)
          end
      val () = processPair 1
    in
      Array.vector outMap
    end

  fun map2alm {nside : Int64.int, lmax : int, iter : int} (ringMap : real vector) : alm =
    let
      val ctx = "Healpix.map2alm"
      val (_, ns) = validateNside (ctx, nside)
      val np = nsideToNpix ns
      val () =
        if Word64.fromInt (Vector.length ringMap) <> np then
          invalidArg (ctx, "ringMap length does not match 12 * nside^2")
        else if lmax < 0 then
          invalidArg (ctx, "lmax must be >= 0")
        else if iter < 0 then
          invalidArg (ctx, "iter must be >= 0")
        else ()
      val a0 = map2almPass (ctx, ns, lmax, ringMap)
      fun refine (k, curAlm : alm) =
        if k >= iter then curAlm
        else
          let
            val synth = alm2map {nside = ns} curAlm
            val resMap = Vector.tabulate (Vector.length ringMap, fn i =>
              let val v = Vector.sub (ringMap, i)
              in if isValidMapVal v then v - Vector.sub (synth, i) else 0.0 end)
            val delta = map2almPass (ctx, ns, lmax, resMap)
            val dCur = #data curAlm
            val dDel = #data delta
            val nextData = Vector.tabulate (Vector.length dCur, fn i =>
              Complex.add (Vector.sub (dCur, i), Vector.sub (dDel, i)))
          in
            refine (k + 1, {lmax = lmax, data = nextData})
          end
    in
      refine (0, a0)
    end

  fun alm2cl (a : alm) : real vector =
    let
      val lmax = #lmax a
      val data = #data a
    in
      Vector.tabulate (lmax + 1, fn l =>
        let
          val c0 = Vector.sub (data, almIndex (lmax, l, 0))
          val s0 = Complex.absSq c0
          fun sumM (m, acc) =
            if m > l then acc
            else
              let
                val cm = Vector.sub (data, almIndex (lmax, l, m))
              in
                sumM (m + 1, acc + 2.0 * Complex.absSq cm)
              end
          val tot = sumM (1, s0)
        in
          tot / Real.fromInt (2 * l + 1)
        end)
    end

  fun alm2clCross (a : alm, b : alm) : real vector =
    let
      val lmaxA = #lmax a
      val lmaxB = #lmax b
      val lmax = Int.min (lmaxA, lmaxB)
      val dA = #data a
      val dB = #data b
    in
      Vector.tabulate (lmax + 1, fn l =>
        let
          val a0 = Vector.sub (dA, almIndex (lmaxA, l, 0))
          val b0 = Vector.sub (dB, almIndex (lmaxB, l, 0))
          val s0 = #re a0 * #re b0 + #im a0 * #im b0
          fun sumM (m, acc) =
            if m > l then acc
            else
              let
                val am = Vector.sub (dA, almIndex (lmaxA, l, m))
                val bm = Vector.sub (dB, almIndex (lmaxB, l, m))
                val prodRe = #re am * #re bm + #im am * #im bm
              in
                sumM (m + 1, acc + 2.0 * prodRe)
              end
          val tot = sumM (1, s0)
        in
          tot / Real.fromInt (2 * l + 1)
        end)
    end

  fun anafast args ringMap =
    alm2cl (map2alm args ringMap)

  fun smoothAlm {fwhmRad : real} (a : alm) : alm =
    let
      val ctx = "Healpix.smoothAlm"
      val () =
        if not (Real.isFinite fwhmRad) orelse fwhmRad < 0.0 then
          invalidArg (ctx, "fwhmRad must be finite and >= 0")
        else ()
    in
      if Real.== (fwhmRad, 0.0) then a
      else
        let
          val sigma = fwhmRad / Math.sqrt (8.0 * Math.ln 2.0)
          val s2 = 0.5 * sigma * sigma
          val lmax = #lmax a
          val data = #data a
          val bl = Vector.tabulate (lmax + 1, fn l =>
            let val dl = Real.fromInt l
            in Math.exp (~s2 * dl * (dl + 1.0)) end)
          val arr = Array.array (Vector.length data, Complex.zero)
          fun loopM m =
            if m > lmax then ()
            else
              let
                fun loopL l =
                  if l > lmax then ()
                  else
                    let
                      val idx = almIndex (lmax, l, m)
                      val b = Vector.sub (bl, l)
                    in
                      Array.update (arr, idx, Complex.scale (b, Vector.sub (data, idx)));
                      loopL (l + 1)
                    end
              in
                loopL m;
                loopM (m + 1)
              end
        in
          loopM 0;
          {lmax = lmax, data = Array.vector arr}
        end
    end

  fun smoothMap {nside : Int64.int, lmax : int, fwhmRad : real, iter : int} (ringMap : real vector) : real vector =
    let
      val a = map2alm {nside = nside, lmax = lmax, iter = iter} ringMap
      val sm = smoothAlm {fwhmRad = fwhmRad} a
    in
      alm2map {nside = nside} sm
    end

  fun gaussianPair (rng : Random.gen) : real * real * Random.gen =
    let
      fun drawU1 r =
        let
          val (u, r') = Random.real r
        in
          if u <= 1.0e~300 then drawU1 r' else (u, r')
        end
      val (u1, rng1) = drawU1 rng
      val (u2, rng2) = Random.real rng1
      val mag = Math.sqrt (~2.0 * Math.ln u1)
      val theta = twoPi * u2
    in
      (mag * Math.cos theta, mag * Math.sin theta, rng2)
    end

  fun synfast {nside : Int64.int, cl : real vector, fwhmRadOpt : real option} (rng : Random.gen)
      : real vector * Random.gen =
    let
      val ctx = "Healpix.synfast"
      val (_, ns) = validateNside (ctx, nside)
      val lmax = Vector.length cl - 1
      val () = if lmax < 0 then invalidArg (ctx, "cl must be non-empty") else ()
      val () = Vector.app (fn c =>
        if not (Real.isFinite c) orelse c < 0.0 then
          invalidArg (ctx, "C_l values must be finite and >= 0")
        else ()) cl
      val total = almNumCoeffs lmax
      val arr = Array.array (total, Complex.zero)
      val rngRef = ref rng
      fun nextGauss () =
        let val (g1, g2, r') = gaussianPair (!rngRef)
        in rngRef := r'; (g1, g2) end
      fun loopL l =
        if l > lmax then ()
        else
          let
            val clVal = Vector.sub (cl, l)
            val sd0 = Math.sqrt clVal
            val sdM = Math.sqrt (0.5 * clVal)
            val (g0, _) = nextGauss ()
            val () = Array.update (arr, almIndex (lmax, l, 0), Complex.fromReal (sd0 * g0))
            fun loopM m =
              if m > l then ()
              else
                let
                  val (gr, gi) = nextGauss ()
                in
                  Array.update (arr, almIndex (lmax, l, m), {re = sdM * gr, im = sdM * gi});
                  loopM (m + 1)
                end
          in
            loopM 1;
            loopL (l + 1)
          end
      val () = loopL 0
      val a0 : alm = {lmax = lmax, data = Array.vector arr}
      val a =
        case fwhmRadOpt of
          NONE => a0
        | SOME fwhm => smoothAlm {fwhmRad = fwhm} a0
    in
      (alm2map {nside = ns} a, !rngRef)
    end
end
