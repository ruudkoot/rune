(* Core quantum chemistry volumetric grids, triclinic Marching Cubes via
   `MeshImplicit`, Molden GTO/MO grid evaluation, CODATA 2022 constants via
   `PhysConst`, and Huckel molecular orbital solver.

   Implements: CHEM_QUANTUM *)
structure ChemQuantum :> CHEM_QUANTUM =
struct
  structure G3 = Geom3d

  (* ---- CODATA 2022 Atomic-Unit Conversion Constants (from lib/units PhysConst) ---- *)

  val bohrToAng : real =
    UncertainQuantity.value (UncertainQuantity.to (PhysConst.bohrRadius, SiUnits.angstrom))
  val angToBohr : real = 1.0 / bohrToAng
  val auToDebye : real =
    UncertainQuantity.value PhysConst.eCharge
    * UncertainQuantity.value PhysConst.bohrRadius
    * UncertainQuantity.value PhysConst.c
    * 1.0e21
  val piVal : real = Math.pi

  fun smlRealToAscii (s : string) : string =
    String.map (fn c => if c = #"~" then #"-" else c) s

  fun fmtFix (dec : int) (x : real) : string =
    let
      val y = if not (Real.isFinite x) then 0.0
              else if Real.abs x < 0.5e~12 then 0.0
              else x
    in
      smlRealToAscii (Real.fmt (StringCvt.FIX (SOME dec)) y)
    end

  (* ---- Gaussian Cube Grid Types and Bounds Validation ---- *)

  type cube_grid = {
    title : string,
    comment : string,
    origin : G3.point3,
    counts : int * int * int,
    axes : G3.vec3 * G3.vec3 * G3.vec3,
    atomicNums : int vector,
    charges : real vector,
    coords : G3.point3 vector,
    values : real vector
  }

  type isosurface = {
    vertices : G3.point3 vector,
    normals : G3.vec3 vector,
    triangles : (int * int * int) vector
  }

  fun checkGridBounds (lim : ChemLimits.limits, nx : IntInf.int, ny : IntInf.int, nz : IntInf.int)
      : int * int * int =
    let
      val () = ChemLimits.validate lim
      val zero = IntInf.fromInt 0
      val () =
        if IntInf.<= (nx, zero) orelse IntInf.<= (ny, zero) orelse IntInf.<= (nz, zero) then
          ChemError.fail (ChemError.Format, "CUBE-DIMS",
            "cube grid counts must be strictly positive")
        else ()
      val totalPts = IntInf.* (nx, IntInf.* (ny, nz))
      val () =
        if IntInf.> (totalPts, #maxCubeGridPoints lim) then
          ChemError.fail (ChemError.LimitExceeded, "CUBE-GRID-LIMIT",
            "cube grid point count " ^ IntInf.toString totalPts
            ^ " exceeds maxCubeGridPoints " ^ IntInf.toString (#maxCubeGridPoints lim))
        else ()
      val max31 = IntInf.fromInt 1073741823
      val maxI =
        case Int.maxInt of
          SOME m => IntInf.min (IntInf.fromInt m, max31)
        | NONE => max31
      val () =
        if IntInf.> (totalPts, maxI) then
          ChemError.fail (ChemError.LimitExceeded, "CUBE-GRID-INT31",
            "cube grid point count exceeds 31-bit vector size")
        else ()
    in
      (IntInf.toInt nx, IntInf.toInt ny, IntInf.toInt nz)
    end

  (* ---- Triclinic Marching Cubes (delegated to MeshImplicit.marchingCubesAffine) ---- *)

  fun mapMeshError (MeshError.MeshError {category, code, message}) : 'a =
    let
      val cat =
        case category of
          MeshError.LimitExceeded => ChemError.LimitExceeded
        | MeshError.Unsupported => ChemError.Unsupported
        | _ => ChemError.Format
    in
      ChemError.fail (cat, "MC-" ^ code, message)
    end
    | mapMeshError ex = raise ex

  fun isFinitePt3 (p : G3.point3) : bool =
    Real.isFinite (#x p) andalso Real.isFinite (#y p) andalso Real.isFinite (#z p)

  fun isFiniteVec3 (v : G3.vec3) : bool =
    Real.isFinite (#dx v) andalso Real.isFinite (#dy v) andalso Real.isFinite (#dz v)

  fun checkFiniteAxes (orig : G3.point3, (ax, ay, az) : G3.vec3 * G3.vec3 * G3.vec3, code : string) : unit =
    if isFinitePt3 orig andalso isFiniteVec3 ax andalso isFiniteVec3 ay andalso isFiniteVec3 az then ()
    else ChemError.fail (ChemError.Format, code, "non-finite cube grid origin or axes")

  fun checkNonSingularAxes ((ax, ay, az) : G3.vec3 * G3.vec3 * G3.vec3) : unit =
    let
      val lx = G3.norm3 ax
      val ly = G3.norm3 ay
      val lz = G3.norm3 az
      val ux = G3.normalize3 ax
      val uy = G3.normalize3 ay
      val uz = G3.normalize3 az
      val unitDet = G3.det3x3 (
        (#dx ux, #dx uy, #dx uz),
        (#dy ux, #dy uy, #dy uz),
        (#dz ux, #dz uy, #dz uz)
      )
    in
      if lx > 0.0 andalso ly > 0.0 andalso lz > 0.0
         andalso Real.isFinite lx andalso Real.isFinite ly andalso Real.isFinite lz
         andalso Real.isFinite unitDet andalso Real.abs unitDet > 1.0e~12
      then ()
      else ChemError.fail (ChemError.Format, "MC-AXES", "cube grid axes are singular or degenerate")
    end

  fun marchingCubes {isoLevel : real} (grid : cube_grid) : isosurface =
    let
      val (nx, ny, nz) = #counts grid
      val vals = #values grid
      val () =
        if not (Real.isFinite isoLevel) then
          ChemError.fail (ChemError.Format, "MC-ISO", "non-finite isoLevel")
        else if nx <= 0 orelse ny <= 0 orelse nz <= 0 then
          ChemError.fail (ChemError.Format, "MC-DIMS", "cube grid counts must be positive")
        else
          let
            val totalPts = IntInf.* (IntInf.fromInt nx, IntInf.* (IntInf.fromInt ny, IntInf.fromInt nz))
            val max31 = IntInf.fromInt 1073741823
            val maxI =
              case Int.maxInt of
                SOME m => IntInf.min (IntInf.fromInt m, max31)
              | NONE => max31
            val lenInf = IntInf.fromInt (Vector.length vals)
          in
            if IntInf.> (totalPts, maxI) then
              ChemError.fail (ChemError.LimitExceeded, "MC-GRID-INT31",
                "cube grid point count exceeds 31-bit vector size")
            else if totalPts <> lenInf then
              ChemError.fail (ChemError.Format, "MC-LEN", "cube values vector length mismatches counts")
            else ()
          end
      val () = checkFiniteAxes (#origin grid, #axes grid, "MC-AXES")
      val () = checkNonSingularAxes (#axes grid)
      val () =
        if Vector.all Real.isFinite vals then ()
        else ChemError.fail (ChemError.Format, "MC-NAN", "non-finite scalar value in cube grid")
    in
      if nx < 2 orelse ny < 2 orelse nz < 2 then
        {vertices = Vector.fromList [], normals = Vector.fromList [], triangles = Vector.fromList []}
      else
        let
          val orig = #origin grid
          val nVals = Vector.length vals
          (* Reorder from Gaussian Cube Z-fastest (ix*ny + iy)*nz + iz to MeshImplicit X-fastest ix + nx*(iy + ny*iz). *)
          val reordered =
            RealVector.tabulate (nVals, fn idx =>
              let
                val ix = idx mod nx
                val rem = idx div nx
                val iy = rem mod ny
                val iz = rem div ny
              in
                Vector.sub (vals, (ix * ny + iy) * nz + iz)
              end)
          val affineGrid : MeshImplicit.affine_sdf_grid = {
            counts = (nx, ny, nz),
            origin = G3.vec3 (#x orig, #y orig, #z orig),
            axes = #axes grid,
            values = reordered,
            limits = MeshLimits.unlimited
          }
          val meshRaw =
            MeshImplicit.marchingCubesAffine {isoLevel = isoLevel} affineGrid
            handle ex as MeshError.MeshError _ => mapMeshError ex
          val nv = Mesh.vertexCount meshRaw
          val nt = Mesh.triangleCount meshRaw
        in
          if nv = 0 orelse nt = 0 then
            {vertices = Vector.fromList [], normals = Vector.fromList [], triangles = Vector.fromList []}
          else
            let
              val meshWithNorms =
                Mesh.computeVertexNormals Mesh.AreaWeighted meshRaw
                handle ex as MeshError.MeshError _ => mapMeshError ex
              val posVec = Mesh.positions meshWithNorms
              val normVec =
                case Mesh.normals meshWithNorms of
                  SOME ns => ns
                | NONE => RealVector.tabulate (3 * nv, fn k => if k mod 3 = 2 then 1.0 else 0.0)
              val idxVec = Mesh.indices meshWithNorms
              val verts =
                Vector.tabulate (nv, fn v =>
                  let val base = 3 * v
                  in
                    G3.pt3 (
                      RealVector.sub (posVec, base),
                      RealVector.sub (posVec, base + 1),
                      RealVector.sub (posVec, base + 2)
                    )
                  end)
              val norms =
                Vector.tabulate (nv, fn v =>
                  let
                    val base = 3 * v
                    val g = G3.vec3 (
                      RealVector.sub (normVec, base),
                      RealVector.sub (normVec, base + 1),
                      RealVector.sub (normVec, base + 2)
                    )
                  in
                    if G3.norm3 g > 1.0e~12 then g else G3.unitZ
                  end)
              val tris =
                Vector.tabulate (nt, fn f =>
                  let val base = 3 * f
                  in
                    (Vector.sub (idxVec, base),
                     Vector.sub (idxVec, base + 1),
                     Vector.sub (idxVec, base + 2))
                  end)
            in
              {vertices = verts, normals = norms, triangles = tris}
            end
        end
    end

  (* ---- Molden GTO / MO Types & Grid Evaluation ---- *)

  datatype gto_shell_kind =
      ShellS
    | ShellP
    | ShellD
    | ShellF
    | ShellG

  type gto_primitive = {
    alpha : real,
    coeff : real
  }

  type gto_shell = {
    atomIdx : int,
    kind : gto_shell_kind,
    primitives : gto_primitive list
  }

  type mo_orbital = {
    symmetry : string,
    energy : real,
    spin : string,
    occupation : real,
    coeffs : real vector
  }

  type molden_doc = {
    atoms : {symbol : string, atomicNum : int, pos : G3.point3} vector,
    spherical : {d : bool, f : bool, g : bool},
    shells : gto_shell list,
    mos : mo_orbital list,
    vibFreqs : real list,
    vibModes : G3.vec3 vector list
  }

  fun shellBasisCount (sph : {d : bool, f : bool, g : bool}) (k : gto_shell_kind) : int =
    case k of
      ShellS => 1
    | ShellP => 3
    | ShellD => if #d sph then 5 else 6
    | ShellF => if #f sph then 7 else 10
    | ShellG => if #g sph then 9 else 15

  fun totalAoCount (sph : {d : bool, f : bool, g : bool}) (shells : gto_shell list) : int =
    List.foldl (fn (sh, acc) => acc + shellBasisCount sph (#kind sh)) 0 shells

  fun evaluateMoOnGrid {origin : G3.point3, counts = (nx, ny, nz), axes = (ax, ay, az),
                        limits : ChemLimits.limits}
                       (doc : molden_doc) (moIdx : int) : cube_grid =
    let
      val (nx, ny, nz) = checkGridBounds (limits, IntInf.fromInt nx, IntInf.fromInt ny, IntInf.fromInt nz)
      val () = checkFiniteAxes (origin, (ax, ay, az), "MOLDEN-AXES")
      val mos = #mos doc
      val numMos = List.length mos
      val () =
        if moIdx < 0 orelse moIdx >= numMos then
          ChemError.fail (ChemError.Format, "MOLDEN-MO-IDX",
            "MO index " ^ Int.toString moIdx ^ " out of bounds 0.." ^ Int.toString (numMos - 1))
        else ()
      val mo = List.nth (mos, moIdx)
      val sph = #spherical doc
      val shells = #shells doc
      val nAo = totalAoCount sph shells
      val coeffs = #coeffs mo
      val () =
        if Vector.length coeffs < nAo then
          ChemError.fail (ChemError.Format, "MOLDEN-COEFF-LEN",
            "MO coefficient vector shorter than AO basis count")
        else
          let
            fun chkCoeff i =
              if i >= nAo then ()
              else if Real.isFinite (Vector.sub (coeffs, i)) then chkCoeff (i + 1)
              else ChemError.fail (ChemError.Format, "MOLDEN-COEFF-NAN",
                "non-finite MO coefficient at index " ^ Int.toString i)
          in
            chkCoeff 0
          end
      val atoms = #atoms doc
      val nAtoms = Vector.length atoms
      val () =
        Vector.appi (fn (i, a) =>
          if isFinitePt3 (#pos a) then ()
          else ChemError.fail (ChemError.Format, "MOLDEN-ATOM-NAN",
            "non-finite atom coordinate at index " ^ Int.toString i)) atoms

      fun doubleFactOdd L =
        if L <= 0 then 1.0
        else Real.fromInt (2 * L - 1) * doubleFactOdd (L - 1)

      fun shellAngL k =
        case k of
          ShellS => 0
        | ShellP => 1
        | ShellD => 2
        | ShellF => 3
        | ShellG => 4

      val norm2OverPi34 = Math.pow (2.0 / piVal, 0.75)

      val compiledShells =
        List.foldl (fn (sh, (aoOff, acc)) =>
          let
            val aIdx = #atomIdx sh
            val () =
              if aIdx < 0 orelse aIdx >= nAtoms then
                ChemError.fail (ChemError.Format, "MOLDEN-ATOM-IDX", "shell atomIdx out of range")
              else ()
            val k = #kind sh
            val L = shellAngL k
            val dfL = Math.sqrt (doubleFactOdd L)
            val prims =
              List.map (fn {alpha, coeff} =>
                if not (Real.isFinite alpha) orelse alpha <= 0.0 orelse not (Real.isFinite coeff) then
                  ChemError.fail (ChemError.Format, "MOLDEN-PRIM",
                    "GTO primitive exponent must be finite and positive with finite coefficient")
                else
                  let
                    val n0 = norm2OverPi34 * Math.pow (alpha, 0.75) * Math.pow (4.0 * alpha, 0.5 * Real.fromInt L) / dfL
                  in
                    if Real.isFinite (coeff * n0) then (alpha, coeff * n0)
                    else ChemError.fail (ChemError.Format, "MOLDEN-PRIM",
                      "GTO primitive normalization overflowed")
                  end) (#primitives sh)
            val cnt = shellBasisCount sph k
          in
            (aoOff + cnt, (aIdx, #pos (Vector.sub (atoms, aIdx)), k, aoOff, prims) :: acc)
          end) (0, []) shells
      val shellList = List.rev (#2 compiledShells)

      val s3 = Math.sqrt 3.0
      val s5 = Math.sqrt 5.0
      val s7 = Math.sqrt 7.0
      val s15 = Math.sqrt 15.0
      val s35 = Math.sqrt 35.0
      val s35o3 = Math.sqrt (35.0 / 3.0)
      val s3o8 = Math.sqrt (3.0 / 8.0)
      val s5o8 = Math.sqrt (5.0 / 8.0)
      val s35o8 = Math.sqrt (35.0 / 8.0)

      fun evalShellContrib (k, aoOff, dx, dy, dz, r2, radial) : real =
        let
          fun c j = Vector.sub (coeffs, aoOff + j)
        in
          case k of
            ShellS => c 0 * radial
          | ShellP => radial * (c 0 * dx + c 1 * dy + c 2 * dz)
          | ShellD =>
              let
                val x2 = dx * dx
                val y2 = dy * dy
                val z2 = dz * dz
                val ang =
                  if #d sph then
                    c 0 * (0.5 * (2.0 * z2 - x2 - y2))
                    + c 1 * (s3 * dx * dz)
                    + c 2 * (s3 * dy * dz)
                    + c 3 * (0.5 * s3 * (x2 - y2))
                    + c 4 * (s3 * dx * dy)
                  else
                    c 0 * x2
                    + c 1 * y2
                    + c 2 * z2
                    + c 3 * (s3 * dx * dy)
                    + c 4 * (s3 * dx * dz)
                    + c 5 * (s3 * dy * dz)
              in
                radial * ang
              end
          | ShellF =>
              let
                val x2 = dx * dx
                val y2 = dy * dy
                val z2 = dz * dz
                val ang =
                  if #f sph then
                    c 0 * (0.5 * dz * (2.0 * z2 - 3.0 * x2 - 3.0 * y2))
                    + c 1 * (s3o8 * dx * (4.0 * z2 - x2 - y2))
                    + c 2 * (s3o8 * dy * (4.0 * z2 - x2 - y2))
                    + c 3 * (0.5 * s15 * dz * (x2 - y2))
                    + c 4 * (s15 * dx * dy * dz)
                    + c 5 * (s5o8 * dx * (x2 - 3.0 * y2))
                    + c 6 * (s5o8 * dy * (3.0 * x2 - y2))
                  else
                    c 0 * (dx * x2)
                    + c 1 * (dy * y2)
                    + c 2 * (dz * z2)
                    + c 3 * (s5 * dx * y2)
                    + c 4 * (s5 * x2 * dy)
                    + c 5 * (s5 * x2 * dz)
                    + c 6 * (s5 * dx * z2)
                    + c 7 * (s5 * dy * z2)
                    + c 8 * (s5 * y2 * dz)
                    + c 9 * (s15 * dx * dy * dz)
              in
                radial * ang
              end
          | ShellG =>
              let
                val x2 = dx * dx
                val y2 = dy * dy
                val z2 = dz * dz
                val ang =
                  if #g sph then
                    let
                      val x4 = x2 * x2
                      val y4 = y2 * y2
                      val z4 = z2 * z2
                      val r4 = r2 * r2
                    in
                      c 0 * (0.125 * (35.0 * z4 - 30.0 * z2 * r2 + 3.0 * r4))
                      + c 1 * (s5o8 * dx * dz * (7.0 * z2 - 3.0 * r2))
                      + c 2 * (s5o8 * dy * dz * (7.0 * z2 - 3.0 * r2))
                      + c 3 * (0.25 * s5 * (x2 - y2) * (7.0 * z2 - r2))
                      + c 4 * (0.5 * s5 * dx * dy * (7.0 * z2 - r2))
                      + c 5 * (s35o8 * dx * dz * (x2 - 3.0 * y2))
                      + c 6 * (s35o8 * dy * dz * (3.0 * x2 - y2))
                      + c 7 * (0.125 * s35 * (x4 - 6.0 * x2 * y2 + y4))
                      + c 8 * (0.5 * s35 * dx * dy * (x2 - y2))
                    end
                  else
                    c 0 * (x2 * x2)
                    + c 1 * (y2 * y2)
                    + c 2 * (z2 * z2)
                    + c 3 * (s7 * x2 * dx * dy)
                    + c 4 * (s7 * x2 * dx * dz)
                    + c 5 * (s7 * dx * y2 * dy)
                    + c 6 * (s7 * y2 * dy * dz)
                    + c 7 * (s7 * dx * z2 * dz)
                    + c 8 * (s7 * dy * z2 * dz)
                    + c 9 * (s35o3 * x2 * y2)
                    + c 10 * (s35o3 * x2 * z2)
                    + c 11 * (s35o3 * y2 * z2)
                    + c 12 * (s35 * x2 * dy * dz)
                    + c 13 * (s35 * dx * y2 * dz)
                    + c 14 * (s35 * dx * dy * z2)
              in
                radial * ang
              end
        end

      val totalPts = nx * ny * nz
      val outArr = Array.array (totalPts, 0.0)

      fun evalPoint (x, y, z) =
        List.foldl (fn ((_, cen, k, aoOff, prims), sum) =>
          let
            val dx = x - #x cen
            val dy = y - #y cen
            val dz = z - #z cen
            val r2 = dx * dx + dy * dy + dz * dz
            val radial =
              List.foldl (fn ((a, cw), rs) =>
                let val arg = ~a * r2
                in if arg < ~80.0 then rs else rs + cw * Math.exp arg
                end) 0.0 prims
          in
            if Real.abs radial <= 1.0e~30 then sum
            else sum + evalShellContrib (k, aoOff, dx, dy, dz, r2, radial)
          end) 0.0 shellList

      fun loopX ix =
        if ix >= nx then ()
        else
          let
            val fx = Real.fromInt ix
            fun loopY iy =
              if iy >= ny then ()
              else
                let
                  val fy = Real.fromInt iy
                  val base = (ix * ny + iy) * nz
                  fun loopZ iz =
                    if iz >= nz then ()
                    else
                      let
                        val fz = Real.fromInt iz
                        val x = #x origin + fx * #dx ax + fy * #dx ay + fz * #dx az
                        val y = #y origin + fx * #dy ax + fy * #dy ay + fz * #dy az
                        val z = #z origin + fx * #dz ax + fy * #dz ay + fz * #dz az
                      in
                        Array.update (outArr, base + iz, evalPoint (x, y, z));
                        loopZ (iz + 1)
                      end
                in
                  loopZ 0;
                  loopY (iy + 1)
                end
          in
            loopY 0;
            loopX (ix + 1)
          end
      val () = loopX 0
    in
      {
        title = "MO " ^ Int.toString (moIdx + 1) ^ " (" ^ #symmetry mo ^ ")",
        comment = "Energy=" ^ fmtFix 6 (#energy mo) ^ " Eh Occup=" ^ fmtFix 2 (#occupation mo),
        origin = origin,
        counts = (nx, ny, nz),
        axes = (ax, ay, az),
        atomicNums = Vector.tabulate (nAtoms, fn i => #atomicNum (Vector.sub (atoms, i))),
        charges = Vector.tabulate (nAtoms, fn i => Real.fromInt (#atomicNum (Vector.sub (atoms, i)))),
        coords = Vector.tabulate (nAtoms, fn i => #pos (Vector.sub (atoms, i))),
        values = Array.vector outArr
      }
    end

  (* ---- Huckel Molecular Orbital (HMO) Solver ---- *)

  type huckel_result = {
    piAtomIndices : int vector,
    energies : real vector,
    orbitals : real vector vector,
    totalPiEnergy : real,
    homoIndex : int option,
    lumoIndex : int option,
    charges : real vector,
    bondOrders : (int * int * real) list
  }

  fun huckelMo {alpha : real, beta : real} (rawMol : ChemMol.t) : huckel_result =
    let
      val () =
        if not (Real.isFinite alpha) orelse not (Real.isFinite beta) then
          ChemError.fail (ChemError.Format, "HMO-PARAM", "non-finite alpha or beta in huckelMo")
        else ()
      val mol =
        case ChemMol.sanitizeState rawMol of
          ChemMol.Sanitized _ => rawMol
        | ChemMol.Unsanitized => ChemPerceive.sanitize ChemPerceive.defaultOptions rawMol
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol

      fun isHalogen z = z = 9 orelse z = 17 orelse z = 35 orelse z = 53

      fun isBasePiAtom a =
        let val at = ChemMol.atom (mol, a)
        in
          #atomicNum at > 1
          andalso (
            #aromatic at
            orelse #hybridization at = ChemMol.Sp2
            orelse List.exists (fn (_, b) =>
              let val ord = #order (ChemMol.bond (mol, b))
              in ord = ChemMol.Double orelse ord = ChemMol.Aromatic
              end) (ChemMol.neighbors (mol, a)))
        end

      val inPiMask = Array.tabulate (n, isBasePiAtom)

      val () =
        let
          fun scanHal a =
            if a >= n then ()
            else
              (if not (Array.sub (inPiMask, a)) then
                 let
                   val at = ChemMol.atom (mol, a)
                   val z = #atomicNum at
                   val nbrs = ChemMol.neighbors (mol, a)
                 in
                   if isHalogen z andalso #formalCharge at = 0
                      andalso List.length nbrs = 1
                      andalso #explicitH at + #implicitH at = 0
                      andalso Array.sub (inPiMask, #1 (hd nbrs))
                   then Array.update (inPiMask, a, true)
                   else ()
                 end
               else ();
               scanHal (a + 1))
        in
          scanHal 0
        end

      val piAtomsDyn = DynArray.new (16, 0)
      val globalToLocal = Array.array (n, ~1)
      val () =
        let
          fun collect a =
            if a >= n then ()
            else
              (if Array.sub (inPiMask, a) then
                 let val lIdx = DynArray.length piAtomsDyn
                 in
                   Array.update (globalToLocal, a, lIdx);
                   DynArray.push (piAtomsDyn, a)
                 end
               else ();
               collect (a + 1))
        in
          collect 0
        end
      val numPi = DynArray.length piAtomsDyn
    in
      if numPi = 0 then
        {
          piAtomIndices = Vector.fromList [],
          energies = Vector.fromList [],
          orbitals = Vector.fromList [],
          totalPiEnergy = 0.0,
          homoIndex = NONE,
          lumoIndex = NONE,
          charges = Vector.fromList [],
          bondOrders = []
        }
      else
        let
          val maxHmoPiAtoms = 4096
          val () =
            if numPi > maxHmoPiAtoms then
              ChemError.fail (ChemError.LimitExceeded, "HMO-MAX-PI",
                "Huckel pi-system size " ^ Int.toString numPi ^ " exceeds limit " ^ Int.toString maxHmoPiAtoms)
            else ()
          val piAtoms = DynArray.toVector piAtomsDyn

          fun classifyPiAtom (a : int) : real * int * int =
            let
              val at = ChemMol.atom (mol, a)
              val z = #atomicNum at
              val q = #formalCharge at
              val nbrs = ChemMol.neighbors (mol, a)
              val hasDouble =
                List.exists (fn (_, b) => #order (ChemMol.bond (mol, b)) = ChemMol.Double) nbrs
              val sigma = List.length nbrs + #explicitH at + #implicitH at
            in
              if z = 6 orelse z = 14 orelse z = 32 then
                let val nE = Int.min (2, Int.max (0, 1 - q))
                in (0.0, nE, 0)
                end
              else if z = 5 then
                (if q < 0 then (~0.5, 1, 11) else (~1.0, 0, 11))
              else if z = 7 orelse z = 15 orelse z = 33 then
                if q > 0 then (2.0, 1, 1)
                else if q < 0 then (1.0, 2, 2)
                else if hasDouble orelse sigma <= 2 then (0.5, 1, 1)
                else (1.5, 2, 2)
              else if z = 8 orelse z = 34 then
                if q > 0 then (2.5, 1, 3)
                else if q < 0 then (1.0, 2, 4)
                else if hasDouble then (1.0, 1, 3)
                else (2.0, 2, 4)
              else if z = 16 then
                if q > 0 then (1.5, 1, 5)
                else if hasDouble then (0.5, 1, 5)
                else (1.0, 2, 6)
              else if z = 9 then (3.0, 2, 7)
              else if z = 17 then (2.0, 2, 8)
              else if z = 35 then (1.5, 2, 9)
              else if z = 53 then (1.0, 2, 10)
              else (0.0, 1, 0)
            end

          fun kParam (cat1 : int, cat2 : int) : real =
            let
              val (a, b) = if cat1 <= cat2 then (cat1, cat2) else (cat2, cat1)
            in
              if a = 0 andalso b = 0 then 1.0
              else if a = 0 andalso b = 1 then 1.0
              else if a = 0 andalso b = 2 then 0.8
              else if a = 0 andalso b = 3 then 1.0
              else if a = 0 andalso b = 4 then 0.8
              else if a = 0 andalso b = 5 then 0.8
              else if a = 0 andalso b = 6 then 0.8
              else if a = 0 andalso b = 7 then 0.7
              else if a = 0 andalso b = 8 then 0.4
              else if a = 0 andalso b = 9 then 0.3
              else if a = 0 andalso b = 10 then 0.25
              else if a = 0 andalso b = 11 then 0.7
              else if a = 1 andalso b = 1 then 1.0
              else if a = 1 andalso b = 2 then 0.9
              else if a = 1 andalso b = 3 then 1.0
              else if a = 1 andalso b = 4 then 0.8
              else if b = 11 then 0.8
              else 0.8
            end

          val atomInfo = Vector.tabulate (numPi, fn i => classifyPiAtom (Vector.sub (piAtoms, i)))
          val hArr = Array.array (numPi * numPi, 0.0)
          val () =
            Vector.appi (fn (i, (hVal, _, _)) =>
              Array.update (hArr, i * numPi + i, alpha + hVal * beta)) atomInfo

          val piBondsRev = ref []
          val () =
            let
              fun scanB b =
                if b >= m then ()
                else
                  let
                    val bd = ChemMol.bond (mol, b)
                    val u = #src bd
                    val v = #dst bd
                    val lu = Array.sub (globalToLocal, u)
                    val lv = Array.sub (globalToLocal, v)
                  in
                    if lu >= 0 andalso lv >= 0 andalso lu <> lv
                       andalso #order bd <> ChemMol.Hydrogen then
                      let
                        val k = kParam (#3 (Vector.sub (atomInfo, lu)), #3 (Vector.sub (atomInfo, lv)))
                        val hij = k * beta
                        val (au, av) = if u < v then (u, v) else (v, u)
                      in
                        Array.update (hArr, lu * numPi + lv, hij);
                        Array.update (hArr, lv * numPi + lu, hij);
                        piBondsRev := (au, av) :: !piBondsRev
                      end
                    else ();
                    scanB (b + 1)
                  end
            in
              scanB 0
            end

          val hMat = Tensor.tabulate TensorDtype.f64 ([numPi, numPi], fn [i, j] => Array.sub (hArr, i * numPi + j) | _ => 0.0)
          val {values = evalsT, vectors = evecs} = Lapack.eigh {uplo = Lapack.Lower} hMat
          val evals = Tensor.toVector evalsT
          val orbitalsVec =
            Vector.tabulate (numPi, fn k =>
              Vector.tabulate (numPi, fn i => Tensor.get (evecs, [i, k])))

          val totalPiElec = Vector.foldl (fn ((_, ne, _), acc) => acc + ne) 0 atomInfo

          val occArr = Array.array (numPi, 0.0)
          val degTol = 1.0e~7 * Real.max (1.0, Real.abs beta)
          fun fillShells (k, rem) =
            if k >= numPi orelse rem <= 0 then ()
            else
              let
                val ek = Vector.sub (evals, k)
                fun findEnd j =
                  if j >= numPi then j
                  else if Real.abs (Vector.sub (evals, j) - ek) <= degTol then findEnd (j + 1)
                  else j
                val kEnd = findEnd (k + 1)
                val g = kEnd - k
                val cap = 2 * g
                val use = Int.min (rem, cap)
                (* Evenly occupy degenerate shells to preserve symmetry-invariant charges and bond orders. *)
                val occPerOrb = Real.fromInt use / Real.fromInt g
                fun setOcc j =
                  if j >= g then ()
                  else
                    (Array.update (occArr, k + j, occPerOrb);
                     setOcc (j + 1))
              in
                setOcc 0;
                fillShells (kEnd, rem - use)
              end
          val () = fillShells (0, totalPiElec)

          val totalE =
            let
              fun sum (k, acc) =
                if k >= numPi then acc
                else sum (k + 1, acc + Array.sub (occArr, k) * Vector.sub (evals, k))
            in
              sum (0, 0.0)
            end

          val homoIdx =
            let
              fun findH (k, best) =
                if k >= numPi then best
                else if Array.sub (occArr, k) > 0.0 then findH (k + 1, SOME k)
                else findH (k + 1, best)
            in
              findH (0, NONE)
            end

          val lumoIdx =
            let
              fun findL k =
                if k >= numPi then NONE
                else if Array.sub (occArr, k) <= 0.0 then SOME k
                else findL (k + 1)
            in
              findL 0
            end

          val chargesVec =
            Vector.tabulate (numPi, fn i =>
              let
                val nCore = Real.fromInt (#2 (Vector.sub (atomInfo, i)))
                fun sumDens (k, acc) =
                  if k >= numPi then acc
                  else
                    let
                      val ok = Array.sub (occArr, k)
                      val cik = Vector.sub (Vector.sub (orbitalsVec, k), i)
                    in
                      sumDens (k + 1, acc + ok * cik * cik)
                    end
              in
                nCore - sumDens (0, 0.0)
              end)

          val sortedPairs =
            ListSort.sort (fn ((u1, v1), (u2, v2)) =>
              case Int.compare (u1, u2) of
                EQUAL => Int.compare (v1, v2)
              | ord => ord) (!piBondsRev)

          val bondOrdersList =
            List.map (fn (u, v) =>
              let
                val lu = Array.sub (globalToLocal, u)
                val lv = Array.sub (globalToLocal, v)
                fun sumBo (k, acc) =
                  if k >= numPi then acc
                  else
                    let
                      val ok = Array.sub (occArr, k)
                      val mo = Vector.sub (orbitalsVec, k)
                    in
                      sumBo (k + 1, acc + ok * Vector.sub (mo, lu) * Vector.sub (mo, lv))
                    end
              in
                (u, v, sumBo (0, 0.0))
              end) sortedPairs
        in
          {
            piAtomIndices = piAtoms,
            energies = evals,
            orbitals = orbitalsVec,
            totalPiEnergy = totalE,
            homoIndex = homoIdx,
            lumoIndex = lumoIdx,
            charges = chargesVec,
            bondOrders = bondOrdersList
          }
        end
    end
end
