(* Standalone Rune-only example: Exact Rational.t Buckingham Pi theorem
   (pipe flow, ship drag, convective heat transfer deriving Re, Fr, Ma, Nu, Pr),
   Navier-Stokes dimensional homogeneity checking via checkEquation, and
   transformation from SI dimensions into the {c, hbar, G} Planck basis via
   changeBasis.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure BuckinghamPiFluidMechanicsExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("buckingham_pi_fluid_mechanics failed: " ^ msg)

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir
               andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun verifyPiGroup (vars : DimAnalysis.var_spec list) (g : DimAnalysis.pi_group) : bool =
    let
      fun findDim nm =
        case List.find (fn v => #name v = nm) vars of
          SOME v => #dim v
        | NONE => raise Fail ("unknown variable in Pi group: " ^ nm)
      val prod =
        List.foldl (fn ((nm, q), acc) =>
          Dimension.mul (acc, Dimension.powRat (findDim nm, q)))
          Dimension.one (#factors g)
    in
      Dimension.isDimensionless prod andalso not (List.null (#factors g))
    end

  fun formatFactors (factors : (string * Rational.t) list) : string =
    String.concatWith " * "
      (List.map (fn (nm, q) => nm ^ "^(" ^ Rational.toString q ^ ")") factors)

  fun runExample (outOpt : string option) : unit =
    let
      (* 1. Pipe Flow (Darcy-Weisbach pressure drop): dP, D, L, rho, v, mu, eps *)
      val pipeVars : DimAnalysis.var_spec list = [
        {name = "dP", dim = Dimension.pressure},
        {name = "D", dim = Dimension.length},
        {name = "L", dim = Dimension.length},
        {name = "rho", dim = Dimension.density},
        {name = "v", dim = Dimension.velocity},
        {name = "mu", dim = Dimension.dynamicViscosity},
        {name = "eps", dim = Dimension.length}
      ]
      val pipeCanon = DimAnalysis.buckinghamPi pipeVars
      val pipeRep = DimAnalysis.buckinghamPiWithRepeating {
        vars = pipeVars,
        repeating = ["rho", "v", "D"]
      }
      val () = need (List.length pipeCanon = 4 andalso List.length pipeRep = 4,
                     "pipe flow should yield 4 Pi groups")
      val () = need (List.all (verifyPiGroup pipeVars) (pipeCanon @ pipeRep),
                     "pipe Pi group not dimensionless")

      (* 2. Ship Drag & Compressible Hydrodynamics: F_D, rho, v, L, mu, g, c -> Re, Fr, Ma, C_D *)
      val shipVars : DimAnalysis.var_spec list = [
        {name = "F_D", dim = Dimension.force},
        {name = "rho", dim = Dimension.density},
        {name = "v", dim = Dimension.velocity},
        {name = "L", dim = Dimension.length},
        {name = "mu", dim = Dimension.dynamicViscosity},
        {name = "g", dim = Dimension.acceleration},
        {name = "c", dim = Dimension.velocity}
      ]
      val shipPis = DimAnalysis.buckinghamPiWithRepeating {
        vars = shipVars,
        repeating = ["rho", "v", "L"]
      }
      val () = need (List.length shipPis = 4 andalso List.all (verifyPiGroup shipVars) shipPis,
                     "ship drag Pi groups invalid")

      (* 3. Convective Heat Transfer: h, L, k, cp, mu -> Nu = h*L/k, Pr = cp*mu/k *)
      val dimK = Dimension.divOp (Dimension.power, Dimension.mul (Dimension.length, Dimension.temperature))
      val dimCp = Dimension.divOp (Dimension.energy, Dimension.mul (Dimension.mass, Dimension.temperature))
      val dimH = Dimension.divOp (Dimension.power, Dimension.mul (Dimension.area, Dimension.temperature))
      val heatVars : DimAnalysis.var_spec list = [
        {name = "h", dim = dimH},
        {name = "L", dim = Dimension.length},
        {name = "k", dim = dimK},
        {name = "cp", dim = dimCp},
        {name = "mu", dim = Dimension.dynamicViscosity}
      ]
      val heatPis = DimAnalysis.buckinghamPiWithRepeating {
        vars = heatVars,
        repeating = ["L", "k", "mu"]
      }
      val () = need (List.length heatPis = 2 andalso List.all (verifyPiGroup heatVars) heatPis,
                     "convective heat transfer Pi groups invalid")

      (* 4. Navier-Stokes Momentum Equation Homogeneity Check:
         rho * (du/dt + (u . grad) u) = -grad(p) + mu * laplacian(u) + rho * g *)
      val nsEnv : DimAnalysis.var_spec list = [
        {name = "rho", dim = Dimension.density},
        {name = "u", dim = Dimension.velocity},
        {name = "t", dim = Dimension.time},
        {name = "x", dim = Dimension.length},
        {name = "p", dim = Dimension.pressure},
        {name = "mu", dim = Dimension.dynamicViscosity},
        {name = "g", dim = Dimension.acceleration}
      ]
      val duDt = DimAnalysis.DimDiv (DimAnalysis.DimVar "u", DimAnalysis.DimVar "t")
      val convect = DimAnalysis.DimDiv (DimAnalysis.DimPow (DimAnalysis.DimVar "u", 2), DimAnalysis.DimVar "x")
      val lhsNs = DimAnalysis.DimMul (DimAnalysis.DimVar "rho", DimAnalysis.DimAdd (duDt, convect))
      val gradP = DimAnalysis.DimDiv (DimAnalysis.DimVar "p", DimAnalysis.DimVar "x")
      val visc = DimAnalysis.DimMul (DimAnalysis.DimVar "mu",
        DimAnalysis.DimDiv (DimAnalysis.DimVar "u", DimAnalysis.DimPow (DimAnalysis.DimVar "x", 2)))
      val body = DimAnalysis.DimMul (DimAnalysis.DimVar "rho", DimAnalysis.DimVar "g")
      val rhsNs = DimAnalysis.DimAdd (DimAnalysis.DimAdd (gradP, visc), body)
      val nsRes = DimAnalysis.checkEquation {env = nsEnv, lhs = lhsNs, rhs = rhsNs}
      val () =
        case nsRes of
          DimAnalysis.Homogeneous d =>
            need (Dimension.sameExponents (d, Dimension.divOp (Dimension.force, Dimension.volume)),
                  "Navier-Stokes dimension != force/volume")
        | DimAnalysis.Inhomogeneous {message, ...} =>
            raise Fail ("Navier-Stokes failed homogeneity: " ^ message)

      (* Negative check: corrupt viscous term missing x^2 *)
      val badRhs = DimAnalysis.DimAdd (gradP, DimAnalysis.DimMul (DimAnalysis.DimVar "mu", DimAnalysis.DimVar "u"))
      val badRes = DimAnalysis.checkEquation {env = nsEnv, lhs = lhsNs, rhs = badRhs}
      val () =
        case badRes of
          DimAnalysis.Inhomogeneous _ => ()
        | DimAnalysis.Homogeneous _ => raise Fail "corrupted Navier-Stokes unexpectedly passed"

      (* 5. Exact Scaling Law: capillary-gravity wave frequency omega ~ g^a * k^b *)
      val waveSol = DimAnalysis.solveScaling {
        target = Dimension.frequency,
        vars = [
          {name = "g", dim = Dimension.acceleration},
          {name = "k", dim = Dimension.inv Dimension.length}
        ]
      }
      val waveSolStr =
        case waveSol of
          DimAnalysis.Unique xs => formatFactors xs
        | _ => raise Fail "expected unique deep-water gravity wave scaling"

      (* 6. Change of Basis: SI {L, M, T} -> Planck natural basis {c, hbar, G} *)
      val dimHbar = Dimension.mul (Dimension.stripKind Dimension.energy, Dimension.time)
      val dimG = Dimension.divOp (Dimension.pow (Dimension.length, 3),
                   Dimension.mul (Dimension.mass, Dimension.pow (Dimension.time, 2)))
      val planckBasis : DimAnalysis.var_spec list = [
        {name = "c", dim = Dimension.velocity},
        {name = "hbar", dim = dimHbar},
        {name = "G", dim = dimG}
      ]
      val () = need (DimAnalysis.isIndependent (List.map #dim planckBasis),
                     "Planck basis must be linearly independent")
      val () = need (DimAnalysis.dimensionRank (List.map #dim planckBasis) = 3,
                     "Planck basis rank must be 3")

      val lPlanck = DimAnalysis.changeBasis {newBasis = planckBasis, target = Dimension.length}
      val mPlanck = DimAnalysis.changeBasis {newBasis = planckBasis, target = Dimension.mass}
      val tPlanck = DimAnalysis.changeBasis {newBasis = planckBasis, target = Dimension.time}
      val ePlanck = DimAnalysis.changeBasis {newBasis = planckBasis, target = Dimension.stripKind Dimension.energy}

      val half = Rational.make (1, 2)
      val negHalf = Rational.make (~1, 2)
      val neg3Half = Rational.make (~3, 2)
      val neg5Half = Rational.make (~5, 2)
      val fiveHalf = Rational.make (5, 2)
      val () = need (lPlanck = [("c", neg3Half), ("hbar", half), ("G", half)], "Planck length mismatch")
      val () = need (mPlanck = [("c", half), ("hbar", half), ("G", negHalf)], "Planck mass mismatch")
      val () = need (tPlanck = [("c", neg5Half), ("hbar", half), ("G", half)], "Planck time mismatch")
      val () = need (ePlanck = [("c", fiveHalf), ("hbar", half), ("G", negHalf)], "Planck energy mismatch")

      fun fmtGroups (pis : DimAnalysis.pi_group list) : string =
        String.concat (List.map (fn g => "  " ^ DimAnalysis.formatPiGroup g ^ "\n") pis)

      val report = String.concat [
        "=== Buckingham Pi & Dimensional Analysis Report ===\n\n",
        "1. Pipe Flow Canonical Nullspace (dP, D, L, rho, v, mu, eps):\n",
        fmtGroups pipeCanon, "\n",
        "2. Pipe Flow with Repeating {rho, v, D} (Euler, L/D, Re^-1, eps/D):\n",
        fmtGroups pipeRep, "\n",
        "3. Ship Drag with Repeating {rho, v, L} (C_D, Re^-1, Fr^-2, Ma^-1):\n",
        fmtGroups shipPis, "\n",
        "4. Convective Heat Transfer with Repeating {L, k, mu} (Nu, Pr):\n",
        fmtGroups heatPis, "\n",
        "5. Navier-Stokes Homogeneity Check: Homogeneous (N/m^3)\n",
        "   Corrupted Viscous Term Check:   Inhomogeneous (detected)\n",
        "   Deep-water wave dispersion:     omega ~ ", waveSolStr, "\n\n",
        "6. Planck Basis {c, hbar, G} Change of Basis:\n",
        "   Length (l_P): ", formatFactors lPlanck, "\n",
        "   Mass   (m_P): ", formatFactors mPlanck, "\n",
        "   Time   (t_P): ", formatFactors tPlanck, "\n",
        "   Energy (E_P): ", formatFactors ePlanck, "\n"
      ]

      val outBytes =
        withOutputDir (outOpt, fn dir =>
          let
            val p = OS.Path.concat (dir, "buckingham_pi_report.txt")
            val () = writeText (p, report)
            val sz = Position.toInt (OS.FileSys.fileSize p)
            val () = need (sz > 0, "empty Buckingham Pi report")
          in sz end)
    in
      print "Buckingham Pi & Fluid Mechanics Dimensional Analysis Example\n";
      print ("  pipe_groups=" ^ Int.toString (List.length pipeRep) ^
             " ship_groups=" ^ Int.toString (List.length shipPis) ^
             " heat_groups=" ^ Int.toString (List.length heatPis) ^ "\n");
      print ("  l_P=" ^ formatFactors lPlanck ^
             " wave=" ^ waveSolStr ^
             " report=" ^ Int.toString outBytes ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir => print ("  saved: " ^ dir ^ " (buckingham_pi_report.txt)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: buckingham_pi_fluid_mechanics [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = BuckinghamPiFluidMechanicsExample.main ()
