(* Extensible records: polymorphic #lab, with, where, \, ++, and sigmatch coercions *)
fun getX r = #x r
fun bumpX (r, d) = {r where x = #x r + d}
fun addTag (r, t) = {r with tag = t}
fun dropTmp r = r \ {tmp}
fun merge (a, b) = a ++ b
fun mergeRightOpen b = {a = 1} ++ b
fun callMixed b = merge ({a = 10}, b)

signature POLY_MOD =
sig
  val gx : {x : int, y : string} -> int
  val m : {a : int} * {b : string} -> {a : int, b : string}
  val ext : {x : int} -> {x : int, tag : string}
end

structure PolyMod :> POLY_MOD =
struct
  fun gx r = #x r
  fun m (x, y) = x ++ y
  fun ext r = {r with tag = "ok"}
end

functor UseRec (M : POLY_MOD) =
struct
  val ans = Int.toString (M.gx {x = 7, y = "hi"}) ^ ":" ^ #b (M.m ({a = 1}, {b = "z"})) ^ ":" ^ #tag (M.ext {x = 3})
end

structure U = UseRec (PolyMod)

structure UnascribedMod =
struct
  fun gx r = #x r
  fun m (x, y) = x ++ y
  fun ext r = {r with tag = "ok"}
end

structure U2 = UseRec (UnascribedMod)

functor UseMR (M : sig val mr : {b : string} -> {a : int, b : string} end) =
struct
  val ans = Int.toString (#a (M.mr {b = "mr"})) ^ ":" ^ #b (M.mr {b = "mr"})
end

structure U3 = UseMR (struct fun mr b = {a = 5} ++ b end)

(* Types.realize on KPolyRec inside functor bodies, including DAG sharing & cycles *)
functor TagF (X : sig type t val v : t end) =
struct
  fun addX r = {r with tag = X.v}
  fun useBoth (r1, r2) = (addX r1, addX {r2 with extra = 1})
  fun cycShare r =
    let
      val o1 = {r with a = 1}
      val o2 = {o1 with b = 2}
      val o3 = o1 ++ {tag = X.v}
    in
      (o1, o2, o3, r)
    end
end

structure TagS = TagF (struct type t = string val v = "tagged" end)
structure TagI = TagF (struct type t = int val v = 99 end)

(* 0-field record Unit lowering *)
fun dropAB r = r \ {a, b}
fun mergeEmpty (a, b) = a ++ b
fun mergeRightEmpty b = () ++ b

(* Chained/nested KPolyRec + KFlex/KPolyRec group *)
fun chainExt r = {{r with x = 1} with y = "hi"}
fun dropAdd r = {(r \ {a}) with a = "new"}
fun nestedMerge (x, y) = merge ({k = 1}, y) ++ x
fun flexPoly r = (#x r, {r with y = 2})
fun topUseBoth (r1, r2) = (addTag (r1, "T"), addTag ({r2 with extra = 1}, "T2"))

(* General DVal patterns with KPolyRec *)
val SOME fSome = SOME (fn r => #x r)
val {f = fRec} = {f = fn r => #x r}
val allRec as {f = fAll} = {f = fn r => #x r}
val [fList] = [fn r => #x r]
val optFn = SOME (fn r => #x r)
val SOME fOptVar = optFn

(* Opaque signature ascription over KPolyRec functions *)
structure OpaqueRec :>
sig
  type t
  val mk : int -> t
  val get : t -> int
end =
struct
  type t = {x : int, y : string}
  fun mk x = {x = x, y = "ok"}
  fun get r = #x r
end

(* Flexible record pattern + KPolyRec selector in local helper *)
fun findLangAttr (attrs : {attrType : int, name : {uri : string option, localName : string, prefix : string option}, specified : bool, value : string} list) =
  let
    fun findAttr [] = NONE
      | findAttr ({name, value, ...} :: rest) =
          if not (Option.isSome (#uri name)) andalso #localName name = "lang"
          then SOME value
          else findAttr rest
  in
    findAttr attrs
  end

val () =
  let
    val r0 = {x = 10, tmp = "dropme"}
    val r1 = bumpX (r0, 5)
    val r2 = addTag (dropTmp r1, "v1")
    val r3 = mergeRightOpen {b = "right"}
    val r4 = callMixed {b = "mixed"}
    val xs = List.map #x [{x = 1, y = "a"}, {x = 2, y = "b"}, {x = 3, y = "c"}]
    val sum = List.foldl op+ 0 xs
    val opq = OpaqueRec.get (OpaqueRec.mk 42)
    val lang = getOpt (findLangAttr [{attrType = 0, name = {uri = NONE, localName = "lang", prefix = NONE}, specified = true, value = "en"}], "")
    val u1 : unit = dropAB {a = 1, b = "x"}
    val u2 : unit = ({a = 1} \ {a})
    val u3 : unit = ({} ++ {})
    val u4 : unit = mergeEmpty ((), ())
    val u5 : unit = mergeRightEmpty ()
    val () = (u1; u2; u3; u4; u5)
    val ts = #tag (TagS.addX {x = 1})
    val ti = #tag (TagI.addX {x = 1})
    val (cs1, cs2, cs3, cs0) = TagS.cycShare {z = 7}
    val (_, ci2, ci3, _) = TagI.cycShare {z = 8}
    val cycRes = Int.toString (#a cs1 + #b cs2 + #z cs0 + #b ci2 + #z ci2) ^ ":" ^ #tag cs3 ^ ":" ^ Int.toString (#tag ci3)
    val (ub1, ub2) = TagS.useBoth ({x = 1}, {y = 2})
    val (tub1, tub2) = topUseBoth ({x = 3}, {y = 4})
    val ubRes = #tag ub1 ^ ":" ^ #tag ub2 ^ ":" ^ Int.toString (#extra ub2) ^ ":" ^ #tag tub1 ^ ":" ^ #tag tub2 ^ ":" ^ Int.toString (#extra tub2)
    val ch = chainExt {z = true}
    val da = dropAdd {a = 1, b = 2}
    val nm = nestedMerge ({a = 1}, {b = "ok"})
    val (fx, fy) = flexPoly {x = 7}
    val dv = fSome {x = 1} + fRec {x = 2} + (#f allRec {x = 3}) + fAll {x = 4} + fList {x = 5} + fOptVar {x = 6}
  in
    print (Int.toString (getX r0) ^ " " ^ Int.toString (#x r2) ^ " " ^ #tag r2 ^ " "
           ^ Int.toString (#a r3) ^ " " ^ #b r3 ^ " " ^ Int.toString (#a r4) ^ " " ^ #b r4 ^ " "
           ^ Int.toString sum ^ " " ^ U.ans ^ " " ^ U2.ans ^ " " ^ U3.ans ^ " "
           ^ ts ^ " " ^ Int.toString ti ^ " " ^ cycRes ^ " " ^ ubRes ^ " "
           ^ #y ch ^ " " ^ #a da ^ " " ^ Int.toString (#k nm) ^ " "
           ^ Int.toString fx ^ ":" ^ Int.toString (#y fy) ^ " " ^ Int.toString dv ^ " "
           ^ Int.toString opq ^ " " ^ lang ^ "\n")
  end
