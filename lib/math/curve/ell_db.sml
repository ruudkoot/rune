(* Cremona elliptic curve database: name conversion, lookup by label or
   conductor, curve identification, and streaming iteration, backed by
   `MathData` PARI `elldata` files and built-in Cremona tables for `N <= 100`.

   Implements: ELL_DB *)

structure EllDb :> ELL_DB =
struct
  type entry = {
    name : string,
    conductor : int,
    isoClass : string,
    curveNum : int,
    model : Rational.t Ell.weierstrass,
    generators : Rational.t Ell.point list
  }

  (* ---- Built-in Cremona table for N <= 100 ---- *)

  local
    fun mk (nm, c, iso, num, (a1, a2, a3, a4, a6), gs) : entry =
      {
        name = nm,
        conductor = c,
        isoClass = iso,
        curveNum = num,
        model = {
          a1 = Rational.fromInt a1,
          a2 = Rational.fromInt a2,
          a3 = Rational.fromInt a3,
          a4 = Rational.fromInt a4,
          a6 = Rational.fromInt a6
        },
        generators = List.map (fn (x, y) =>
          Ell.Affine (Rational.fromInt x, Rational.fromInt y)) gs
      }

    val builtinRaw : (string * int * string * int * (int * int * int * int * int) * (int * int) list) list = [
      ("11a1",11,"a",1,(0,~1,1,~10,~20),[]),
      ("11a2",11,"a",2,(0,~1,1,~7820,~263580),[]),
      ("11a3",11,"a",3,(0,~1,1,0,0),[]),
      ("14a1",14,"a",1,(1,0,1,4,~6),[]),
      ("14a2",14,"a",2,(1,0,1,~36,~70),[]),
      ("14a3",14,"a",3,(1,0,1,~171,~874),[]),
      ("14a4",14,"a",4,(1,0,1,~1,0),[]),
      ("14a5",14,"a",5,(1,0,1,~2731,~55146),[]),
      ("14a6",14,"a",6,(1,0,1,~11,12),[]),
      ("15a1",15,"a",1,(1,1,1,~10,~10),[]),
      ("15a2",15,"a",2,(1,1,1,~135,~660),[]),
      ("15a3",15,"a",3,(1,1,1,~5,2),[]),
      ("15a4",15,"a",4,(1,1,1,35,~28),[]),
      ("15a5",15,"a",5,(1,1,1,~2160,~39540),[]),
      ("15a6",15,"a",6,(1,1,1,~110,~880),[]),
      ("15a7",15,"a",7,(1,1,1,~80,242),[]),
      ("15a8",15,"a",8,(1,1,1,0,0),[]),
      ("17a1",17,"a",1,(1,~1,1,~1,~14),[]),
      ("17a2",17,"a",2,(1,~1,1,~6,~4),[]),
      ("17a3",17,"a",3,(1,~1,1,~91,~310),[]),
      ("17a4",17,"a",4,(1,~1,1,~1,0),[]),
      ("19a1",19,"a",1,(0,1,1,~9,~15),[]),
      ("19a2",19,"a",2,(0,1,1,~769,~8470),[]),
      ("19a3",19,"a",3,(0,1,1,1,0),[]),
      ("20a1",20,"a",1,(0,1,0,4,4),[]),
      ("20a2",20,"a",2,(0,1,0,~1,0),[]),
      ("20a3",20,"a",3,(0,1,0,~36,~140),[]),
      ("20a4",20,"a",4,(0,1,0,~41,~116),[]),
      ("21a1",21,"a",1,(1,0,0,~4,~1),[]),
      ("21a2",21,"a",2,(1,0,0,~49,~136),[]),
      ("21a3",21,"a",3,(1,0,0,~39,90),[]),
      ("21a4",21,"a",4,(1,0,0,1,0),[]),
      ("21a5",21,"a",5,(1,0,0,~784,~8515),[]),
      ("21a6",21,"a",6,(1,0,0,~34,~217),[]),
      ("24a1",24,"a",1,(0,~1,0,~4,4),[]),
      ("24a2",24,"a",2,(0,~1,0,~24,~36),[]),
      ("24a3",24,"a",3,(0,~1,0,~64,220),[]),
      ("24a4",24,"a",4,(0,~1,0,1,0),[]),
      ("24a5",24,"a",5,(0,~1,0,~384,~2772),[]),
      ("24a6",24,"a",6,(0,~1,0,16,~180),[]),
      ("26a1",26,"a",1,(1,0,1,~5,~8),[]),
      ("26a2",26,"a",2,(1,0,1,~460,~3830),[]),
      ("26a3",26,"a",3,(1,0,1,0,0),[]),
      ("26b1",26,"b",1,(1,~1,1,~3,3),[]),
      ("26b2",26,"b",2,(1,~1,1,~213,~1257),[]),
      ("27a1",27,"a",1,(0,0,1,0,~7),[]),
      ("27a2",27,"a",2,(0,0,1,~270,~1708),[]),
      ("27a3",27,"a",3,(0,0,1,0,0),[]),
      ("27a4",27,"a",4,(0,0,1,~30,63),[]),
      ("30a1",30,"a",1,(1,0,1,1,2),[]),
      ("30a2",30,"a",2,(1,0,1,~19,26),[]),
      ("30a3",30,"a",3,(1,0,1,~14,~64),[]),
      ("30a4",30,"a",4,(1,0,1,~69,~194),[]),
      ("30a5",30,"a",5,(1,0,1,~289,1862),[]),
      ("30a6",30,"a",6,(1,0,1,~334,~2368),[]),
      ("30a7",30,"a",7,(1,0,1,~5334,~150368),[]),
      ("30a8",30,"a",8,(1,0,1,~454,~544),[]),
      ("32a1",32,"a",1,(0,0,0,4,0),[]),
      ("32a2",32,"a",2,(0,0,0,~1,0),[]),
      ("32a3",32,"a",3,(0,0,0,~11,~14),[]),
      ("32a4",32,"a",4,(0,0,0,~11,14),[]),
      ("33a1",33,"a",1,(1,1,0,~11,0),[]),
      ("33a2",33,"a",2,(1,1,0,~6,~9),[]),
      ("33a3",33,"a",3,(1,1,0,~146,621),[]),
      ("33a4",33,"a",4,(1,1,0,44,55),[]),
      ("34a1",34,"a",1,(1,0,0,~3,1),[]),
      ("34a2",34,"a",2,(1,0,0,~43,105),[]),
      ("34a3",34,"a",3,(1,0,0,~103,~411),[]),
      ("34a4",34,"a",4,(1,0,0,~113,~329),[]),
      ("35a1",35,"a",1,(0,1,1,9,1),[]),
      ("35a2",35,"a",2,(0,1,1,~131,~650),[]),
      ("35a3",35,"a",3,(0,1,1,~1,0),[]),
      ("36a1",36,"a",1,(0,0,0,0,1),[]),
      ("36a2",36,"a",2,(0,0,0,~15,22),[]),
      ("36a3",36,"a",3,(0,0,0,0,~27),[]),
      ("36a4",36,"a",4,(0,0,0,~135,~594),[]),
      ("37a1",37,"a",1,(0,0,1,~1,0),[(0,0)]),
      ("37b1",37,"b",1,(0,1,1,~23,~50),[]),
      ("37b2",37,"b",2,(0,1,1,~1873,~31833),[]),
      ("37b3",37,"b",3,(0,1,1,~3,1),[]),
      ("38a1",38,"a",1,(1,0,1,9,90),[]),
      ("38a2",38,"a",2,(1,0,1,~86,~2456),[]),
      ("38a3",38,"a",3,(1,0,1,~16,22),[]),
      ("38b1",38,"b",1,(1,1,1,0,1),[]),
      ("38b2",38,"b",2,(1,1,1,~70,~279),[]),
      ("39a1",39,"a",1,(1,1,0,~4,~5),[]),
      ("39a2",39,"a",2,(1,1,0,~69,~252),[]),
      ("39a3",39,"a",3,(1,1,0,~19,22),[]),
      ("39a4",39,"a",4,(1,1,0,1,0),[]),
      ("40a1",40,"a",1,(0,0,0,~7,~6),[]),
      ("40a2",40,"a",2,(0,0,0,~107,~426),[]),
      ("40a3",40,"a",3,(0,0,0,~2,1),[]),
      ("40a4",40,"a",4,(0,0,0,13,~34),[]),
      ("42a1",42,"a",1,(1,1,1,~4,5),[]),
      ("42a2",42,"a",2,(1,1,1,~84,261),[]),
      ("42a3",42,"a",3,(1,1,1,~104,101),[]),
      ("42a4",42,"a",4,(1,1,1,~1344,18405),[]),
      ("42a5",42,"a",5,(1,1,1,~914,~10915),[]),
      ("42a6",42,"a",6,(1,1,1,386,1277),[]),
      ("43a1",43,"a",1,(0,1,1,0,0),[(0,0)]),
      ("44a1",44,"a",1,(0,1,0,3,~1),[]),
      ("44a2",44,"a",2,(0,1,0,~77,~289),[]),
      ("45a1",45,"a",1,(1,~1,0,0,~5),[]),
      ("45a2",45,"a",2,(1,~1,0,~45,~104),[]),
      ("45a3",45,"a",3,(1,~1,0,~720,~7259),[]),
      ("45a4",45,"a",4,(1,~1,0,~90,175),[]),
      ("45a5",45,"a",5,(1,~1,0,~1215,16600),[]),
      ("45a6",45,"a",6,(1,~1,0,315,1066),[]),
      ("45a7",45,"a",7,(1,~1,0,~19440,1048135),[]),
      ("45a8",45,"a",8,(1,~1,0,~990,22765),[]),
      ("46a1",46,"a",1,(1,~1,0,~10,~12),[]),
      ("46a2",46,"a",2,(1,~1,0,~170,~812),[]),
      ("48a1",48,"a",1,(0,1,0,~4,~4),[]),
      ("48a2",48,"a",2,(0,1,0,~64,~220),[]),
      ("48a3",48,"a",3,(0,1,0,~24,36),[]),
      ("48a4",48,"a",4,(0,1,0,1,0),[]),
      ("48a5",48,"a",5,(0,1,0,~384,2772),[]),
      ("48a6",48,"a",6,(0,1,0,16,180),[]),
      ("49a1",49,"a",1,(1,~1,0,~2,~1),[]),
      ("49a2",49,"a",2,(1,~1,0,~37,~78),[]),
      ("49a3",49,"a",3,(1,~1,0,~107,552),[]),
      ("49a4",49,"a",4,(1,~1,0,~1822,30393),[]),
      ("50a1",50,"a",1,(1,0,1,~1,~2),[]),
      ("50a2",50,"a",2,(1,0,1,~126,~552),[]),
      ("50a3",50,"a",3,(1,0,1,~76,298),[]),
      ("50a4",50,"a",4,(1,0,1,549,~2202),[]),
      ("50b1",50,"b",1,(1,1,1,~3,1),[]),
      ("50b2",50,"b",2,(1,1,1,22,~9),[]),
      ("50b3",50,"b",3,(1,1,1,~13,~219),[]),
      ("50b4",50,"b",4,(1,1,1,~3138,~68969),[]),
      ("51a1",51,"a",1,(0,1,1,1,~1),[]),
      ("51a2",51,"a",2,(0,1,1,~59,~196),[]),
      ("52a1",52,"a",1,(0,0,0,1,~10),[]),
      ("52a2",52,"a",2,(0,0,0,~4,~3),[]),
      ("53a1",53,"a",1,(1,~1,1,0,0),[(0,0)]),
      ("54a1",54,"a",1,(1,~1,0,12,8),[]),
      ("54a2",54,"a",2,(1,~1,0,~123,~667),[]),
      ("54a3",54,"a",3,(1,~1,0,~3,3),[]),
      ("54b1",54,"b",1,(1,~1,1,1,~1),[]),
      ("54b2",54,"b",2,(1,~1,1,~29,~53),[]),
      ("54b3",54,"b",3,(1,~1,1,~14,29),[]),
      ("55a1",55,"a",1,(1,~1,0,~4,3),[]),
      ("55a2",55,"a",2,(1,~1,0,~29,~52),[]),
      ("55a3",55,"a",3,(1,~1,0,~59,190),[]),
      ("55a4",55,"a",4,(1,~1,0,1,0),[]),
      ("56a1",56,"a",1,(0,0,0,1,2),[]),
      ("56a2",56,"a",2,(0,0,0,~19,30),[]),
      ("56a3",56,"a",3,(0,0,0,~59,~138),[]),
      ("56a4",56,"a",4,(0,0,0,~299,1990),[]),
      ("56b1",56,"b",1,(0,~1,0,0,~4),[]),
      ("56b2",56,"b",2,(0,~1,0,~40,~84),[]),
      ("57a1",57,"a",1,(0,~1,1,~2,2),[(2,1)]),
      ("57b1",57,"b",1,(1,0,1,~7,5),[]),
      ("57b2",57,"b",2,(1,0,1,~2,~1),[]),
      ("57b3",57,"b",3,(1,0,1,~102,385),[]),
      ("57b4",57,"b",4,(1,0,1,8,29),[]),
      ("57c1",57,"c",1,(0,1,1,20,~32),[]),
      ("57c2",57,"c",2,(0,1,1,~4390,~113432),[]),
      ("58a1",58,"a",1,(1,~1,0,~1,1),[(0,1)]),
      ("58b1",58,"b",1,(1,1,1,5,9),[]),
      ("58b2",58,"b",2,(1,1,1,~455,~3951),[]),
      ("61a1",61,"a",1,(1,0,0,~2,1),[(1,0)]),
      ("62a1",62,"a",1,(1,~1,1,~1,1),[]),
      ("62a2",62,"a",2,(1,~1,1,~21,41),[]),
      ("62a3",62,"a",3,(1,~1,1,~31,5),[]),
      ("62a4",62,"a",4,(1,~1,1,~331,2397),[]),
      ("63a1",63,"a",1,(1,~1,0,9,0),[]),
      ("63a2",63,"a",2,(1,~1,0,~36,27),[]),
      ("63a3",63,"a",3,(1,~1,0,~351,~2430),[]),
      ("63a4",63,"a",4,(1,~1,0,~441,3672),[]),
      ("63a5",63,"a",5,(1,~1,0,~7056,229905),[]),
      ("63a6",63,"a",6,(1,~1,0,~306,5859),[]),
      ("64a1",64,"a",1,(0,0,0,~4,0),[]),
      ("64a2",64,"a",2,(0,0,0,~44,~112),[]),
      ("64a3",64,"a",3,(0,0,0,~44,112),[]),
      ("64a4",64,"a",4,(0,0,0,1,0),[]),
      ("65a1",65,"a",1,(1,0,0,~1,0),[(1,0)]),
      ("65a2",65,"a",2,(1,0,0,4,1),[(1,2)]),
      ("66a1",66,"a",1,(1,0,1,~6,4),[]),
      ("66a2",66,"a",2,(1,0,1,4,20),[]),
      ("66a3",66,"a",3,(1,0,1,~81,~284),[]),
      ("66a4",66,"a",4,(1,0,1,~41,~556),[]),
      ("66b1",66,"b",1,(1,1,1,~2,~1),[]),
      ("66b2",66,"b",2,(1,1,1,~22,~49),[]),
      ("66b3",66,"b",3,(1,1,1,~352,~2689),[]),
      ("66b4",66,"b",4,(1,1,1,~12,~81),[]),
      ("66c1",66,"c",1,(1,0,0,~45,81),[]),
      ("66c2",66,"c",2,(1,0,0,115,561),[]),
      ("66c3",66,"c",3,(1,0,0,~10065,~389499),[]),
      ("66c4",66,"c",4,(1,0,0,~10055,~390309),[]),
      ("67a1",67,"a",1,(0,1,1,~12,~21),[]),
      ("69a1",69,"a",1,(1,0,1,~1,~1),[]),
      ("69a2",69,"a",2,(1,0,1,~16,~25),[]),
      ("70a1",70,"a",1,(1,~1,1,2,~3),[]),
      ("70a2",70,"a",2,(1,~1,1,~18,~19),[]),
      ("70a3",70,"a",3,(1,~1,1,~268,~1619),[]),
      ("70a4",70,"a",4,(1,~1,1,~88,317),[]),
      ("72a1",72,"a",1,(0,0,0,6,~7),[]),
      ("72a2",72,"a",2,(0,0,0,~39,~70),[]),
      ("72a3",72,"a",3,(0,0,0,~579,~5362),[]),
      ("72a4",72,"a",4,(0,0,0,~219,1190),[]),
      ("72a5",72,"a",5,(0,0,0,~3459,78302),[]),
      ("72a6",72,"a",6,(0,0,0,141,4718),[]),
      ("73a1",73,"a",1,(1,~1,0,4,~3),[]),
      ("73a2",73,"a",2,(1,~1,0,~1,0),[]),
      ("75a1",75,"a",1,(0,~1,1,~8,~7),[]),
      ("75a2",75,"a",2,(0,~1,1,42,443),[]),
      ("75b1",75,"b",1,(1,0,1,~1,23),[]),
      ("75b2",75,"b",2,(1,0,1,~126,523),[]),
      ("75b3",75,"b",3,(1,0,1,~251,~727),[]),
      ("75b4",75,"b",4,(1,0,1,~2001,34273),[]),
      ("75b5",75,"b",5,(1,0,1,~3376,~75727),[]),
      ("75b6",75,"b",6,(1,0,1,874,~5227),[]),
      ("75b7",75,"b",7,(1,0,1,~54001,~4834477),[]),
      ("75b8",75,"b",8,(1,0,1,~2751,~104477),[]),
      ("75c1",75,"c",1,(0,1,1,2,4),[]),
      ("75c2",75,"c",2,(0,1,1,~208,~1256),[]),
      ("76a1",76,"a",1,(0,~1,0,~21,~31),[]),
      ("77a1",77,"a",1,(0,0,1,2,0),[(2,3)]),
      ("77b1",77,"b",1,(0,1,1,~49,600),[]),
      ("77b2",77,"b",2,(0,1,1,441,~15815),[]),
      ("77b3",77,"b",3,(0,1,1,~89,295),[]),
      ("77c1",77,"c",1,(1,1,0,4,11),[]),
      ("77c2",77,"c",2,(1,1,0,~51,110),[]),
      ("78a1",78,"a",1,(1,1,0,~19,685),[]),
      ("78a2",78,"a",2,(1,1,0,~1299,17325),[]),
      ("78a3",78,"a",3,(1,1,0,~2339,~15747),[]),
      ("78a4",78,"a",4,(1,1,0,~20739,1140957),[]),
      ("79a1",79,"a",1,(1,1,1,~2,0),[(0,0)]),
      ("80a1",80,"a",1,(0,0,0,~7,6),[]),
      ("80a2",80,"a",2,(0,0,0,~2,~1),[]),
      ("80a3",80,"a",3,(0,0,0,~107,426),[]),
      ("80a4",80,"a",4,(0,0,0,13,34),[]),
      ("80b1",80,"b",1,(0,~1,0,4,~4),[]),
      ("80b2",80,"b",2,(0,~1,0,~1,0),[]),
      ("80b3",80,"b",3,(0,~1,0,~36,140),[]),
      ("80b4",80,"b",4,(0,~1,0,~41,116),[]),
      ("82a1",82,"a",1,(1,0,1,~2,0),[(0,0)]),
      ("82a2",82,"a",2,(1,0,1,~12,~16),[(~2,1)]),
      ("83a1",83,"a",1,(1,1,1,1,0),[(0,0)]),
      ("84a1",84,"a",1,(0,1,0,7,0),[]),
      ("84a2",84,"a",2,(0,1,0,~28,~28),[]),
      ("84a3",84,"a",3,(0,1,0,~113,~516),[]),
      ("84a4",84,"a",4,(0,1,0,~1828,~30700),[]),
      ("84b1",84,"b",1,(0,~1,0,~1,~2),[]),
      ("84b2",84,"b",2,(0,~1,0,~36,~72),[]),
      ("85a1",85,"a",1,(1,1,0,~8,~13),[]),
      ("85a2",85,"a",2,(1,1,0,~3,~22),[]),
      ("88a1",88,"a",1,(0,0,0,~4,4),[(2,2)]),
      ("89a1",89,"a",1,(1,1,1,~1,0),[(0,0)]),
      ("89b1",89,"b",1,(1,1,0,4,5),[]),
      ("89b2",89,"b",2,(1,1,0,~1,0),[]),
      ("90a1",90,"a",1,(1,~1,0,6,0),[]),
      ("90a2",90,"a",2,(1,~1,0,~24,18),[]),
      ("90a3",90,"a",3,(1,~1,0,~69,~235),[]),
      ("90a4",90,"a",4,(1,~1,0,~1149,~14707),[]),
      ("90b1",90,"b",1,(1,~1,1,~8,11),[]),
      ("90b2",90,"b",2,(1,~1,1,~128,587),[]),
      ("90b3",90,"b",3,(1,~1,1,52,~53),[]),
      ("90b4",90,"b",4,(1,~1,1,~218,~269),[]),
      ("90c1",90,"c",1,(1,~1,1,13,~61),[]),
      ("90c2",90,"c",2,(1,~1,1,~167,~709),[]),
      ("90c3",90,"c",3,(1,~1,1,~122,1721),[]),
      ("90c4",90,"c",4,(1,~1,1,~2597,~50281),[]),
      ("90c5",90,"c",5,(1,~1,1,~617,5231),[]),
      ("90c6",90,"c",6,(1,~1,1,~3002,63929),[]),
      ("90c7",90,"c",7,(1,~1,1,~4082,14681),[]),
      ("90c8",90,"c",8,(1,~1,1,~48002,4059929),[]),
      ("91a1",91,"a",1,(0,0,1,1,0),[(0,0)]),
      ("91b1",91,"b",1,(0,1,1,~7,5),[(3,4)]),
      ("91b2",91,"b",2,(0,1,1,13,42),[(~2,3)]),
      ("91b3",91,"b",3,(0,1,1,~117,~1245),[(15,24)]),
      ("92a1",92,"a",1,(0,1,0,2,1),[]),
      ("92a2",92,"a",2,(0,1,0,~18,~43),[]),
      ("92b1",92,"b",1,(0,0,0,~1,1),[(1,1)]),
      ("94a1",94,"a",1,(1,~1,1,0,~1),[]),
      ("94a2",94,"a",2,(1,~1,1,~10,~9),[]),
      ("96a1",96,"a",1,(0,1,0,~2,0),[]),
      ("96a2",96,"a",2,(0,1,0,~17,~33),[]),
      ("96a3",96,"a",3,(0,1,0,~32,60),[]),
      ("96a4",96,"a",4,(0,1,0,8,8),[]),
      ("96b1",96,"b",1,(0,~1,0,~2,0),[]),
      ("96b2",96,"b",2,(0,~1,0,~32,~60),[]),
      ("96b3",96,"b",3,(0,~1,0,~17,33),[]),
      ("96b4",96,"b",4,(0,~1,0,8,~8),[]),
      ("98a1",98,"a",1,(1,1,0,~25,~111),[]),
      ("98a2",98,"a",2,(1,1,0,~515,~4717),[]),
      ("98a3",98,"a",3,(1,1,0,220,2192),[]),
      ("98a4",98,"a",4,(1,1,0,~1740,22184),[]),
      ("98a5",98,"a",5,(1,1,0,~8355,291341),[]),
      ("98a6",98,"a",6,(1,1,0,~133795,18781197),[]),
      ("99a1",99,"a",1,(1,~1,1,~2,0),[(0,0)]),
      ("99a2",99,"a",2,(1,~1,1,~17,30),[(0,5)]),
      ("99b1",99,"b",1,(1,~1,1,~59,186),[]),
      ("99b2",99,"b",2,(1,~1,1,~104,~102),[]),
      ("99b3",99,"b",3,(1,~1,1,~1319,~18084),[]),
      ("99b4",99,"b",4,(1,~1,1,391,~1092),[]),
      ("99c1",99,"c",1,(1,~1,0,~15,8),[]),
      ("99c2",99,"c",2,(1,~1,0,~150,~667),[]),
      ("99d1",99,"d",1,(0,0,1,~3,~5),[]),
      ("99d2",99,"d",2,(0,0,1,~93,625),[]),
      ("99d3",99,"d",3,(0,0,1,~70383,7187035),[]),
      ("100a1",100,"a",1,(0,~1,0,~33,62),[]),
      ("100a2",100,"a",2,(0,~1,0,92,312),[]),
      ("100a3",100,"a",3,(0,~1,0,~1033,~12438),[]),
      ("100a4",100,"a",4,(0,~1,0,~908,~15688),[])
    ]

    val builtinEntries : entry list = List.map mk builtinRaw

    fun isoStrToInt (s : string) : int =
      let
        val n = String.size s
        fun validLower c = Char.>= (c, #"a") andalso Char.<= (c, #"z")
        fun loop (i, acc) =
          if i >= n then acc
          else
            let val c = String.sub (s, i) in
              if not (validLower c) then
                MathError.raiseError (MathError.Domain, "EllDb.convertName", "invalid isogeny class letters")
              else
                let val d = Char.ord c - Char.ord #"a" in
                  loop (i + 1, acc * 26 + d + 1)
                end
            end
      in
        if n = 0 then
          MathError.raiseError (MathError.Domain, "EllDb.convertName", "empty isogeny class")
        else
          loop (0, 0) - 1
      end

    fun intToIsoStr (k : int) : string =
      if k < 0 then
        MathError.raiseError (MathError.Domain, "EllDb.formatName", "isoClass must be >= 0")
      else
        let
          fun go (n, acc) =
            let
              val rem = n mod 26
              val ch = Char.chr (Char.ord #"a" + rem)
              val q = n div 26 - 1
            in
              if q < 0 then String.implode (ch :: acc)
              else go (q, ch :: acc)
            end
        in
          go (k, [])
        end

    fun splitName (s : string) : {cond : int, iso : string, num : int} =
      let
        val cs = String.explode s
        fun takeDigits ([], acc) = (List.rev acc, [])
          | takeDigits (c :: rest, acc) =
              if Char.isDigit c then takeDigits (rest, c :: acc)
              else (List.rev acc, c :: rest)
        fun takeAlpha ([], acc) = (List.rev acc, [])
          | takeAlpha (c :: rest, acc) =
              if Char.>= (c, #"a") andalso Char.<= (c, #"z") then takeAlpha (rest, c :: acc)
              else (List.rev acc, c :: rest)
        val (d1, r1) = takeDigits (cs, [])
        val (al, r2) = takeAlpha (r1, [])
        val (d2, r3) = takeDigits (r2, [])
      in
        if List.null d1 orelse List.null al orelse List.null d2 orelse not (List.null r3) then
          MathError.raiseError (MathError.Domain, "EllDb.convertName", "malformed Cremona label: " ^ s)
        else
          case (Int.fromString (String.implode d1), Int.fromString (String.implode d2)) of
            (SOME c, SOME n) =>
              if c >= 1 andalso n >= 1 then {cond = c, iso = String.implode al, num = n}
              else MathError.raiseError (MathError.Domain, "EllDb.convertName",
                "conductor and curveNum must be >= 1: " ^ s)
          | _ => MathError.raiseError (MathError.Domain, "EllDb.convertName", "malformed Cremona label: " ^ s)
      end

    fun candidateRoots (cfg : MathData.config) : string list =
      let
        fun envOpt name =
          case OS.Process.getEnv name of
            SOME s => if String.size s > 0 then SOME s else NONE
          | NONE => NONE
        val raw =
          List.mapPartial (fn x => x) [
            case #dataDir cfg of SOME d => if String.size d > 0 then SOME d else NONE | NONE => NONE,
            envOpt "RUNE_PARI_DATA",
            envOpt "RUNE_MATH_DATA",
            envOpt "PARI_DATADIR",
            SOME "/home/ruud/math/pari/pari-2.19.1/data",
            SOME "/usr/share/pari"
          ]
        fun dedup ([], acc) = List.rev acc
          | dedup (x :: xs, acc) =
              if List.exists (fn y => y = x) acc then dedup (xs, acc) else dedup (xs, x :: acc)
      in
        dedup (raw, [])
      end

    fun readGzBounded (maxB : int, path : string) : string option =
      if maxB < 0 then NONE
      else
        let
          val ins = BinIO.openIn path
          fun readLoop (total, chunks) =
            let
              val chunk = BinIO.inputN (ins, 65536)
              val len = Word8Vector.length chunk
            in
              if len = 0 then
                let
                  val () = BinIO.closeIn ins
                  val raw = Word8Vector.concat (List.rev chunks)
                  val decomp = Gzip.decompress raw
                in
                  if Word8Vector.length decomp > maxB then NONE
                  else SOME (Byte.bytesToString decomp)
                end
              else if total + len > maxB then
                (BinIO.closeIn ins; NONE)
              else readLoop (total + len, chunk :: chunks)
            end
        in
          readLoop (0, [])
          handle _ => ((BinIO.closeIn ins handle _ => ()); NONE)
        end
        handle IO.Io _ => NONE
             | OS.SysErr _ => NONE

    fun loadEllDataFile (cfg : MathData.config, fileName : string) : MathData.datum option =
      let
        val bdg = #budget cfg
        val maxB = #maxDataBytes bdg
        fun tryRoots [] = NONE
          | tryRoots (root :: rest) =
              let
                val plain =
                  SOME (MathData.loadPackageFile ({dataDir = SOME root, budget = bdg}, MathData.EllData, fileName))
                  handle MathError.Error _ => NONE
              in
                case plain of
                  SOME d => SOME d
                | NONE =>
                    let
                      val gzPath = OS.Path.concat (OS.Path.concat (root, "elldata"), fileName ^ ".gz")
                    in
                      case readGzBounded (maxB, gzPath) of
                        SOME text =>
                          (SOME (MathData.parseDatum (bdg, text)) handle MathError.Error _ => tryRoots rest)
                      | NONE => tryRoots rest
                    end
              end
      in
        tryRoots (candidateRoots cfg)
      end

    fun parseEllDataDatum (cond : int, datum : MathData.datum) : entry list =
      let
        fun parseRat (MathData.DInt z) = Rational.fromIntInf z
          | parseRat (MathData.DRat q) = q
          | parseRat (MathData.DNeg d) = Rational.~ (parseRat d)
          | parseRat _ = Rational.zero
        fun parsePt (MathData.DVec v) =
              if Vector.length v = 2 then
                SOME (Ell.Affine (parseRat (Vector.sub (v, 0)), parseRat (Vector.sub (v, 1))))
              else NONE
          | parsePt _ = NONE
        fun parseEntry d =
          case d of
            MathData.DVec v =>
              if Vector.length v < 3 then NONE
              else
                (case (Vector.sub (v, 0), Vector.sub (v, 1), Vector.sub (v, 2)) of
                   (MathData.DStr nm, MathData.DVec wVec, MathData.DVec gVec) =>
                     if Vector.length wVec <> 5 then NONE
                     else
                       let
                         val {cond = cParsed, iso, num} = splitName nm
                         val w = {
                           a1 = parseRat (Vector.sub (wVec, 0)),
                           a2 = parseRat (Vector.sub (wVec, 1)),
                           a3 = parseRat (Vector.sub (wVec, 2)),
                           a4 = parseRat (Vector.sub (wVec, 3)),
                           a6 = parseRat (Vector.sub (wVec, 4))
                         }
                         val gs = List.mapPartial parsePt (Vector.foldr op:: [] gVec)
                       in
                         if cParsed = cond then
                           SOME {name = nm, conductor = cond, isoClass = iso, curveNum = num, model = w, generators = gs}
                         else NONE
                       end
                 | _ => NONE)
          | _ => NONE
      in
        case datum of
          MathData.DVec outer =>
            let
              val len = Vector.length outer
              fun find i =
                if i >= len then []
                else
                  case Vector.sub (outer, i) of
                    MathData.DVec grp =>
                      if Vector.length grp >= 2 then
                        (case Vector.sub (grp, 0) of
                           MathData.DInt n =>
                             if n = IntInf.fromInt cond then
                               let
                                 fun collect (j, acc) =
                                   if j >= Vector.length grp then List.rev acc
                                   else
                                     case parseEntry (Vector.sub (grp, j)) of
                                       SOME e => collect (j + 1, e :: acc)
                                     | NONE => collect (j + 1, acc)
                               in
                                 collect (1, [])
                               end
                             else find (i + 1)
                         | _ => find (i + 1))
                      else find (i + 1)
                  | _ => find (i + 1)
            in
              find 0
            end
        | _ => []
      end
  in
    fun convertName (label : string) : {conductor : int, isoClass : int, curveNum : int} =
      let val {cond, iso, num} = splitName label
      in {conductor = cond, isoClass = isoStrToInt iso, curveNum = num} end

    fun formatName ({conductor, isoClass, curveNum} : {conductor : int, isoClass : int, curveNum : int}) : string =
      if conductor < 1 orelse curveNum < 1 then
        MathError.raiseError (MathError.Domain, "EllDb.formatName", "conductor and curveNum must be >= 1")
      else
        Int.toString conductor ^ intToIsoStr isoClass ^ Int.toString curveNum

    fun searchByConductor (cfg : MathData.config, conductor : int) : entry list =
      if conductor < 1 then []
      else
        let
          val fileName = "ell" ^ Int.toString (conductor div 1000)
        in
          case loadEllDataFile (cfg, fileName) of
            SOME datum => parseEllDataDatum (conductor, datum)
          | NONE => List.filter (fn e => #conductor e = conductor) builtinEntries
        end

    fun searchByName (cfg : MathData.config, pattern : string) : entry list =
      let
        val cs = String.explode pattern
        fun takeDigits ([], acc) = (List.rev acc, [])
          | takeDigits (c :: rest, acc) =
              if Char.isDigit c then takeDigits (rest, c :: acc)
              else (List.rev acc, c :: rest)
        fun takeAlpha ([], acc) = (List.rev acc, [])
          | takeAlpha (c :: rest, acc) =
              if Char.>= (c, #"a") andalso Char.<= (c, #"z") then takeAlpha (rest, c :: acc)
              else (List.rev acc, c :: rest)
        val (d1, r1) = takeDigits (cs, [])
        val (al, r2) = takeAlpha (r1, [])
        val (d2, r3) = takeDigits (r2, [])
      in
        if List.null d1 orelse not (List.null r3) then []
        else
          case Int.fromString (String.implode d1) of
            NONE => []
          | SOME cond =>
              let val byC = searchByConductor (cfg, cond) in
                if List.null al andalso List.null d2 then byC
                else if List.null d2 then
                  let val iso = String.implode al
                  in List.filter (fn e => #isoClass e = iso) byC end
                else
                  List.filter (fn e => #name e = pattern) byC
              end
      end

    fun identify (cfg : MathData.config, e : Ell.curve_q) : (entry * Rational.t Ell.change) option =
      let
        val (eMin, _) = Ell.minimalModel e
        val gr = Ell.globalRed eMin
        val cond = IntInf.toInt (#conductor gr)
        val cands = searchByConductor (cfg, cond)
        fun tryCands [] = NONE
          | tryCands (ent :: rest) =
              let
                val eCand = Ell.initQ {model = #model ent, prec = 128}
              in
                case Ell.isIsomQ (e, eCand) of
                  SOME ch => SOME (ent, ch)
                | NONE => tryCands rest
              end
      in
        tryCands cands
      end

    fun forEll (cfg : MathData.config, lo : int, hi : int, optimalOnly : bool) : entry MathIter.stream =
      let
        val loC = Int.max (1, lo)
        fun lookupWithCache (c, cache) =
          let
            val fName = "ell" ^ Int.toString (c div 1000)
            val (datumOpt, cache') =
              case cache of
                SOME (cf, dOpt) =>
                  if cf = fName then (dOpt, cache)
                  else let val dNew = loadEllDataFile (cfg, fName) in (dNew, SOME (fName, dNew)) end
              | NONE =>
                  let val dOpt = loadEllDataFile (cfg, fName)
                  in (dOpt, SOME (fName, dOpt)) end
            val es =
              case datumOpt of
                SOME d => parseEllDataDatum (c, d)
              | NONE => List.filter (fn e => #conductor e = c) builtinEntries
          in
            (es, cache')
          end
        fun step (c, [], cache) =
              if c > hi then MathIter.Nil
              else
                let
                  val (es, cache') = lookupWithCache (c, cache)
                  val filt = if optimalOnly then List.filter (fn e => #curveNum e = 1) es else es
                in
                  step (c + 1, filt, cache')
                end
          | step (c, ent :: rest, cache) =
              MathIter.Cons (ent, fn () => step (c, rest, cache))
      in
        step (loC, [], NONE)
      end
  end
end
