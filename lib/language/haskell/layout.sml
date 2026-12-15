(* Implements: HS_LAYOUT *)
structure HsLayout :> HS_LAYOUT =
struct
  structure T = HsToken

  val empty : T.item vector = Vector.fromList []
  val file = ref ""
  val toks = ref empty
  (* the next written token to read *)
  val idx = ref 0
  (* the layout contexts, innermost first: 0 for explicit braces, and a
     multi-way `if`'s guards, which have no semicolons, by its column
     negated (MultiWayIf) *)
  val ctx : int list ref = ref []
  val current = ref T.EOF
  (* the written token the current one is, or, for one of layout's, the
     next written one *)
  val curIdx = ref 0
  (* a {n} is owed before the next written token *)
  val pendOpen = ref false
  (* an <n> is owed before the next written token *)
  val pendBol = ref false
  (* the } of an empty block is owed *)
  val pendClose = ref false
  val stop = ref 0
  (* whether `\case` and `\cases` open a block (LambdaCase) *)
  val lambdaCase = ref false
  (* whether a `do` block may open at the column of the block around it
     (NondecreasingIndentation) *)
  val nondecreasing = ref false
  (* whether `if |` opens a context (MultiWayIf) *)
  val multiWayIf = ref false

  (* the column of a context, its own or a multi-way `if`'s *)
  fun colOf m = Int.abs m

  fun item k = Vector.sub (!toks, k)

  fun isVirtual t =
    case t of T.VLBRACE => true | T.VSEMI => true | T.VRBRACE => true | _ => false

  fun here () =
    let val {start, stop, ...} = item (!curIdx)
    in
      if isVirtual (!current) then {file = !file, start = start, stop = start}
      else {file = !file, start = start, stop = stop}
    end

  fun currentStart () = #start (item (!curIdx))

  fun trivia () = if isVirtual (!current) then [] else #trivia (item (!curIdx))
  fun lastStop () = !stop
  fun nextTight () =
    not (isVirtual (!current)) andalso !idx < Vector.length (!toks) andalso
    #start (item (!idx)) = #stop (item (!curIdx))

  fun fail msg = raise HsSource.Error (here (), msg)

  fun peek k =
    let val v = !toks val j = !idx + k
    in if j < Vector.length v then #token (Vector.sub (v, j)) else T.EOF end

  fun setVirtual t = (current := t; curIdx := !idx)

  fun rawNext () =
    let val {token, ...} = item (!idx)
    in
      case token of
        T.EOF =>
          (curIdx := !idx;
           case !ctx of
             [] => current := T.EOF
           | 0 :: _ => (current := T.EOF; fail "the end of the input inside braces: a `{` is not closed")
           | _ :: ms => (ctx := ms; setVirtual T.VRBRACE))
      | _ =>
          (curIdx := !idx;
           idx := !idx + 1;
           current := token;
           let
             val {token = next, first, ...} = item (!idx)
             val brace = case next of T.LBRACE => true | _ => false
             fun opener () = if brace then pendBol := first else pendOpen := true
             (* the `case` of `\case` or the `cases` of `\cases` *)
             fun lambdaOpener () =
               if !lambdaCase andalso !curIdx > 0 andalso #token (item (!curIdx - 1)) = T.BACKSLASH then opener ()
               else pendBol := first
           in
             case token of
               T.LET => opener ()
             | T.WHERE => opener ()
             | T.OF => opener ()
             | T.DO => opener ()
             | T.QDO _ => opener ()
             (* GHC's layout_if: a context at the `|` of `if |`, which
                its guards' lines at its column continue, opened here, so
                that fetch tests nothing more for it; where the `|` begins a
                line at or left of the context it is in, a program GHC
                refuses, it is read as any such token, which ends the `if` *)
             | T.IF =>
                 if !multiWayIf andalso next = T.BAR then
                   let val n = #column (item (!idx))
                   in
                     if n > (case !ctx of m :: _ => colOf m | [] => 0) then ctx := ~n :: !ctx
                     else pendBol := first
                   end
                 else pendBol := first
             | T.CASE => lambdaOpener ()
             | T.VARID "cases" => lambdaOpener ()
             | _ => pendBol := first
           end)
    end

  fun fetch () =
    if !pendOpen then
      let
        val () = pendOpen := false
        val {token, column, ...} = item (!idx)
        val n = case token of T.EOF => 0 | _ => column
        fun openBlock () = (ctx := n :: !ctx; setVirtual T.VLBRACE)
        fun emptyBlock () = (pendClose := true; setVirtual T.VLBRACE)
        (* NondecreasingIndentation: a `do` block, an `M.do`'s too, opens at
           its context's column too, as GHC's new_layout_context opens one *)
        val nondecreasingDo =
          !nondecreasing andalso
          (case !ctx of
             m :: _ =>
               n = colOf m
               andalso (case #token (item (!idx - 1)) of T.DO => true | T.QDO _ => true | _ => false)
           | [] => false)
      in
        if nondecreasingDo then openBlock ()
        else
          case !ctx of
            m :: _ => if n > colOf m then openBlock () else emptyBlock ()
          | [] => if n > 0 then openBlock () else emptyBlock ()
      end
    else if !pendClose then
      (pendClose := false;
       (case #token (item (!idx)) of T.EOF => () | _ => pendBol := true);
       setVirtual T.VRBRACE)
    else if !pendBol then
      (case !ctx of
         m :: ms =>
           let val n = #column (item (!idx))
           in
             (* a context's own column first, as the Report's L; a
                multi-way `if`'s, negated, after: a line at its column goes
                on with the guard before it, with no `;` *)
             if n = m then (pendBol := false; setVirtual T.VSEMI)
             else if n < m then (ctx := ms; setVirtual T.VRBRACE)
             else if m >= 0 orelse n >= ~m then (pendBol := false; rawNext ())
             else (ctx := ms; setVirtual T.VRBRACE)
           end
       | [] => (pendBol := false; rawNext ()))
    else rawNext ()

  fun advance () =
    let val t = !current
    in
      case t of
        T.LBRACE => ctx := 0 :: !ctx
      | T.RBRACE =>
          (case !ctx of
             0 :: ms => ctx := ms
           | _ => fail "a `}` that no `{` opened")
      | _ => ();
      if isVirtual t then () else stop := #stop (item (!curIdx));
      fetch ()
    end

  fun closeImplicit () =
    case !ctx of
      [] => false
    | 0 :: _ => false
    | _ :: ms => (ctx := ms; true)

  fun closeIf () =
    case !ctx of
      m :: ms => if m < 0 then (ctx := ms; true) else false
    | [] => false

  type mark =
    {idx : int, ctx : int list, current : T.token, curIdx : int, pendOpen : bool,
     pendBol : bool, pendClose : bool, stop : int}

  fun save () : mark =
    {idx = !idx, ctx = !ctx, current = !current, curIdx = !curIdx, pendOpen = !pendOpen,
     pendBol = !pendBol, pendClose = !pendClose, stop = !stop}

  fun restore (m : mark) =
    (idx := #idx m; ctx := #ctx m; current := #current m; curIdx := #curIdx m;
     pendOpen := #pendOpen m; pendBol := #pendBol m; pendClose := #pendClose m; stop := #stop m)

  fun start (f, v, language) =
    (file := f; toks := v; lambdaCase := HsLanguage.has (language, HsLanguage.LambdaCase);
     multiWayIf := HsLanguage.has (language, HsLanguage.MultiWayIf);
     nondecreasing := HsLanguage.has (language, HsLanguage.NondecreasingIndentation);
     idx := 0; ctx := []; current := T.EOF; curIdx := 0;
     pendOpen := false; pendBol := false; pendClose := false; stop := 0;
     case #token (item 0) of
       T.LBRACE => ()
     | T.MODULE => ()
     | T.EOF => ()
     | _ => pendOpen := true;
     fetch ())
end
