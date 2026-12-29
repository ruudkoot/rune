(* Display-only REPL configuration and automatic `Compiler.addPrettyPrinter`
   hooks for `Mesh.t`, `PolyMesh.t`, `HalfEdge.t`, `MeshBvh.t`,
   `MeshPointCloud.t`, `MeshScene.scene`, and `MeshRepair.mesh_report`.

   Implements: MESH_REPL *)
structure MeshRepl :> MESH_REPL =
struct
  type print_options = {
    maxItems : int,
    ascii : bool,
    showDetails : bool
  }

  val defaultOptions : print_options = {
    maxItems = 16,
    ascii = false,
    showDetails = true
  }

  val maxItems : int ref = ref (#maxItems defaultOptions)
  val ascii : bool ref = ref (#ascii defaultOptions)
  val showDetails : bool ref = ref (#showDetails defaultOptions)
  val replOptions : print_options ref = ref defaultOptions
  val lastReplOptions : print_options ref = ref defaultOptions

  fun syncOptions () : print_options =
    let
      val ro = !replOptions
    in
      if ro <> !lastReplOptions then
        (maxItems := #maxItems ro;
         ascii := #ascii ro;
         showDetails := #showDetails ro;
         lastReplOptions := ro;
         ro)
      else
        let
          val cur : print_options = {
            maxItems = !maxItems,
            ascii = !ascii,
            showDetails = !showDetails
          }
        in
          replOptions := cur;
          lastReplOptions := cur;
          cur
        end
    end

  fun setPrintOptions (opts : print_options) : unit =
    (maxItems := #maxItems opts;
     ascii := #ascii opts;
     showDetails := #showDetails opts;
     replOptions := opts;
     lastReplOptions := opts)

  fun getPrintOptions () : print_options = syncOptions ()

  fun sep (opts : print_options) : string =
    if #ascii opts then " | " else " \194\183 "

  fun branchMid (opts : print_options) : string =
    if #ascii opts then "|- " else "\226\148\156\226\148\128 "

  fun branchEnd (opts : print_options) : string =
    if #ascii opts then "`- " else "\226\148\148\226\148\128 "

  fun fmtFixed (dec : int) (x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then
      if x < 0.0 then "-inf" else "inf"
    else
      let
        val y = if Real.abs x < 0.5e~12 then 0.0 else x
        val mode =
          if Real.abs y >= 1.0e12 then StringCvt.SCI (SOME dec)
          else StringCvt.FIX (SOME dec)
        val s = Real.fmt mode y
      in
        String.map (fn c => if c = #"~" then #"-" else c) s
      end

  fun fmtPt ({x, y, z} : Geom3d.point3) : string =
    "(" ^ fmtFixed 3 x ^ ", " ^ fmtFixed 3 y ^ ", " ^ fmtFixed 3 z ^ ")"

  fun fmtBBox (Geom3d.EmptyBox3) : string = "empty"
    | fmtBBox (Geom3d.Box3 {minX, minY, minZ, maxX, maxY, maxZ}) =
        fmtPt {x = minX, y = minY, z = minZ}
        ^ " .. "
        ^ fmtPt {x = maxX, y = maxY, z = maxZ}

  fun joinLines ([] : unit Pretty.doc list) : unit Pretty.doc = Pretty.empty
    | joinLines [d] = d
    | joinLines (d :: ds) = Pretty.concat [d, Pretty.hardline, joinLines ds]

  fun optQuoted NONE = ""
    | optQuoted (SOME s) = if s = "" then "" else " \"" ^ s ^ "\""

  fun prettyMesh (m : Mesh.t) : unit Pretty.doc =
    let
      val opts = syncOptions ()
      val v = Mesh.vertexCount m
      val t = Mesh.triangleCount m
      val s = sep opts
      val hdr =
        Pretty.text (
          "Mesh" ^ optQuoted (Mesh.name m) ^ ": "
          ^ Int.toString v ^ " vertices"
          ^ s ^ Int.toString t ^ " triangles")
      val extra =
        if not (#showDetails opts) then []
        else
          let
            val chans =
              (if isSome (Mesh.normals m) then ["normals"] else [])
              @ (if isSome (Mesh.tangents m) then ["tangents"] else [])
              @ (if isSome (Mesh.texcoords0 m) then ["uv0"] else [])
              @ (if isSome (Mesh.texcoords1 m) then ["uv1"] else [])
              @ (if isSome (Mesh.colors m) then ["colors"] else [])
              @ (if isSome (Mesh.joints m) then ["joints"] else [])
              @ (if isSome (Mesh.weights m) then ["weights"] else [])
              @ (if isSome (Mesh.materialIds m) then ["matIds"] else [])
              @ (let val nm = Vector.length (Mesh.morphTargets m)
                 in if nm > 0 then ["morphs(" ^ Int.toString nm ^ ")"] else [] end)
            val chanLine =
              if List.null chans then []
              else [Pretty.text ("Channels: " ^ String.concatWith ", " chans)]
            val bboxLine =
              [Pretty.text ("Bounds: " ^ fmtBBox (Mesh.bounds m))]
          in
            bboxLine @ chanLine
          end
    in
      Pretty.group (joinLines (hdr :: extra))
    end

  fun prettyPolyMesh (pm : PolyMesh.t) : unit Pretty.doc =
    let
      val opts = syncOptions ()
      val raw = PolyMesh.toRaw pm
      val v = PolyMesh.vertexCount pm
      val f = PolyMesh.faceCount pm
      val c = PolyMesh.cornerCount pm
      val s = sep opts
      val kind =
        if f = 0 then "empty"
        else if PolyMesh.isPureTriangles pm then "triangles"
        else if PolyMesh.isPureQuads pm then "quads"
        else "n-gons"
      val hdr =
        Pretty.text (
          "PolyMesh" ^ optQuoted (#name raw) ^ ": "
          ^ Int.toString v ^ " vertices"
          ^ s ^ Int.toString f ^ " faces (" ^ kind ^ ")"
          ^ s ^ Int.toString c ^ " corners")
      val extra =
        if not (#showDetails opts) then []
        else
          let
            val chans =
              (if isSome (#normals raw) then ["normals"] else [])
              @ (if isSome (#texcoords raw) then ["uv"] else [])
              @ (if isSome (#colors raw) then ["colors"] else [])
              @ (if isSome (#faceMaterialIds raw) then ["matIds"] else [])
              @ (if isSome (#faceSmoothingGroups raw) then ["smoothing"] else [])
            val chanLine =
              if List.null chans then []
              else [Pretty.text ("Channels: " ^ String.concatWith ", " chans)]
          in
            [Pretty.text ("Bounds: " ^ fmtBBox (PolyMesh.bounds pm))] @ chanLine
          end
    in
      Pretty.group (joinLines (hdr :: extra))
    end

  fun prettyHalfEdge (he : HalfEdge.t) : unit Pretty.doc =
    let
      val opts = syncOptions ()
      val v = HalfEdge.vertexCount he
      val e = HalfEdge.edgeCount he
      val f = HalfEdge.faceCount he
      val h = HalfEdge.halfEdgeCount he
      val chi = HalfEdge.eulerCharacteristic he
      val s = sep opts
      val closedStr =
        if HalfEdge.isClosed he then "closed"
        else "open (" ^ Int.toString (List.length (HalfEdge.boundaryLoops he)) ^ " loops)"
      val hdr =
        Pretty.text (
          "HalfEdge: "
          ^ Int.toString v ^ "V"
          ^ s ^ Int.toString e ^ "E"
          ^ s ^ Int.toString f ^ "F"
          ^ s ^ Int.toString h ^ "H"
          ^ s ^ "chi=" ^ Int.toString chi
          ^ s ^ closedStr)
      val extra =
        if not (#showDetails opts) then []
        else
          case HalfEdge.genus he of
            NONE => []
          | SOME g => [Pretty.text ("Genus: " ^ Int.toString g)]
    in
      Pretty.group (joinLines (hdr :: extra))
    end

  fun prettyBvh (bvh : MeshBvh.t) : unit Pretty.doc =
    let
      val opts = syncOptions ()
      val st = MeshBvh.stats bvh
      val s = sep opts
      val hdr =
        Pretty.text (
          "MeshBvh: "
          ^ Int.toString (#triangleCount st) ^ " triangles"
          ^ s ^ Int.toString (#nodeCount st) ^ " nodes"
          ^ s ^ Int.toString (#leafCount st) ^ " leaves"
          ^ s ^ "depth=" ^ Int.toString (#maxDepth st)
          ^ s ^ "SAH=" ^ fmtFixed 2 (#sahCost st))
      val extra =
        if not (#showDetails opts) then []
        else [Pretty.text ("Bounds: " ^ fmtBBox (MeshBvh.bounds bvh))]
    in
      Pretty.group (joinLines (hdr :: extra))
    end

  fun prettyPointCloud (pc : MeshPointCloud.t) : unit Pretty.doc =
    let
      val opts = syncOptions ()
      val n = MeshPointCloud.pointCount pc
      val raw = MeshPointCloud.toRaw pc
      val s = sep opts
      val chans =
        (if isSome (#normals raw) then ["normals"] else [])
        @ (if isSome (#colors raw) then ["colors"] else [])
        @ (if isSome (#intensities raw) then ["intensities"] else [])
        @ (let val nc = List.length (#customAttrs raw)
           in if nc > 0 then ["custom(" ^ Int.toString nc ^ ")"] else [] end)
      val hdr =
        Pretty.text (
          "PointCloud: " ^ Int.toString n ^ " points"
          ^ (if List.null chans then "" else s ^ String.concatWith ", " chans))
      val extra =
        if not (#showDetails opts) then []
        else [Pretty.text ("Bounds: " ^ fmtBBox (MeshPointCloud.bounds pc))]
    in
      Pretty.group (joinLines (hdr :: extra))
    end

  fun prettyScene (sc : MeshScene.scene) : unit Pretty.doc =
    let
      val opts = syncOptions ()
      val s = sep opts
      val nNodes = Vector.length (#nodes sc)
      val nRoots = Vector.length (#roots sc)
      val nMeshes = Vector.length (#meshes sc)
      val nMats = Vector.length (#materials sc)
      val nSkins = Vector.length (#skins sc)
      val nAnims = Vector.length (#animations sc)
      val hdr =
        Pretty.text (
          "Scene" ^ optQuoted (#name sc) ^ ": "
          ^ Int.toString nNodes ^ " nodes (" ^ Int.toString nRoots ^ " roots)"
          ^ s ^ Int.toString nMeshes ^ " meshes"
          ^ s ^ Int.toString nMats ^ " materials"
          ^ s ^ Int.toString nSkins ^ " skins"
          ^ s ^ Int.toString nAnims ^ " animations")
      val nodeLines =
        if not (#showDetails opts) orelse nNodes = 0 orelse #maxItems opts <= 0 then []
        else
          let
            val cap = Int.min (#maxItems opts, nNodes)
            val truncated = nNodes > cap
            fun fmtNode i =
              let
                val nd = Vector.sub (#nodes sc, i)
                val pfx = if i = cap - 1 andalso not truncated then branchEnd opts else branchMid opts
                val tag =
                  case #name nd of
                    SOME nm => if nm = "" then "#" ^ Int.toString i else nm
                  | NONE => "#" ^ Int.toString i
                val parts =
                  (case #meshIndex nd of SOME mi => ["mesh=" ^ Int.toString mi] | NONE => [])
                  @ (case #skinIndex nd of SOME si => ["skin=" ^ Int.toString si] | NONE => [])
                  @ (case #cameraIndex nd of SOME ci => ["cam=" ^ Int.toString ci] | NONE => [])
                  @ (case #lightIndex nd of SOME li => ["light=" ^ Int.toString li] | NONE => [])
                  @ (let val nc = Vector.length (#children nd)
                     in if nc > 0 then ["children=" ^ Int.toString nc] else [] end)
                val info = if List.null parts then "" else " (" ^ String.concatWith ", " parts ^ ")"
              in
                Pretty.text (pfx ^ tag ^ info)
              end
            val lines = List.tabulate (cap, fmtNode)
          in
            if truncated then
              lines @ [Pretty.text (branchEnd opts ^ "... (" ^ Int.toString (nNodes - cap) ^ " more)")]
            else
              lines
          end
    in
      Pretty.group (joinLines (hdr :: nodeLines))
    end

  fun prettyReport (rep : MeshRepair.mesh_report) : unit Pretty.doc =
    let
      val opts = syncOptions ()
      val s = sep opts
      val yesNo = fn true => "yes" | false => "no"
      val genusStr = case #genus rep of NONE => "n/a" | SOME g => Int.toString g
      val selfStr = case #selfIntersections rep of NONE => "unchecked" | SOME n => Int.toString n
      val l1 =
        Pretty.text (
          "MeshReport: "
          ^ Int.toString (#vertexCount rep) ^ "V"
          ^ s ^ Int.toString (#edgeCount rep) ^ "E"
          ^ s ^ Int.toString (#triangleCount rep) ^ "T"
          ^ s ^ Int.toString (#connectedComponents rep) ^ " comp(s)")
      val l2 =
        Pretty.text (
          branchMid opts ^ "manifold=" ^ yesNo (#isManifold rep)
          ^ s ^ "watertight=" ^ yesNo (#isWatertight rep)
          ^ s ^ "oriented=" ^ yesNo (#isConsistentlyOriented rep)
          ^ s ^ "chi=" ^ Int.toString (#eulerCharacteristic rep)
          ^ s ^ "genus=" ^ genusStr)
      val l3 =
        Pretty.text (
          branchMid opts ^ "boundaryEdges=" ^ Int.toString (#boundaryEdges rep)
          ^ " (" ^ Int.toString (#boundaryLoops rep) ^ " loops)"
          ^ s ^ "nonManifoldE=" ^ Int.toString (#nonManifoldEdges rep)
          ^ s ^ "nonManifoldV=" ^ Int.toString (#nonManifoldVertices rep))
      val l4 =
        Pretty.text (
          branchEnd opts ^ "degen=" ^ Int.toString (#degenerateTriangles rep)
          ^ s ^ "dup=" ^ Int.toString (#duplicateTriangles rep)
          ^ s ^ "unrefV=" ^ Int.toString (#unreferencedVertices rep)
          ^ s ^ "selfIsect=" ^ selfStr)
    in
      Pretty.group (joinLines [l1, l2, l3, l4])
    end

  fun docToPretty (doc : unit Pretty.doc) : Compiler.pretty =
    PrettyRepl.unitDocToPrettyWith (Int.max (40, !Compiler.lineLength)) doc

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun ppMesh (d : int) () (m : Mesh.t) : Compiler.pretty =
    if d <= 0 then dots else docToPretty (prettyMesh m)

  fun ppPolyMesh (d : int) () (pm : PolyMesh.t) : Compiler.pretty =
    if d <= 0 then dots else docToPretty (prettyPolyMesh pm)

  fun ppHalfEdge (d : int) () (he : HalfEdge.t) : Compiler.pretty =
    if d <= 0 then dots else docToPretty (prettyHalfEdge he)

  fun ppBvh (d : int) () (bvh : MeshBvh.t) : Compiler.pretty =
    if d <= 0 then dots else docToPretty (prettyBvh bvh)

  fun ppPointCloud (d : int) () (pc : MeshPointCloud.t) : Compiler.pretty =
    if d <= 0 then dots else docToPretty (prettyPointCloud pc)

  fun ppScene (d : int) () (sc : MeshScene.scene) : Compiler.pretty =
    if d <= 0 then dots else docToPretty (prettyScene sc)

  fun ppReport (d : int) () (rep : MeshRepair.mesh_report) : Compiler.pretty =
    if d <= 0 then dots else docToPretty (prettyReport rep)

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter ppMesh;
     Compiler.addPrettyPrinter ppPolyMesh;
     Compiler.addPrettyPrinter ppHalfEdge;
     Compiler.addPrettyPrinter ppBvh;
     Compiler.addPrettyPrinter ppPointCloud;
     Compiler.addPrettyPrinter ppScene;
     Compiler.addPrettyPrinter ppReport)

  val () = installPrinters ()
end
