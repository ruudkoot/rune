(* Immutable hierarchical parameter trees (`'a t`) and traced variable trees
   (`'a var_tree`) with dot-separated PyTorch/Safetensors keys, `Autograd`
   differentiation, and `.npy` directory checkpointing.

   Implements: PARAM_TREE *)
structure ParamTree :> PARAM_TREE =
struct
  type 'a t = 'a Tensor.t StringMap.map
  type 'a var_tree = 'a Autograd.var StringMap.map

  (* ---- Key Validation Helpers ---- *)

  fun hasBadControlChar (s : string) : bool =
    let
      val n = String.size s
      fun loop i =
        if i >= n then false
        else
          let val c = String.sub (s, i)
          in
            c = #"\000" orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
            orelse loop (i + 1)
          end
    in
      loop 0
    end

  fun validateKey (opName : string, key : string) : unit =
    let
      val n = String.size key
    in
      if n = 0 then
        NnError.argError (opName, "empty parameter key")
      else if hasBadControlChar key then
        NnError.argError (opName, "parameter key contains control characters: '" ^ key ^ "'")
      else if String.sub (key, 0) = #"." orelse String.sub (key, n - 1) = #"." then
        NnError.argError (opName, "parameter key cannot start or end with '.': '" ^ key ^ "'")
      else
        let
          fun checkDots (i, prevDot) =
            if i >= n then ()
            else if String.sub (key, i) = #"." then
              if prevDot then
                NnError.argError (opName, "parameter key contains empty segment '..': '" ^ key ^ "'")
              else checkDots (i + 1, true)
            else checkDots (i + 1, false)
        in
          checkDots (0, false)
        end
    end

  (* ---- Construction & Basic Queries ---- *)

  val empty : 'a t = StringMap.empty

  fun isEmpty (tree : 'a t) : bool = StringMap.isEmpty tree

  fun singleton (key : string, tensor : 'a Tensor.t) : 'a t =
    (validateKey ("ParamTree.singleton", key);
     StringMap.singleton (key, tensor))

  fun fromList (kvs : (string * 'a Tensor.t) list) : 'a t =
    List.foldl (fn ((k, v), acc) =>
      (validateKey ("ParamTree.fromList", k);
       StringMap.insert (acc, k, v))) StringMap.empty kvs

  fun toList (tree : 'a t) : (string * 'a Tensor.t) list = StringMap.toList tree

  fun keys (tree : 'a t) : string list = StringMap.keys tree

  fun size (tree : 'a t) : int = StringMap.size tree

  fun mem (tree : 'a t, key : string) : bool = StringMap.member (tree, key)

  fun find (tree : 'a t, key : string) : 'a Tensor.t option = StringMap.find (tree, key)

  fun lookup (tree : 'a t, key : string) : 'a Tensor.t =
    case StringMap.find (tree, key) of
      SOME v => v
    | NONE => NnError.paramError ("ParamTree.lookup", "missing parameter '" ^ key ^ "'")

  fun insert (tree : 'a t, key : string, tensor : 'a Tensor.t) : 'a t =
    (validateKey ("ParamTree.insert", key);
     StringMap.insert (tree, key, tensor))

  fun remove (tree : 'a t, key : string) : 'a t =
    StringMap.remove (tree, key)

  (* ---- Hierarchical Subtrees, Merging & Traversals ---- *)

  fun prefix (p : string) (tree : 'a t) : 'a t =
    if p = "" then tree
    else
      let
        val () = validateKey ("ParamTree.prefix", p)
        val pfx = p ^ "."
      in
        StringMap.foldli (fn (k, v, acc) =>
          StringMap.insert (acc, pfx ^ k, v)) StringMap.empty tree
      end

  fun subTree (p : string) (tree : 'a t) : 'a t =
    if p = "" then tree
    else
      let
        val () = validateKey ("ParamTree.subTree", p)
        val pfx = p ^ "."
        val plen = String.size pfx
      in
        StringMap.foldli (fn (k, v, acc) =>
          if String.isPrefix pfx k then
            StringMap.insert (acc, String.extract (k, plen, NONE), v)
          else acc) StringMap.empty tree
      end

  fun merge (a : 'a t, b : 'a t) : 'a t =
    StringMap.foldli (fn (k, v, acc) =>
      if StringMap.member (acc, k) then
        NnError.argError ("ParamTree.merge", "duplicate parameter key '" ^ k ^ "'")
      else
        StringMap.insert (acc, k, v)) a b

  fun mergeWith (f : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t) (a : 'a t, b : 'a t) : 'a t =
    StringMap.unionWith f (a, b)

  fun map (f : 'a Tensor.t -> 'b Tensor.t) (tree : 'a t) : 'b t =
    StringMap.map f tree

  fun mapi (f : string * 'a Tensor.t -> 'b Tensor.t) (tree : 'a t) : 'b t =
    StringMap.mapi f tree

  fun map2 (f : 'a Tensor.t * 'b Tensor.t -> 'c Tensor.t) (a : 'a t, b : 'b t) : 'c t =
    let
      val () =
        StringMap.appi (fn (k, _) =>
          if StringMap.member (a, k) then ()
          else NnError.paramError ("ParamTree.map2", "missing key '" ^ k ^ "' in first tree")) b
    in
      StringMap.mapi (fn (k, va) =>
        case StringMap.find (b, k) of
          SOME vb => f (va, vb)
        | NONE => NnError.paramError ("ParamTree.map2", "missing key '" ^ k ^ "' in second tree")) a
    end

  fun fold (f : string * 'a Tensor.t * 'b -> 'b) (init : 'b) (tree : 'a t) : 'b =
    StringMap.foldli f init tree

  fun filter (p : string * 'a Tensor.t -> bool) (tree : 'a t) : 'a t =
    StringMap.filteri p tree

  (* ---- Statistics, Casting & Dynamic Interop ---- *)

  fun numParams (tree : 'a t) : IntInf.int =
    StringMap.foldl (fn (t, acc) =>
      IntInf.+ (acc, IntInf.fromInt (Tensor.size t))) (IntInf.fromInt 0) tree

  fun totalBytes (tree : 'a t) : IntInf.int =
    StringMap.foldl (fn (t, acc) =>
      let
        val itemSz =
          case TensorDtype.itemSize (Tensor.dtypeId t) of
            SOME b => b
          | NONE => 0
        val bytes = IntInf.* (IntInf.fromInt (Tensor.size t), IntInf.fromInt itemSz)
      in
        IntInf.+ (acc, bytes)
      end) (IntInf.fromInt 0) tree

  fun globalNorm (tree : 'a t) : real =
    StringMap.foldl (fn (t, acc) =>
      let
        val n = Tensor.item (Tensor.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false} t)
      in
        if Real.isNan n orelse Real.isNan acc then 0.0 / 0.0
        else Special.hypot (acc, n)
      end) 0.0 tree

  fun cast (dt : 'b TensorDtype.dtype) (tree : 'a t) : 'b t =
    StringMap.map (Tensor.cast dt) tree

  fun toDynList (tree : 'a t) : (string * DynTensor.t) list =
    List.map (fn (k, t) => (k, DynTensor.pack t)) (StringMap.toList tree)

  fun fromDynList (dt : 'a TensorDtype.dtype) (kvs : (string * DynTensor.t) list) : 'a t =
    List.foldl (fn ((k, d), acc) =>
      let
        val () = validateKey ("ParamTree.fromDynList", k)
        val t =
          DynTensor.unpackExn dt d
          handle TensorError.TensorError {message, ...} =>
            NnError.dtypeError ("ParamTree.fromDynList",
              "key '" ^ k ^ "' expected " ^ TensorDtype.name dt ^ ": " ^ message)
      in
        StringMap.insert (acc, k, t)
      end) StringMap.empty kvs

  (* ---- Traced Variable Trees & Autograd Differentiation ---- *)

  fun toVarTree (tape : Autograd.tape) (tree : 'a t) : 'a var_tree =
    StringMap.map (Autograd.variable tape) tree

  fun constVarTree (tree : 'a t) : 'a var_tree =
    StringMap.map Autograd.const tree

  fun fromVarTree (vt : 'a var_tree) : 'a t =
    StringMap.map Autograd.primal vt

  fun varKeys (vt : 'a var_tree) : string list = StringMap.keys vt

  fun findVar (vt : 'a var_tree, key : string) : 'a Autograd.var option =
    StringMap.find (vt, key)

  fun lookupVar (vt : 'a var_tree, key : string) : 'a Autograd.var =
    case StringMap.find (vt, key) of
      SOME v => v
    | NONE => NnError.paramError ("ParamTree.lookupVar", "missing parameter '" ^ key ^ "'")

  fun prefixVar (p : string) (vt : 'a var_tree) : 'a var_tree =
    if p = "" then vt
    else
      let
        val () = validateKey ("ParamTree.prefixVar", p)
        val pfx = p ^ "."
      in
        StringMap.foldli (fn (k, v, acc) =>
          StringMap.insert (acc, pfx ^ k, v)) StringMap.empty vt
      end

  fun subVarTree (p : string) (vt : 'a var_tree) : 'a var_tree =
    if p = "" then vt
    else
      let
        val () = validateKey ("ParamTree.subVarTree", p)
        val pfx = p ^ "."
        val plen = String.size pfx
      in
        StringMap.foldli (fn (k, v, acc) =>
          if String.isPrefix pfx k then
            StringMap.insert (acc, String.extract (k, plen, NONE), v)
          else acc) StringMap.empty vt
      end

  fun mergeVar (a : 'a var_tree, b : 'a var_tree) : 'a var_tree =
    StringMap.foldli (fn (k, v, acc) =>
      if StringMap.member (acc, k) then
        NnError.argError ("ParamTree.mergeVar", "duplicate parameter key '" ^ k ^ "'")
      else
        StringMap.insert (acc, k, v)) a b

  fun mapVar (f : 'a Autograd.var -> 'b Autograd.var) (vt : 'a var_tree) : 'b var_tree =
    StringMap.map f vt

  fun valueAndGradTree (f : 'a var_tree -> 'a Autograd.var) (params : 'a t) : 'a Tensor.t * 'a t =
    Autograd.withTape (fn tape =>
      Autograd.enableGrad (fn () =>
        let
          val vt = toVarTree tape params
          val loss = f vt
          val () = Autograd.backward tape loss
          val grads = StringMap.map (Autograd.gradOf tape) vt
        in
          (Autograd.primal loss, grads)
        end))

  fun gradTree (f : 'a var_tree -> 'a Autograd.var) (params : 'a t) : 'a t =
    #2 (valueAndGradTree f params)

  (* ---- Native `.npy` Directory Checkpointing ---- *)

  fun validateRelNpyFilename (opName : string, fname : string) : unit =
    let
      val n = String.size fname
      fun hasBadChar i =
        if i >= n then false
        else
          let val c = String.sub (fname, i)
          in
            c = #"/" orelse c = #"\\" orelse c = #":" orelse c = #"\000"
            orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
            orelse hasBadChar (i + 1)
          end
    in
      if n = 0 orelse n > 255 then
        NnError.formatError (opName, "invalid checkpoint entry filename '" ^ fname ^ "'")
      else if String.sub (fname, 0) = #"." then
        NnError.formatError (opName, "checkpoint entry filename cannot start with '.': '" ^ fname ^ "'")
      else if hasBadChar 0 orelse String.isSubstring ".." fname then
        NnError.formatError (opName, "unsafe checkpoint entry filename '" ^ fname ^ "'")
      else if not (String.isSuffix ".npy" fname) then
        NnError.formatError (opName, "checkpoint entry must end with .npy: '" ^ fname ^ "'")
      else if not (OS.Path.isRelative fname)
              orelse OS.Path.dir fname <> ""
              orelse OS.Path.file fname <> fname then
        NnError.formatError (opName, "checkpoint entry must be a plain filename: '" ^ fname ^ "'")
      else ()
    end

  fun mapSaveExn (opName : string, ex : exn) : 'a =
    case ex of
      NnError.NnError _ => raise ex
    | TensorError.TensorError {code = TensorError.UnsupportedDtype, message} =>
        NnError.unsupportedError (opName, message)
    | TensorError.TensorError {message, ...} =>
        NnError.formatError (opName, message)
    | IO.Io {name, function, ...} =>
        NnError.ioError (opName, function ^ " failed on '" ^ name ^ "'")
    | OS.SysErr (msg, _) =>
        NnError.ioError (opName, msg)
    | _ => raise ex

  fun mapLoadExn (opName : string, ex : exn) : 'a =
    case ex of
      NnError.NnError _ => raise ex
    | FileIo.FileTooLarge {path, limit} =>
        NnError.limitError (opName,
          "file '" ^ path ^ "' exceeds byte limit " ^ IntInf.toString limit)
    | TensorError.TensorError {code = TensorError.DtypeMismatch, message} =>
        NnError.dtypeError (opName, message)
    | TensorError.TensorError {code = TensorError.LimitExceeded, message} =>
        NnError.limitError (opName, message)
    | TensorError.TensorError {code = TensorError.UnsupportedDtype, message} =>
        NnError.dtypeError (opName, message)
    | TensorError.TensorError {message, ...} =>
        NnError.formatError (opName, message)
    | IO.Io {name, function, ...} =>
        NnError.ioError (opName, function ^ " failed on '" ^ name ^ "'")
    | OS.SysErr (msg, _) =>
        NnError.ioError (opName, msg)
    | _ => raise ex

  fun saveNpyDir (dir : string) (tree : 'a t) : unit =
    let
      val opName = "ParamTree.saveNpyDir"
      val () =
        if dir = "" then NnError.argError (opName, "directory path must be non-empty")
        else ()
      val () = FileIo.mkdirs dir handle ex => mapSaveExn (opName, ex)
      val entries = StringMap.toList tree
      fun writeEntries ([], _, acc) = String.concat (List.rev acc)
        | writeEntries ((k, t) :: rest, idx, acc) =
            let
              val () = validateKey (opName, k)
              val fname = "param_" ^ Int.toString idx ^ ".npy"
              val fpath = OS.Path.joinDirFile {dir = dir, file = fname}
              val bytes = TensorNpy.encodeTyped t handle ex => mapSaveExn (opName, ex)
              val () = FileIo.writeBytesAtomic (fpath, bytes) handle ex => mapSaveExn (opName, ex)
              val line = k ^ "\t" ^ fname ^ "\n"
            in
              writeEntries (rest, idx + 1, line :: acc)
            end
      val manifest = writeEntries (entries, 0, [])
      val manifestPath = OS.Path.joinDirFile {dir = dir, file = "manifest.tsv"}
    in
      FileIo.writeTextAtomic (manifestPath, manifest)
      handle ex => mapSaveExn (opName, ex)
    end

  fun splitLines (s : string) : string list =
    let
      val raw = String.fields (fn c => c = #"\n") s
    in
      List.filter (fn ln => ln <> "") raw
    end

  fun loadNpyDir (dt : 'a TensorDtype.dtype) (dir : string) : 'a t =
    let
      val opName = "ParamTree.loadNpyDir"
      val lim = NnLimits.defaultLimits
      val tLim = NnLimits.toTensorLimits lim
      val () =
        if dir = "" then NnError.argError (opName, "directory path must be non-empty")
        else ()
      val isDir =
        OS.FileSys.isDir dir
        handle ex => mapLoadExn (opName, ex)
      val () =
        if isDir then ()
        else NnError.ioError (opName, "checkpoint path is not a directory: '" ^ dir ^ "'")
      val manifestPath = OS.Path.joinDirFile {dir = dir, file = "manifest.tsv"}
      val manifestText =
        FileIo.readTextBounded (IntInf.fromInt (#maxHeaderBytes lim), manifestPath)
        handle ex => mapLoadExn (opName, ex)
      val lines = splitLines manifestText
      val () =
        if List.length lines > #maxEntries lim then
          NnError.limitError (opName,
            "checkpoint manifest entries exceed maxEntries " ^ Int.toString (#maxEntries lim))
        else ()
      fun parseLine (ln : string) : string * string =
        case String.fields (fn c => c = #"\t") ln of
          [k, fname] =>
            let
              val () = validateKey (opName, k)
              val () = validateRelNpyFilename (opName, fname)
            in
              (k, fname)
            end
        | _ => NnError.formatError (opName, "malformed manifest line: '" ^ ln ^ "'")
      fun loadAll ([], _, acc) = acc
        | loadAll (ln :: rest, seenFiles, acc) =
            let
              val (k, fname) = parseLine ln
              val () =
                if StringMap.member (acc, k) then
                  NnError.formatError (opName, "duplicate parameter key '" ^ k ^ "' in manifest")
                else if StringSet.member (seenFiles, fname) then
                  NnError.formatError (opName, "duplicate filename '" ^ fname ^ "' in manifest")
                else ()
              val fpath = OS.Path.joinDirFile {dir = dir, file = fname}
              val bytes =
                FileIo.readBytesBounded (#maxTensorBytes lim, fpath)
                handle ex => mapLoadExn (opName, ex)
              val t =
                TensorNpy.decodeAs tLim dt bytes
                handle ex => mapLoadExn (opName, ex)
            in
              loadAll (rest, StringSet.add (seenFiles, fname), StringMap.insert (acc, k, t))
            end
    in
      loadAll (lines, StringSet.empty, StringMap.empty)
    end
end
