(* Internal icosahedral gnomonic FaceIJK and base-cell tables for H3 v4
   (docs/plans/lib/gis.md, M8). Not exported from lib/gis. *)
structure H3Tables =
struct
  type vec3 = {x : real, y : real, z : real}
  type face_info = {center : vec3, iHat : vec3, jHat : vec3}
  type face_nbr = {face : int, trans : int * int * int, mapI : int, mapJ : int, mapK : int, ccwRot60 : int}
  type base_cell_info = {homeFace : int, homeI : int, homeJ : int, homeK : int, isPentagon : bool}
  type pent_sector = {leadDigit : int, face : int, i : int, j : int, k : int, ccwRot60 : int}

  val faceInfos : face_info vector = Vector.fromList [
    {center = {x = ~0.21392402336558966, y = 0.14781699138953677, z = 0.96560170323152617}, iHat = {x = 0.972137271738582, y = ~0.064768425004933156, z = 0.22528687493737085}, jHat = {x = 0.095841729553179822, y = 0.98689168006368655, z = ~0.12984288466192198}},
    {center = {x = 0.10926195613382897, y = ~0.48119537182191413, z = 0.86977746526279875}, iHat = {x = 0.54908133223012978, y = 0.75861944811080284, z = 0.3507224309114641}, jHat = {x = ~0.82859611122560495, y = 0.4392579505088447, z = 0.34710364068470134}},
    {center = {x = 0.21993045284808446, y = 0.65836898246962894, z = 0.71984781643896234}, iHat = {x = 0.4042143892892413, y = ~0.73308965784074021, z = 0.54698288918253379}, jHat = {x = 0.88782955763004545, y = 0.17067465098500081, z = ~0.42735095660310157}},
    {center = {x = ~0.80754106724762542, y = 0.15335523032879059, z = 0.56952576591350978}, iHat = {x = ~0.58197232544582489, y = ~0.05026912722414878, z = ~0.81165339108716927}, jHat = {x = ~0.095841729553179794, y = ~0.98689168006368677, z = 0.12984288466192212}},
    {center = {x = 0.74285635236557057, y = ~0.35939440055039262, z = 0.5648009424595033}, iHat = {x = ~0.28030449997795409, y = 0.59917990678500666, z = 0.7499418821463566}, jHat = {x = ~0.6079422892365921, y = ~0.71541533682060132, z = 0.3443647322238983}},
    {center = {x = 0.81125324481883654, y = 0.34489510276960811, z = 0.47213932356503663}, iHat = {x = ~0.36983719456171482, y = ~0.32274702202076522, z = 0.87123751600550803}, jHat = {x = 0.45286711327897189, y = ~0.88140894473693021, z = ~0.13427453164357611}},
    {center = {x = ~0.28461516773013906, y = ~0.86440815269123084, z = 0.41447889193405058}, iHat = {x = ~0.48210236543679125, y = ~0.24464463712843415, z = ~0.84126470909253481}, jHat = {x = 0.82859611122560506, y = ~0.43925795050884442, z = ~0.34710364068470112}},
    {center = {x = ~0.85123059716854244, y = ~0.47223431298038332, z = 0.22891313655627527}, iHat = {x = 0.26517512732995419, y = ~0.010631358411612075, z = 0.96414165248881689}, jHat = {x = ~0.45286711327897183, y = 0.88140894473693043, z = 0.13427453164357595}},
    {center = {x = ~0.10554977856261777, y = 0.97944570492031269, z = 0.1718876242157476}, iHat = {x = ~0.44790391921015821, y = 0.10750011453156658, z = ~0.88759551853976826}, jHat = {x = ~0.88782955763004556, y = ~0.17067465098500068, z = 0.4273509566031013}},
    {center = {x = ~0.74056210045428705, y = 0.66733004131115981, z = 0.078983487732438865}, iHat = {x = 0.28631092946044917, y = 0.20700606707415886, z = 0.9355076375241318}, jHat = {x = 0.6079422892365921, y = 0.71541533682060143, z = ~0.34436473222389824}},
    {center = {x = 0.74056210045428705, y = ~0.66733004131115981, z = ~0.078983487732438865}, iHat = {x = ~0.28631092946044917, y = ~0.20700606707415886, z = ~0.9355076375241318}, jHat = {x = 0.6079422892365921, y = 0.71541533682060143, z = ~0.34436473222389824}},
    {center = {x = 0.10554977856261773, y = ~0.97944570492031269, z = ~0.17188762421574758}, iHat = {x = 0.44790391921015837, y = ~0.10750011453156685, z = 0.88759551853976815}, jHat = {x = ~0.88782955763004556, y = ~0.17067465098500065, z = 0.42735095660310141}},
    {center = {x = 0.85123059716854244, y = 0.47223431298038326, z = ~0.22891313655627524}, iHat = {x = ~0.26517512732995419, y = 0.010631358411612148, z = ~0.96414165248881689}, jHat = {x = ~0.45286711327897178, y = 0.88140894473693043, z = 0.134274531643576}},
    {center = {x = 0.28461516773013917, y = 0.86440815269123084, z = ~0.41447889193405052}, iHat = {x = 0.48210236543679114, y = 0.24464463712843418, z = 0.84126470909253492}, jHat = {x = 0.82859611122560517, y = ~0.43925795050884442, z = ~0.34710364068470101}},
    {center = {x = ~0.81125324481883654, y = ~0.34489510276960811, z = ~0.47213932356503663}, iHat = {x = 0.36983719456171482, y = 0.32274702202076522, z = ~0.87123751600550803}, jHat = {x = 0.45286711327897189, y = ~0.88140894473693021, z = ~0.13427453164357611}},
    {center = {x = ~0.74285635236557057, y = 0.35939440055039268, z = ~0.5648009424595033}, iHat = {x = 0.28030449997795409, y = ~0.59917990678500666, z = ~0.7499418821463566}, jHat = {x = ~0.60794228923659221, y = ~0.71541533682060132, z = 0.3443647322238983}},
    {center = {x = 0.80754106724762542, y = ~0.15335523032879059, z = ~0.56952576591350978}, iHat = {x = 0.58197232544582489, y = 0.05026912722414878, z = 0.81165339108716927}, jHat = {x = ~0.095841729553179794, y = ~0.98689168006368677, z = 0.12984288466192212}},
    {center = {x = ~0.21993045284808446, y = ~0.65836898246962894, z = ~0.71984781643896234}, iHat = {x = ~0.4042143892892413, y = 0.73308965784074021, z = ~0.54698288918253379}, jHat = {x = 0.88782955763004545, y = 0.17067465098500081, z = ~0.42735095660310157}},
    {center = {x = ~0.10926195613382896, y = 0.48119537182191402, z = ~0.86977746526279875}, iHat = {x = ~0.54908133223012978, y = ~0.75861944811080284, z = ~0.35072243091146416}, jHat = {x = ~0.82859611122560495, y = 0.4392579505088447, z = 0.34710364068470129}},
    {center = {x = 0.21392402336558966, y = ~0.1478169913895368, z = ~0.96560170323152617}, iHat = {x = ~0.972137271738582, y = 0.064768425004933197, z = ~0.22528687493737085}, jHat = {x = 0.095841729553179877, y = 0.98689168006368655, z = ~0.12984288466192198}}
  ]

  (* Adjacent faces across (0=IJ, 1=JK, 2=KI) edges *)
  val faceNeighbors : face_nbr vector vector = Vector.fromList [
    Vector.fromList [{face = 2, trans = (1, 0, 1), mapI = 2, mapJ = 0, mapK = 1, ccwRot60 = 1}, {face = 3, trans = (0, 1, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 1, trans = (1, 1, 0), mapI = 1, mapJ = 2, mapK = 0, ccwRot60 = 5}],
    Vector.fromList [{face = 0, trans = (1, 0, 1), mapI = 2, mapJ = 0, mapK = 1, ccwRot60 = 1}, {face = 6, trans = (0, 1, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 4, trans = (1, 1, 0), mapI = 1, mapJ = 2, mapK = 0, ccwRot60 = 5}],
    Vector.fromList [{face = 5, trans = (1, 0, 1), mapI = 2, mapJ = 0, mapK = 1, ccwRot60 = 1}, {face = 8, trans = (0, 1, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 0, trans = (1, 1, 0), mapI = 1, mapJ = 2, mapK = 0, ccwRot60 = 5}],
    Vector.fromList [{face = 7, trans = (1, 1, 0), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 0, trans = (0, 1, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 9, trans = (1, 0, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}],
    Vector.fromList [{face = 1, trans = (1, 0, 1), mapI = 2, mapJ = 0, mapK = 1, ccwRot60 = 1}, {face = 10, trans = (0, 1, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 5, trans = (1, 1, 0), mapI = 1, mapJ = 2, mapK = 0, ccwRot60 = 5}],
    Vector.fromList [{face = 4, trans = (1, 0, 1), mapI = 2, mapJ = 0, mapK = 1, ccwRot60 = 1}, {face = 12, trans = (0, 1, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 2, trans = (1, 1, 0), mapI = 1, mapJ = 2, mapK = 0, ccwRot60 = 5}],
    Vector.fromList [{face = 11, trans = (1, 1, 0), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 1, trans = (0, 1, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 7, trans = (1, 0, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}],
    Vector.fromList [{face = 3, trans = (1, 1, 0), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 14, trans = (0, 1, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 6, trans = (1, 0, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}],
    Vector.fromList [{face = 9, trans = (1, 1, 0), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 2, trans = (0, 1, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 13, trans = (1, 0, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}],
    Vector.fromList [{face = 8, trans = (1, 1, 0), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 15, trans = (0, 1, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 3, trans = (1, 0, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}],
    Vector.fromList [{face = 16, trans = (1, 1, 0), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 4, trans = (0, 1, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 11, trans = (1, 0, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}],
    Vector.fromList [{face = 6, trans = (1, 1, 0), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 17, trans = (0, 1, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 10, trans = (1, 0, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}],
    Vector.fromList [{face = 13, trans = (1, 1, 0), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 5, trans = (0, 1, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 16, trans = (1, 0, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}],
    Vector.fromList [{face = 12, trans = (1, 1, 0), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 18, trans = (0, 1, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 8, trans = (1, 0, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}],
    Vector.fromList [{face = 17, trans = (1, 0, 1), mapI = 2, mapJ = 0, mapK = 1, ccwRot60 = 1}, {face = 7, trans = (0, 1, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 15, trans = (1, 1, 0), mapI = 1, mapJ = 2, mapK = 0, ccwRot60 = 5}],
    Vector.fromList [{face = 14, trans = (1, 0, 1), mapI = 2, mapJ = 0, mapK = 1, ccwRot60 = 1}, {face = 9, trans = (0, 1, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 18, trans = (1, 1, 0), mapI = 1, mapJ = 2, mapK = 0, ccwRot60 = 5}],
    Vector.fromList [{face = 10, trans = (1, 1, 0), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 19, trans = (0, 1, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 12, trans = (1, 0, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}],
    Vector.fromList [{face = 19, trans = (1, 0, 1), mapI = 2, mapJ = 0, mapK = 1, ccwRot60 = 1}, {face = 11, trans = (0, 1, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 14, trans = (1, 1, 0), mapI = 1, mapJ = 2, mapK = 0, ccwRot60 = 5}],
    Vector.fromList [{face = 15, trans = (1, 0, 1), mapI = 2, mapJ = 0, mapK = 1, ccwRot60 = 1}, {face = 13, trans = (0, 1, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 19, trans = (1, 1, 0), mapI = 1, mapJ = 2, mapK = 0, ccwRot60 = 5}],
    Vector.fromList [{face = 18, trans = (1, 0, 1), mapI = 2, mapJ = 0, mapK = 1, ccwRot60 = 1}, {face = 16, trans = (0, 1, 1), mapI = 0, mapJ = 1, mapK = 2, ccwRot60 = 3}, {face = 17, trans = (1, 1, 0), mapI = 1, mapJ = 2, mapK = 0, ccwRot60 = 5}]
  ]

  val baseCells : base_cell_info vector = Vector.fromList [
    {homeFace = 0, homeI = 1, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 0, homeI = 1, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 0, homeI = 0, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 1, homeI = 1, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 0, homeI = 2, homeJ = 0, homeK = 0, isPentagon = true},
    {homeFace = 0, homeI = 1, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 0, homeI = 0, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 1, homeI = 0, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 2, homeI = 1, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 1, homeI = 0, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 0, homeI = 0, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 0, homeI = 0, homeJ = 1, homeK = 1, isPentagon = false},
    {homeFace = 4, homeI = 1, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 1, homeI = 1, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 0, homeI = 0, homeJ = 0, homeK = 2, isPentagon = true},
    {homeFace = 5, homeI = 1, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 2, homeI = 0, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 3, homeI = 0, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 2, homeI = 0, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 1, homeI = 0, homeJ = 1, homeK = 1, isPentagon = false},
    {homeFace = 6, homeI = 0, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 1, homeI = 0, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 2, homeI = 1, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 3, homeI = 0, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 0, homeI = 0, homeJ = 2, homeK = 0, isPentagon = true},
    {homeFace = 3, homeI = 0, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 4, homeI = 0, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 7, homeI = 1, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 4, homeI = 1, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 4, homeI = 0, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 2, homeI = 0, homeJ = 1, homeK = 1, isPentagon = false},
    {homeFace = 5, homeI = 0, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 8, homeI = 0, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 2, homeI = 0, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 6, homeI = 0, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 3, homeI = 1, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 6, homeI = 0, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 9, homeI = 1, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 1, homeI = 0, homeJ = 0, homeK = 2, isPentagon = true},
    {homeFace = 3, homeI = 1, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 6, homeI = 1, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 5, homeI = 0, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 4, homeI = 0, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 4, homeI = 0, homeJ = 1, homeK = 1, isPentagon = false},
    {homeFace = 5, homeI = 0, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 3, homeI = 1, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 7, homeI = 0, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 10, homeI = 0, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 8, homeI = 0, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 2, homeI = 0, homeJ = 2, homeK = 0, isPentagon = true},
    {homeFace = 8, homeI = 0, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 11, homeI = 1, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 8, homeI = 1, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 5, homeI = 0, homeJ = 1, homeK = 1, isPentagon = false},
    {homeFace = 6, homeI = 1, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 6, homeI = 1, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 7, homeI = 0, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 9, homeI = 0, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 4, homeI = 0, homeJ = 0, homeK = 2, isPentagon = true},
    {homeFace = 9, homeI = 0, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 7, homeI = 0, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 12, homeI = 0, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 10, homeI = 0, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 3, homeI = 2, homeJ = 0, homeK = 0, isPentagon = true},
    {homeFace = 10, homeI = 0, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 12, homeI = 0, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 13, homeI = 1, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 8, homeI = 1, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 7, homeI = 0, homeJ = 1, homeK = 1, isPentagon = false},
    {homeFace = 10, homeI = 1, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 8, homeI = 1, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 11, homeI = 0, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 6, homeI = 2, homeJ = 0, homeK = 0, isPentagon = true},
    {homeFace = 11, homeI = 0, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 9, homeI = 0, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 12, homeI = 0, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 16, homeI = 1, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 14, homeI = 0, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 9, homeI = 0, homeJ = 1, homeK = 1, isPentagon = false},
    {homeFace = 15, homeI = 0, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 14, homeI = 0, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 12, homeI = 1, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 10, homeI = 1, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 8, homeI = 2, homeJ = 0, homeK = 0, isPentagon = true},
    {homeFace = 10, homeI = 1, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 13, homeI = 0, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 12, homeI = 1, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 13, homeI = 0, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 17, homeI = 0, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 11, homeI = 0, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 14, homeI = 0, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 11, homeI = 0, homeJ = 1, homeK = 1, isPentagon = false},
    {homeFace = 15, homeI = 0, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 14, homeI = 1, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 12, homeI = 1, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 15, homeI = 0, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 16, homeI = 0, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 10, homeI = 2, homeJ = 0, homeK = 0, isPentagon = true},
    {homeFace = 16, homeI = 0, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 14, homeI = 1, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 18, homeI = 0, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 13, homeI = 0, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 13, homeI = 0, homeJ = 1, homeK = 1, isPentagon = false},
    {homeFace = 17, homeI = 0, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 16, homeI = 0, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 17, homeI = 0, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 14, homeI = 1, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 12, homeI = 2, homeJ = 0, homeK = 0, isPentagon = true},
    {homeFace = 15, homeI = 1, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 15, homeI = 1, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 16, homeI = 0, homeJ = 1, homeK = 1, isPentagon = false},
    {homeFace = 19, homeI = 0, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 18, homeI = 0, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 17, homeI = 1, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 18, homeI = 0, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 19, homeI = 0, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 17, homeI = 1, homeJ = 1, homeK = 0, isPentagon = false},
    {homeFace = 14, homeI = 2, homeJ = 0, homeK = 0, isPentagon = true},
    {homeFace = 18, homeI = 1, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 19, homeI = 0, homeJ = 0, homeK = 0, isPentagon = false},
    {homeFace = 18, homeI = 1, homeJ = 0, homeK = 1, isPentagon = false},
    {homeFace = 19, homeI = 1, homeJ = 0, homeK = 0, isPentagon = false}
  ]

  (* Flattened 20 * 27 lookup: idx = ((f * 3 + i) * 3 + j) * 3 + k -> (baseCell, ccwRot60) *)
  val faceIjkToBaseCell : (int * int) vector = Vector.fromList [
    (2, 0), (6, 0), (14, 0), (10, 0), (11, 0), (17, 3), (24, 0), (23, 3), (25, 3), (0, 0), (1, 0), (9, 5), (5, 0), (2, 0), (6, 0), (18, 1), (10, 0), (11, 0), (4, 0), (3, 5), (7, 5), (8, 1), (0, 0), (1, 0), (16, 1), (5, 0), (2, 0),
    (7, 0), (21, 0), (38, 0), (9, 0), (19, 0), (34, 3), (14, 1), (20, 3), (36, 3), (3, 0), (13, 0), (29, 5), (1, 1), (7, 0), (21, 0), (6, 1), (9, 0), (19, 0), (4, 2), (12, 5), (26, 5), (0, 1), (3, 0), (13, 0), (2, 1), (1, 1), (7, 0),
    (16, 0), (18, 0), (24, 5), (33, 0), (30, 0), (32, 3), (49, 0), (48, 3), (50, 3), (8, 0), (5, 5), (10, 5), (22, 0), (16, 0), (18, 0), (41, 1), (33, 0), (30, 0), (4, 5), (0, 5), (2, 5), (15, 1), (8, 0), (5, 5), (31, 1), (22, 0), (16, 0),
    (25, 0), (23, 0), (24, 2), (17, 0), (11, 3), (10, 3), (14, 3), (6, 3), (2, 3), (45, 0), (39, 0), (37, 3), (35, 0), (25, 0), (23, 0), (27, 3), (17, 0), (11, 3), (63, 0), (59, 3), (57, 3), (56, 3), (45, 0), (39, 0), (46, 3), (35, 0), (25, 0),
    (26, 0), (42, 0), (58, 0), (29, 0), (43, 0), (62, 3), (38, 1), (47, 3), (64, 3), (12, 0), (28, 0), (44, 5), (13, 1), (26, 0), (42, 0), (21, 1), (29, 0), (43, 0), (4, 3), (15, 5), (31, 5), (3, 1), (12, 0), (28, 0), (7, 1), (13, 1), (26, 0),
    (31, 0), (41, 0), (49, 5), (44, 0), (53, 0), (61, 3), (58, 1), (65, 3), (75, 3), (15, 0), (22, 5), (33, 5), (28, 1), (31, 0), (41, 0), (42, 1), (44, 0), (53, 0), (4, 4), (8, 5), (16, 5), (12, 1), (15, 0), (22, 5), (26, 1), (28, 1), (31, 0),
    (36, 0), (20, 0), (14, 4), (34, 0), (19, 3), (9, 3), (38, 3), (21, 3), (7, 3), (55, 0), (40, 0), (27, 3), (54, 0), (36, 0), (20, 0), (51, 3), (34, 0), (19, 3), (72, 0), (60, 3), (46, 3), (73, 3), (55, 0), (40, 0), (71, 3), (54, 0), (36, 0),
    (46, 0), (60, 0), (72, 4), (56, 0), (68, 0), (80, 3), (63, 3), (77, 3), (90, 3), (27, 0), (40, 3), (55, 3), (35, 3), (46, 0), (60, 0), (45, 3), (56, 0), (68, 0), (14, 0), (20, 3), (36, 3), (17, 3), (27, 0), (40, 3), (25, 3), (35, 3), (46, 0),
    (50, 0), (48, 0), (49, 2), (32, 0), (30, 3), (33, 3), (24, 2), (18, 3), (16, 3), (70, 0), (67, 0), (66, 3), (52, 0), (50, 0), (48, 0), (37, 3), (32, 0), (30, 3), (83, 0), (87, 3), (85, 3), (74, 3), (70, 0), (67, 0), (57, 3), (52, 0), (50, 0),
    (57, 0), (59, 0), (63, 4), (74, 0), (78, 0), (79, 3), (83, 3), (92, 3), (95, 3), (37, 0), (39, 3), (45, 3), (52, 3), (57, 0), (59, 0), (70, 3), (74, 0), (78, 0), (24, 5), (23, 3), (25, 3), (32, 3), (37, 0), (39, 3), (50, 3), (52, 3), (57, 0),
    (64, 0), (47, 0), (38, 4), (62, 0), (43, 3), (29, 3), (58, 3), (42, 3), (26, 3), (84, 0), (69, 0), (51, 3), (82, 0), (64, 0), (47, 0), (76, 3), (62, 0), (43, 3), (97, 0), (89, 3), (71, 3), (98, 3), (84, 0), (69, 0), (96, 3), (82, 0), (64, 0),
    (71, 0), (89, 0), (97, 4), (73, 0), (91, 0), (103, 3), (72, 3), (88, 3), (105, 3), (51, 0), (69, 3), (84, 3), (54, 3), (71, 0), (89, 0), (55, 3), (73, 0), (91, 0), (38, 0), (47, 3), (64, 3), (34, 3), (51, 0), (69, 3), (36, 3), (54, 3), (71, 0),
    (75, 0), (65, 0), (58, 4), (61, 0), (53, 3), (44, 3), (49, 2), (41, 3), (31, 3), (94, 0), (86, 0), (76, 3), (81, 0), (75, 0), (65, 0), (66, 3), (61, 0), (53, 3), (107, 0), (104, 3), (96, 3), (101, 3), (94, 0), (86, 0), (85, 3), (81, 0), (75, 0),
    (85, 0), (87, 0), (83, 4), (101, 0), (102, 0), (100, 3), (107, 3), (112, 3), (114, 3), (66, 0), (67, 3), (70, 3), (81, 3), (85, 0), (87, 0), (94, 3), (101, 0), (102, 0), (49, 5), (48, 3), (50, 3), (61, 3), (66, 0), (67, 3), (75, 3), (81, 3), (85, 0),
    (90, 0), (77, 0), (63, 0), (80, 0), (68, 3), (56, 3), (72, 1), (60, 3), (46, 3), (106, 0), (93, 0), (79, 5), (99, 0), (90, 0), (77, 0), (88, 1), (80, 0), (68, 3), (117, 0), (109, 5), (95, 5), (113, 1), (106, 0), (93, 0), (105, 1), (99, 0), (90, 0),
    (95, 0), (92, 0), (83, 0), (79, 0), (78, 3), (74, 3), (63, 1), (59, 3), (57, 3), (109, 0), (108, 0), (100, 5), (93, 1), (95, 0), (92, 0), (77, 1), (79, 0), (78, 3), (117, 2), (118, 5), (114, 5), (106, 1), (109, 0), (108, 0), (90, 1), (93, 1), (95, 0),
    (96, 0), (104, 0), (107, 4), (98, 0), (110, 0), (115, 3), (97, 3), (111, 3), (119, 3), (76, 0), (86, 3), (94, 3), (82, 3), (96, 0), (104, 0), (84, 3), (98, 0), (110, 0), (58, 0), (65, 3), (75, 3), (62, 3), (76, 0), (86, 3), (64, 3), (82, 3), (96, 0),
    (105, 0), (88, 0), (72, 0), (103, 0), (91, 3), (73, 3), (97, 1), (89, 3), (71, 3), (113, 0), (99, 5), (80, 5), (116, 0), (105, 0), (88, 0), (111, 1), (103, 0), (91, 3), (117, 5), (106, 5), (90, 5), (121, 1), (113, 0), (99, 5), (119, 1), (116, 0), (105, 0),
    (114, 0), (112, 0), (107, 0), (100, 0), (102, 3), (101, 3), (83, 1), (87, 3), (85, 3), (118, 0), (120, 0), (115, 5), (108, 1), (114, 0), (112, 0), (92, 1), (100, 0), (102, 3), (117, 3), (121, 5), (119, 5), (109, 1), (118, 0), (120, 0), (95, 1), (108, 1), (114, 0),
    (119, 0), (111, 0), (97, 0), (115, 0), (110, 3), (98, 3), (107, 1), (104, 3), (96, 3), (121, 0), (116, 5), (103, 5), (120, 1), (119, 0), (111, 0), (112, 1), (115, 0), (110, 3), (117, 4), (113, 5), (105, 5), (118, 1), (121, 0), (116, 5), (114, 1), (120, 1), (119, 0)
  ]

  fun lookupPentSectors (bc : int) : pent_sector list =
    case bc of
      4 => [{leadDigit = 3, face = 0, i = 2, j = 0, k = 0, ccwRot60 = 0}, {leadDigit = 2, face = 2, i = 2, j = 0, k = 0, ccwRot60 = 5}, {leadDigit = 6, face = 5, i = 2, j = 0, k = 0, ccwRot60 = 4}, {leadDigit = 4, face = 4, i = 2, j = 0, k = 0, ccwRot60 = 3}, {leadDigit = 5, face = 1, i = 2, j = 0, k = 0, ccwRot60 = 2}]
    | 14 => [{leadDigit = 6, face = 0, i = 0, j = 0, k = 2, ccwRot60 = 0}, {leadDigit = 4, face = 1, i = 0, j = 2, k = 0, ccwRot60 = 1}, {leadDigit = 5, face = 6, i = 0, j = 0, k = 2, ccwRot60 = 4}, {leadDigit = 3, face = 7, i = 2, j = 0, k = 0, ccwRot60 = 0}, {leadDigit = 2, face = 3, i = 0, j = 2, k = 0, ccwRot60 = 3}]
    | 24 => [{leadDigit = 5, face = 0, i = 0, j = 2, k = 0, ccwRot60 = 0}, {leadDigit = 3, face = 3, i = 0, j = 0, k = 2, ccwRot60 = 2}, {leadDigit = 2, face = 9, i = 2, j = 0, k = 0, ccwRot60 = 5}, {leadDigit = 6, face = 8, i = 0, j = 2, k = 0, ccwRot60 = 2}, {leadDigit = 4, face = 2, i = 0, j = 0, k = 2, ccwRot60 = 5}]
    | 38 => [{leadDigit = 6, face = 1, i = 0, j = 0, k = 2, ccwRot60 = 0}, {leadDigit = 4, face = 4, i = 0, j = 2, k = 0, ccwRot60 = 1}, {leadDigit = 5, face = 10, i = 0, j = 0, k = 2, ccwRot60 = 4}, {leadDigit = 3, face = 11, i = 2, j = 0, k = 0, ccwRot60 = 0}, {leadDigit = 2, face = 6, i = 0, j = 2, k = 0, ccwRot60 = 3}]
    | 49 => [{leadDigit = 5, face = 2, i = 0, j = 2, k = 0, ccwRot60 = 0}, {leadDigit = 3, face = 8, i = 0, j = 0, k = 2, ccwRot60 = 2}, {leadDigit = 2, face = 13, i = 2, j = 0, k = 0, ccwRot60 = 5}, {leadDigit = 6, face = 12, i = 0, j = 2, k = 0, ccwRot60 = 2}, {leadDigit = 4, face = 5, i = 0, j = 0, k = 2, ccwRot60 = 5}]
    | 58 => [{leadDigit = 6, face = 4, i = 0, j = 0, k = 2, ccwRot60 = 0}, {leadDigit = 4, face = 5, i = 0, j = 2, k = 0, ccwRot60 = 1}, {leadDigit = 5, face = 12, i = 0, j = 0, k = 2, ccwRot60 = 4}, {leadDigit = 3, face = 16, i = 2, j = 0, k = 0, ccwRot60 = 0}, {leadDigit = 2, face = 10, i = 0, j = 2, k = 0, ccwRot60 = 3}]
    | 63 => [{leadDigit = 3, face = 3, i = 2, j = 0, k = 0, ccwRot60 = 0}, {leadDigit = 2, face = 7, i = 0, j = 2, k = 0, ccwRot60 = 3}, {leadDigit = 6, face = 14, i = 0, j = 0, k = 2, ccwRot60 = 0}, {leadDigit = 4, face = 15, i = 0, j = 2, k = 0, ccwRot60 = 1}, {leadDigit = 5, face = 9, i = 0, j = 0, k = 2, ccwRot60 = 4}]
    | 72 => [{leadDigit = 3, face = 6, i = 2, j = 0, k = 0, ccwRot60 = 0}, {leadDigit = 2, face = 11, i = 0, j = 2, k = 0, ccwRot60 = 3}, {leadDigit = 6, face = 17, i = 0, j = 0, k = 2, ccwRot60 = 0}, {leadDigit = 4, face = 14, i = 0, j = 2, k = 0, ccwRot60 = 1}, {leadDigit = 5, face = 7, i = 0, j = 0, k = 2, ccwRot60 = 4}]
    | 83 => [{leadDigit = 3, face = 8, i = 2, j = 0, k = 0, ccwRot60 = 0}, {leadDigit = 2, face = 9, i = 0, j = 2, k = 0, ccwRot60 = 3}, {leadDigit = 6, face = 15, i = 0, j = 0, k = 2, ccwRot60 = 0}, {leadDigit = 4, face = 18, i = 0, j = 2, k = 0, ccwRot60 = 1}, {leadDigit = 5, face = 13, i = 0, j = 0, k = 2, ccwRot60 = 4}]
    | 97 => [{leadDigit = 3, face = 10, i = 2, j = 0, k = 0, ccwRot60 = 0}, {leadDigit = 2, face = 16, i = 0, j = 2, k = 0, ccwRot60 = 3}, {leadDigit = 6, face = 19, i = 0, j = 0, k = 2, ccwRot60 = 0}, {leadDigit = 4, face = 17, i = 0, j = 2, k = 0, ccwRot60 = 1}, {leadDigit = 5, face = 11, i = 0, j = 0, k = 2, ccwRot60 = 4}]
    | 107 => [{leadDigit = 3, face = 12, i = 2, j = 0, k = 0, ccwRot60 = 0}, {leadDigit = 2, face = 13, i = 0, j = 2, k = 0, ccwRot60 = 3}, {leadDigit = 6, face = 18, i = 0, j = 0, k = 2, ccwRot60 = 0}, {leadDigit = 4, face = 19, i = 0, j = 2, k = 0, ccwRot60 = 1}, {leadDigit = 5, face = 16, i = 0, j = 0, k = 2, ccwRot60 = 4}]
    | 117 => [{leadDigit = 3, face = 14, i = 2, j = 0, k = 0, ccwRot60 = 0}, {leadDigit = 2, face = 17, i = 2, j = 0, k = 0, ccwRot60 = 5}, {leadDigit = 6, face = 19, i = 2, j = 0, k = 0, ccwRot60 = 4}, {leadDigit = 4, face = 18, i = 2, j = 0, k = 0, ccwRot60 = 3}, {leadDigit = 5, face = 15, i = 2, j = 0, k = 0, ccwRot60 = 2}]
    | _ => []
end
