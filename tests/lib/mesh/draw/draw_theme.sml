(* libraries: test/unit color font geom2d geom3d draw svg svg/draw pdf pdf/draw viz image mesh mesh/geom *)
(* Unit tests for MeshDrawTheme and MeshDraw: all 6 curated themes, camera
   framing, Draw3d conversion across all 4 color_modes + InvalidAttribute errors,
   PolyMesh/MeshScene conversion, all 6 diagnostic overlays, toScene3d, toDraw
   with FontBook.default (), deterministic SvgDraw/PdfDraw export, and
   fourViewSheet / comparisonSheet compositions. *)
structure MeshDrawThemeTests =
struct
  val check = Expect.that
  structure G2 = Geom2d
  structure G3 = Geom3d

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun isNonEmptyNode3d (n : Draw3d.node3d) : bool =
    case n of
      Draw3d.Empty3d => false
    | _ => true

  fun isInvalidAttr (ex : exn) : bool =
    case ex of
      MeshError.MeshError {category = MeshError.InvalidAttribute, ...} => true
    | _ => false

  fun countArrows (n : Draw3d.node3d) : int =
    case n of
      Draw3d.Arrows3d {arrows, ...} => Vector.length arrows
    | _ => 0

  fun countGroup (n : Draw3d.node3d) : int =
    case n of
      Draw3d.Group3d xs => List.length xs
    | _ => 0

  fun testThemes () =
    let
      val presets : (string * MeshDrawTheme.t * bool) list = [
        ("studio", MeshDrawTheme.studio, true),
        ("blueprint", MeshDrawTheme.blueprint, false),
        ("clay", MeshDrawTheme.clay, true),
        ("cadShaded", MeshDrawTheme.cadShaded, true),
        ("darkInspect", MeshDrawTheme.darkInspect, false),
        ("wireframePaper", MeshDrawTheme.wireframePaper, true)
      ]
      fun validTheme (expectedName, th : MeshDrawTheme.t, expectLightBg) =
        let
          val bgLum = Color.luminance (#background (#base th))
          val bgOk = if expectLightBg then bgLum > 0.5 else bgLum < 0.2
          val keyLen = G3.norm3 (#keyLightDir th)
          val fillLen = G3.norm3 (#fillLightDir th)
        in
          #name th = expectedName
          andalso bgOk
          andalso Real.isFinite keyLen andalso keyLen > 0.5
          andalso Real.isFinite fillLen andalso fillLen > 0.5
          andalso #ambient th >= 0.0 andalso #ambient th <= 1.0
          andalso #wireWidthPt th > 0.0
          andalso Color.alpha (#surfaceColor th) > 0.0
          andalso Color.alpha (#boundaryColor th) > 0.0
          andalso Color.alpha (#nonManifoldColor th) > 0.0
          andalso Color.alpha (#normalArrowColor th) > 0.0
          andalso Color.alpha (#bvhBoxColor th) > 0.0
          andalso Color.alpha (#sectionColor th) > 0.0
          andalso Color.alpha (#skyColor th) > 0.0
          andalso Color.alpha (#groundColor th) > 0.0
        end
      val darkFromStudio = MeshDrawTheme.withBase VizTheme.dark MeshDrawTheme.studio
    in
      check ("all 6 MeshDrawTheme presets have valid names, contrast, lights, and colors",
        List.all validTheme presets);
      check ("dark themes have distinct surface vs background contrast",
        Color.luminance (#surfaceColor MeshDrawTheme.darkInspect) >
        Color.luminance (#background (#base MeshDrawTheme.darkInspect))
        andalso Color.luminance (#wireColor MeshDrawTheme.blueprint) >
                Color.luminance (#background (#base MeshDrawTheme.blueprint)));
      check ("MeshDrawTheme.withBase replaces base VizTheme and preserves legibility",
        #name (#base darkFromStudio) = "dark"
        andalso Color.luminance (#background (#base darkFromStudio)) < 0.1
        andalso Color.contrastRatio (#background (#base darkFromStudio), #wireColor darkFromStudio) >= 2.0)
    end

  fun testCameras () =
    let
      val bbox = G3.Box3 {minX = ~1.0, minY = ~2.0, minZ = ~0.5, maxX = 3.0, maxY = 2.0, maxZ = 1.5}
      val center = G3.pt3 (1.0, 0.0, 0.5)
      val cPersp = MeshDraw.autoOrbitCamera {
        azimuthDeg = 30.0, elevationDeg = 20.0, aspect = 1.5,
        fovYRad = SOME (Math.pi / 4.0), margin = 1.2
      } bbox
      val cPerspWide = MeshDraw.autoOrbitCamera {
        azimuthDeg = 30.0, elevationDeg = 20.0, aspect = 1.5,
        fovYRad = SOME (Math.pi / 4.0), margin = 2.0
      } bbox
      val cOrtho = MeshDraw.autoOrbitCamera {
        azimuthDeg = 0.0, elevationDeg = 0.0, aspect = 1.0,
        fovYRad = NONE, margin = 1.2
      } G3.EmptyBox3
      val fv = MeshDraw.fourViewCameras {aspect = 1.25, margin = 1.15} bbox
      fun isParallel (cam : G3.camera) =
        case #projection cam of
          G3.Orthographic _ => true
        | G3.Isometric _ => true
        | G3.Perspective _ => false
      fun isPersp (cam : G3.camera) = not (isParallel cam)
      fun dirOf (cam : G3.camera) =
        G3.normalize3 (G3.diff3 (#eye cam, #target cam))
    in
      check ("autoOrbitCamera supports Perspective and Isometric/Orthographic + EmptyBox3",
        isPersp cPersp andalso isParallel cOrtho
        andalso G3.dist3 (#target cPersp, center) < 1.0e~9
        andalso G3.dist3 (#eye cPerspWide, #target cPerspWide) >
                G3.dist3 (#eye cPersp, #target cPersp));
      check ("fourViewCameras builds 4 distinct parallel cameras aimed at box center",
        isParallel (#front fv) andalso isParallel (#top fv)
        andalso isParallel (#right fv) andalso isParallel (#iso fv)
        andalso G3.dist3 (#target (#front fv), center) < 1.0e~9
        andalso G3.dist3 (#target (#top fv), center) < 1.0e~9
        andalso G3.dist3 (#target (#right fv), center) < 1.0e~9
        andalso G3.dist3 (#target (#iso fv), center) < 1.0e~9
        andalso G3.dot3 (dirOf (#front fv), dirOf (#right fv)) < 0.1
        andalso G3.dot3 (dirOf (#front fv), dirOf (#top fv)) < 0.1
        andalso #dz (dirOf (#front fv)) > 0.9
        andalso #dx (dirOf (#right fv)) > 0.9
        andalso #dy (dirOf (#top fv)) > 0.9)
    end

  fun testNode3dAndColorModes () =
    let
      val th = MeshDrawTheme.studio
      val baseBox = MeshPrim.box {width = 2.0, height = 1.0, depth = 1.0}
      val nV = Mesh.vertexCount baseBox
      val nT = Mesh.triangleCount baseBox
      val vColors = RealVector.tabulate (4 * nV, fn k =>
        case k mod 4 of
          0 => 0.8
        | 1 => 0.3
        | 2 => 0.2
        | _ => 1.0)
      val matIds = Vector.tabulate (nT, fn t => t mod 3)
      val coloredBox = Mesh.withColors (baseBox, SOME vColors)
      val matBox = Mesh.withMaterialIds (baseBox, SOME matIds)
      val vScalar = RealVector.tabulate (nV, fn i => #y (Mesh.vertexPos (baseBox, i)))
      val fScalar = RealVector.tabulate (nT, fn i => Real.fromInt i)
      val badScalar = RealVector.tabulate (nV + 1, fn _ => 0.0)

      val nEmpty = MeshDraw.meshToNode3d {
        theme = th, shading = Draw3d.FlatDirectional, colorMode = MeshDraw.SolidColor Color.black
      } Mesh.empty
      val nSolid = MeshDraw.meshToNode3d {
        theme = th, shading = Draw3d.HemisphereSmooth, colorMode = MeshDraw.SolidColor Color.white
      } baseBox
      val nVCol = MeshDraw.meshToNode3d {
        theme = th, shading = Draw3d.FlatDirectional, colorMode = MeshDraw.VertexColors
      } coloredBox
      val nVColFallback = MeshDraw.meshToNode3d {
        theme = th, shading = Draw3d.FlatDirectional, colorMode = MeshDraw.VertexColors
      } baseBox
      val nMat = MeshDraw.meshToNode3d {
        theme = th, shading = Draw3d.FlatDirectional, colorMode = MeshDraw.MaterialPalette
      } matBox
      val nVScal = MeshDraw.meshToNode3d {
        theme = th, shading = Draw3d.HemisphereSmooth,
        colorMode = MeshDraw.ScalarColormap {
          field = MeshDraw.VertexScalar vScalar,
          stops = ColorPalette.viridis,
          range = NONE,
          label = SOME "y"
        }
      } baseBox
      val nFScal = MeshDraw.meshToNode3d {
        theme = th, shading = Draw3d.FlatDirectional,
        colorMode = MeshDraw.ScalarColormap {
          field = MeshDraw.FaceScalar fScalar,
          stops = ColorPalette.coolwarm,
          range = SOME (0.0, Real.fromInt (nT - 1)),
          label = NONE
        }
      } baseBox

      val polyEmpty = MeshDraw.polyMeshToNode3d {
        theme = th, shading = Draw3d.FlatDirectional
      } PolyMesh.empty
      val polyBox = MeshDraw.polyMeshToNode3d {
        theme = th, shading = Draw3d.ShadedWireframe {wireColor = Color.black, wireWidthPt = 0.5}
      } (MeshPrim.polyBox {width = 1.0, height = 1.0, depth = 1.0})

      val scEmpty = MeshDraw.sceneToNode3d {
        theme = th, shading = Draw3d.FlatDirectional, pose = MeshScene.restPose MeshScene.empty
      } MeshScene.empty
      val sc = MeshScene.fromMesh baseBox
      val scNode = MeshDraw.sceneToNode3d {
        theme = th, shading = Draw3d.HemisphereSmooth, pose = MeshScene.restPose sc
      } sc
    in
      check ("meshToNode3d handles Empty + all 4 color_modes",
        not (isNonEmptyNode3d nEmpty)
        andalso isNonEmptyNode3d nSolid
        andalso isNonEmptyNode3d nVCol
        andalso isNonEmptyNode3d nVColFallback
        andalso isNonEmptyNode3d nMat
        andalso isNonEmptyNode3d nVScal
        andalso isNonEmptyNode3d nFScal);
      Expect.raises ("meshToNode3d rejects mismatched VertexScalar length", isInvalidAttr, fn () =>
        MeshDraw.meshToNode3d {
          theme = th, shading = Draw3d.FlatDirectional,
          colorMode = MeshDraw.ScalarColormap {
            field = MeshDraw.VertexScalar badScalar,
            stops = ColorPalette.viridis, range = NONE, label = NONE
          }
        } baseBox);
      Expect.raises ("meshToNode3d rejects mismatched FaceScalar length", isInvalidAttr, fn () =>
        MeshDraw.meshToNode3d {
          theme = th, shading = Draw3d.FlatDirectional,
          colorMode = MeshDraw.ScalarColormap {
            field = MeshDraw.FaceScalar (RealVector.fromList [1.0]),
            stops = ColorPalette.viridis, range = NONE, label = NONE
          }
        } baseBox);
      check ("polyMeshToNode3d and sceneToNode3d convert empty and non-empty inputs",
        not (isNonEmptyNode3d polyEmpty)
        andalso isNonEmptyNode3d polyBox
        andalso not (isNonEmptyNode3d scEmpty)
        andalso isNonEmptyNode3d scNode)
    end

  fun testAllSixOverlays () =
    let
      val plane = MeshPrim.plane {width = 2.0, depth = 2.0, segX = 1, segZ = 1}
      val closedBox = MeshPrim.box {width = 1.0, height = 1.0, depth = 1.0}
      val tet = MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0}
      val closedIco = MeshPrim.icoSphere {radius = 1.0, subdivisions = 0}

      (* 3 triangles sharing edge (0, 1) -> exactly 1 non-manifold edge *)
      val nonManifoldMesh = Mesh.fromPointsAndTriangles {
        positions = Vector.fromList [
          G3.pt3 (0.0, 0.0, 0.0),
          G3.pt3 (1.0, 0.0, 0.0),
          G3.pt3 (0.5, 1.0, 0.0),
          G3.pt3 (0.5, ~1.0, 0.0),
          G3.pt3 (0.5, 0.0, 1.0)
        ],
        triangles = Vector.fromList [
          (0, 1, 2),
          (0, 1, 3),
          (0, 1, 4)
        ]
      }

      val ovBoundOpen = MeshDraw.boundaryOverlay {color = Color.black, widthPt = 1.0} plane
      val ovBoundClosed = MeshDraw.boundaryOverlay {color = Color.black, widthPt = 1.0} closedIco
      val ovNmClosed = MeshDraw.nonManifoldOverlay {color = Color.black, widthPt = 1.0} closedBox
      val ovNm3 = MeshDraw.nonManifoldOverlay {color = Color.black, widthPt = 1.2} nonManifoldMesh
      val ovNorm1 = MeshDraw.normalQuivers {color = Color.black, scale = 0.25, stride = 1} tet
      val ovNorm2 = MeshDraw.normalQuivers {color = Color.black, scale = 0.25, stride = 2} tet
      val ovNormEmpty = MeshDraw.normalQuivers {color = Color.black, scale = 0.25, stride = 1} Mesh.empty

      val bvh = MeshBvh.build MeshBvh.defaultMode tet
      val ovBvh = MeshDraw.bvhOverlay {color = Color.black, maxDepth = 2, widthPt = 0.8} bvh

      val boxPts = Vector.tabulate (Mesh.vertexCount closedBox, fn i => Mesh.vertexPos (closedBox, i))
      val obbOpt = MeshHull.orientedBoundingBox boxPts
      val ovObbCount =
        case obbOpt of
          SOME obb => countGroup (MeshDraw.obbOverlay {color = Color.black, widthPt = 1.0} obb)
        | NONE => 0

      val pc = MeshPointCloud.fromPoints (Vector.fromList [
        G3.pt3 (0.0, 0.0, 0.0),
        G3.pt3 (1.0, 0.0, 0.0),
        G3.pt3 (0.0, 1.0, 0.0)
      ])
      val ovPc = MeshDraw.pointCloudOverlay {color = Color.black, radiusPt = 2.0} pc
      val ovPcEmpty = MeshDraw.pointCloudOverlay {color = Color.black, radiusPt = 2.0} MeshPointCloud.empty
    in
      check ("boundaryOverlay emits 4 open edges for unit plane and Empty3d for closed icosphere",
        countGroup ovBoundOpen = 4 andalso not (isNonEmptyNode3d ovBoundClosed));
      check ("nonManifoldOverlay emits Empty3d for closed box and 1 edge for 3-fan mesh",
        not (isNonEmptyNode3d ovNmClosed) andalso countGroup ovNm3 = 1);
      check ("normalQuivers emits vertex normal arrows respecting stride",
        countArrows ovNorm1 = Mesh.vertexCount tet
        andalso countArrows ovNorm2 = (Mesh.vertexCount tet + 1) div 2
        andalso not (isNonEmptyNode3d ovNormEmpty));
      check ("bvhOverlay emits non-empty node boxes",
        countGroup ovBvh > 0);
      check ("obbOverlay emits 12 edges for box OBB",
        ovObbCount = 12);
      check ("pointCloudOverlay emits Points3d of matching length",
        (case ovPc of
           Draw3d.Points3d {points} => Vector.length points = 3
         | _ => false)
        andalso not (isNonEmptyNode3d ovPcEmpty))
    end

  fun testToScene3dToDrawAndExport () =
    let
      val book = FontBook.default ()
      val m = MeshPrim.icoSphere {radius = 1.0, subdivisions = 1}
      val nV = Mesh.vertexCount m
      val scalars = RealVector.tabulate (nV, fn i => #y (Mesh.vertexPos (m, i)))
      val spec : MeshDraw.view_spec = {
        widthPt = 280.0,
        heightPt = 200.0,
        theme = MeshDrawTheme.cadShaded,
        camera = NONE,
        shading = Draw3d.HemisphereSmooth,
        colorMode = MeshDraw.ScalarColormap {
          field = MeshDraw.VertexScalar scalars,
          stops = ColorPalette.viridis,
          range = SOME (~1.0, 1.0),
          label = SOME "Height y"
        },
        overlays = {
          showWireframe = true,
          showBoundaryEdges = true,
          showNonManifoldEdges = true,
          showVertexNormals = SOME 0.2,
          showBvhDepth = SOME 1,
          showObb = true
        },
        hsr = Draw3d.DepthSortPainter,
        title = SOME "Icosphere Height",
        showColorbar = true
      }

      val sc3d = MeshDraw.toScene3d spec m
      val drawSc = MeshDraw.toDraw book spec m

      val svg1 = Svg.toString (SvgDraw.fromDraw drawSc)
      val svg2 = Svg.toString (SvgDraw.fromDraw drawSc)
      val pdfDoc = PdfDraw.fromDraw (book, PdfDraw.defaultOptions) drawSc
      val pdfBytes1 = PdfDraw.fromDrawBytes (book, PdfDraw.defaultOptions) drawSc
      val pdfBytes2 = PdfDraw.fromDrawBytes (book, PdfDraw.defaultOptions) drawSc
    in
      check ("toScene3d preserves dimensions and builds non-empty root",
        approx (1.0e~9, #widthPt sc3d, 280.0)
        andalso approx (1.0e~9, #heightPt sc3d, 200.0)
        andalso isNonEmptyNode3d (#root sc3d));
      check ("toDraw produces valid Draw.scene with background and non-empty bounds",
        approx (1.0e~9, #widthPt drawSc, 280.0)
        andalso approx (1.0e~9, #heightPt drawSc, 200.0)
        andalso Option.isSome (#background drawSc)
        andalso (case Draw.bounds (#root drawSc) of
                   G2.Box _ => true
                 | G2.EmptyBox => false));
      check ("SvgDraw.fromDraw produces deterministic valid SVG XML",
        svg1 = svg2
        andalso String.isSubstring "<svg" svg1
        andalso String.size svg1 > 200);
      check ("PdfDraw.fromDraw produces deterministic valid single-page PDF 2.0",
        Pdf.pageCount pdfDoc = 1
        andalso PdfValidate.isValid PdfValidate.ProfilePdf2_0 pdfDoc
        andalso pdfBytes1 = pdfBytes2
        andalso Word8Vector.length pdfBytes1 > 200)
    end

  fun testSheets () =
    let
      val book = FontBook.default ()
      val box = MeshPrim.box {width = 1.6, height = 1.0, depth = 0.8}
      val tet = MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0}
      val oct = MeshPrim.platonic {solid = MeshPrim.Octahedron, radius = 1.0}

      val singlePanel = MeshDraw.meshPanel MeshDraw.defaultViewSpec tet
      val singleDraw = VizFigure.toDraw book (VizFigure.single singlePanel)

      val fvFig = MeshDraw.fourViewSheet {
        theme = MeshDrawTheme.blueprint,
        panelSizePt = (140.0, 100.0),
        shading = Draw3d.ShadedWireframe {
          wireColor = #wireColor MeshDrawTheme.blueprint,
          wireWidthPt = 0.5
        },
        colorMode = MeshDraw.SolidColor (#surfaceColor MeshDrawTheme.blueprint),
        title = SOME "Four-View Box"
      } box
      val fvCompiled = VizFigure.compile book fvFig
      val fvDraw = VizFigure.toDraw book fvFig
      val fvSvg1 = Svg.toString (SvgDraw.fromDraw fvDraw)
      val fvSvg2 = Svg.toString (SvgDraw.fromDraw fvDraw)

      val compFig = MeshDraw.comparisonSheet {
        theme = MeshDrawTheme.clay,
        panelSizePt = (110.0, 90.0),
        shading = Draw3d.FlatDirectional,
        title = SOME "Comparison"
      } [("Tetra", tet), ("Octa", oct), ("Box", box)]
      val compCompiled = VizFigure.compile book compFig
      val compDraw = VizFigure.toDraw book compFig
    in
      check ("meshPanel integrates with VizFigure.single",
        approx (1.0e~9, #widthPt singleDraw, 320.0)
        andalso approx (1.0e~9, #heightPt singleDraw, 240.0));
      check ("fourViewSheet produces 4 panels and deterministic SVG export",
        Vector.length (#panels fvCompiled) = 4
        andalso #widthPt fvDraw > 280.0
        andalso #heightPt fvDraw > 200.0
        andalso fvSvg1 = fvSvg2);
      check ("comparisonSheet produces 3 panels with valid Draw.scene",
        Vector.length (#panels compCompiled) = 3
        andalso #widthPt compDraw > 330.0
        andalso Option.isSome (#background compDraw))
    end

  fun testHardeningRegressions () =
    let
      val nan = 0.0 / 0.0
      val posInf = 1.0 / 0.0

      (* 1. Tiny bbox + wide FOV produces valid perspective near < far (no Domain in projMatrix) *)
      val tinyBox = G3.Box3 {minX = ~1.0e~5, minY = ~1.0e~5, minZ = ~1.0e~5,
                             maxX = 1.0e~5, maxY = 1.0e~5, maxZ = 1.0e~5}
      val tinyCam = MeshDraw.autoOrbitCamera {
        azimuthDeg = 30.0, elevationDeg = 10.0, aspect = 1.0,
        fovYRad = SOME 3.09, margin = 1.0
      } tinyBox
      val tinyProjOk =
        (Vector.all Real.isFinite (G3.toCols4 (G3.viewProjMatrix tinyCam)))
        handle Domain => false

      (* 2. Non-finite and huge bboxes produce finite valid cameras *)
      val nanBox = G3.Box3 {minX = nan, minY = 0.0, minZ = 0.0, maxX = posInf, maxY = 1.0, maxZ = 1.0}
      val hugeBox = G3.Box3 {minX = ~1.0e250, minY = ~1.0e250, minZ = ~1.0e250,
                             maxX = 1.0e250, maxY = 1.0e250, maxZ = 1.0e250}
      val nanCam = MeshDraw.autoOrbitCamera {
        azimuthDeg = nan, elevationDeg = posInf, aspect = nan,
        fovYRad = SOME nan, margin = posInf
      } nanBox
      val hugeCam = MeshDraw.autoOrbitCamera {
        azimuthDeg = 45.0, elevationDeg = 20.0, aspect = 1.5,
        fovYRad = SOME (Math.pi / 4.0), margin = 1.2
      } hugeBox
      val camsOk =
        tinyProjOk
        andalso Vector.all Real.isFinite (G3.toCols4 (G3.viewProjMatrix nanCam))
        andalso Vector.all Real.isFinite (G3.toCols4 (G3.viewProjMatrix hugeCam))

      (* 3. Cyclic MeshScene graph terminates cleanly in sceneToNode3d *)
      val tet = MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0}
      val cycScene : MeshScene.scene = {
        name = NONE,
        meshes = Vector.fromList [tet],
        materials = Vector.fromList [MeshScene.defaultMaterial],
        images = Vector.fromList [],
        textures = Vector.fromList [],
        samplers = Vector.fromList [],
        cameras = Vector.fromList [],
        lights = Vector.fromList [],
        nodes = Vector.fromList [{
          name = SOME "self", transform = MeshScene.identityTransform,
          children = Vector.fromList [0], meshIndex = SOME 0, skinIndex = NONE,
          cameraIndex = NONE, lightIndex = NONE, morphWeights = NONE, instanceTransforms = NONE
        }],
        roots = Vector.fromList [0],
        skins = Vector.fromList [],
        animations = Vector.fromList []
      }
      val cycNode = MeshDraw.sceneToNode3d {
        theme = MeshDrawTheme.studio, shading = Draw3d.FlatDirectional,
        pose = MeshScene.restPose cycScene
      } cycScene

      (* 4. Overflow-safe ScalarColormap range, Int.minInt MaterialPalette, Int.maxInt stride *)
      val nV = Mesh.vertexCount tet
      val nT = Mesh.triangleCount tet
      val extScalar = RealVector.tabulate (nV, fn i => if i mod 2 = 0 then ~1.0e308 else 1.0e308)
      val extNode = MeshDraw.meshToNode3d {
        theme = MeshDrawTheme.studio, shading = Draw3d.FlatDirectional,
        colorMode = MeshDraw.ScalarColormap {
          field = MeshDraw.VertexScalar extScalar,
          stops = [], range = NONE, label = NONE
        }
      } tet
      val minId = Option.getOpt (Int.minInt, ~1073741824)
      val maxId = Option.getOpt (Int.maxInt, 1073741823)
      val matMinMesh = Mesh.withMaterialIds (tet, SOME (Vector.tabulate (nT, fn _ => minId)))
      val matMinNode = MeshDraw.meshToNode3d {
        theme = MeshDrawTheme.studio, shading = Draw3d.FlatDirectional,
        colorMode = MeshDraw.MaterialPalette
      } matMinMesh
      val bigStrideArrows = MeshDraw.normalQuivers {
        color = Color.black, scale = 0.2, stride = maxId
      } tet
    in
      check ("tiny/wide-fov, NaN, and huge bboxes produce finite valid viewProjMatrix", camsOk);
      check ("cyclic MeshScene terminates cleanly in sceneToNode3d", isNonEmptyNode3d cycNode);
      check ("extreme scalar range, Int.minInt material id, and Int.maxInt normal stride do not overflow",
        isNonEmptyNode3d extNode andalso isNonEmptyNode3d matMinNode andalso countArrows bigStrideArrows = 1)
    end

  val tests =
    Test.describe "mesh/draw/draw_theme"
      [Test.it "themes" testThemes,
       Test.it "cameras" testCameras,
       Test.it "node3d-and-color-modes" testNode3dAndColorModes,
       Test.it "all-six-overlays" testAllSixOverlays,
       Test.it "to-scene3d-draw-and-export" testToScene3dToDrawAndExport,
       Test.it "four-view-and-comparison-sheets" testSheets,
       Test.it "hardening-regressions" testHardeningRegressions]
end

structure MeshDrawThemeTestsMain =
  Main (struct val name = "mesh/draw/draw_theme" val tests = MeshDrawThemeTests.tests end)
val () = MeshDrawThemeTestsMain.main ()
