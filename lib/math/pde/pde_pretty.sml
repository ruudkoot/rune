(* Pretty-printing layout documents and summaries for `lib/math/pde`.

   Implements: PDE_PRETTY *)
structure PdePretty :> PDE_PRETTY =
struct
  type print_options = {
    precision : int,
    maxItems : int,
    lineWidth : int
  }

  val defaultOptions : print_options = {
    precision = 6,
    maxItems = 6,
    lineWidth = 80
  }

  fun fmtReal (opts : print_options) (x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then
      if x < 0.0 then "-inf" else "inf"
    else
      let
        val p = Int.max (1, Int.min (16, #precision opts))
        val raw = Real.fmt (StringCvt.GEN (SOME p)) x
      in
        String.map (fn #"~" => #"-" | c => c) raw
      end

  fun fmtRealVec (opts : print_options) (v : RealVector.vector) : unit Pretty.doc =
    let
      val n = RealVector.length v
      val lim = Int.max (1, #maxItems opts)
      val items =
        if n <= lim then
          List.tabulate (n, fn i => Pretty.text (fmtReal opts (RealVector.sub (v, i))))
        else
          let
            val headN = Int.max (1, lim div 2)
            val tailN = Int.max (1, lim - headN)
          in
            List.tabulate (headN, fn i => Pretty.text (fmtReal opts (RealVector.sub (v, i))))
            @ [Pretty.ellipsis]
            @ List.tabulate (tailN, fn i => Pretty.text (fmtReal opts (RealVector.sub (v, n - tailN + i))))
          end
    in
      Pretty.sequence {opening = "[", closing = "]", separator = ","} items
    end

  fun mkSummary (title : string, fields : (string * unit Pretty.doc) list) : unit Pretty.doc =
    let
      val kvDocs = List.map (fn (k, v) => Pretty.concat [Pretty.text (k ^ "="), v]) fields
    in
      Pretty.group (Pretty.concat [
        Pretty.text title,
        Pretty.sequence {opening = "(", closing = ")", separator = ","} kvDocs
      ])
    end

  fun fluxName s =
    case s of
      PdeHyperbolic.Upwind => "Upwind"
    | PdeHyperbolic.LaxFriedrichs => "LaxFriedrichs"
    | PdeHyperbolic.Roe => "Roe"
    | PdeHyperbolic.Osher => "Osher"
    | PdeHyperbolic.Hll => "Hll"
    | PdeHyperbolic.Hllc => "Hllc"

  fun recName r =
    case r of
      PdeHyperbolic.PieceConst => "PieceConst"
    | PdeHyperbolic.Muscl PdeHyperbolic.Minmod => "MUSCL(Minmod)"
    | PdeHyperbolic.Muscl PdeHyperbolic.VanLeer => "MUSCL(VanLeer)"
    | PdeHyperbolic.Muscl PdeHyperbolic.Superbee => "MUSCL(Superbee)"
    | PdeHyperbolic.Muscl PdeHyperbolic.Mc => "MUSCL(Mc)"
    | PdeHyperbolic.Weno5 => "WENO5"

  fun mol2dMethodName m =
    case m of
      Pde2dMol.Bdf2 => "BDF2"
    | Pde2dMol.Rosenbrock2 => "ROS2"

  fun bsSchemeName s =
    case s of
      PdeBlackScholes.CrankNicolsonRannacher => "CrankNicolsonRannacher"
    | PdeBlackScholes.Bdf2 => "BDF2"

  fun femOrderName ord =
    case ord of
      Geom2dFemMesh.P1 => "P1"
    | Geom2dFemMesh.P2 => "P2"

  fun doc1dMol (opts : print_options) (sol : Pde1dMol.solution) : unit Pretty.doc =
    mkSummary ("Pde1dMolSolution", [
      ("method", Pretty.text (#method sol)),
      ("span", Pretty.text ("[" ^ fmtReal opts (#t0 sol) ^ ", " ^ fmtReal opts (#tEnd sol) ^ "]")),
      ("nodes", Pretty.text (Int.toString (RealVector.length (#xs sol)))),
      ("numPde", Pretty.text (Int.toString (#numPde sol))),
      ("numOde", Pretty.text (Int.toString (#numOde sol))),
      ("steps", Pretty.text (Int.toString (#steps sol)))
    ])

  fun docHyperbolic (opts : print_options) (sol : PdeHyperbolic.solution) : unit Pretty.doc =
    mkSummary ("PdeHyperbolicSolution", [
      ("flux", Pretty.text (fluxName (#fluxScheme sol))),
      ("recon", Pretty.text (recName (#reconstruction sol))),
      ("nx", Pretty.text (Int.toString (#nx sol))),
      ("numVars", Pretty.text (Int.toString (#numVars sol))),
      ("tEnd", Pretty.text (fmtReal opts (#tEnd sol))),
      ("steps", Pretty.text (Int.toString (#steps sol))),
      ("mass", fmtRealVec opts (#finalMass sol))
    ])

  fun doc2dMol (opts : print_options) (sol : Pde2dMol.solution) : unit Pretty.doc =
    let val bg = #baseGrid sol
    in
      mkSummary ("Pde2dMolSolution", [
        ("method", Pretty.text (mol2dMethodName (#method sol))),
        ("baseGrid", Pretty.text (Int.toString (#nx bg) ^ "x" ^ Int.toString (#ny bg))),
        ("patches", Pretty.text (Int.toString (Vector.length (#patches sol)))),
        ("maxLevel", Pretty.text (Int.toString (#maxLevelUsed sol))),
        ("tEnd", Pretty.text (fmtReal opts (#tEnd sol))),
        ("steps", Pretty.text (Int.toString (#steps sol)))
      ])
    end

  fun docElliptic2d (opts : print_options) (res : PdeElliptic.result_2d) : unit Pretty.doc =
    mkSummary ("PdeElliptic2dResult", [
      ("method", Pretty.text (#method res)),
      ("grid", Pretty.text (Int.toString (#nx res) ^ "x" ^ Int.toString (#ny res))),
      ("residual", Pretty.text (fmtReal opts (#residualNorm res))),
      ("iterations", Pretty.text (Int.toString (#iterations res))),
      ("converged", Pretty.text (Bool.toString (#converged res)))
    ])

  fun docElliptic3d (opts : print_options) (res : PdeElliptic.result_3d) : unit Pretty.doc =
    mkSummary ("PdeElliptic3dResult", [
      ("method", Pretty.text (#method res)),
      ("grid", Pretty.text (Int.toString (#nx res) ^ "x" ^ Int.toString (#ny res) ^ "x" ^ Int.toString (#nz res))),
      ("residual", Pretty.text (fmtReal opts (#residualNorm res))),
      ("iterations", Pretty.text (Int.toString (#iterations res))),
      ("converged", Pretty.text (Bool.toString (#converged res)))
    ])

  fun docFem2d (opts : print_options) (sol : PdeFem2d.solution) : unit Pretty.doc =
    mkSummary ("PdeFem2dSolution", [
      ("order", Pretty.text (femOrderName (#order sol))),
      ("dofs", Pretty.text (Int.toString (#numDofs (#dofMap sol)))),
      ("triangles", Pretty.text (Int.toString (Vector.length (#triangles (#mesh sol))))),
      ("residual", Pretty.text (fmtReal opts (#residualNorm sol))),
      ("converged", Pretty.text (Bool.toString (#converged sol)))
    ])

  fun docBlackScholes (opts : print_options) (res : PdeBlackScholes.pde_result) : unit Pretty.doc =
    mkSummary ("PdeBlackScholesResult", [
      ("scheme", Pretty.text (bsSchemeName (#scheme res))),
      ("price", Pretty.text (fmtReal opts (#price res))),
      ("delta", Pretty.text (fmtReal opts (#delta res))),
      ("gamma", Pretty.text (fmtReal opts (#gamma res))),
      ("theta", Pretty.text (fmtReal opts (#theta res))),
      ("grid", Pretty.text (Int.toString (#gridSize res))),
      ("steps", Pretty.text (Int.toString (#steps res)))
    ])

  fun renderDef (d : unit Pretty.doc) : string =
    Pretty.render (Int.max (20, #lineWidth defaultOptions)) d

  fun toString1dMol s = renderDef (doc1dMol defaultOptions s)
  fun toStringHyperbolic s = renderDef (docHyperbolic defaultOptions s)
  fun toString2dMol s = renderDef (doc2dMol defaultOptions s)
  fun toStringElliptic2d r = renderDef (docElliptic2d defaultOptions r)
  fun toStringElliptic3d r = renderDef (docElliptic3d defaultOptions r)
  fun toStringFem2d s = renderDef (docFem2d defaultOptions s)
  fun toStringBlackScholes r = renderDef (docBlackScholes defaultOptions r)
end
