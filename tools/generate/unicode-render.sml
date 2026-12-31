(* Rendering is kept separate from UCD validation and the reference model. *)
structure GenerateUnicodeRender =
struct
  open GenerateUnicodeBase
  fun normal cfg directory (model:GenerateUnicodeNormal.model) checked =
    let val canonical= #canonical model
        val compat=sorted (fn ((a,_),(b,_)) => a<b) (#compat model)
        val index=Array.array (top,~1) val ()=List.app (fn ((cp,_),i) => Array.update (index,cp,i)) (ListPair.zip (canonical,List.tabulate (length canonical,fn i => i)))
        (* A composition's first point need not itself be decomposable. *)
        val primary=let val result=ref [] in rangeEach 0 (top-1) (fn a => List.app (fn (b,cp) => result:=(a,b,cp):: !result) (Array.sub (#comp model,a)));
                sorted (fn ((a,b,_),(c,d,_)) => a<c orelse (a=c andalso b<d)) (!result) end
        fun mapping [] _ acc=List.rev acc | mapping ((cp,m)::rest) previous acc=
              mapping rest cp ((if length m>1 then List.nth (m,1) else 0)::hd m::(cp-previous)::acc)
        fun compatMapping [] _ acc=List.rev acc
          | compatMapping ((cp,m)::rest) previous acc=
              (need (cp>previous orelse (previous=0 andalso cp=0),"duplicate/unsorted compat decomposition at " ^ hx cp);
               compatMapping rest cp (length m::(cp-previous)::acc))
        val compatPool=List.concat (List.map #2 compat)
        val normProps=records (directory ^ "/DerivedNormalizationProps.txt")
        val qc=merge (List.mapPartial (fn (a,b,f) => if hd f="NFC_QC" then SOME (a,b,case List.nth (f,1) of "N" => 1 | "M" => 2 | _ => raise Failed "invalid NFC quick check") else NONE) normProps)
        val qckc=merge (List.mapPartial (fn (a,b,f) => if hd f="NFKC_QC" then SOME (a,b,case List.nth (f,1) of "N" => 1 | "M" => 2 | _ => raise Failed "invalid NFKC quick check") else NONE) normProps)
        val classes=List.filter (fn (_,_,v) => v<>0) (runs (fn c => Array.sub (#ccc model,c)) top)
        fun minimum xs=List.foldl Int.min (hd xs) (tl xs)
        val data=[header cfg true "The canonical and compatibility decompositions, the combining classes\n   and the quick checks of normalisation (lib/unicode/normalize.sml), UAX #15." ["UnicodeData.txt","CompositionExclusions.txt","DerivedNormalizationProps.txt"]] @
             beginModule cfg "UnicodeNormalizeData" @
             ["  (* no code point below the first of these has a canonical decomposition,\n     a compatibility decomposition, a combining class other than 0, an\n     NFC_Quick_Check or NFKC_Quick_Check other than Yes, or is the second\n     of a primary composite: what ASCII needs of no table *)",
              "  val firstDecomposed = 0x" ^ hx (#1 (hd canonical)),
              "  val firstCompatDecomposed = 0x" ^ hx (#1 (hd compat)),
              "  val firstCombining = 0x" ^ hx (#1 (hd classes)),
              "  val firstQuickCheck = 0x" ^ hx (#1 (hd qc)),
              "  val firstQuickCheckNFKC = 0x" ^ hx (#1 (hd qckc)),
              "  val firstSecond = 0x" ^ hx (minimum (List.map #2 primary)),"",numbers cfg,
              "  (* decompositions, each written as three numbers: the distance of its\n     code point from the one before, the first code point it maps to,\n     and the second (0 where it maps to one); built as the triples code\n     point, first, second *)\n  fun decompositions (s : string) () : int vector =\n    let\n      val v = numbers s ()\n      fun go (i, prev, acc) =\n        if i >= Vector.length v then Vector.fromList (rev acc)\n        else\n          let val c = prev + Vector.sub (v, i)\n          in go (i + 3, c, Vector.sub (v, i + 2) :: Vector.sub (v, i + 1) :: c :: acc) end\n    in\n      go (0, 0, [])\n    end\n",
              "  (* compatibility decompositions index, each written as two numbers: the\n     distance of its code point from the one before, and the length of\n     its mapping in compatPool; built as the triples code point, offset,\n     length *)\n  fun compatDecompositions (s : string) () : int vector =\n    let\n      val v = numbers s ()\n      fun go (i, prev, off, acc) =\n        if i >= Vector.length v then Vector.fromList (rev acc)\n        else\n          let\n            val c = prev + Vector.sub (v, i)\n            val len = Vector.sub (v, i + 1)\n          in\n            go (i + 2, c, off + len, len :: off :: c :: acc)\n          end\n    in\n      go (0, 0, 0, [])\n    end\n",
              numberTable "combiningClass" (deltaRanges classes) "Canonical_Combining_Class other than 0: lo, hi, class" "ranges","",
              numberTable "decomposition" (mapping canonical 0 []) "the canonical decomposition mappings, but Hangul's: code point,\n     first, second (0 for a singleton), in order of code point" "decompositions","",
              numberTable "compatDecomposition" (compatMapping compat 0 []) "the compatibility decomposition mappings: code point, offset in\n     compatPool, length, in order of code point" "compatDecompositions","",
              numberTable "compatPool" compatPool "concatenated target scalars for compatDecomposition" "numbers","",
              numberTable "composition" (List.map (fn (_,_,cp) => Array.sub (index,cp)) primary) "the primary composites, but Hangul's: the index in decomposition of\n     each mapping to two code points that composes again, in order of\n     first and second" "numbers","",
              numberTable "quickCheck" (deltaRanges qc) "NFC_Quick_Check: lo, hi, 1 for No, 2 for Maybe" "ranges","",
              numberTable "quickCheckNFKC" (deltaRanges qckc) "NFKC_Quick_Check: lo, hi, 1 for No, 2 for Maybe" "ranges","end",""]
        val summary="ccc " ^ Int.toString (length classes) ^ " ranges, decomposition " ^ Int.toString (length canonical) ^ ", compat " ^ Int.toString (length compat) ^ " (" ^ Int.toString (length compatPool) ^ " scalars), composition " ^ Int.toString (length primary) ^ ", quick check " ^ Int.toString (length qc) ^ "/" ^ Int.toString (length qckc) ^ " ranges; NormalizationTest " ^ Int.toString checked ^ " lines checked"
    in (String.concatWith "\n" data,summary) end
  fun widths cfg directory =
    let val categories=records (directory ^ "/DerivedGeneralCategory.txt")
        val emoji=records (directory ^ "/emoji-data.txt")
        fun select names rows=List.mapPartial (fn (a,b,f) => if List.exists (fn name => name=hd f) names then SOME (a,b,0) else NONE) rows
        val zero=subtract (select ["Mn","Me","Cf"] categories) [(0xAD,0xAD)] @ [(0x1160,0x11FF,0),(0xD7B0,0xD7FF,0)]
        val control=select ["Cc"] categories
        val wide=subtract (merge (select ["W","F"] (records (directory ^ "/EastAsianWidth.txt")) @ select ["Emoji_Presentation"] emoji)) (List.map (fn (a,b,_) => (a,b)) (merge zero))
        val data=[header cfg false "The display widths of code points (lib/unicode/display_width.sml)." ["DerivedGeneralCategory.txt","EastAsianWidth.txt","emoji-data.txt"]] @ beginModule cfg "UnicodeWidthData" @
              [text (field "ONCE" cfg),vector "zero" (pairs (merge zero)) "nonspacing, enclosing and format marks; conjoining jamo","",vector "control" (pairs (merge control)) "the control characters, C0 and C1","",vector "wide" (pairs (merge wide)) "East Asian Wide and Fullwidth, and emoji presentation","end",""]
    in (String.concatWith "\n" data,[length (merge zero),length (merge control),length (merge wide)]) end
  fun graphemes cfg directory =
    let val gcb=List.map text (array (field "GCB" cfg)) val incb=List.map text (array (field "INCB" cfg))
        fun index names value=let fun loop [] _=raise Failed ("unknown Unicode property " ^ value) | loop (first::rest) i=if first=value then i else loop rest (i+1) in loop names 0 end
        val breaks=merge (List.map (fn (a,b,f) => (a,b,index gcb (hd f))) (records (directory ^ "/GraphemeBreakProperty.txt")))
        val pict=merge (List.mapPartial (fn (a,b,f) => if hd f="Extended_Pictographic" then SOME (a,b,0) else NONE) (records (directory ^ "/emoji-data.txt")))
        fun emoji name=List.mapPartial (fn (a,b,f) => if hd f=name then SOME (a,b,0) else NONE) (records (directory ^ "/emoji-data.txt"))
        val selected=subtract (merge (emoji "Emoji")) (List.map (fn (a,b,_) => (a,b)) (merge (emoji "Emoji_Presentation")))
        val conj=merge (List.mapPartial (fn (a,b,f) => if hd f="InCB" then SOME (a,b,index incb (List.nth (f,1))) else NONE) (records (directory ^ "/DerivedCoreProperties.txt")))
        fun labels names=ListPair.map (fn (name,i) => Int.toString i ^ " " ^ name) (names,List.tabulate (length names,fn i => i))
        val names=labels gcb
        val rows=List.tabulate (3,fn group => String.concatWith ", " (List.filter (fn s => s<>"") (ListPair.map (fn (label,i) => if i div 5=group then label else "") (names,List.tabulate (length names,fn i => i)))))
        val data=[header cfg false "The properties of grapheme clusters (lib/unicode/grapheme.sml)." ["GraphemeBreakProperty.txt","emoji-data.txt","DerivedCoreProperties.txt"]] @ beginModule cfg "UnicodeGraphemeData" @
             [text (field "ONCE" cfg),"  (* Grapheme_Cluster_Break, a value of each range:\n     " ^ String.concatWith "\n     " rows ^ " *)",vector "breakProperty" (triples breaks) "lo, hi, value","",vector "pictographic" (pairs pict) "Extended_Pictographic","",vector "selected" (pairs (merge selected)) "Emoji without Emoji_Presentation: wide with U+FE0F after them","", "  (* Indic_Conjunct_Break: " ^ String.concatWith ", " (labels incb) ^ " *)",vector "conjunct" (triples conj) "lo, hi, value","end",""]
    in (String.concatWith "\n" data,[length breaks,length pict,length conj]) end
  (* The general categories, the simple case mappings and the property
     White_Space of code points (lib/unicode/code_point.sml, D21 of
     docs/plans/language/haskell98.md, D26 of haskell2010.md). The
     categories come from DerivedGeneralCategory.txt, the mappings from
     UnicodeData.txt and White_Space from PropList.txt, and
     tests/lib/unicode/code_point.sml reads UnicodeData.txt's categories
     instead, so that two files of the UCD check each other. *)
  fun codePoints cfg directory =
    let val names=List.map text (array (field "CATEGORIES" cfg))
        fun index name=let fun loop [] _=raise Failed ("unknown Unicode general category " ^ name) | loop (x::xs) i=if x=name then i else loop xs (i+1) in loop names 0 end
        val unassigned=index "Cn"
        val ()=need (length names=30 andalso unassigned=29,"the general categories are 30, Cn the last")
        val category=Array.array (top,unassigned)
        val ()=List.app (fn (a,b,f) => rangeEach a b (fn c => Array.update (category,c,index (hd f)))) (records (directory ^ "/DerivedGeneralCategory.txt"))
        val ranges=List.filter (fn (_,_,v) => v<>unassigned) (runs (fn c => Array.sub (category,c)) top)
        val latin1=String.implode (List.tabulate (256,fn c => Char.chr (48+Array.sub (category,c))))
        (* fields 12 to 14 of UnicodeData.txt; an empty titlecase is the
           uppercase (UAX #44, 5.3), and a mapping to the code point itself
           is no mapping *)
        val upper=ref [] val lower=ref [] val title=ref []
        fun mapping s=if s="" then NONE else SOME (hex s)
        fun add c (r,SOME m)=if m<>c then r:=(c,m):: !r else () | add _ (_,NONE)=()
        val ()=List.app (fn (c,c',f) =>
              let val ()=need (c=c' andalso length f=14,"invalid UnicodeData.txt record at " ^ hx c)
                  val u=mapping (List.nth (f,11)) val l=mapping (List.nth (f,12))
                  val t=case mapping (List.nth (f,13)) of NONE => u | t => t
              in add c (upper,u);add c (lower,l);add c (title,t) end) (records (directory ^ "/UnicodeData.txt"))
        (* runs lo, hi, step, d of mappings c to c + d, the code points
           step apart, step 1 or 2 *)
        fun caseRuns pairs =
          let fun loop [] acc=List.rev acc
                | loop ((c,m)::rest) []=loop rest [(c,c,1,m-c)]
                | loop ((c,m)::rest) ((lo,hi,step,d)::acc)=
                    if m-c=d andalso (c-hi=step orelse (lo=hi andalso c-hi=2)) then loop rest ((lo,c,c-hi,d)::acc)
                    else loop rest ((c,c,1,m-c)::(lo,hi,step,d)::acc)
          in loop (sorted (fn ((a,_),(b,_)) => a<b) pairs) [] end
        fun zigzag d=if d>=0 then 2*d else ~2*d-1
        fun encode rows =
          let fun loop [] _ acc=List.rev acc | loop ((lo,hi,step,d)::rest) next acc=
                   (need (lo>=next andalso hi>=lo,"overlapping Unicode case runs");loop rest (hi+1) (zigzag d::step::(hi-lo)::(lo-next)::acc))
          in loop rows 0 [] end
        val (ups,lows,titles)=(caseRuns (!upper),caseRuns (!lower),caseRuns (!title))
        val white=merge (List.mapPartial (fn (a,b,f) => if hd f="White_Space" then SOME (a,b,0) else NONE) (records (directory ^ "/PropList.txt")))
        (* ranges, each written as the distance of its first code point
           from the end of the one before and its length less one *)
        fun encodeSpans rows=let fun loop [] _ acc=List.rev acc | loop ((lo,hi,_)::rest) next acc=loop rest (hi+1) ((hi-lo)::(lo-next)::acc) in loop rows 0 [] end
        val labels=ListPair.map (fn (name,i) => Int.toString i ^ " " ^ name) (names,List.tabulate (length names,fn i => i))
        val rows=List.tabulate (3,fn group => String.concatWith ", " (List.take (List.drop (labels,10*group),10)))
        val runsDecoder="  (* runs of case mappings, each written as four numbers: the distance of\n     its first code point from the end of the run before it, the distance\n     to its last, the step between its code points (1 or 2), and the\n     distance d of each code point's mapping from it, written as 2 d, or\n     as ~2 d - 1 where d is below 0; built as the quadruples lo, hi, step,\n     d *)\n  fun runs (s : string) () : int vector =\n    let\n      val v = numbers s ()\n      fun distance e = if e mod 2 = 0 then e div 2 else ~ ((e + 1) div 2)\n      fun go (i, next, acc) =\n        if i >= Vector.length v then Vector.fromList (rev acc)\n        else\n          let\n            val lo = next + Vector.sub (v, i)\n            val hi = lo + Vector.sub (v, i + 1)\n          in\n            go (i + 4, hi + 1, distance (Vector.sub (v, i + 3)) :: Vector.sub (v, i + 2) :: hi :: lo :: acc)\n          end\n    in\n      go (0, 0, [])\n    end\n"
        val data=[headerBy "bin/rune-generate unicode" cfg true "The general categories, the simple case mappings and the property\n   White_Space of code points (lib/unicode/code_point.sml)." ["DerivedGeneralCategory.txt","UnicodeData.txt","PropList.txt"]] @ ["structure UnicodeCodePointData =","struct","  val version = \"" ^ text (field "VERSION" cfg) ^ "\"",""] @
             [numbers cfg,runsDecoder,
              "  (* ranges of code points, each written as two numbers: the distance of\n     its first code point from the end of the range before it, and its\n     length less one; built as the pairs lo, hi *)\n  fun spans (s : string) () : int vector =\n    let\n      val v = numbers s ()\n      fun go (i, next, acc) =\n        if i >= Vector.length v then Vector.fromList (rev acc)\n        else\n          let\n            val lo = next + Vector.sub (v, i)\n            val hi = lo + Vector.sub (v, i + 1)\n          in\n            go (i + 2, hi + 1, hi :: lo :: acc)\n          end\n    in\n      go (0, 0, [])\n    end\n",
              "  (* General_Category, a value of each code point:\n     " ^ String.concatWith ",\n     " rows ^ " *)","",
              stringTable "latin1" latin1 "the value of each code point below 0x100, as the character \"0\" plus\n     the value","",
              numberTable "category" (deltaRanges ranges) "the values other than Cn's: lo, hi, value" "ranges","",
              numberTable "upper" (encode ups) "Simple_Uppercase_Mapping where it is not the code point itself" "runs","",
              numberTable "lower" (encode lows) "Simple_Lowercase_Mapping where it is not the code point itself" "runs","",
              numberTable "title" (encode titles) "Simple_Titlecase_Mapping where it is not the code point itself" "runs","",
              numberTable "whiteSpace" (encodeSpans white) "White_Space: lo, hi" "spans","end",""]
        fun count r=Int.toString (length (!r))
        val summary="general category " ^ Int.toString (length ranges) ^ " ranges; simple case mappings: upper " ^ count upper ^ " in " ^ Int.toString (length ups) ^ " runs, lower " ^ count lower ^ " in " ^ Int.toString (length lows) ^ " runs, title " ^ count title ^ " in " ^ Int.toString (length titles) ^ " runs; White_Space " ^ Int.toString (length white) ^ " ranges"
    in (String.concatWith "\n" data,summary) end
  fun caseFold cfg directory =
    let val simpleUpper=Array.tabulate (top,fn i => i)
        val simpleLower=Array.tabulate (top,fn i => i)
        val simpleTitle=Array.tabulate (top,fn i => i)
        fun mapping s=if s="" then NONE else SOME (hex s)
        val ()=List.app (fn (c,c',f) =>
              let val ()=need (c=c' andalso length f=14,"invalid UnicodeData.txt record at " ^ hx c)
                  val u=case mapping (List.nth (f,11)) of NONE => c | SOME m => m
                  val l=case mapping (List.nth (f,12)) of NONE => c | SOME m => m
                  val t=case mapping (List.nth (f,13)) of NONE => u | SOME m => m
              in Array.update (simpleUpper,c,u);Array.update (simpleLower,c,l);Array.update (simpleTitle,c,t) end) (records (directory ^ "/UnicodeData.txt"))
        val simpleFold=ref [] val fullFold=ref []
        val ()=List.app (fn (c,c',f) =>
              let val ()=need (c=c' andalso length f>=2,"invalid CaseFolding.txt record at " ^ hx c)
                  val status=hd f
                  val targets=List.map hex (String.tokens Char.isSpace (List.nth (f,1)))
              in case status of
                   "T" => ()
                 | "C" => (need (length targets=1,"invalid CaseFolding C record at " ^ hx c);
                           need (c>=0x80 orelse (c>=0x41 andalso c<=0x5A andalso hd targets=c+32),"unexpected ASCII CaseFolding at " ^ hx c);
                           simpleFold:=(c,hd targets):: !simpleFold)
                 | "S" => (need (length targets=1 andalso c>=0x80,"invalid CaseFolding S record at " ^ hx c);
                           simpleFold:=(c,hd targets):: !simpleFold)
                 | "F" => (need ((length targets=2 orelse length targets=3) andalso c>=0x80,"invalid CaseFolding F record at " ^ hx c);
                           fullFold:=(c,targets):: !fullFold)
                 | _ => raise Failed ("unknown CaseFolding status " ^ status ^ " at " ^ hx c) end)
              (records (directory ^ "/CaseFolding.txt"))
        val spLower=ref [] val spTitle=ref [] val spUpper=ref []
        val ()=List.app (fn (c,c',f) =>
              let val ()=need (c=c' andalso length f>=4,"invalid SpecialCasing.txt record at " ^ hx c)
                  val lo=List.map hex (String.tokens Char.isSpace (List.nth (f,0)))
                  val ti=List.map hex (String.tokens Char.isSpace (List.nth (f,1)))
                  val up=List.map hex (String.tokens Char.isSpace (List.nth (f,2)))
                  val cond=List.nth (f,3)
                  fun checkLen xs=need (length xs>=1 andalso length xs<=3 andalso List.all (fn x => x>0) xs,"invalid SpecialCasing target at " ^ hx c)
              in if cond="" then
                   (need (c>=0x80,"unexpected ASCII SpecialCasing at " ^ hx c);
                    checkLen lo;checkLen ti;checkLen up;
                    if lo<>[Array.sub (simpleLower,c)] then spLower:=(c,lo):: !spLower else ();
                    if ti<>[Array.sub (simpleTitle,c)] then spTitle:=(c,ti):: !spTitle else ();
                    if up<>[Array.sub (simpleUpper,c)] then spUpper:=(c,up):: !spUpper else ())
                 else if String.isPrefix "lt" cond orelse String.isPrefix "tr" cond orelse String.isPrefix "az" cond then ()
                 else need (c=0x03A3 andalso cond="Final_Sigma" andalso lo=[0x03C2],"unsupported language-insensitive SpecialCasing condition at " ^ hx c) end)
              (records (directory ^ "/SpecialCasing.txt"))
        val cased=Word8Array.array (top,0w0)
        val caseIgnorable=Word8Array.array (top,0w0)
        val ()=List.app (fn (lo,hi,f) =>
              case hd f of
                "Cased" => rangeEach lo hi (fn c => Word8Array.update (cased,c,0w1))
              | "Case_Ignorable" => rangeEach lo hi (fn c => Word8Array.update (caseIgnorable,c,0w1))
              | _ => ()) (records (directory ^ "/DerivedCoreProperties.txt"))
        val ()=rangeEach 0 0x7F (fn c =>
              let val wantCased=(c>=0x41 andalso c<=0x5A) orelse (c>=0x61 andalso c<=0x7A)
                  val wantCI=c=0x27 orelse c=0x2E orelse c=0x3A orelse c=0x5E orelse c=0x60
              in need ((Word8Array.sub (cased,c)<>0w0)=wantCased,"unexpected ASCII Cased at " ^ hx c);
                 need ((Word8Array.sub (caseIgnorable,c)<>0w0)=wantCI,"unexpected ASCII Case_Ignorable at " ^ hx c) end)
        val casedRanges=spans (fn c => Word8Array.sub (cased,c)<>0w0)
        val ciRanges=spans (fn c => Word8Array.sub (caseIgnorable,c)<>0w0)
        fun caseRuns pairs =
          let fun loop [] acc=List.rev acc
                | loop ((c,m)::rest) []=loop rest [(c,c,1,m-c)]
                | loop ((c,m)::rest) ((lo,hi,step,d)::acc)=
                    if m-c=d andalso (c-hi=step orelse (lo=hi andalso c-hi=2)) then loop rest ((lo,c,c-hi,d)::acc)
                    else loop rest ((c,c,1,m-c)::(lo,hi,step,d)::acc)
          in loop (sorted (fn ((a,_),(b,_)) => a<b) pairs) [] end
        fun zigzag d=if d>=0 then 2*d else ~2*d-1
        fun encodeRuns rows =
          let fun loop [] _ acc=List.rev acc | loop ((lo,hi,step,d)::rest) next acc=
                   (need (lo>=next andalso hi>=lo,"overlapping Unicode case folding runs");loop rest (hi+1) (zigzag d::step::(hi-lo)::(lo-next)::acc))
          in loop rows 0 [] end
        fun deltaPairs rows =
          let fun loop [] _ acc=List.rev acc | loop ((lo,hi,_)::rest) next acc=
                   (need (lo>=next andalso hi>=lo,"overlapping Unicode property ranges");loop rest (hi+1) ((hi-lo)::(lo-next)::acc))
          in loop rows 0 [] end
        fun encodeMappings rows =
          let fun loop [] _ acc=List.rev acc
                | loop ((cp,ms)::rest) prev acc=
                    let val ()=need (cp>prev,"duplicate or unsorted SpecialCasing/CaseFolding key at " ^ hx cp)
                        val c1=List.nth (ms,0)
                        val c2=if length ms>=2 then List.nth (ms,1) else 0
                        val c3=if length ms>=3 then List.nth (ms,2) else 0
                    in loop rest cp (c3::c2::c1::(cp-prev)::acc) end
          in loop (sorted (fn ((a,_),(b,_)) => a<b) rows) 0 [] end
        val sfRuns=caseRuns (!simpleFold)
        val runsDecoder="  (* runs of simple case foldings, each written as four numbers: the\n     distance of its first code point from the end of the run before it,\n     the distance to its last, the step between its code points (1 or 2),\n     and the distance d of each code point's mapping from it, written as\n     2 d, or as ~2 d - 1 where d is below 0; built as the quadruples lo,\n     hi, step, d *)\n  fun runs (s : string) () : int vector =\n    let\n      val v = numbers s ()\n      fun distance e = if e mod 2 = 0 then e div 2 else ~ ((e + 1) div 2)\n      fun go (i, next, acc) =\n        if i >= Vector.length v then Vector.fromList (rev acc)\n        else\n          let\n            val lo = next + Vector.sub (v, i)\n            val hi = lo + Vector.sub (v, i + 1)\n          in\n            go (i + 4, hi + 1, distance (Vector.sub (v, i + 3)) :: Vector.sub (v, i + 2) :: hi :: lo :: acc)\n          end\n    in\n      go (0, 0, [])\n    end\n"
        val pairsDecoder="  (* pairs, each written as two numbers: the distance of its first code\n     point from the end of the range before it, and its length less one;\n     built as the pairs lo, hi *)\n  fun pairs (s : string) () : int vector =\n    let\n      val v = numbers s ()\n      fun go (i, next, acc) =\n        if i >= Vector.length v then Vector.fromList (rev acc)\n        else\n          let\n            val lo = next + Vector.sub (v, i)\n            val hi = lo + Vector.sub (v, i + 1)\n          in\n            go (i + 2, hi + 1, hi :: lo :: acc)\n          end\n    in\n      go (0, 0, [])\n    end\n"
        val mappingsDecoder="  (* multi-code-point case mappings, each written as four numbers: the\n     distance of its code point from the one before, and up to three\n     mapped code points (0 where unused); built as quadruples code point,\n     c1, c2, c3 *)\n  fun mappings (s : string) () : int vector =\n    let\n      val v = numbers s ()\n      fun go (i, prev, acc) =\n        if i >= Vector.length v then Vector.fromList (rev acc)\n        else\n          let val c = prev + Vector.sub (v, i)\n          in go (i + 4, c, Vector.sub (v, i + 3) :: Vector.sub (v, i + 2) :: Vector.sub (v, i + 1) :: c :: acc) end\n    in\n      go (0, 0, [])\n    end\n"
        val data=[headerBy "bin/rune-generate unicode" cfg true "Full case folding (C+S+F), unconditional special casing, and the\n   Cased and Case_Ignorable properties (lib/unicode/case_fold.sml)." ["CaseFolding.txt","SpecialCasing.txt","DerivedCoreProperties.txt","UnicodeData.txt"]] @ beginModule cfg "UnicodeCaseFoldData" @
             [numbers cfg,runsDecoder,pairsDecoder,mappingsDecoder,
              numberTable "simpleFold" (encodeRuns sfRuns) "CaseFolding.txt statuses C and S: lo, hi, step, d" "runs","",
              numberTable "fullFold" (encodeMappings (!fullFold)) "CaseFolding.txt status F: code point, c1, c2, c3" "mappings","",
              numberTable "specialLower" (encodeMappings (!spLower)) "unconditional SpecialCasing.txt lowercase mappings differing from UnicodeData.txt" "mappings","",
              numberTable "specialTitle" (encodeMappings (!spTitle)) "unconditional SpecialCasing.txt titlecase mappings differing from UnicodeData.txt" "mappings","",
              numberTable "specialUpper" (encodeMappings (!spUpper)) "unconditional SpecialCasing.txt uppercase mappings differing from UnicodeData.txt" "mappings","",
              numberTable "cased" (deltaPairs casedRanges) "Cased property ranges: lo, hi" "pairs","",
              numberTable "caseIgnorable" (deltaPairs ciRanges) "Case_Ignorable property ranges: lo, hi" "pairs","end",""]
        val summary="case folding: simple " ^ Int.toString (length (!simpleFold)) ^ " in " ^ Int.toString (length sfRuns) ^ " runs, full " ^ Int.toString (length (!fullFold)) ^ "; special casing: lower " ^ Int.toString (length (!spLower)) ^ ", title " ^ Int.toString (length (!spTitle)) ^ ", upper " ^ Int.toString (length (!spUpper)) ^ "; Cased " ^ Int.toString (length casedRanges) ^ " ranges, Case_Ignorable " ^ Int.toString (length ciRanges) ^ " ranges"
    in (String.concatWith "\n" data,summary) end

  fun readMissing path =
    let
      val stream = TextIO.openIn path
      fun loop acc =
        case TextIO.inputLine stream of
          NONE => List.rev acc
        | SOME line =>
            let val s = trim line
            in
              if String.isPrefix "# @missing:" s then
                let val rest = trim (String.extract (s, size "# @missing:", NONE))
                in
                  case List.map trim (fields #";" rest) of
                    rng :: prop :: _ =>
                      let
                        val (a, b) =
                          case T.splitAt ".." rng of
                            NONE => (hex rng, hex rng)
                          | SOME (x, y) => (hex x, hex y)
                      in
                        loop ((a, b, prop) :: acc)
                      end
                  | _ => loop acc
                end
              else loop acc
            end
    in
      loop [] before TextIO.closeIn stream
    end

  fun bidi cfg directory =
    let
      fun bidiCode s =
        case s of
          "L" => 0 | "Left_To_Right" => 0
        | "R" => 1 | "Right_To_Left" => 1
        | "AL" => 2 | "Arabic_Letter" => 2
        | "EN" => 3 | "European_Number" => 3
        | "ES" => 4 | "European_Separator" => 4
        | "ET" => 5 | "European_Terminator" => 5
        | "AN" => 6 | "Arabic_Number" => 6
        | "CS" => 7 | "Common_Separator" => 7
        | "NSM" => 8 | "Nonspacing_Mark" => 8
        | "BN" => 9 | "Boundary_Neutral" => 9
        | "B" => 10 | "Paragraph_Separator" => 10
        | "S" => 11 | "Segment_Separator" => 11
        | "WS" => 12 | "White_Space" => 12
        | "ON" => 13 | "Other_Neutral" => 13
        | "LRE" => 14 | "Left_To_Right_Embedding" => 14
        | "LRO" => 15 | "Left_To_Right_Override" => 15
        | "RLE" => 16 | "Right_To_Left_Embedding" => 16
        | "RLO" => 17 | "Right_To_Left_Override" => 17
        | "PDF" => 18 | "Pop_Directional_Format" => 18
        | "LRI" => 19 | "Left_To_Right_Isolate" => 19
        | "RLI" => 20 | "Right_To_Left_Isolate" => 20
        | "FSI" => 21 | "First_Strong_Isolate" => 21
        | "PDI" => 22 | "Pop_Directional_Isolate" => 22
        | _ => raise Failed ("unknown Bidi_Class: " ^ s)
      val cls = Array.array (top, 0)
      val () = List.app (fn (a, b, prop) =>
        let val v = bidiCode prop
        in rangeEach a b (fn c => Array.update (cls, c, v)) end)
        (readMissing (directory ^ "/DerivedBidiClass.txt"))
      val () = List.app (fn (a, b, f) =>
        let val v = bidiCode (hd f)
        in rangeEach a b (fn c => Array.update (cls, c, v)) end)
        (records (directory ^ "/DerivedBidiClass.txt"))
      val clsRanges = List.filter (fn (_, _, v) => v <> 0) (runs (fn c => Array.sub (cls, c)) top)
      val latin1 = String.implode (List.tabulate (256, fn c => Char.chr (48 + Array.sub (cls, c))))

      val mirrorsRaw = List.map (fn (c, c', f) =>
        (need (c = c' andalso length f >= 1, "invalid BidiMirroring.txt record at " ^ hx c);
         (c, hex (hd f)))) (records (directory ^ "/BidiMirroring.txt"))
      val mirrorsSorted = sorted (fn ((a, _), (b, _)) => a < b) mirrorsRaw
      fun encodePairs2 [] _ acc = List.rev acc
        | encodePairs2 ((cp, m) :: rest) prev acc =
            (need (cp > prev orelse (prev = 0 andalso cp = 0), "duplicate/unsorted BidiMirroring at " ^ hx cp);
             encodePairs2 rest cp (m :: (cp - prev) :: acc))

      val bracketsRaw = List.map (fn (c, c', f) =>
        let
          val () = need (c = c' andalso length f >= 2, "invalid BidiBrackets.txt record at " ^ hx c)
          val pairCp = hex (List.nth (f, 0))
          val kind =
            case List.nth (f, 1) of
              "o" => 1
            | "c" => 0
            | k => raise Failed ("unknown Bidi_Paired_Bracket_Type: " ^ k)
        in
          (c, pairCp, kind)
        end) (records (directory ^ "/BidiBrackets.txt"))
      val bracketsSorted = sorted (fn ((a, _, _), (b, _, _)) => a < b) bracketsRaw
      fun encodeTriples3 [] _ acc = List.rev acc
        | encodeTriples3 ((cp, p, k) :: rest) prev acc =
            (need (cp > prev orelse (prev = 0 andalso cp = 0), "duplicate/unsorted BidiBrackets at " ^ hx cp);
             encodeTriples3 rest cp (k :: p :: (cp - prev) :: acc))

      val pairs2Decoder =
        "  (* code point / mirror pairs: delta from previous code point, mirror code point *)\n" ^
        "  fun pairs2 (s : string) () : int vector =\n" ^
        "    let\n" ^
        "      val v = numbers s ()\n" ^
        "      fun go (i, prev, acc) =\n" ^
        "        if i >= Vector.length v then Vector.fromList (rev acc)\n" ^
        "        else\n" ^
        "          let val c = prev + Vector.sub (v, i)\n" ^
        "          in go (i + 2, c, Vector.sub (v, i + 1) :: c :: acc) end\n" ^
        "    in\n" ^
        "      go (0, 0, [])\n" ^
        "    end\n"

      val bracketsDecoder =
        "  (* bracket triples: delta from previous code point, paired bracket, 1=open/0=close *)\n" ^
        "  fun bracketTriples (s : string) () : int vector =\n" ^
        "    let\n" ^
        "      val v = numbers s ()\n" ^
        "      fun go (i, prev, acc) =\n" ^
        "        if i >= Vector.length v then Vector.fromList (rev acc)\n" ^
        "        else\n" ^
        "          let val c = prev + Vector.sub (v, i)\n" ^
        "          in go (i + 3, c, Vector.sub (v, i + 2) :: Vector.sub (v, i + 1) :: c :: acc) end\n" ^
        "    in\n" ^
        "      go (0, 0, [])\n" ^
        "    end\n"

      val data =
        [headerBy "bin/rune-generate unicode" cfg true
           "The BiDi classes, paired brackets, and mirroring glyphs of UAX #9\n   (lib/unicode/bidi.sml)."
           ["DerivedBidiClass.txt", "BidiBrackets.txt", "BidiMirroring.txt"]]
        @ beginModule cfg "UnicodeBidiData"
        @ [numbers cfg, pairs2Decoder, bracketsDecoder,
           stringTable "latin1" latin1
             "Bidi_Class of each code point below 0x100, as \"0\" + class code", "",
           numberTable "bidiClass" (deltaRanges clsRanges)
             "Bidi_Class other than L (0): lo, hi, value" "ranges", "",
           numberTable "mirror" (encodePairs2 mirrorsSorted 0 [])
             "Bidi_Mirroring_Glyph: code point, mirror code point" "pairs2", "",
           numberTable "brackets" (encodeTriples3 bracketsSorted 0 [])
             "Bidi_Paired_Bracket: code point, paired code point, 1=open / 0=close" "bracketTriples",
           "end", ""]
      val summary =
        "bidi: class " ^ Int.toString (length clsRanges) ^ " ranges, "
        ^ Int.toString (length mirrorsSorted) ^ " mirrors, "
        ^ Int.toString (length bracketsSorted) ^ " brackets"
    in
      (String.concatWith "\n" data, summary)
    end

  fun lineBreak cfg directory =
    let
      val lbNames = [
        "AI", "AK", "AL", "AP", "AS", "B2", "BA", "BB", "BK", "CB", "CJ", "CL",
        "CM", "CP", "CR", "EB", "EM", "EX", "GL", "H2", "H3", "HH", "HL", "HY",
        "ID", "IN", "IS", "JL", "JT", "JV", "LF", "NL", "NS", "NU", "OP", "PO",
        "PR", "QU", "RI", "SA", "SG", "SP", "SY", "VF", "VI", "WJ", "XX", "ZW", "ZWJ"
      ]
      fun lbIndex s =
        let
          fun go [] _ = raise Failed ("unknown Line_Break class: " ^ s)
            | go (x :: xs) i = if x = s then i else go xs (i + 1)
        in
          go lbNames 0
        end
      val xxIdx = lbIndex "XX"
      val lb = Array.array (top, xxIdx)
      val () = List.app (fn (a, b, prop) =>
        let val v = lbIndex prop
        in rangeEach a b (fn c => Array.update (lb, c, v)) end)
        (readMissing (directory ^ "/LineBreak.txt"))
      val () = List.app (fn (a, b, f) =>
        let val v = lbIndex (hd f)
        in rangeEach a b (fn c => Array.update (lb, c, v)) end)
        (records (directory ^ "/LineBreak.txt"))
      val lbRanges = List.filter (fn (_, _, v) => v <> xxIdx) (runs (fn c => Array.sub (lb, c)) top)
      val latin1 = List.tabulate (256, fn c => Array.sub (lb, c))
      val eastAsian = merge (List.mapPartial (fn (a, b, f) =>
        if List.exists (fn width => width = hd f) ["F", "W", "H"] then SOME (a, b, 1) else NONE)
        (records (directory ^ "/EastAsianWidth.txt")))
      val data =
        [headerBy "bin/rune-generate unicode" cfg true
           "The Line_Break property values of UAX #14 (lib/unicode/line_break.sml)."
           ["LineBreak.txt", "EastAsianWidth.txt"]]
        @ beginModule cfg "UnicodeLineBreakData"
        @ [numbers cfg,
           numberTable "latin1" latin1
             "Line_Break class (0..48) of each code point below 0x100" "numbers", "",
           numberTable "lineBreak" (deltaRanges lbRanges)
             "Line_Break classes other than XX (46): lo, hi, value" "ranges", "",
           numberTable "eastAsian" (deltaRanges eastAsian)
             "East_Asian_Width F, W or H: lo, hi, 1" "ranges",
           "end", ""]
      val summary = "line break: " ^ Int.toString (length lbRanges) ^ " ranges (" ^ Int.toString (length lbNames) ^ " classes)"
    in
      (String.concatWith "\n" data, summary)
    end

  fun script cfg directory =
    let
      val aliases = ref [] : (string * string) list ref
      val () = List.app (fn line =>
        case List.map trim (fields #";" line) of
          "sc" :: short :: long :: rest =>
            List.app (fn name => aliases := (name, short) :: !aliases) (long :: rest)
        | _ => ()) (load (directory ^ "/PropertyValueAliases.txt"))
      val rawNames = GenerateText.distinct (List.map #2 (!aliases))
      val otherNames = sort (List.filter (fn s => s <> "Zzzz") rawNames)
      val names = "Zzzz" :: otherNames
      val nameIndex = ListPair.zip (names, List.tabulate (length names, fn i => i))
      fun index name =
        case List.find (fn (k, _) => k = name) nameIndex of
          SOME (_, i) => i
        | NONE => raise Failed ("unknown Unicode script: " ^ name)
      val () = need (List.all (fn s => size s = 4) names, "script short names must have 4 chars")

      val scArr = Array.array (top, 0) (* 0 = Zzzz *)
      val () = List.app (fn (a, b, f) =>
        let
          val short =
            case List.find (fn (nm, _) => nm = hd f) (!aliases) of
              SOME (_, v) => v
            | NONE => raise Failed ("missing script alias: " ^ hd f)
          val idx = index short
        in
          rangeEach a b (fn c => Array.update (scArr, c, idx))
        end) (records (directory ^ "/Scripts.txt"))
      val scRanges = List.filter (fn (_, _, v) => v <> 0) (runs (fn c => Array.sub (scArr, c)) top)

      val extArr = Array.array (top, 0)
      val extSets = ref [([], 0)] : (int list * int) list ref
      val extOrdered = ref [[]] : int list list ref
      fun registerExt items =
        let val items = sorted (op <) (GenerateText.distinct items)
        in
          case List.find (fn (old, _) => old = items) (!extSets) of
            SOME (_, i) => i
          | NONE =>
              let val i = length (!extOrdered)
              in
                extSets := (items, i) :: !extSets;
                extOrdered := !extOrdered @ [items];
                i
              end
        end
      val () = List.app (fn (a, b, f) =>
        let
          val idxs = List.map index (String.tokens Char.isSpace (hd f))
          val sid = registerExt idxs
        in
          rangeEach a b (fn c => Array.update (extArr, c, sid))
        end) (records (directory ^ "/ScriptExtensions.txt"))
      val extRanges = List.filter (fn (_, _, v) => v <> 0) (runs (fn c => Array.sub (extArr, c)) top)
      val extSerialized = List.concat (List.map (fn [] => [0] | xs => length xs :: xs) (!extOrdered))

      fun joiningCode s =
        case s of
          "U" => 0 | "Non_Joining" => 0
        | "C" => 1 | "Join_Causing" => 1
        | "T" => 2 | "Transparent" => 2
        | "L" => 3 | "Left_Joining" => 3
        | "R" => 4 | "Right_Joining" => 4
        | "D" => 5 | "Dual_Joining" => 5
        | _ => raise Failed ("unknown Joining_Type: " ^ s)
      val jtArr = Array.array (top, 0)
      val () = List.app (fn (a, b, prop) =>
        let val v = joiningCode prop
        in rangeEach a b (fn c => Array.update (jtArr, c, v)) end)
        (readMissing (directory ^ "/DerivedJoiningType.txt"))
      val () = List.app (fn (a, b, f) =>
        let val v = joiningCode (hd f)
        in rangeEach a b (fn c => Array.update (jtArr, c, v)) end)
        (records (directory ^ "/DerivedJoiningType.txt"))
      val jtRanges = List.filter (fn (_, _, v) => v <> 0) (runs (fn c => Array.sub (jtArr, c)) top)

      val blocksRaw = List.map (fn (a, b, f) =>
        let val nm = hd f
        in
          need (length f >= 1 andalso nm <> "" andalso List.all (fn ch => Char.ord ch >= 32 andalso Char.ord ch < 127) (String.explode nm),
                "invalid block name at " ^ hx a);
          (a, b, nm)
        end) (records (directory ^ "/Blocks.txt"))
      val blocksSorted = sorted (fn ((a, _, _), (c, _, _)) => a < c) blocksRaw
      fun encodeSpans [] _ acc = List.rev acc
        | encodeSpans ((lo, hi, _) :: rest) next acc =
            (need (lo >= next andalso hi >= lo, "overlapping Blocks.txt range at " ^ hx lo);
             encodeSpans rest (hi + 1) ((hi - lo) :: (lo - next) :: acc))
      val spansDecoder =
        "  (* spans of code points, each written as delta from previous end + 1\n" ^
        "     and length less one; built as the pairs lo, hi *)\n" ^
        "  fun spans (s : string) () : int vector =\n" ^
        "    let\n" ^
        "      val v = numbers s ()\n" ^
        "      fun go (i, next, acc) =\n" ^
        "        if i >= Vector.length v then Vector.fromList (rev acc)\n" ^
        "        else\n" ^
        "          let\n" ^
        "            val lo = next + Vector.sub (v, i)\n" ^
        "            val hi = lo + Vector.sub (v, i + 1)\n" ^
        "          in\n" ^
        "            go (i + 2, hi + 1, hi :: lo :: acc)\n" ^
        "          end\n" ^
        "    in\n" ^
        "      go (0, 0, [])\n" ^
        "    end\n"
      val blockNameVec =
        "  val blockNames : string vector = Vector.fromList [\n    "
        ^ String.concatWith ",\n    " (List.map (fn (_, _, nm) => GenerateFixtures.literal nm) blocksSorted)
        ^ "\n  ]\n"

      val data =
        [headerBy "bin/rune-generate unicode" cfg true
           "The scripts, script extensions, joining types, and blocks of UAX #24\n   and UAX #44 (lib/unicode/script.sml)."
           ["Scripts.txt", "ScriptExtensions.txt", "PropertyValueAliases.txt", "DerivedJoiningType.txt", "Blocks.txt"]]
        @ beginModule cfg "UnicodeScriptData"
        @ [numbers cfg, spansDecoder,
           "  (* ISO 15924 script short names, four ASCII characters each, index 0 = Zzzz *)",
           stringTable "scriptNames" (String.concat names) "concatenated 4-char script codes", "",
           numberTable "scripts" (deltaRanges scRanges)
             "Script property other than Zzzz (0): lo, hi, index in scriptNames" "ranges", "",
           numberTable "scriptExtSets" extSerialized
             "Script_Extensions sets: count followed by scriptNames indices" "numbers", "",
           numberTable "scriptExt" (deltaRanges extRanges)
             "explicit Script_Extensions set index (1..k): lo, hi, index" "ranges", "",
           numberTable "joiningType" (deltaRanges jtRanges)
             "Joining_Type other than U (0): lo, hi, jt (1=C, 2=T, 3=L, 4=R, 5=D)" "ranges", "",
           numberTable "blockBounds" (encodeSpans blocksSorted 0 [])
             "Blocks.txt inclusive ranges: lo, hi" "spans", "",
           blockNameVec,
           "end", ""]
      val summary =
        "script: " ^ Int.toString (length names) ^ " scripts in " ^ Int.toString (length scRanges) ^ " ranges, "
        ^ Int.toString (length (!extOrdered) - 1) ^ " ext sets in " ^ Int.toString (length extRanges) ^ " ranges, "
        ^ Int.toString (length jtRanges) ^ " joining ranges, "
        ^ Int.toString (length blocksSorted) ^ " blocks"
    in
      (String.concatWith "\n" data, summary)
    end

  fun wordBreak cfg directory =
    let
      val wbNames = List.map text (array (field "WB" cfg))
      fun wbIndex s =
        let
          fun go [] _ = raise Failed ("unknown Word_Break property: " ^ s)
            | go (x :: xs) i = if x = s then i else go xs (i + 1)
        in
          go wbNames 0
        end
      val otherIdx = wbIndex "Other"
      val () = need (otherIdx = 0, "Word_Break Other must be index 0")
      val wbArr = Array.array (top, otherIdx)
      val () = List.app (fn (a, b, f) =>
        let val v = wbIndex (hd f)
        in rangeEach a b (fn c => Array.update (wbArr, c, v)) end)
        (records (directory ^ "/WordBreakProperty.txt"))
      val wbRanges = List.filter (fn (_, _, v) => v <> otherIdx) (runs (fn c => Array.sub (wbArr, c)) top)
      val latin1 = String.implode (List.tabulate (256, fn c => Char.chr (48 + Array.sub (wbArr, c))))
      val pict = merge (List.mapPartial (fn (a, b, f) =>
        if hd f = "Extended_Pictographic" then SOME (a, b, 0) else NONE)
        (records (directory ^ "/emoji-data.txt")))
      fun encodeSpans [] _ acc = List.rev acc
        | encodeSpans ((lo, hi, _) :: rest) next acc =
            encodeSpans rest (hi + 1) ((hi - lo) :: (lo - next) :: acc)
      val spansDecoder =
        "  (* spans of code points, each written as delta from previous end + 1\n" ^
        "     and length less one; built as the pairs lo, hi *)\n" ^
        "  fun spans (s : string) () : int vector =\n" ^
        "    let\n" ^
        "      val v = numbers s ()\n" ^
        "      fun go (i, next, acc) =\n" ^
        "        if i >= Vector.length v then Vector.fromList (rev acc)\n" ^
        "        else\n" ^
        "          let\n" ^
        "            val lo = next + Vector.sub (v, i)\n" ^
        "            val hi = lo + Vector.sub (v, i + 1)\n" ^
        "          in\n" ^
        "            go (i + 2, hi + 1, hi :: lo :: acc)\n" ^
        "          end\n" ^
        "    in\n" ^
        "      go (0, 0, [])\n" ^
        "    end\n"
      val data =
        [headerBy "bin/rune-generate unicode" cfg true
           "The Word_Break property values and Extended_Pictographic spans of UAX #29\n   (lib/unicode/word_break.sml)."
           ["WordBreakProperty.txt", "emoji-data.txt"]]
        @ beginModule cfg "UnicodeWordBreakData"
        @ [numbers cfg, spansDecoder,
           stringTable "latin1" latin1
             "Word_Break property of each code point below 0x100, as \"0\" + property code", "",
           numberTable "wordBreak" (deltaRanges wbRanges)
             "Word_Break property other than Other (0): lo, hi, value" "ranges", "",
           numberTable "pictographic" (encodeSpans pict 0 [])
             "Extended_Pictographic code point spans: lo, hi" "spans",
           "end", ""]
      val summary = "word break: " ^ Int.toString (length wbRanges) ^ " ranges, " ^ Int.toString (length pict) ^ " pictographic spans"
    in
      (String.concatWith "\n" data, summary)
    end

  fun sentenceBreak cfg directory =
    let
      val sbNames = List.map text (array (field "SB" cfg))
      fun sbIndex s =
        let
          fun go [] _ = raise Failed ("unknown Sentence_Break property: " ^ s)
            | go (x :: xs) i = if x = s then i else go xs (i + 1)
        in
          go sbNames 0
        end
      val otherIdx = sbIndex "Other"
      val () = need (otherIdx = 0, "Sentence_Break Other must be index 0")
      val sbArr = Array.array (top, otherIdx)
      val () = List.app (fn (a, b, f) =>
        let val v = sbIndex (hd f)
        in rangeEach a b (fn c => Array.update (sbArr, c, v)) end)
        (records (directory ^ "/SentenceBreakProperty.txt"))
      val sbRanges = List.filter (fn (_, _, v) => v <> otherIdx) (runs (fn c => Array.sub (sbArr, c)) top)
      val latin1 = String.implode (List.tabulate (256, fn c => Char.chr (48 + Array.sub (sbArr, c))))
      val data =
        [headerBy "bin/rune-generate unicode" cfg true
           "The Sentence_Break property values of UAX #29\n   (lib/unicode/sentence_break.sml)."
           ["SentenceBreakProperty.txt"]]
        @ beginModule cfg "UnicodeSentenceBreakData"
        @ [numbers cfg,
           stringTable "latin1" latin1
             "Sentence_Break property of each code point below 0x100, as \"0\" + property code", "",
           numberTable "sentenceBreak" (deltaRanges sbRanges)
             "Sentence_Break property other than Other (0): lo, hi, value" "ranges",
           "end", ""]
      val summary = "sentence break: " ^ Int.toString (length sbRanges) ^ " ranges"
    in
      (String.concatWith "\n" data, summary)
    end
end
