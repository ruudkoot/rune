(* Polymorphic typed-record Grammar-of-Graphics aesthetics and small-multiple
   faceting over arbitrary SML row datasets with zero stringly-typed column
   lookups.

   Area: Graphics *)
signature PLOT_STAT =
sig
  (* ---- Types ---- *)

  (* Polymorphic immutable tabular dataset represented as a vector of typed rows. *)
  type 'row dataset = 'row vector

  (* ---- Grouped statistical layer combinators ---- *)

  (* `scatterBy aes ds` projects rows of `ds` into grouped scatter or bubble `Plot.layer2d` layers.

     Partitions by `#colorBy aes` when present and emits area-scaled bubbles when `#sizeBy aes` is given.

     Example: `List.length (scatterBy {x = #1, y = #2, colorBy = NONE, sizeBy = NONE} (Vector.fromList [(1.0, 2.0), (3.0, 4.0)])) = 1` *)
  val scatterBy : {
    x : 'row -> real,
    y : 'row -> real,
    colorBy : ('row -> string) option,
    sizeBy : ('row -> real) option
  } -> 'row dataset -> Plot.layer2d list

  (* `lineBy aes ds` projects rows of `ds` into grouped x-sorted line `Plot.layer2d` layers. *)
  val lineBy : {
    x : 'row -> real,
    y : 'row -> real,
    groupBy : ('row -> string) option
  } -> 'row dataset -> Plot.layer2d list

  (* `histogramBy aes ds` projects rows of `ds` into grouped histogram `Plot.layer2d` layers. *)
  val histogramBy : {
    x : 'row -> real,
    groupBy : ('row -> string) option,
    bins : Stats.bin_rule,
    density : bool
  } -> 'row dataset -> Plot.layer2d list

  (* `kdeBy aes ds` projects rows of `ds` into grouped 1D KDE `Plot.layer2d` layers. *)
  val kdeBy : {
    x : 'row -> real,
    groupBy : ('row -> string) option,
    bandwidth : Stats.bw_rule,
    filled : bool
  } -> 'row dataset -> Plot.layer2d list

  (* `boxplotBy aes ds` groups rows of `ds` by `#group aes` and constructs a `Plot.boxplot` layer. *)
  val boxplotBy : {
    group : 'row -> string,
    y : 'row -> real,
    notched : bool
  } -> 'row dataset -> Plot.layer2d

  (* `violinBy aes ds` groups rows of `ds` by `#group aes` and constructs a `Plot.violin` layer. *)
  val violinBy : {
    group : 'row -> string,
    y : 'row -> real,
    showBoxplot : bool
  } -> 'row dataset -> Plot.layer2d

  (* `ridgelineBy aes ds` groups rows of `ds` by `#group aes` and constructs a `Plot.ridgeline` layer. *)
  val ridgelineBy : {
    group : 'row -> string,
    x : 'row -> real,
    overlap : real
  } -> 'row dataset -> Plot.layer2d

  (* `smoothOlsBy aes ds` groups rows of `ds` and builds `Plot.smoothOls` layers with optional 95% CI bands. *)
  val smoothOlsBy : {
    x : 'row -> real,
    y : 'row -> real,
    groupBy : ('row -> string) option,
    showCi95 : bool
  } -> 'row dataset -> Plot.layer2d list

  (* `smoothLoessBy aes ds` groups rows of `ds` and builds `Plot.smoothLoess` layers with optional 95% CI bands. *)
  val smoothLoessBy : {
    x : 'row -> real,
    y : 'row -> real,
    groupBy : ('row -> string) option,
    span : real,
    showCi95 : bool
  } -> 'row dataset -> Plot.layer2d list

  (* ---- Small-multiple faceting ---- *)

  (* `facetWrap cfg mkPlot ds` partitions `ds` by `#by cfg` into a wrapped multi-panel `Plot.figure`.

     Enforces shared X and Y axis limits across all panels when `#freeScales cfg` is `false`.

     Example: `let val ds = Vector.fromList [("A", 1.0, 2.0), ("B", 3.0, 4.0)] val fig = facetWrap {by = #1, cols = 2, freeScales = false} (fn (_, sub) => Plot.plot2d (scatterBy {x = #2, y = #3, colorBy = NONE, sizeBy = NONE} sub)) ds in Vector.length (#panels2d (Plot.compile (FontBook.default ()) fig)) = 2 end` *)
  val facetWrap : {
    by : 'row -> string,
    cols : int,
    freeScales : bool
  } -> (string * 'row dataset -> Plot.plot2d) -> 'row dataset -> Plot.figure

  (* `facetGrid cfg mkPlot ds` partitions `ds` into a 2D row-by-column small-multiple `Plot.figure`.

     Enforces shared X and Y axis limits across all grid panels when `#freeScales cfg` is `false`. *)
  val facetGrid : {
    rowBy : 'row -> string,
    colBy : 'row -> string,
    freeScales : bool
  } -> (string * string * 'row dataset -> Plot.plot2d) -> 'row dataset -> Plot.figure
end
