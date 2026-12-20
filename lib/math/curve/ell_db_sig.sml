(* Cremona elliptic curve database: name conversion, lookup by label or
   conductor, curve identification, and streaming iteration.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `ellconvertname`, `ellidentify`, `ellsearch`, `forell`. *)
signature ELL_DB =
sig
  (* ---- Types ---- *)

  (* Cremona database entry for an elliptic curve over `Q`. *)
  type entry = {
    name : string,                              (* Cremona label such as `"11a1"`. *)
    conductor : int,                            (* Curve conductor `N`. *)
    isoClass : string,                          (* Isogeny class letters such as `"a"`. *)
    curveNum : int,                             (* Index `>= 1` within the isogeny class. *)
    model : Rational.t Ell.weierstrass,         (* Minimal Weierstrass model. *)
    generators : Rational.t Ell.point list      (* Known Mordell-Weil generators. *)
  }

  (* ---- Database operations ---- *)

  (* `convertName label` parses a Cremona label (e.g. `"11a1"`) into `{conductor, isoClass, curveNum}` where `isoClass` is zero-based (`"a" -> 0`).

     Equivalents: PARI/GP `ellconvertname`. *)
  val convertName : string -> {conductor : int, isoClass : int, curveNum : int}

  (* `formatName parts` formats `{conductor, isoClass, curveNum}` back into a Cremona label string.

     Equivalents: PARI/GP `ellconvertname`. *)
  val formatName : {conductor : int, isoClass : int, curveNum : int} -> string

  (* `identify (cfg, e)` identifies the minimal model of `e / Q` in the Cremona database, returning `(entry, change)` mapping `e` to the model of `entry`.

     Equivalents: PARI/GP `ellidentify`. *)
  val identify : MathData.config * Ell.curve_q -> (entry * Rational.t Ell.change) option

  (* `searchByName (cfg, pattern)` finds database entries matching a Cremona label, isogeny class prefix (e.g. `"11a"`), or conductor string.

     Equivalents: PARI/GP `ellsearch`. *)
  val searchByName : MathData.config * string -> entry list

  (* `searchByConductor (cfg, conductor)` returns all Cremona database entries with conductor `conductor`.

     Equivalents: PARI/GP `ellsearch`. *)
  val searchByConductor : MathData.config * int -> entry list

  (* `forEll (cfg, lo, hi, optimalOnly)` streams Cremona entries with conductors in `[lo, hi]`; when `optimalOnly` is true, yields only curve `"1"` per isogeny class.

     Equivalents: PARI/GP `forell`. *)
  val forEll : MathData.config * int * int * bool -> entry MathIter.stream
end
