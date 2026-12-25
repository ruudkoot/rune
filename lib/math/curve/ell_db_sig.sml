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

  (* Pure `elldata` lookup hook mapping conductor `N` to Cremona curve records. *)
  type ell_hook = Ell.ell_hook

  (* ---- Database operations ---- *)

  (* `convertName label` parses a Cremona label (e.g. `"11a1"`) into `{conductor, isoClass, curveNum}` where `isoClass` is zero-based (`"a" -> 0`).

     Equivalents: PARI/GP `ellconvertname`. *)
  val convertName : string -> {conductor : int, isoClass : int, curveNum : int}

  (* `formatName parts` formats `{conductor, isoClass, curveNum}` back into a Cremona label string.

     Equivalents: PARI/GP `ellconvertname`. *)
  val formatName : {conductor : int, isoClass : int, curveNum : int} -> string

  (* `identify (hookOpt, e)` identifies the minimal model of `e / Q` in the Cremona database.

     Consults `hookOpt` or built-in `N <= 100` tables, returning `(entry, change)` mapping `e` to the model of `entry`.

     Equivalents: PARI/GP `ellidentify`. *)
  val identify : ell_hook option * Ell.curve_q -> (entry * Rational.t Ell.change) option

  (* `searchByName (hookOpt, pattern)` finds database entries matching a Cremona label, isogeny class prefix (e.g. `"11a"`), or conductor string.

     Equivalents: PARI/GP `ellsearch`. *)
  val searchByName : ell_hook option * string -> entry list

  (* `searchByConductor (hookOpt, conductor)` returns all Cremona database entries with conductor `conductor`.

     Equivalents: PARI/GP `ellsearch`. *)
  val searchByConductor : ell_hook option * int -> entry list

  (* `forEll (hookOpt, lo, hi, optimalOnly)` streams Cremona entries with conductors in `[lo, hi]`; when `optimalOnly` is true, yields only curve `"1"` per isogeny class.

     Equivalents: PARI/GP `forell`. *)
  val forEll : ell_hook option * int * int * bool -> entry MathIter.stream
end
