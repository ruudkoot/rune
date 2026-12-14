(* The printers of the REPL (docs/repl.md, Printing; the incremental roadmap's
   D10): for each value a declaration binds, SML text that shows it, made
   from the type the elaborator gave it and compiled with the declaration,
   so that the back end represents the printer's values as it represents the
   value's own and the printer never reads a value's bits.

   A printer is an expression of type `int -> t -> RuneCompiler.pretty`, the
   depth left and the value to a document with the roles of its parts,
   built from the pieces of RuneShow (lib/basis/compiler.sml), which the
   REPL lays out (docs/plans/repl.md, D16).
   A datatype gets a function per type it is shown at, all of them one
   recursive group, which matches its constructors by names of their own:
   `rune'c<stamp>'<tag>`, bound in the environment the printer is elaborated
   in to the constructors the elaborator registered (Elaborate.dataCons), so
   that a datatype whose constructors are out of scope still shows them. An
   abstract type, a type variable and a function show as `?`, `?` and `fn`.
   A type is named by the shortest path that names it in the session, and
   `?.t` where none does, as SML/NJ names one a later declaration hid. *)
structure ReplShow =
struct
  open Types

  (* What the printers of one declaration need beyond its environment: the
     constructors they name, and the functions of the datatypes they made,
     by datatype and type, in the order they were made. *)
  type gen = {env : Env.env,                           (* the session, which names types *)
              cons : Env.valstatus StringMap.map ref,
              funs : (string * string) list ref,      (* name, text of its clause *)
              made : string StringMap.map ref,         (* the datatype at its arguments -> name *)
              count : int ref}

  fun newGen (env : Env.env) : gen =
    {env = env, cons = ref StringMap.empty, funs = ref [], made = ref StringMap.empty, count = ref 0}

  fun isTuple (fields : (string * ty) list) =
    List.length fields >= 2
    andalso #2 (List.foldl (fn ((l, _), (i, ok)) => (i + 1, ok andalso l = Int.toString i)) (1, true) fields)

  (* the type with the generic variables of a scheme replaced *)
  fun subst (m : ty IntMap.map) (t : ty) : ty =
    case prune t of
      TVar (r as ref (Unbound {id, ...})) => (case IntMap.find (m, id) of SOME u => u | NONE => TVar r)
    | TVar r => TVar r
    | TCon (c, args) => TCon (c, List.map (subst m) args)
    | TRecord fs => TRecord (List.map (fn (l, a) => (l, subst m a)) fs)
    | TRelation {fields, fds} => TRelation {fields = List.map (fn (l, a) => (l, subst m a)) fields, fds = fds}
    | TArrow (a, b) => TArrow (subst m a, subst m b)

  (* a constructor's argument at the datatype's arguments *)
  fun argAt (scheme : ty, args : ty list) : ty option =
    case prune scheme of
      TArrow (a, res) =>
        (case prune res of
           TCon (_, ps) =>
             let
               val m = ListPair.foldl (fn (p, u, m) => case prune p of
                                                         TVar (ref (Unbound {id, ...})) => IntMap.insert (m, id, u)
                                                       | _ => m) IntMap.empty (ps, args)
             in SOME (subst m a) end
         | _ => SOME a)
    | _ => NONE

  fun quote s = "\"" ^ String.toString s ^ "\""

  (* ---- the names of types in the session ---- *)

  (* the paths that name a type constructor, as Env finds them for the
     elaborator's messages too *)
  val tyconOf = Env.tyconOf
  val pathOfWhen = Env.pathOfWhen
  val pathOf = Env.pathOf

  (* the environment of the structure at a path *)
  fun structureAt (env : Env.env, path : string list) : Env.env option =
    case path of
      [] => SOME env
    | p :: rest => (case StringMap.find (Env.strs env, p) of SOME e => structureAt (e, rest) | NONE => NONE)

  (* a type as the session names it, the type constructors of `local` by
     the names given there first *)
  fun typeNamed (env : Env.env, local' : string IntMap.map) (t : ty) : string =
    let
      val memo : string IntMap.map ref = ref local'
      fun nameOf (c : tycon) =
        case IntMap.find (!memo, #stamp c) of
          SOME n => SOME n
        | NONE =>
            let val n = case pathOf (env, c) of
                          SOME p => p
                        (* a new type of --free-tyvars, named so already *)
                        | NONE => if String.isPrefix "?." (#name c) then #name c else "?." ^ #name c
            in memo := IntMap.insert (!memo, #stamp c, n); SOME n end
    in toStringNamed (nameOf, newPrinter ()) t end

  fun typeIn (env : Env.env) (t : ty) : string = typeNamed (env, IntMap.empty) t

  (* the type constructors a structure's or a signature's environment
     declares, by the paths they have in it *)
  fun ownNames (prefix : string, e : Env.env, acc : string IntMap.map) : string IntMap.map =
    let
      (* a type the environment declares, a datatype or an abstract type,
         has its own name; an abbreviation names another *)
      val acc = StringMap.foldli (fn (n, Env.TyStr {fcn = TName c, ...}, acc) =>
                                       if #name c <> n orelse IntMap.member (acc, #stamp c) then acc
                                       else IntMap.insert (acc, #stamp c, prefix ^ n)
                                   | (_, _, acc) => acc) acc (Env.tys e)
    in StringMap.foldli (fn (n, s, acc) => ownNames (prefix ^ n ^ ".", s, acc)) acc (Env.strs e) end

  (* ---- signatures, as the REPL shows a structure's ---- *)

  fun params (k : int) : string =
    case k of
      0 => ""
    | 1 => "'a "
    | _ => "(" ^ String.concatWith ", " (List.tabulate (k, fn i => "'" ^ String.str (Char.chr (97 + i)))) ^ ") "

  (* a type's specification: a datatype with its constructors, an
     abbreviation with what it stands for, else the type alone *)
  fun typeSpecNamed (env : Env.env, own : string IntMap.map) (name : string, ts as Env.TyStr {fcn, cons}) : string =
    case (fcn, cons) of
      (_, _ :: _) =>
        "datatype " ^ params (fcnArity fcn) ^ name ^ " = "
        ^ String.concatWith " | "
            (List.map (fn (n, Env.Con {scheme, info}) =>
                            if #hasArg info then
                              (case prune scheme of TArrow (a, _) => n ^ " of " ^ typeNamed (env, own) a | _ => n)
                            else n
                        | (n, _) => n) cons)
    | (TAbbrev (ps, body), []) =>
        (case fcnIsName fcn of
           SOME c => if #name c = name then "type " ^ params (List.length ps) ^ name
                     else "type " ^ params (List.length ps) ^ name ^ " = " ^ typeNamed (env, own) body
         | NONE => "type " ^ params (List.length ps) ^ name ^ " = " ^ typeNamed (env, own) body)
    | (TName c, []) => (if #eq c then "eqtype " else "type ") ^ params (#arity c) ^ name

  fun typeSpec (env : Env.env) = typeSpecNamed (env, IntMap.empty)

  (* the specifications of a structure's environment, each line indented,
     its own types by the names it gives them *)
  fun signatureLines (env : Env.env, e : Env.env, indent : string) : string list =
    signatureLinesNamed (env, ownNames ("", e, IntMap.empty), e, indent)
  and signatureLinesNamed (env : Env.env, own : string IntMap.map, e : Env.env, indent : string) : string list =
    let
      val typeIn = fn env => typeNamed (env, own)
      val typeSpec = fn env => typeSpecNamed (env, own)
      val tys = StringMap.foldri (fn (n, ts, acc) => (indent ^ typeSpec env (n, ts)) :: acc) [] (Env.tys e)
      val vals =
        StringMap.foldri
          (fn (n, Env.Val {scheme, ...}, acc) => (indent ^ "val " ^ n ^ " : " ^ typeIn env scheme) :: acc
            | (n, Env.Prim {scheme, ...}, acc) => (indent ^ "val " ^ n ^ " : " ^ typeIn env scheme) :: acc
            | (n, Env.ConAsVal {scheme, ...}, acc) => (indent ^ "val " ^ n ^ " : " ^ typeIn env scheme) :: acc
            | (n, Env.Exn {ty, info}, acc) =>
                (indent ^ "exception " ^ n
                 ^ (if #hasArg info then case prune ty of TArrow (a, _) => " of " ^ typeIn env a | _ => "" else "")) :: acc
            | (n, Env.ExnAsVal {ty, ...}, acc) => (indent ^ "val " ^ n ^ " : " ^ typeIn env ty) :: acc
            | (_, Env.Con _, acc) => acc)
          [] (Env.vals e)
      val strs =
        StringMap.foldri (fn (n, s, acc) => (indent ^ "structure " ^ n ^ " :") :: (indent ^ "  sig")
                                            :: signatureLinesNamed (env, own, s, indent ^ "    ") @ [indent ^ "  end"] @ acc)
                         [] (Env.strs e)
    in tys @ vals @ strs end

  (* A type with a visible name S.t, of no arguments, whose structure has
     S.toString : t -> string, prints by it: Word8.word, IntInf.int,
     Time.time; a word with 0wx before it, as a word prints. Search names
     with a matching formatter independently of the shortest displayed
     type name: a top-level abbreviation has no structure of its own. *)
  fun shownBy (env : Env.env, c : tycon, args : ty list) : string option =
    let
      fun at path =
        let
          val parts = String.fields (fn ch => ch = #".") path
          val structure' = List.take (parts, List.length parts - 1)
        in
          if List.null structure' then NONE
          else
            case Option.mapPartial (fn e => StringMap.find (Env.vals e, "toString"))
                                   (structureAt (env, structure')) of
              SOME (Env.Val {scheme, ...}) =>
                (case prune scheme of
                   TArrow (a, r) =>
                     (case (prune a, prune r) of
                        (TCon (c', []), TCon (s, [])) =>
                          if #stamp c' = #stamp c andalso #stamp s = #stamp stringTycon then
                            let
                              val name = String.concatWith "." structure' ^ ".toString"
                              val kind = Overload.kindOf c
                              val word = kind = SOME "word" orelse String.isPrefix "Word" (List.last structure') orelse List.last structure' = "LargeWord"
                                         orelse List.last structure' = "SysWord"
                              val numeric = word orelse kind = SOME "int" orelse kind = SOME "real"
                                            orelse String.isPrefix "Int" (List.last structure')
                                            orelse List.last structure' = "LargeInt" orelse List.last structure' = "Position"
                                            orelse String.isPrefix "Real" (List.last structure')
                                            orelse List.last structure' = "LargeReal"
                            in
                              SOME ("(fn _ => fn x => RuneShow.role (" ^ (if numeric then "\"syn.number\"" else "\"text\"")
                                    ^ ", " ^ (if word then "\"0wx\" ^ " else "") ^ name ^ " x))")
                            end
                          else NONE
                      | _ => NONE)
                 | _ => NONE)
            | _ => NONE
        end
    in
      if not (List.null args) then NONE
      else Option.mapPartial at (pathOfWhen (env, c, fn path => isSome (at path)))
    end

  (* The printer of WideString.string and WideChar.char, where the type of
     the stamp is one of them as the session names them: their text in
     UTF-8, with what would not show escaped (RuneShow.wideString; D14) *)
  fun wideOf (env : Env.env, s : int) : string option =
    let
      (* the structure at path, where it has the members *)
      fun having (path, members) =
        case structureAt (env, path) of
          SOME e => if List.all (fn m => StringMap.member (Env.vals e, m)) members then SOME e else NONE
        | NONE => NONE
      fun names (e, name) = Option.mapPartial Env.tyconOf (StringMap.find (Env.tys e, name)) = SOME s
    in
      case (having (["WideChar"], ["ord"]), having (["WideString"], ["size", "sub"])) of
        (SOME c, w) =>
          if names (c, "char") then SOME "(fn _ => fn x => RuneShow.wideChar (WideChar.ord x))"
          else if (case w of SOME w => names (w, "string") | NONE => false)
          then SOME "(fn _ => fn x => RuneShow.wideString (WideString.size x, fn i => WideChar.ord (WideString.sub (x, i))))"
          else NONE
      | (NONE, _) => NONE
    end

  (* SML text of an `int -> t -> RuneCompiler.pretty` printer for t *)
  fun printer (g : gen, t : ty) : string =
    case prune t of
      TVar _ => "RuneShow.hidden"
    | TArrow _ => "RuneShow.function"
    | TRelation {fields, ...} =>
        (case Env.findStr (#env g, ["RelRt"]) of
           SOME _ =>
             let
               val rowP =
                 "(fn d => fn v => RuneShow.record d ["
                 ^ String.concatWith ", "
                     (List.map (fn (l, a) => "(" ^ quote l ^ ", fn d => " ^ printer (g, a) ^ " d (#" ^ l ^ " v))") fields)
                 ^ "])"
             in
               "(fn d => fn r => RuneShow.list " ^ rowP ^ " d (RelRt.toRows r))"
             end
         | NONE => "RuneShow.hidden")
    | TRecord [] => "RuneShow.unit"
    | TRecord fields =>
        if isTuple fields then
          "(fn d => fn v => RuneShow.tuple d ["
          ^ String.concatWith ", " (List.map (fn (l, a) => "fn d => " ^ printer (g, a) ^ " d (#" ^ l ^ " v)") fields)
          ^ "])"
        else
          "(fn d => fn v => RuneShow.record d ["
          ^ String.concatWith ", "
              (List.map (fn (l, a) => "(" ^ quote l ^ ", fn d => " ^ printer (g, a) ^ " d (#" ^ l ^ " v))") fields)
          ^ "])"
    | TCon (c, args) =>
        let val s = #stamp c
        in
          case Option.mapPartial (fn k => (Usage.use ("p", k); if RuneShow.hasPrinter k then SOME k else NONE))
                                 (UnitBasis.stableName (UnitBasis.kTycon, s)) of
            SOME key => installed (g, key, args)
          | NONE =>
          if s = #stamp intTycon then "RuneShow.int"
          else if s = #stamp wordTycon then "RuneShow.word"
          else if s = #stamp realTycon then "RuneShow.real"
          else if s = #stamp charTycon then "RuneShow.char"
          else if s = #stamp stringTycon then "RuneShow.string"
          else if s = #stamp exnTycon then "RuneShow.exn"
          else if s = #stamp boolTycon then "(fn _ => fn b => RuneShow.con0 (if b then \"true\" else \"false\"))"
          else
            case (s = #stamp listTycon, s = #stamp refTycon, s = #stamp arrayTycon, s = #stamp vectorTycon, args) of
              (true, _, _, _, [a]) => "(RuneShow.list " ^ printer (g, a) ^ ")"
            | (_, true, _, _, [a]) => "(RuneShow.reference " ^ printer (g, a) ^ ")"
            | (_, _, true, _, [a]) => "(RuneShow.array " ^ printer (g, a) ^ ")"
            | (_, _, _, true, [a]) => "(RuneShow.vector " ^ printer (g, a) ^ ")"
            | _ =>
                case wideOf (#env g, s) of
                  SOME p => p
                | NONE =>
                case shownBy (#env g, c, args) of
                  SOME p => p
                | NONE => case IntMap.find (!Elaborate.dataCons, s) of
                            SOME cons => datatypeAt (g, c, cons, args)
                          | NONE => "RuneShow.hidden"
        end

  (* the printer Compiler.addPrettyPrinter installed for the type key
     names, given how to show the type's arguments: () for none, a function
     for one, a tuple of them for more *)
  and installed (g : gen, key : string, args : ty list) : string =
    let
      fun one a = "RuneShow.argument " ^ printer (g, a)
      val shown =
        case args of
          [] => "()"
        | [a] => one a
        | _ => "(" ^ String.concatWith ", " (List.map one args) ^ ")"
    in "(RuneShow.installed (" ^ quote key ^ ", " ^ shown ^ "))" end

  (* the function that shows the datatype c at args, made once *)
  and datatypeAt (g : gen, c : tycon, cons : (string * Env.valstatus) list, args : ty list) : string =
    let val key = Int.toString (#stamp c) ^ ":" ^ String.concatWith "," (List.map toString args)
    in
      case StringMap.find (!(#made g), key) of
        SOME name => name
      | NONE =>
          if !(#count g) >= 64 then "RuneShow.hidden"    (* a datatype nested without end at ever larger types *)
          else
            let
              val name = "rune's" ^ Int.toString (!(#count g))
              val () = #count g := !(#count g) + 1
              val () = #made g := StringMap.insert (!(#made g), key, name)
              fun clause (cname, v) =
                case v of
                  Env.Con {scheme, info} =>
                    let
                      val synth = "rune'c" ^ Int.toString (#stamp c) ^ "'" ^ Int.toString (#tag info)
                      val () = #cons g := StringMap.insert (!(#cons g), synth, v)
                    in
                      if #hasArg info then
                        case argAt (scheme, args) of
                          SOME a => synth ^ " a => RuneShow.con1 d (" ^ quote cname ^ ", fn d => " ^ printer (g, a) ^ " d a)"
                        | NONE => synth ^ " _ => " ^ quote cname
                      else synth ^ " => RuneShow.con0 " ^ quote cname
                    end
                | _ => "_ => \"?\""
              val body = "fn d => fn v => case v of " ^ String.concatWith " | " (List.map clause cons)
            in
              #funs g := (name, body) :: !(#funs g);
              name
            end
    end

  (* a value's name as a declaration writes it: an alphanumeric one as it
     is, Unicode ones too (Ident), a symbolic one after op *)
  fun valueName n = if Ident.isAlphanumeric n then n else "(op " ^ n ^ ")"

  (* the exception constructors with an argument a declaration declared, at
     their paths, with the argument's type *)
  fun exceptions (delta : Env.env) : (string * string * ty) list =
    let
      fun go (prefix, e) =
        StringMap.foldri (fn (n, Env.Exn {ty, info}, acc) =>
                              if #hasArg info then
                                case prune ty of TArrow (a, _) => (prefix ^ valueName n, n, a) :: acc | _ => acc
                              else acc
                            | (_, _, acc) => acc) [] (Env.vals e)
        @ List.concat (StringMap.foldri (fn (n, s, acc) => go (prefix ^ n ^ ".", s) :: acc) [] (Env.strs e))
    in go ("", delta) end

  (* The text of the declaration that echoes the values bound and registers
     the printers of the exceptions declared, and the environment it is
     elaborated in beside the session's: the constructors it names. NONE
     where there is nothing to do. echo says whether the values are shown;
     env is the session after the declaration, which names the types. *)
  fun echoes (env : Env.env, bound : (string * ty) list, delta : Env.env, echo : bool) : (string * Env.env) option =
    echoesOf (env, List.map (fn (n, t) => (n, t, valueName n)) (if echo then bound else []), exceptions delta)

  (* the same of values each given by an expression of SML, which may be of
     any type the printer makes it (the debugger's, RuneDebug.register) *)
  and echoesOf (env : Env.env, bound : (string * ty * string) list, exns : (string * string * ty) list)
      : (string * Env.env) option =
    case (bound, exns) of
      ([], []) => NONE
    | (bound, exns) =>
        let
          val g = newGen env
          fun hasPolyConstraint (t : ty) : bool =
            let
              val visited : int list ref = ref []
              fun go t =
                case prune t of
                  TVar (ref (Unbound {id, kind, ordHash, ...})) =>
                    if List.exists (fn i => i = id) (!visited) then false
                    else
                      (visited := id :: !visited;
                       ordHash orelse
                       (case kind of
                          KPolyRec _ => true
                        | KFlex (fs, _) => List.exists (fn (_, a) => go a) fs
                        | _ => false))
                | TVar _ => false
                | TCon (_, args) => List.exists go args
                | TRecord fs => List.exists (fn (_, a) => go a) fs
                | TRelation {fields, ...} => List.exists (fn (_, a) => go a) fields
                | TArrow (a, b) => go a orelse go b
            in go t end
          val lines =
            List.map (fn (n, t, value) =>
                        let
                          val body =
                            if !Types.experimentalRecords andalso hasPolyConstraint t then
                              (case prune t of
                                 TArrow _ => "RuneShow.function (!RuneCompiler.printDepth) ()"
                               | _ => "RuneShow.hidden (!RuneCompiler.printDepth) ()")
                            else printer (g, t) ^ " (!RuneCompiler.printDepth) (" ^ value ^ ")"
                        in
                          "val () = RuneShow.echo (" ^ quote n ^ ", fn () => " ^ body ^ ", " ^ quote (typeIn env t) ^ ")"
                        end) bound
            @ List.map (fn (path, n, a) =>
                          "val () = RuneShow.addExn (fn d => fn e => case e of " ^ path ^ " a => SOME (RuneShow.con1 d ("
                          ^ quote n ^ ", fn d => " ^ printer (g, a) ^ " d a)) | _ => NONE)") exns
          val funs = List.rev (!(#funs g))
          val group =
            case funs of
              [] => ""
            | _ => "val rec " ^ String.concatWith " and " (List.map (fn (n, b) => n ^ " = " ^ b) funs) ^ " "
          val text = "local " ^ group ^ "in " ^ String.concatWith " " lines ^ " end"
          val env = StringMap.foldli (fn (n, v, e) => Env.bindVal (e, n, v)) Env.empty (!(#cons g))
        in SOME (text, env) end
end
