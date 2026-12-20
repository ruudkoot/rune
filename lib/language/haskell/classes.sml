(* Implements: HS_CLASSES *)
structure HsClasses :> HS_CLASSES =
struct
  structure M = StringMap

  fun foldPrefix f init (m, p) =
    let
      fun nextPrefix s =
        let
          fun find i =
            if i < 0 then NONE
            else if Char.ord (String.sub (s, i)) < 255 then
              SOME (String.substring (s, 0, i) ^ String.str (Char.chr (Char.ord (String.sub (s, i)) + 1)))
            else find (i - 1)
        in
          find (String.size s - 1)
        end
    in
      if p = "" then M.foldli f init m
      else
        case nextPrefix p of
          SOME hi => M.foldRange f init (p, hi) m
        | NONE => M.foldli (fn (k, v, acc) => if String.isPrefix p k then f (k, v, acc) else acc) init m
    end

  type class = {key : string, supers : HsTypes.pred list, methods : string list, kinds : HsTypes.kind list,
                defaults : string list, fundeps : (int list * int list) list}
  datatype overlap = Exclusive | Overlappable | Overlapping | Overlaps | Incoherent

  type instance = {id : string, cls : string, tycon : string, vars : int, head : HsTypes.ty list,
                   ctx : HsTypes.pred list, derived : bool, home : string, overlap : overlap}

  fun simpleHead (tycon, vars) = [HsTypes.apply (HsTypes.TCon tycon, List.tabulate (vars, HsTypes.TGen))]
  fun superNames ({supers, ...} : class) = List.map #cls supers

  fun isSimple ({kinds, supers, ...} : class) =
    length kinds = 1 andalso List.all (fn {tys, ...} => case tys of [HsTypes.TGen 0] => true | _ => false) supers
  fun superTag (c, (i, {cls, ...} : HsTypes.pred)) = if isSimple c then cls else cls ^ "/" ^ Int.toString i

  (* a key as Core writes it, `Prelude.Int`: its module's name, a dot, its
     name (HsTypes.nameOfKey's, qualified) *)
  fun keyText k =
    case String.fields (fn c => c = #"\t") k of
      [sh, n] => (if size sh > 1 then String.extract (sh, 1, NONE) ^ "." else "") ^ n
    | _ => k
  fun flatText t =
    case HsTypes.spine t of
      (HsTypes.TCon c, []) => keyText c
    | (HsTypes.TCon c, args) => keyText c ^ "{" ^ String.concatWith "," (List.map flatText args) ^ "}"
    | (HsTypes.TGen i, []) => "g" ^ Int.toString i
    | (HsTypes.TGen i, args) => "g" ^ Int.toString i ^ "{" ^ String.concatWith "," (List.map flatText args) ^ "}"
    | _ => "?"
  fun flexId (cls, head) = cls ^ "@{" ^ String.concatWith "," (List.map flatText head) ^ "}"

  (* with the instances' identities by their modules: what a unit finds
     of its own, beside the instances of every unit before it
     (build-cache-issues.md, issue 39); by their classes; and the classes
     whose instances are found by matching *)
  type env = {classes : class M.map, instances : instance M.map, byHome : unit M.map M.map, byClass : unit M.map M.map,
              matching : unit M.map}

  val empty : env = {classes = M.empty, instances = M.empty, byHome = M.empty, byClass = M.empty, matching = M.empty}

  fun instanceId (cls, tycon) = cls ^ "@" ^ tycon

  fun showInstance id =
    case String.fields (fn c => c = #"@") id of
      [cls, tycon] => HsTypes.nameOfKey cls ^ " " ^ (if String.isPrefix "{" tycon then tycon else HsTypes.nameOfKey tycon)
    | _ => id

  fun addTo (m, k, id) = M.insert (m, k, M.insert (getOpt (M.find (m, k), M.empty), id, ()))

  fun addClass ({classes, instances, byHome, byClass, matching} : env, c : class) =
    {classes = M.insert (classes, #key c, c), instances = instances, byHome = byHome, byClass = byClass,
     matching = if length (#kinds c) = 1 then matching else M.insert (matching, #key c, ())}
  fun addInstance ({classes, instances, byHome, byClass, matching} : env, i : instance) =
    {classes = classes, instances = M.insert (instances, #id i, i), byHome = addTo (byHome, #home i, #id i),
     byClass = addTo (byClass, #cls i, #id i),
     matching = if #tycon i = "" then M.insert (matching, #cls i, ()) else matching}

  fun withContext (env as {classes, instances, byHome, byClass, matching} : env, id, ctx) =
    case M.find (instances, id) of
      SOME {id, cls, tycon, vars, head, derived, home, overlap, ...} =>
        {classes = classes,
         instances = M.insert (instances, id, {id = id, cls = cls, tycon = tycon, vars = vars, head = head, ctx = ctx,
                                               derived = derived, home = home, overlap = overlap}),
         byHome = byHome, byClass = byClass, matching = matching}
    | NONE => env

  fun ofClass ({instances, byClass, ...} : env, cls) =
    (HsUsage.read (HsUsage.Instance {cls = cls, tycon = ""});
     List.rev (M.foldli (fn (k, (), acc) => case M.find (instances, k) of SOME i => i :: acc | NONE => acc) []
                  (getOpt (M.find (byClass, cls), M.empty))))
  fun byMatching ({matching, ...} : env, cls) = M.member (matching, cls)

  fun findClass ({classes, ...} : env, k) = M.find (classes, k)
  fun findInstance ({instances, ...} : env, cls, tycon) =
    (HsUsage.read (HsUsage.Instance {cls = cls, tycon = tycon}); M.find (instances, instanceId (cls, tycon)))
  fun instances ({instances, ...} : env) = M.values instances
  fun instanceById ({instances, ...} : env, id) = M.find (instances, id)
  fun instancesOf ({instances, byHome, ...} : env, homes : string list) =
    let
      val ids = List.foldl (fn (h, s) => case M.find (byHome, h) of
                                           SOME is => M.foldli (fn (k, (), s) => M.insert (s, k, ())) s is
                                         | NONE => s)
                  M.empty homes
    in
      List.rev (M.foldli (fn (k, (), acc) => case M.find (instances, k) of SOME i => i :: acc | NONE => acc) [] ids)
    end
  fun classList ({classes, ...} : env) = M.values classes
  fun classesAt ({classes, ...} : env, prefixes : string list) =
    List.rev (List.foldl (fn (p, acc) => foldPrefix (fn (_, c, acc) => c :: acc) acc (classes, p)) [] prefixes)

  fun superPath (env, c, s) =
    if c = s then SOME [c]
    else
      case findClass (env, c) of
        NONE => NONE
      | SOME k =>
          List.foldl (fn (d, SOME p) => SOME p
                       | (d, NONE) => Option.map (fn p => c :: p) (superPath (env, d, s)))
            NONE (superNames k)

  fun superclasses (env, c) =
    let
      fun go ([], acc) = List.rev acc
        | go (d :: rest, acc) =
            if List.exists (fn x => x = d) acc then go (rest, acc)
            else go (rest @ (case findClass (env, d) of SOME k => superNames k | NONE => []), d :: acc)
    in
      go (case findClass (env, c) of SOME k => superNames k | NONE => [], [])
    end
end
