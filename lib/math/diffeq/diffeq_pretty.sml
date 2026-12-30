(* Pretty-printing layout documents and summaries for `lib/math/diffeq`.

   Implements: DIFFEQ_PRETTY *)
structure DiffEqPretty :> DIFFEQ_PRETTY =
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

  fun fmtInterval (opts : print_options) (lo : real, hi : real) : string =
    "[" ^ fmtReal opts lo ^ ", " ^ fmtReal opts hi ^ "]"

  fun mkSummary (title : string, fields : (string * unit Pretty.doc) list) : unit Pretty.doc =
    let
      val kvDocs = List.map (fn (k, v) => Pretty.concat [Pretty.text (k ^ "="), v]) fields
    in
      Pretty.group (Pretty.concat [
        Pretty.text title,
        Pretty.sequence {opening = "(", closing = ")", separator = ","} kvDocs
      ])
    end

  fun docIvp (opts : print_options) (sol : Ivp.solution) : unit Pretty.doc =
    let
      val ys = #ys sol
      val yEnd = Vector.sub (ys, Vector.length ys - 1)
      val st = #stats sol
    in
      mkSummary ("IvpSolution", [
        ("method", Pretty.text (Ivp.methodName (#method sol))),
        ("status", Pretty.text (Ivp.statusName (#status sol))),
        ("span", Pretty.text (fmtInterval opts (#t0 sol, #tEnd sol))),
        ("steps", Pretty.text (Int.toString (#stepsAccepted st))),
        ("events", Pretty.text (Int.toString (Vector.length (#events sol)))),
        ("yEnd", fmtRealVec opts yEnd)
      ])
    end

  fun docDae (opts : print_options) (sol : Dae.solution) : unit Pretty.doc =
    let
      val ys = #ys sol
      val yEnd = Vector.sub (ys, Vector.length ys - 1)
      val st = #stats sol
    in
      mkSummary ("DaeSolution", [
        ("method", Pretty.text (Dae.methodName (#method sol))),
        ("status", Pretty.text (Ivp.statusName (#status sol))),
        ("span", Pretty.text (fmtInterval opts (#t0 sol, #tEnd sol))),
        ("steps", Pretty.text (Int.toString (#stepsAccepted st))),
        ("yEnd", fmtRealVec opts yEnd)
      ])
    end

  fun docBvp (opts : print_options) (sol : Bvp.solution) : unit Pretty.doc =
    mkSummary ("BvpSolution", [
      ("method", Pretty.text (#method sol)),
      ("status", Pretty.text (Bvp.statusName (#status sol))),
      ("nodes", Pretty.text (Int.toString (RealVector.length (#xs sol)))),
      ("maxResidual", Pretty.text (fmtReal opts (#maxResidual sol))),
      ("params", fmtRealVec opts (#params sol))
    ])

  fun docSlEigenvalue (opts : print_options) (r : SturmLiouville.eigenvalue_result) : unit Pretty.doc =
    mkSummary ("SturmLiouvilleEigenvalue", [
      ("index", Pretty.text (Int.toString (#index r))),
      ("lambda", Pretty.text (fmtReal opts (#lambda r))),
      ("estError", Pretty.text (fmtReal opts (#estError r))),
      ("domain", Pretty.text (fmtInterval opts (#truncA r, #truncB r))),
      ("converged", Pretty.text (Bool.toString (#converged r)))
    ])

  fun docSlEigenpair (opts : print_options) (r : SturmLiouville.eigenpair_result) : unit Pretty.doc =
    mkSummary ("SturmLiouvilleEigenpair", [
      ("index", Pretty.text (Int.toString (#index r))),
      ("lambda", Pretty.text (fmtReal opts (#lambda r))),
      ("estError", Pretty.text (fmtReal opts (#estError r))),
      ("nodes", Pretty.text (Int.toString (RealVector.length (#xs r)))),
      ("l2Norm", Pretty.text (fmtReal opts (#l2Norm r))),
      ("converged", Pretty.text (Bool.toString (#converged r)))
    ])

  fun docIntEq (opts : print_options) (sol : IntEq.solution) : unit Pretty.doc =
    mkSummary ("IntEqSolution", [
      ("method", Pretty.text (#method sol)),
      ("nodes", Pretty.text (Int.toString (#nodes sol))),
      ("maxResidual", Pretty.text (fmtReal opts (#maxResidual sol))),
      ("converged", Pretty.text (Bool.toString (#converged sol))),
      ("ys", fmtRealVec opts (#ys sol))
    ])

  fun renderDef (d : unit Pretty.doc) : string =
    Pretty.render (Int.max (20, #lineWidth defaultOptions)) d

  fun toStringIvp s = renderDef (docIvp defaultOptions s)
  fun toStringDae s = renderDef (docDae defaultOptions s)
  fun toStringBvp s = renderDef (docBvp defaultOptions s)
  fun toStringSlEigenvalue r = renderDef (docSlEigenvalue defaultOptions r)
  fun toStringSlEigenpair r = renderDef (docSlEigenpair defaultOptions r)
  fun toStringIntEq s = renderDef (docIntEq defaultOptions s)
end
