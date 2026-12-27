(* Shared 2D collision-free label placement solver using `Geom2dSpatial` R-tree
   queries and deterministic greedy + simulated-annealing refinement.

   Area: Graphics

   Equivalents: D3 `d3-force` label placement; Mapbox/MapLibre collision index; Matplotlib `adjustText`; ggplot2 `ggrepel`. *)
signature VIZ_LABEL =
sig
  (* ---- Types ---- *)

  (* Candidate placement slot relative to an anchor point. *)
  type candidate = {
    origin : Geom2d.point, (* Top-left or anchor origin for rendering the candidate label. *)
    bbox : Geom2d.box,     (* Unpadded axis-aligned bounding box of the candidate label. *)
    penalty : real         (* Preference penalty (`0.0` = most preferred slot). *)
  }

  (* Input label placement request with pre-measured dimensions and ordered candidate slots. *)
  type item = {
    id : int,                    (* Caller-supplied unique identifier preserved in output. *)
    priority : real,             (* Descending placement priority (higher values placed first). *)
    candidates : candidate vector (* Ordered candidate placement slots for this label. *)
  }

  (* Resolved placement selecting a winning candidate slot. *)
  type placement = {
    id : int,             (* Identifier copied from the input `item`. *)
    candidateIndex : int, (* Zero-based index into `#candidates` of the winning slot. *)
    origin : Geom2d.point, (* Winning candidate `#origin`. *)
    bbox : Geom2d.box     (* Winning candidate `#bbox`. *)
  }

  (* Placement algorithm configuration. *)
  type options = {
    obstacles : Geom2d.box vector, (* Fixed obstacle boxes labels should avoid overlapping. *)
    bounds : Geom2d.box option,    (* Optional viewport clipping box. *)
    paddingPt : real,              (* Extra spacing inflated around each label box. *)
    annealIterations : int,        (* Simulated annealing refinement iterations (`0` = greedy only). *)
    seed : Word64.word,            (* Deterministic SplitMix64 seed for annealing. *)
    allowDrop : bool               (* When `true`, suppress lower-priority labels that cannot fit cleanly. *)
  }

  (* ---- Defaults and solver ---- *)

  (* Default deterministic placement options (`paddingPt = 2.0`, `annealIterations = 200`, `allowDrop = true`).

     Example: `Real.== (#paddingPt defaultOptions, 2.0) andalso #annealIterations defaultOptions = 200 andalso #allowDrop defaultOptions` *)
  val defaultOptions : options

  (* `place opts items` solves 2D collision-free label placement over `items` respecting `opts`.

     Returns placed labels sorted by `#id`.

     Example: `let val b0 = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 10.0} val b1 = {minX = 25.0, minY = 0.0, maxX = 45.0, maxY = 10.0} val items = Vector.fromList [{id = 2, priority = 1.0, candidates = Vector.fromList [{origin = Geom2d.pt (0.0, 0.0), bbox = b0, penalty = 0.0}, {origin = Geom2d.pt (25.0, 0.0), bbox = b1, penalty = 1.0}]}, {id = 1, priority = 2.0, candidates = Vector.fromList [{origin = Geom2d.pt (0.0, 0.0), bbox = b0, penalty = 0.0}]}] val res = place defaultOptions items in List.length res = 2 andalso #id (List.nth (res, 0)) = 1 andalso #candidateIndex (List.nth (res, 1)) = 1 end` *)
  val place : options -> item vector -> placement list
end
