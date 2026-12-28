(* Embedded NIST StRD certified regression and ANOVA benchmarks, classic
   survival, time-series, and hierarchical datasets, and deterministic synthetic
   data generators.

   Implements: STATS_DATASET *)
structure StatsDataset :> STATS_DATASET =
struct
  type nist_reg = {
    name : string,
    x : Tensor.f64,
    y : Tensor.f64,
    featureNames : string vector,
    beta : real vector,
    se : real vector,
    residualSd : real,
    residualSS : real,
    rSquared : real,
    fStat : real
  }

  type nist_anova = {
    name : string,
    groups : RealVector.vector vector,
    y : Tensor.f64,
    group : Tensor.i64,
    betweenDF : int,
    withinDF : int,
    betweenSS : real,
    withinSS : real,
    betweenMS : real,
    withinMS : real,
    fStat : real,
    rSquared : real,
    residualSd : real
  }

  val lim = StatsLimits.default

  fun checkPosInt (name : string, n : int, cap : int) : unit =
    if n <= 0 then
      StatsError.fail (StatsError.InvalidConfig, name ^ " must be > 0")
    else if n > cap then
      StatsError.fail (StatsError.LimitExceeded, name ^ " exceeds resource limit")
    else ()

  fun checkNonNegInt (name : string, n : int, cap : int) : unit =
    if n < 0 then
      StatsError.fail (StatsError.InvalidConfig, name ^ " must be >= 0")
    else if n > cap then
      StatsError.fail (StatsError.LimitExceeded, name ^ " exceeds resource limit")
    else ()

  fun checkFiniteReal (name : string, x : real) : unit =
    if not (Real.isFinite x) then
      StatsError.fail (StatsError.NonFiniteInput, name ^ " must be finite")
    else ()

  fun checkPosReal (name : string, x : real) : unit =
    if not (Real.isFinite x) orelse x <= 0.0 then
      StatsError.fail (StatsError.InvalidConfig, name ^ " must be finite and > 0")
    else ()

  fun checkNonNegReal (name : string, x : real) : unit =
    if not (Real.isFinite x) orelse x < 0.0 then
      StatsError.fail (StatsError.InvalidConfig, name ^ " must be finite and >= 0")
    else ()

  fun checkMatrixBytes (name : string, rows : int, cols : int) : unit =
    let
      val bytes = IntInf.* (IntInf.* (IntInf.fromInt rows, IntInf.fromInt cols), IntInf.fromInt 8)
    in
      if bytes > #maxBytes lim then
        StatsError.fail (StatsError.LimitExceeded, name ^ " matrix allocation exceeds maxBytes")
      else ()
    end

  fun checkArStationary (ar : real vector) : unit =
    let
      val p = Vector.length ar
      fun step (m : int, coeffs : real vector) : unit =
        if m <= 0 then ()
        else
          let
            val k = Vector.sub (coeffs, m - 1)
          in
            if not (Real.isFinite k) orelse Real.abs k >= 1.0 - 1.0e~12 then
              StatsError.fail (StatsError.NonStationary, "makeArimaSeries: AR polynomial is not stationary")
            else
              let
                val denom = 1.0 - k * k
                val next = Vector.tabulate (m - 1, fn j =>
                  (Vector.sub (coeffs, j) + k * Vector.sub (coeffs, m - 2 - j)) / denom)
              in
                step (m - 1, next)
              end
          end
    in
      step (p, ar)
    end

  fun drawStdNormal (g : Random.gen) : real * Random.gen =
    Dist.sample (Dist.Normal {mu = 0.0, sigma = 1.0}) g

  fun polyDesign (xs : real list, deg : int) : Tensor.f64 =
    let
      val n = List.length xs
      val p = deg + 1
      val arr = RealArray.array (n * p, 1.0)
      fun fillRow (i, []) = ()
        | fillRow (i, x :: rest) =
            let
              val rowOff = i * p
              fun fillPow (j, xp) =
                if j >= p then ()
                else (
                  RealArray.update (arr, rowOff + j, xp);
                  fillPow (j + 1, xp * x)
                )
            in
              fillPow (1, x);
              fillRow (i + 1, rest)
            end
      val () = fillRow (0, xs)
    in
      Tensor.fromRealVector ([n, p], RealArray.vector arr)
    end

  (* ---- NIST StRD Certified Benchmarks ---- *)

  fun nistNorris () : nist_reg =
    let
      val ys = [
        0.1, 338.8, 118.1, 888.0, 9.2, 228.1, 668.5, 998.5, 449.1, 778.9,
        559.2, 0.3, 0.1, 778.1, 668.8, 339.3, 448.9, 10.8, 557.7, 228.3,
        998.0, 888.8, 119.6, 0.3, 0.6, 557.6, 339.3, 888.0, 998.5, 778.9,
        10.2, 117.6, 228.9, 668.4, 449.2, 0.2
      ]
      val xs = [
        0.2, 337.4, 118.2, 884.6, 10.1, 226.5, 666.3, 996.3, 448.6, 777.0,
        558.2, 0.4, 0.6, 775.5, 666.9, 338.0, 447.5, 11.6, 556.0, 228.1,
        995.8, 887.6, 120.2, 0.3, 0.3, 556.8, 339.1, 887.2, 999.0, 779.0,
        11.1, 118.3, 229.2, 669.1, 448.9, 0.5
      ]
    in
      {
        name = "Norris",
        x = polyDesign (xs, 1),
        y = Tensor.fromRealVector ([36], RealVector.fromList ys),
        featureNames = Vector.fromList ["(Intercept)", "x"],
        beta = Vector.fromList [~0.262323073774029, 1.00211681802045],
        se = Vector.fromList [0.232818234301152, 0.429796848199937e~3],
        residualSd = 0.884796396144373,
        residualSS = 26.6173985294224,
        rSquared = 0.999993745883712,
        fStat = 5436385.54079785
      }
    end

  fun nistPontius () : nist_reg =
    let
      val ys = [
        0.11019, 0.21956, 0.32949, 0.43899, 0.54803, 0.65694, 0.76562, 0.87487, 0.98292, 1.09146,
        1.20001, 1.30822, 1.41599, 1.52399, 1.63194, 1.73947, 1.84646, 1.95392, 2.06128, 2.16844,
        0.11052, 0.22018, 0.32939, 0.43886, 0.54798, 0.65739, 0.76596, 0.87474, 0.98300, 1.09150,
        1.20004, 1.30818, 1.41613, 1.52408, 1.63159, 1.73965, 1.84696, 1.95445, 2.06177, 2.16829
      ]
      val xs = [
        150000.0, 300000.0, 450000.0, 600000.0, 750000.0, 900000.0, 1050000.0, 1200000.0, 1350000.0, 1500000.0,
        1650000.0, 1800000.0, 1950000.0, 2100000.0, 2250000.0, 2400000.0, 2550000.0, 2700000.0, 2850000.0, 3000000.0,
        150000.0, 300000.0, 450000.0, 600000.0, 750000.0, 900000.0, 1050000.0, 1200000.0, 1350000.0, 1500000.0,
        1650000.0, 1800000.0, 1950000.0, 2100000.0, 2250000.0, 2400000.0, 2550000.0, 2700000.0, 2850000.0, 3000000.0
      ]
    in
      {
        name = "Pontius",
        x = polyDesign (xs, 2),
        y = Tensor.fromRealVector ([40], RealVector.fromList ys),
        featureNames = Vector.fromList ["(Intercept)", "x", "x^2"],
        beta = Vector.fromList [0.673565789473684e~3, 0.732059160401003e~6, ~0.316081871345029e~14],
        se = Vector.fromList [0.107938612033077e~3, 0.157817399981659e~9, 0.486652849992036e~16],
        residualSd = 0.205177424076185e~3,
        residualSS = 0.155761768796992e~5,
        rSquared = 0.999999900178537,
        fStat = 185330865.995752
      }
    end

  fun nistLongley () : nist_reg =
    let
      val rows = [
        (60323.0, 83.0, 234289.0, 2356.0, 1590.0, 107608.0, 1947.0),
        (61122.0, 88.5, 259426.0, 2325.0, 1456.0, 108632.0, 1948.0),
        (60171.0, 88.2, 258054.0, 3682.0, 1616.0, 109773.0, 1949.0),
        (61187.0, 89.5, 284599.0, 3351.0, 1650.0, 110929.0, 1950.0),
        (63221.0, 96.2, 328975.0, 2099.0, 3099.0, 112075.0, 1951.0),
        (63639.0, 98.1, 346999.0, 1932.0, 3594.0, 113270.0, 1952.0),
        (64989.0, 99.0, 365385.0, 1870.0, 3547.0, 115094.0, 1953.0),
        (63761.0, 100.0, 363112.0, 3578.0, 3350.0, 116219.0, 1954.0),
        (66019.0, 101.2, 397469.0, 2904.0, 3048.0, 117388.0, 1955.0),
        (67857.0, 104.6, 419180.0, 2822.0, 2857.0, 118734.0, 1956.0),
        (68169.0, 108.4, 442769.0, 2936.0, 2798.0, 120445.0, 1957.0),
        (66513.0, 110.8, 444546.0, 4681.0, 2637.0, 121950.0, 1958.0),
        (68655.0, 112.6, 482704.0, 3813.0, 2552.0, 123366.0, 1959.0),
        (69564.0, 114.2, 502601.0, 3931.0, 2514.0, 125368.0, 1960.0),
        (69331.0, 115.7, 518173.0, 4806.0, 2572.0, 127852.0, 1961.0),
        (70551.0, 116.9, 554894.0, 4007.0, 2827.0, 130081.0, 1962.0)
      ]
      val yArr = RealArray.array (16, 0.0)
      val xArr = RealArray.array (16 * 7, 1.0)
      fun fill (i, []) = ()
        | fill (i, (y, x1, x2, x3, x4, x5, x6) :: rest) =
            let val off = i * 7
            in
              RealArray.update (yArr, i, y);
              RealArray.update (xArr, off + 1, x1);
              RealArray.update (xArr, off + 2, x2);
              RealArray.update (xArr, off + 3, x3);
              RealArray.update (xArr, off + 4, x4);
              RealArray.update (xArr, off + 5, x5);
              RealArray.update (xArr, off + 6, x6);
              fill (i + 1, rest)
            end
      val () = fill (0, rows)
    in
      {
        name = "Longley",
        x = Tensor.fromRealVector ([16, 7], RealArray.vector xArr),
        y = Tensor.fromRealVector ([16], RealArray.vector yArr),
        featureNames = Vector.fromList ["(Intercept)", "GNPDeflator", "GNP", "Unemployed", "ArmedForces", "Population", "Year"],
        beta = Vector.fromList [
          ~3482258.63459582, 15.0618722713733, ~0.358191792925910e~1,
          ~2.02022980381683, ~1.03322686717359, ~0.511041056535807e~1,
          1829.15146461355
        ],
        se = Vector.fromList [
          890420.383607373, 84.9149257747669, 0.334910077722432e~1,
          0.488399681651699, 0.214274163161675, 0.226073200069370,
          455.478499142212
        ],
        residualSd = 304.854073561965,
        residualSS = 836424.055505915,
        rSquared = 0.995479004577296,
        fStat = 330.285339234588
      }
    end

  fun nistFilip () : nist_reg =
    let
      val pairs = [
        (0.8116, ~6.860120914), (0.9072, ~4.324130045), (0.9052, ~4.358625055), (0.9039, ~4.358426747),
        (0.8053, ~6.955852379), (0.8377, ~6.661145254), (0.8667, ~6.355462942), (0.8809, ~6.118102026),
        (0.7975, ~7.115148017), (0.8162, ~6.815308569), (0.8515, ~6.519993057), (0.8766, ~6.204119983),
        (0.8885, ~5.853871964), (0.8859, ~6.109523091), (0.8959, ~5.798329820), (0.8913, ~5.482672118),
        (0.8959, ~5.171791386), (0.8971, ~4.851705903), (0.9021, ~4.517126416), (0.9090, ~4.143573228),
        (0.9139, ~3.709075441), (0.9199, ~3.499489089), (0.8692, ~6.300769497), (0.8872, ~5.953504836),
        (0.8900, ~5.642065153), (0.8910, ~5.031376979), (0.8977, ~4.680685696), (0.9035, ~4.329846955),
        (0.9078, ~3.928486195), (0.7675, ~8.567351340), (0.7705, ~8.363211311), (0.7713, ~8.107682739),
        (0.7736, ~7.823908741), (0.7775, ~7.522878745), (0.7841, ~7.218819279), (0.7971, ~6.920818754),
        (0.8329, ~6.628932138), (0.8641, ~6.323946875), (0.8804, ~5.991399828), (0.7668, ~8.781464495),
        (0.7633, ~8.663140179), (0.7678, ~8.473531488), (0.7697, ~8.247337057), (0.7700, ~7.971428747),
        (0.7749, ~7.676129393), (0.7796, ~7.352812702), (0.7897, ~7.072065318), (0.8131, ~6.774174009),
        (0.8498, ~6.478861916), (0.8741, ~6.159517513), (0.8061, ~6.835647144), (0.8460, ~6.531652670),
        (0.8751, ~6.224098421), (0.8856, ~5.910094889), (0.8919, ~5.598599459), (0.8934, ~5.290645224),
        (0.8940, ~4.974284616), (0.8957, ~4.644548480), (0.9047, ~4.290560426), (0.9129, ~3.885055584),
        (0.9209, ~3.408378962), (0.9219, ~3.132002490), (0.7739, ~8.726767166), (0.7681, ~8.666955970),
        (0.7665, ~8.511026475), (0.7703, ~8.165388579), (0.7702, ~7.886056648), (0.7761, ~7.588043762),
        (0.7809, ~7.283412422), (0.7961, ~6.995678626), (0.8253, ~6.691862621), (0.8602, ~6.392544977),
        (0.8809, ~6.067374056), (0.8301, ~6.684029655), (0.8664, ~6.378719832), (0.8834, ~6.065855188),
        (0.8898, ~5.752272167), (0.8964, ~5.132414673), (0.8963, ~4.811352704), (0.9074, ~4.098269308),
        (0.9119, ~3.661742770), (0.9228, ~3.264401100)
      ]
      val ys = List.map #1 pairs
      val xs = List.map #2 pairs
    in
      {
        name = "Filip",
        x = polyDesign (xs, 10),
        y = Tensor.fromRealVector ([82], RealVector.fromList ys),
        featureNames = Vector.fromList [
          "(Intercept)", "x", "x^2", "x^3", "x^4", "x^5",
          "x^6", "x^7", "x^8", "x^9", "x^10"
        ],
        beta = Vector.fromList [
          ~1467.48961422980, ~2772.17959193342, ~2316.37108160893, ~1127.97394098372,
          ~354.478233703349, ~75.1242017393757, ~10.8753180355343, ~1.06221498588947,
          ~0.670191154593408e~1, ~0.246781078275479e~2, ~0.402962525080404e~4
        ],
        se = Vector.fromList [
          298.084530995537, 559.779865474950, 466.477572127796, 227.204274477751,
          71.6478660875927, 15.2897178747400, 2.23691159816033, 0.221624321934227,
          0.142363763154724e~1, 0.535617408889821e~3, 0.896632837373868e~5
        ],
        residualSd = 0.334801051324544e~2,
        residualSS = 0.795851382172941e~3,
        rSquared = 0.996727416185620,
        fStat = 2162.43954511489
      }
    end

  fun nistWampler1 () : nist_reg =
    let
      val xs = List.tabulate (21, Real.fromInt)
      val ys = List.map (fn x => 1.0 + x * (1.0 + x * (1.0 + x * (1.0 + x * (1.0 + x))))) xs
    in
      {
        name = "Wampler1",
        x = polyDesign (xs, 5),
        y = Tensor.fromRealVector ([21], RealVector.fromList ys),
        featureNames = Vector.fromList ["(Intercept)", "x", "x^2", "x^3", "x^4", "x^5"],
        beta = Vector.fromList [1.0, 1.0, 1.0, 1.0, 1.0, 1.0],
        se = Vector.fromList [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
        residualSd = 0.0,
        residualSS = 0.0,
        rSquared = 1.0,
        fStat = Real.posInf
      }
    end

  fun nistAtmWtAg () : nist_anova =
    let
      val g1 = RealVector.fromList [
        107.8681568, 107.8681465, 107.8681572, 107.8681785,
        107.8681446, 107.8681903, 107.8681526, 107.8681494,
        107.8681616, 107.8681587, 107.8681519, 107.8681486,
        107.8681419, 107.8681569, 107.8681508, 107.8681672,
        107.8681385, 107.8681518, 107.8681662, 107.8681424,
        107.8681360, 107.8681333, 107.8681610, 107.8681477
      ]
      val g2 = RealVector.fromList [
        107.8681079, 107.8681344, 107.8681513, 107.8681197,
        107.8681604, 107.8681385, 107.8681642, 107.8681365,
        107.8681151, 107.8681082, 107.8681517, 107.8681448,
        107.8681198, 107.8681482, 107.8681334, 107.8681609,
        107.8681101, 107.8681512, 107.8681469, 107.8681360,
        107.8681254, 107.8681261, 107.8681450, 107.8681368
      ]
      val yVec = RealVector.concat [g1, g2]
      val grpList = List.tabulate (48, fn i => Int64.fromInt (if i < 24 then 0 else 1))
    in
      {
        name = "AtmWtAg",
        groups = Vector.fromList [g1, g2],
        y = Tensor.fromRealVector ([48], yVec),
        group = Tensor.fromList TensorDtype.i64 ([48], grpList),
        betweenDF = 1,
        withinDF = 46,
        betweenSS = 3.63834187500000e~9,
        withinSS = 1.04951729166667e~8,
        betweenMS = 3.63834187500000e~9,
        withinMS = 2.28155932971014e~10,
        fStat = 15.9467335677930,
        rSquared = 0.257426544538321,
        residualSd = 1.51048314446410e~5
      }
    end

  (* ---- Classic Datasets ---- *)

  fun anscombe () =
    let
      val x123 = Tensor.fromRealVector ([11], RealVector.fromList [
        10.0, 8.0, 13.0, 9.0, 11.0, 14.0, 6.0, 4.0, 12.0, 7.0, 5.0
      ])
      val x4 = Tensor.fromRealVector ([11], RealVector.fromList [
        8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 19.0, 8.0, 8.0, 8.0
      ])
      val y1 = Tensor.fromRealVector ([11], RealVector.fromList [
        8.04, 6.95, 7.58, 8.81, 8.33, 9.96, 7.24, 4.26, 10.84, 4.82, 5.68
      ])
      val y2 = Tensor.fromRealVector ([11], RealVector.fromList [
        9.14, 8.14, 8.74, 8.77, 9.26, 8.10, 6.13, 3.10, 9.13, 7.26, 4.74
      ])
      val y3 = Tensor.fromRealVector ([11], RealVector.fromList [
        7.46, 6.77, 12.74, 7.11, 7.81, 8.84, 6.08, 5.39, 8.15, 6.42, 5.73
      ])
      val y4 = Tensor.fromRealVector ([11], RealVector.fromList [
        6.58, 5.76, 7.71, 8.84, 8.47, 7.04, 5.25, 12.50, 5.56, 7.91, 6.89
      ])
    in
      {quartets = Vector.fromList [
        {x = x123, y = y1},
        {x = x123, y = y2},
        {x = x123, y = y3},
        {x = x4, y = y4}
      ]}
    end

  val lungRows : (real * int * real * int * real option * real option * real option * real option * real option) list = [
    (306.0, 1, 74.0, 1, SOME 1.0, SOME 90.0, SOME 100.0, SOME 1175.0, NONE),
    (455.0, 1, 68.0, 1, SOME 0.0, SOME 90.0, SOME 90.0, SOME 1225.0, SOME 15.0),
    (1010.0, 0, 56.0, 1, SOME 0.0, SOME 90.0, SOME 90.0, NONE, SOME 15.0),
    (210.0, 1, 57.0, 1, SOME 1.0, SOME 90.0, SOME 60.0, SOME 1150.0, SOME 11.0),
    (883.0, 1, 60.0, 1, SOME 0.0, SOME 100.0, SOME 90.0, NONE, SOME 0.0),
    (1022.0, 0, 74.0, 1, SOME 1.0, SOME 50.0, SOME 80.0, SOME 513.0, SOME 0.0),
    (310.0, 1, 68.0, 2, SOME 2.0, SOME 70.0, SOME 60.0, SOME 384.0, SOME 10.0),
    (361.0, 1, 71.0, 2, SOME 2.0, SOME 60.0, SOME 80.0, SOME 538.0, SOME 1.0),
    (218.0, 1, 53.0, 1, SOME 1.0, SOME 70.0, SOME 80.0, SOME 825.0, SOME 16.0),
    (166.0, 1, 61.0, 1, SOME 2.0, SOME 70.0, SOME 70.0, SOME 271.0, SOME 34.0),
    (170.0, 1, 57.0, 1, SOME 1.0, SOME 80.0, SOME 80.0, SOME 1025.0, SOME 27.0),
    (654.0, 1, 68.0, 2, SOME 2.0, SOME 70.0, SOME 70.0, NONE, SOME 23.0),
    (728.0, 1, 68.0, 2, SOME 1.0, SOME 90.0, SOME 90.0, NONE, SOME 5.0),
    (71.0, 1, 60.0, 1, NONE, SOME 60.0, SOME 70.0, SOME 1225.0, SOME 32.0),
    (567.0, 1, 57.0, 1, SOME 1.0, SOME 80.0, SOME 70.0, SOME 2600.0, SOME 60.0),
    (144.0, 1, 67.0, 1, SOME 1.0, SOME 80.0, SOME 90.0, NONE, SOME 15.0),
    (613.0, 1, 70.0, 1, SOME 1.0, SOME 90.0, SOME 100.0, SOME 1150.0, SOME ~5.0),
    (707.0, 1, 63.0, 1, SOME 2.0, SOME 50.0, SOME 70.0, SOME 1025.0, SOME 22.0),
    (61.0, 1, 56.0, 2, SOME 2.0, SOME 60.0, SOME 60.0, SOME 238.0, SOME 10.0),
    (88.0, 1, 57.0, 1, SOME 1.0, SOME 90.0, SOME 80.0, SOME 1175.0, NONE),
    (301.0, 1, 67.0, 1, SOME 1.0, SOME 80.0, SOME 80.0, SOME 1025.0, SOME 17.0),
    (81.0, 1, 49.0, 2, SOME 0.0, SOME 100.0, SOME 70.0, SOME 1175.0, SOME ~8.0),
    (624.0, 1, 50.0, 1, SOME 1.0, SOME 70.0, SOME 80.0, NONE, SOME 16.0),
    (371.0, 1, 58.0, 1, SOME 0.0, SOME 90.0, SOME 100.0, SOME 975.0, SOME 13.0),
    (394.0, 1, 72.0, 1, SOME 0.0, SOME 90.0, SOME 80.0, NONE, SOME 0.0),
    (520.0, 1, 70.0, 2, SOME 1.0, SOME 90.0, SOME 80.0, SOME 825.0, SOME 6.0),
    (574.0, 1, 60.0, 1, SOME 0.0, SOME 100.0, SOME 100.0, SOME 1025.0, SOME ~13.0),
    (118.0, 1, 70.0, 1, SOME 3.0, SOME 60.0, SOME 70.0, SOME 1075.0, SOME 20.0),
    (390.0, 1, 53.0, 1, SOME 1.0, SOME 80.0, SOME 70.0, SOME 875.0, SOME ~7.0),
    (12.0, 1, 74.0, 1, SOME 2.0, SOME 70.0, SOME 50.0, SOME 305.0, SOME 20.0),
    (473.0, 1, 69.0, 2, SOME 1.0, SOME 90.0, SOME 90.0, SOME 1025.0, SOME ~1.0),
    (26.0, 1, 73.0, 1, SOME 2.0, SOME 60.0, SOME 70.0, SOME 388.0, SOME 20.0),
    (533.0, 1, 48.0, 1, SOME 2.0, SOME 60.0, SOME 80.0, NONE, SOME ~11.0),
    (107.0, 1, 60.0, 2, SOME 2.0, SOME 50.0, SOME 60.0, SOME 925.0, SOME ~15.0),
    (53.0, 1, 61.0, 1, SOME 2.0, SOME 70.0, SOME 100.0, SOME 1075.0, SOME 10.0),
    (122.0, 1, 62.0, 2, SOME 2.0, SOME 50.0, SOME 50.0, SOME 1025.0, NONE),
    (814.0, 1, 65.0, 1, SOME 2.0, SOME 70.0, SOME 60.0, SOME 513.0, SOME 28.0),
    (965.0, 0, 66.0, 2, SOME 1.0, SOME 70.0, SOME 90.0, SOME 875.0, SOME 4.0),
    (93.0, 1, 74.0, 1, SOME 2.0, SOME 50.0, SOME 40.0, SOME 1225.0, SOME 24.0),
    (731.0, 1, 64.0, 2, SOME 1.0, SOME 80.0, SOME 100.0, SOME 1175.0, SOME 15.0),
    (460.0, 1, 70.0, 1, SOME 1.0, SOME 80.0, SOME 60.0, SOME 975.0, SOME 10.0),
    (153.0, 1, 73.0, 2, SOME 2.0, SOME 60.0, SOME 70.0, SOME 1075.0, SOME 11.0),
    (433.0, 1, 59.0, 2, SOME 0.0, SOME 90.0, SOME 90.0, SOME 363.0, SOME 27.0),
    (145.0, 1, 60.0, 2, SOME 2.0, SOME 70.0, SOME 60.0, NONE, NONE),
    (583.0, 1, 68.0, 1, SOME 1.0, SOME 60.0, SOME 70.0, SOME 1025.0, SOME 7.0),
    (95.0, 1, 76.0, 2, SOME 2.0, SOME 60.0, SOME 60.0, SOME 625.0, SOME ~24.0),
    (303.0, 1, 74.0, 1, SOME 0.0, SOME 90.0, SOME 70.0, SOME 463.0, SOME 30.0),
    (519.0, 1, 63.0, 1, SOME 1.0, SOME 80.0, SOME 70.0, SOME 1025.0, SOME 10.0),
    (643.0, 1, 74.0, 1, SOME 0.0, SOME 90.0, SOME 90.0, SOME 1425.0, SOME 2.0),
    (765.0, 1, 50.0, 2, SOME 1.0, SOME 90.0, SOME 100.0, SOME 1175.0, SOME 4.0),
    (735.0, 1, 72.0, 2, SOME 1.0, SOME 90.0, SOME 90.0, NONE, SOME 9.0),
    (189.0, 1, 63.0, 1, SOME 0.0, SOME 80.0, SOME 70.0, NONE, SOME 0.0),
    (53.0, 1, 68.0, 1, SOME 0.0, SOME 90.0, SOME 100.0, SOME 1025.0, SOME 0.0),
    (246.0, 1, 58.0, 1, SOME 0.0, SOME 100.0, SOME 90.0, SOME 1175.0, SOME 7.0),
    (689.0, 1, 59.0, 1, SOME 1.0, SOME 90.0, SOME 80.0, SOME 1300.0, SOME 15.0),
    (65.0, 1, 62.0, 1, SOME 0.0, SOME 90.0, SOME 80.0, SOME 725.0, NONE),
    (5.0, 1, 65.0, 2, SOME 0.0, SOME 100.0, SOME 80.0, SOME 338.0, SOME 5.0),
    (132.0, 1, 57.0, 1, SOME 2.0, SOME 70.0, SOME 60.0, NONE, SOME 18.0),
    (687.0, 1, 58.0, 2, SOME 1.0, SOME 80.0, SOME 80.0, SOME 1225.0, SOME 10.0),
    (345.0, 1, 64.0, 2, SOME 1.0, SOME 90.0, SOME 80.0, SOME 1075.0, SOME ~3.0),
    (444.0, 1, 75.0, 2, SOME 2.0, SOME 70.0, SOME 70.0, SOME 438.0, SOME 8.0),
    (223.0, 1, 48.0, 1, SOME 1.0, SOME 90.0, SOME 80.0, SOME 1300.0, SOME 68.0),
    (175.0, 1, 73.0, 1, SOME 1.0, SOME 80.0, SOME 100.0, SOME 1025.0, NONE),
    (60.0, 1, 65.0, 2, SOME 1.0, SOME 90.0, SOME 80.0, SOME 1025.0, SOME 0.0),
    (163.0, 1, 69.0, 1, SOME 1.0, SOME 80.0, SOME 60.0, SOME 1125.0, SOME 0.0),
    (65.0, 1, 68.0, 1, SOME 2.0, SOME 70.0, SOME 50.0, SOME 825.0, SOME 8.0),
    (208.0, 1, 67.0, 2, SOME 2.0, SOME 70.0, NONE, SOME 538.0, SOME 2.0),
    (821.0, 0, 64.0, 2, SOME 0.0, SOME 90.0, SOME 70.0, SOME 1025.0, SOME 3.0),
    (428.0, 1, 68.0, 1, SOME 0.0, SOME 100.0, SOME 80.0, SOME 1039.0, SOME 0.0),
    (230.0, 1, 67.0, 1, SOME 1.0, SOME 80.0, SOME 100.0, SOME 488.0, SOME 23.0),
    (840.0, 0, 63.0, 1, SOME 0.0, SOME 90.0, SOME 90.0, SOME 1175.0, SOME ~1.0),
    (305.0, 1, 48.0, 2, SOME 1.0, SOME 80.0, SOME 90.0, SOME 538.0, SOME 29.0),
    (11.0, 1, 74.0, 1, SOME 2.0, SOME 70.0, SOME 100.0, SOME 1175.0, SOME 0.0),
    (132.0, 1, 40.0, 1, SOME 1.0, SOME 80.0, SOME 80.0, NONE, SOME 3.0),
    (226.0, 1, 53.0, 2, SOME 1.0, SOME 90.0, SOME 80.0, SOME 825.0, SOME 3.0),
    (426.0, 1, 71.0, 2, SOME 1.0, SOME 90.0, SOME 90.0, SOME 1075.0, SOME 19.0),
    (705.0, 1, 51.0, 2, SOME 0.0, SOME 100.0, SOME 80.0, SOME 1300.0, SOME 0.0),
    (363.0, 1, 56.0, 2, SOME 1.0, SOME 80.0, SOME 70.0, SOME 1225.0, SOME ~2.0),
    (11.0, 1, 81.0, 1, SOME 0.0, SOME 90.0, NONE, SOME 731.0, SOME 15.0),
    (176.0, 1, 73.0, 1, SOME 0.0, SOME 90.0, SOME 70.0, SOME 169.0, SOME 30.0),
    (791.0, 1, 59.0, 1, SOME 0.0, SOME 100.0, SOME 80.0, SOME 768.0, SOME 5.0),
    (95.0, 1, 55.0, 1, SOME 1.0, SOME 70.0, SOME 90.0, SOME 1500.0, SOME 15.0),
    (196.0, 0, 42.0, 1, SOME 1.0, SOME 80.0, SOME 80.0, SOME 1425.0, SOME 8.0),
    (167.0, 1, 44.0, 2, SOME 1.0, SOME 80.0, SOME 90.0, SOME 588.0, SOME ~1.0),
    (806.0, 0, 44.0, 1, SOME 1.0, SOME 80.0, SOME 80.0, SOME 1025.0, SOME 1.0),
    (284.0, 1, 71.0, 1, SOME 1.0, SOME 80.0, SOME 90.0, SOME 1100.0, SOME 14.0),
    (641.0, 1, 62.0, 2, SOME 1.0, SOME 80.0, SOME 80.0, SOME 1150.0, SOME 1.0),
    (147.0, 1, 61.0, 1, SOME 0.0, SOME 100.0, SOME 90.0, SOME 1175.0, SOME 4.0),
    (740.0, 0, 44.0, 2, SOME 1.0, SOME 90.0, SOME 80.0, SOME 588.0, SOME 39.0),
    (163.0, 1, 72.0, 1, SOME 2.0, SOME 70.0, SOME 70.0, SOME 910.0, SOME 2.0),
    (655.0, 1, 63.0, 1, SOME 0.0, SOME 100.0, SOME 90.0, SOME 975.0, SOME ~1.0),
    (239.0, 1, 70.0, 1, SOME 1.0, SOME 80.0, SOME 100.0, NONE, SOME 23.0),
    (88.0, 1, 66.0, 1, SOME 1.0, SOME 90.0, SOME 80.0, SOME 875.0, SOME 8.0),
    (245.0, 1, 57.0, 2, SOME 1.0, SOME 80.0, SOME 60.0, SOME 280.0, SOME 14.0),
    (588.0, 0, 69.0, 2, SOME 0.0, SOME 100.0, SOME 90.0, NONE, SOME 13.0),
    (30.0, 1, 72.0, 1, SOME 2.0, SOME 80.0, SOME 60.0, SOME 288.0, SOME 7.0),
    (179.0, 1, 69.0, 1, SOME 1.0, SOME 80.0, SOME 80.0, NONE, SOME 25.0),
    (310.0, 1, 71.0, 1, SOME 1.0, SOME 90.0, SOME 100.0, NONE, SOME 0.0),
    (477.0, 1, 64.0, 1, SOME 1.0, SOME 90.0, SOME 100.0, SOME 910.0, SOME 0.0),
    (166.0, 1, 70.0, 2, SOME 0.0, SOME 90.0, SOME 70.0, NONE, SOME 10.0),
    (559.0, 0, 58.0, 2, SOME 0.0, SOME 100.0, SOME 100.0, SOME 710.0, SOME 15.0),
    (450.0, 1, 69.0, 2, SOME 1.0, SOME 80.0, SOME 90.0, SOME 1175.0, SOME 3.0),
    (364.0, 1, 56.0, 1, SOME 1.0, SOME 70.0, SOME 80.0, NONE, SOME 4.0),
    (107.0, 1, 63.0, 1, SOME 1.0, SOME 90.0, SOME 70.0, NONE, SOME 0.0),
    (177.0, 1, 59.0, 1, SOME 2.0, SOME 50.0, NONE, NONE, SOME 32.0),
    (156.0, 1, 66.0, 1, SOME 1.0, SOME 80.0, SOME 90.0, SOME 875.0, SOME 14.0),
    (529.0, 0, 54.0, 2, SOME 1.0, SOME 80.0, SOME 100.0, SOME 975.0, SOME ~3.0),
    (11.0, 1, 67.0, 1, SOME 1.0, SOME 90.0, SOME 90.0, SOME 925.0, NONE),
    (429.0, 1, 55.0, 1, SOME 1.0, SOME 100.0, SOME 80.0, SOME 975.0, SOME 5.0),
    (351.0, 1, 75.0, 2, SOME 2.0, SOME 60.0, SOME 50.0, SOME 925.0, SOME 11.0),
    (15.0, 1, 69.0, 1, SOME 0.0, SOME 90.0, SOME 70.0, SOME 575.0, SOME 10.0),
    (181.0, 1, 44.0, 1, SOME 1.0, SOME 80.0, SOME 90.0, SOME 1175.0, SOME 5.0),
    (283.0, 1, 80.0, 1, SOME 1.0, SOME 80.0, SOME 100.0, SOME 1030.0, SOME 6.0),
    (201.0, 1, 75.0, 2, SOME 0.0, SOME 90.0, SOME 100.0, NONE, SOME 1.0),
    (524.0, 1, 54.0, 2, SOME 1.0, SOME 80.0, SOME 100.0, NONE, SOME 15.0),
    (13.0, 1, 76.0, 1, SOME 2.0, SOME 70.0, SOME 70.0, SOME 413.0, SOME 20.0),
    (212.0, 1, 49.0, 1, SOME 2.0, SOME 70.0, SOME 60.0, SOME 675.0, SOME 20.0),
    (524.0, 1, 68.0, 1, SOME 2.0, SOME 60.0, SOME 70.0, SOME 1300.0, SOME 30.0),
    (288.0, 1, 66.0, 1, SOME 2.0, SOME 70.0, SOME 60.0, SOME 613.0, SOME 24.0),
    (363.0, 1, 80.0, 1, SOME 1.0, SOME 80.0, SOME 90.0, SOME 346.0, SOME 11.0),
    (442.0, 1, 75.0, 1, SOME 0.0, SOME 90.0, SOME 90.0, NONE, SOME 0.0),
    (199.0, 1, 60.0, 2, SOME 2.0, SOME 70.0, SOME 80.0, SOME 675.0, SOME 10.0),
    (550.0, 1, 69.0, 2, SOME 1.0, SOME 70.0, SOME 80.0, SOME 910.0, SOME 0.0),
    (54.0, 1, 72.0, 1, SOME 2.0, SOME 60.0, SOME 60.0, SOME 768.0, SOME ~3.0),
    (558.0, 1, 70.0, 1, SOME 0.0, SOME 90.0, SOME 90.0, SOME 1025.0, SOME 17.0),
    (207.0, 1, 66.0, 1, SOME 1.0, SOME 80.0, SOME 80.0, SOME 925.0, SOME 20.0),
    (92.0, 1, 50.0, 1, SOME 1.0, SOME 80.0, SOME 60.0, SOME 1075.0, SOME 13.0),
    (60.0, 1, 64.0, 1, SOME 1.0, SOME 80.0, SOME 90.0, SOME 993.0, SOME 0.0),
    (551.0, 0, 77.0, 2, SOME 2.0, SOME 80.0, SOME 60.0, SOME 750.0, SOME 28.0),
    (543.0, 0, 48.0, 2, SOME 0.0, SOME 90.0, SOME 60.0, NONE, SOME 4.0),
    (293.0, 1, 59.0, 2, SOME 1.0, SOME 80.0, SOME 80.0, SOME 925.0, SOME 52.0),
    (202.0, 1, 53.0, 1, SOME 1.0, SOME 80.0, SOME 80.0, NONE, SOME 20.0),
    (353.0, 1, 47.0, 1, SOME 0.0, SOME 100.0, SOME 90.0, SOME 1225.0, SOME 5.0),
    (511.0, 0, 55.0, 2, SOME 1.0, SOME 80.0, SOME 70.0, NONE, SOME 49.0),
    (267.0, 1, 67.0, 1, SOME 0.0, SOME 90.0, SOME 70.0, SOME 313.0, SOME 6.0),
    (511.0, 0, 74.0, 2, SOME 2.0, SOME 60.0, SOME 40.0, SOME 96.0, SOME 37.0),
    (371.0, 1, 58.0, 2, SOME 1.0, SOME 80.0, SOME 70.0, NONE, SOME 0.0),
    (387.0, 1, 56.0, 1, SOME 2.0, SOME 80.0, SOME 60.0, SOME 1075.0, NONE),
    (457.0, 1, 54.0, 1, SOME 1.0, SOME 90.0, SOME 90.0, SOME 975.0, SOME ~5.0),
    (337.0, 1, 56.0, 1, SOME 0.0, SOME 100.0, SOME 100.0, SOME 1500.0, SOME 15.0),
    (201.0, 1, 73.0, 2, SOME 2.0, SOME 70.0, SOME 60.0, SOME 1225.0, SOME ~16.0),
    (404.0, 0, 74.0, 1, SOME 1.0, SOME 80.0, SOME 70.0, SOME 413.0, SOME 38.0),
    (222.0, 1, 76.0, 1, SOME 2.0, SOME 70.0, SOME 70.0, SOME 1500.0, SOME 8.0),
    (62.0, 1, 65.0, 2, SOME 1.0, SOME 80.0, SOME 90.0, SOME 1075.0, SOME 0.0),
    (458.0, 0, 57.0, 1, SOME 1.0, SOME 80.0, SOME 100.0, SOME 513.0, SOME 30.0),
    (356.0, 0, 53.0, 2, SOME 1.0, SOME 90.0, SOME 90.0, NONE, SOME 2.0),
    (353.0, 1, 71.0, 1, SOME 0.0, SOME 100.0, SOME 80.0, SOME 775.0, SOME 2.0),
    (163.0, 1, 54.0, 1, SOME 1.0, SOME 90.0, SOME 80.0, SOME 1225.0, SOME 13.0),
    (31.0, 1, 82.0, 1, SOME 0.0, SOME 100.0, SOME 90.0, SOME 413.0, SOME 27.0),
    (340.0, 1, 59.0, 2, SOME 0.0, SOME 100.0, SOME 90.0, NONE, SOME 0.0),
    (229.0, 1, 70.0, 1, SOME 1.0, SOME 70.0, SOME 60.0, SOME 1175.0, SOME ~2.0),
    (444.0, 0, 60.0, 1, SOME 0.0, SOME 90.0, SOME 100.0, NONE, SOME 7.0),
    (315.0, 0, 62.0, 2, SOME 0.0, SOME 90.0, SOME 90.0, NONE, SOME 0.0),
    (182.0, 1, 53.0, 2, SOME 1.0, SOME 80.0, SOME 60.0, NONE, SOME 4.0),
    (156.0, 1, 55.0, 1, SOME 2.0, SOME 70.0, SOME 30.0, SOME 1025.0, SOME 10.0),
    (329.0, 1, 69.0, 1, SOME 2.0, SOME 70.0, SOME 80.0, SOME 713.0, SOME 20.0),
    (364.0, 0, 68.0, 2, SOME 1.0, SOME 90.0, SOME 90.0, NONE, SOME 7.0),
    (291.0, 1, 62.0, 1, SOME 2.0, SOME 70.0, SOME 60.0, SOME 475.0, SOME 27.0),
    (179.0, 1, 63.0, 1, SOME 1.0, SOME 80.0, SOME 70.0, SOME 538.0, SOME ~2.0),
    (376.0, 0, 56.0, 2, SOME 1.0, SOME 80.0, SOME 90.0, SOME 825.0, SOME 17.0),
    (384.0, 0, 62.0, 2, SOME 0.0, SOME 90.0, SOME 90.0, SOME 588.0, SOME 8.0),
    (268.0, 1, 44.0, 2, SOME 1.0, SOME 90.0, SOME 100.0, SOME 2450.0, SOME 2.0),
    (292.0, 0, 69.0, 1, SOME 2.0, SOME 60.0, SOME 70.0, SOME 2450.0, SOME 36.0),
    (142.0, 1, 63.0, 1, SOME 1.0, SOME 90.0, SOME 80.0, SOME 875.0, SOME 2.0),
    (413.0, 0, 64.0, 1, SOME 1.0, SOME 80.0, SOME 70.0, SOME 413.0, SOME 16.0),
    (266.0, 0, 57.0, 2, SOME 0.0, SOME 90.0, SOME 90.0, SOME 1075.0, SOME 3.0),
    (194.0, 1, 60.0, 2, SOME 1.0, SOME 80.0, SOME 60.0, NONE, SOME 33.0),
    (320.0, 1, 46.0, 1, SOME 0.0, SOME 100.0, SOME 100.0, SOME 860.0, SOME 4.0),
    (181.0, 1, 61.0, 1, SOME 1.0, SOME 90.0, SOME 90.0, SOME 730.0, SOME 0.0),
    (285.0, 1, 65.0, 1, SOME 0.0, SOME 100.0, SOME 90.0, SOME 1025.0, SOME 0.0),
    (301.0, 0, 61.0, 1, SOME 1.0, SOME 90.0, SOME 100.0, SOME 825.0, SOME 2.0),
    (348.0, 1, 58.0, 2, SOME 0.0, SOME 90.0, SOME 80.0, SOME 1225.0, SOME 10.0),
    (197.0, 1, 56.0, 1, SOME 1.0, SOME 90.0, SOME 60.0, SOME 768.0, SOME 37.0),
    (382.0, 0, 43.0, 2, SOME 0.0, SOME 100.0, SOME 90.0, SOME 338.0, SOME 6.0),
    (303.0, 0, 53.0, 1, SOME 1.0, SOME 90.0, SOME 80.0, SOME 1225.0, SOME 12.0),
    (296.0, 0, 59.0, 2, SOME 1.0, SOME 80.0, SOME 100.0, SOME 1025.0, SOME 0.0),
    (180.0, 1, 56.0, 1, SOME 2.0, SOME 60.0, SOME 80.0, SOME 1225.0, SOME ~2.0),
    (186.0, 1, 55.0, 2, SOME 1.0, SOME 80.0, SOME 70.0, NONE, NONE),
    (145.0, 1, 53.0, 2, SOME 1.0, SOME 80.0, SOME 90.0, SOME 588.0, SOME 13.0),
    (269.0, 0, 74.0, 2, SOME 0.0, SOME 100.0, SOME 100.0, SOME 588.0, SOME 0.0),
    (300.0, 0, 60.0, 1, SOME 0.0, SOME 100.0, SOME 100.0, SOME 975.0, SOME 5.0),
    (284.0, 0, 39.0, 1, SOME 0.0, SOME 100.0, SOME 90.0, SOME 1225.0, SOME ~5.0),
    (350.0, 1, 66.0, 2, SOME 0.0, SOME 90.0, SOME 100.0, SOME 1025.0, NONE),
    (272.0, 0, 65.0, 2, SOME 1.0, SOME 80.0, SOME 90.0, NONE, SOME ~1.0),
    (292.0, 0, 51.0, 2, SOME 0.0, SOME 90.0, SOME 80.0, SOME 1225.0, SOME 0.0),
    (332.0, 0, 45.0, 2, SOME 0.0, SOME 90.0, SOME 100.0, SOME 975.0, SOME 5.0),
    (285.0, 1, 72.0, 2, SOME 2.0, SOME 70.0, SOME 90.0, SOME 463.0, SOME 20.0),
    (259.0, 0, 58.0, 1, SOME 0.0, SOME 90.0, SOME 80.0, SOME 1300.0, SOME 8.0),
    (110.0, 1, 64.0, 1, SOME 1.0, SOME 80.0, SOME 60.0, SOME 1025.0, SOME 12.0),
    (286.0, 1, 53.0, 1, SOME 0.0, SOME 90.0, SOME 90.0, SOME 1225.0, SOME 8.0),
    (270.0, 1, 72.0, 1, SOME 1.0, SOME 80.0, SOME 90.0, SOME 488.0, SOME 14.0),
    (81.0, 1, 52.0, 1, SOME 2.0, SOME 60.0, SOME 70.0, SOME 1075.0, NONE),
    (131.0, 1, 50.0, 1, SOME 1.0, SOME 90.0, SOME 80.0, SOME 513.0, NONE),
    (225.0, 0, 64.0, 1, SOME 1.0, SOME 90.0, SOME 80.0, SOME 825.0, SOME 33.0),
    (269.0, 1, 71.0, 1, SOME 1.0, SOME 90.0, SOME 90.0, SOME 1300.0, SOME ~2.0),
    (225.0, 0, 70.0, 1, SOME 0.0, SOME 100.0, SOME 100.0, SOME 1175.0, SOME 6.0),
    (243.0, 0, 63.0, 2, SOME 1.0, SOME 80.0, SOME 90.0, SOME 825.0, SOME 0.0),
    (279.0, 0, 64.0, 1, SOME 1.0, SOME 90.0, SOME 90.0, NONE, SOME 4.0),
    (276.0, 0, 52.0, 2, SOME 0.0, SOME 100.0, SOME 80.0, SOME 975.0, SOME 0.0),
    (135.0, 1, 60.0, 1, SOME 1.0, SOME 90.0, SOME 70.0, SOME 1275.0, SOME 0.0),
    (79.0, 1, 64.0, 2, SOME 1.0, SOME 90.0, SOME 90.0, SOME 488.0, SOME 37.0),
    (59.0, 1, 73.0, 1, SOME 1.0, SOME 60.0, SOME 60.0, SOME 2200.0, SOME 5.0),
    (240.0, 0, 63.0, 2, SOME 0.0, SOME 90.0, SOME 100.0, SOME 1025.0, SOME 0.0),
    (202.0, 0, 50.0, 2, SOME 0.0, SOME 100.0, SOME 100.0, SOME 635.0, SOME 1.0),
    (235.0, 0, 63.0, 2, SOME 0.0, SOME 100.0, SOME 90.0, SOME 413.0, SOME 0.0),
    (105.0, 1, 62.0, 1, SOME 2.0, NONE, SOME 70.0, NONE, NONE),
    (224.0, 0, 55.0, 2, SOME 0.0, SOME 80.0, SOME 90.0, NONE, SOME 23.0),
    (239.0, 1, 50.0, 2, SOME 2.0, SOME 60.0, SOME 60.0, SOME 1025.0, SOME ~3.0),
    (237.0, 0, 69.0, 1, SOME 1.0, SOME 80.0, SOME 70.0, NONE, NONE),
    (173.0, 0, 59.0, 2, SOME 1.0, SOME 90.0, SOME 80.0, NONE, SOME 10.0),
    (252.0, 0, 60.0, 2, SOME 0.0, SOME 100.0, SOME 90.0, SOME 488.0, SOME ~2.0),
    (221.0, 0, 67.0, 1, SOME 1.0, SOME 80.0, SOME 70.0, SOME 413.0, SOME 23.0),
    (185.0, 0, 69.0, 1, SOME 1.0, SOME 90.0, SOME 70.0, SOME 1075.0, SOME 0.0),
    (92.0, 0, 64.0, 2, SOME 2.0, SOME 70.0, SOME 100.0, NONE, SOME 31.0),
    (13.0, 1, 65.0, 1, SOME 1.0, SOME 80.0, SOME 90.0, NONE, SOME 10.0),
    (222.0, 0, 65.0, 1, SOME 1.0, SOME 90.0, SOME 70.0, SOME 1025.0, SOME 18.0),
    (192.0, 0, 41.0, 2, SOME 1.0, SOME 90.0, SOME 80.0, NONE, SOME ~10.0),
    (183.0, 1, 76.0, 1, SOME 2.0, SOME 80.0, SOME 60.0, SOME 825.0, SOME 7.0),
    (211.0, 0, 70.0, 2, SOME 2.0, SOME 70.0, SOME 30.0, SOME 131.0, SOME 3.0),
    (175.0, 0, 57.0, 2, SOME 0.0, SOME 80.0, SOME 80.0, SOME 725.0, SOME 11.0),
    (197.0, 0, 67.0, 1, SOME 1.0, SOME 80.0, SOME 90.0, SOME 1500.0, SOME 2.0),
    (203.0, 0, 71.0, 2, SOME 1.0, SOME 80.0, SOME 90.0, SOME 1025.0, SOME 0.0),
    (116.0, 1, 76.0, 1, SOME 1.0, SOME 80.0, SOME 80.0, NONE, SOME 0.0),
    (188.0, 0, 77.0, 1, SOME 1.0, SOME 80.0, SOME 60.0, NONE, SOME 3.0),
    (191.0, 0, 39.0, 1, SOME 0.0, SOME 90.0, SOME 90.0, SOME 2350.0, SOME ~5.0),
    (105.0, 0, 75.0, 2, SOME 2.0, SOME 60.0, SOME 70.0, SOME 1025.0, SOME 5.0),
    (174.0, 0, 66.0, 1, SOME 1.0, SOME 90.0, SOME 100.0, SOME 1075.0, SOME 1.0),
    (177.0, 0, 58.0, 2, SOME 1.0, SOME 80.0, SOME 90.0, SOME 1060.0, SOME 0.0)
  ]

  fun lungSurvival () =
    {
      time = Tensor.fromRealVector ([228], RealVector.fromList (List.map #1 lungRows)),
      event = Tensor.fromList TensorDtype.i64 ([228], List.map (fn r => Int64.fromInt (#2 r)) lungRows),
      age = Tensor.fromRealVector ([228], RealVector.fromList (List.map #3 lungRows)),
      sex = Tensor.fromList TensorDtype.i64 ([228], List.map (fn r => Int64.fromInt (#4 r)) lungRows),
      phEcog = Vector.fromList (List.map #5 lungRows),
      phKarno = Vector.fromList (List.map #6 lungRows),
      patKarno = Vector.fromList (List.map #7 lungRows),
      mealCal = Vector.fromList (List.map #8 lungRows),
      wtLoss = Vector.fromList (List.map #9 lungRows)
    }

  val veteranRows : (int * string * real * int * real * real * real * int) list = [
    (1, "squamous", 72.0, 1, 60.0, 7.0, 69.0, 0),
    (1, "squamous", 411.0, 1, 70.0, 5.0, 64.0, 10),
    (1, "squamous", 228.0, 1, 60.0, 3.0, 38.0, 0),
    (1, "squamous", 126.0, 1, 60.0, 9.0, 63.0, 10),
    (1, "squamous", 118.0, 1, 70.0, 11.0, 65.0, 10),
    (1, "squamous", 10.0, 1, 20.0, 5.0, 49.0, 0),
    (1, "squamous", 82.0, 1, 40.0, 10.0, 69.0, 10),
    (1, "squamous", 110.0, 1, 80.0, 29.0, 68.0, 0),
    (1, "squamous", 314.0, 1, 50.0, 18.0, 43.0, 0),
    (1, "squamous", 100.0, 0, 70.0, 6.0, 70.0, 0),
    (1, "squamous", 42.0, 1, 60.0, 4.0, 81.0, 0),
    (1, "squamous", 8.0, 1, 40.0, 58.0, 63.0, 10),
    (1, "squamous", 144.0, 1, 30.0, 4.0, 63.0, 0),
    (1, "squamous", 25.0, 0, 80.0, 9.0, 52.0, 10),
    (1, "squamous", 11.0, 1, 70.0, 11.0, 48.0, 10),
    (1, "smallcell", 30.0, 1, 60.0, 3.0, 61.0, 0),
    (1, "smallcell", 384.0, 1, 60.0, 9.0, 42.0, 0),
    (1, "smallcell", 4.0, 1, 40.0, 2.0, 35.0, 0),
    (1, "smallcell", 54.0, 1, 80.0, 4.0, 63.0, 10),
    (1, "smallcell", 13.0, 1, 60.0, 4.0, 56.0, 0),
    (1, "smallcell", 123.0, 0, 40.0, 3.0, 55.0, 0),
    (1, "smallcell", 97.0, 0, 60.0, 5.0, 67.0, 0),
    (1, "smallcell", 153.0, 1, 60.0, 14.0, 63.0, 10),
    (1, "smallcell", 59.0, 1, 30.0, 2.0, 65.0, 0),
    (1, "smallcell", 117.0, 1, 80.0, 3.0, 46.0, 0),
    (1, "smallcell", 16.0, 1, 30.0, 4.0, 53.0, 10),
    (1, "smallcell", 151.0, 1, 50.0, 12.0, 69.0, 0),
    (1, "smallcell", 22.0, 1, 60.0, 4.0, 68.0, 0),
    (1, "smallcell", 56.0, 1, 80.0, 12.0, 43.0, 10),
    (1, "smallcell", 21.0, 1, 40.0, 2.0, 55.0, 10),
    (1, "smallcell", 18.0, 1, 20.0, 15.0, 42.0, 0),
    (1, "smallcell", 139.0, 1, 80.0, 2.0, 64.0, 0),
    (1, "smallcell", 20.0, 1, 30.0, 5.0, 65.0, 0),
    (1, "smallcell", 31.0, 1, 75.0, 3.0, 65.0, 0),
    (1, "smallcell", 52.0, 1, 70.0, 2.0, 55.0, 0),
    (1, "smallcell", 287.0, 1, 60.0, 25.0, 66.0, 10),
    (1, "smallcell", 18.0, 1, 30.0, 4.0, 60.0, 0),
    (1, "smallcell", 51.0, 1, 60.0, 1.0, 67.0, 0),
    (1, "smallcell", 122.0, 1, 80.0, 28.0, 53.0, 0),
    (1, "smallcell", 27.0, 1, 60.0, 8.0, 62.0, 0),
    (1, "smallcell", 54.0, 1, 70.0, 1.0, 67.0, 0),
    (1, "smallcell", 7.0, 1, 50.0, 7.0, 72.0, 0),
    (1, "smallcell", 63.0, 1, 50.0, 11.0, 48.0, 0),
    (1, "smallcell", 392.0, 1, 40.0, 4.0, 68.0, 0),
    (1, "smallcell", 10.0, 1, 40.0, 23.0, 67.0, 10),
    (1, "adeno", 8.0, 1, 20.0, 19.0, 61.0, 10),
    (1, "adeno", 92.0, 1, 70.0, 10.0, 60.0, 0),
    (1, "adeno", 35.0, 1, 40.0, 6.0, 62.0, 0),
    (1, "adeno", 117.0, 1, 80.0, 2.0, 38.0, 0),
    (1, "adeno", 132.0, 1, 80.0, 5.0, 50.0, 0),
    (1, "adeno", 12.0, 1, 50.0, 4.0, 63.0, 10),
    (1, "adeno", 162.0, 1, 80.0, 5.0, 64.0, 0),
    (1, "adeno", 3.0, 1, 30.0, 3.0, 43.0, 0),
    (1, "adeno", 95.0, 1, 80.0, 4.0, 34.0, 0),
    (1, "large", 177.0, 1, 50.0, 16.0, 66.0, 10),
    (1, "large", 162.0, 1, 80.0, 5.0, 62.0, 0),
    (1, "large", 216.0, 1, 50.0, 15.0, 52.0, 0),
    (1, "large", 553.0, 1, 70.0, 2.0, 47.0, 0),
    (1, "large", 278.0, 1, 60.0, 12.0, 63.0, 0),
    (1, "large", 12.0, 1, 40.0, 12.0, 68.0, 10),
    (1, "large", 260.0, 1, 80.0, 5.0, 45.0, 0),
    (1, "large", 200.0, 1, 80.0, 12.0, 41.0, 10),
    (1, "large", 156.0, 1, 70.0, 2.0, 66.0, 0),
    (1, "large", 182.0, 0, 90.0, 2.0, 62.0, 0),
    (1, "large", 143.0, 1, 90.0, 8.0, 60.0, 0),
    (1, "large", 105.0, 1, 80.0, 11.0, 66.0, 0),
    (1, "large", 103.0, 1, 80.0, 5.0, 38.0, 0),
    (1, "large", 250.0, 1, 70.0, 8.0, 53.0, 10),
    (1, "large", 100.0, 1, 60.0, 13.0, 37.0, 10),
    (2, "squamous", 999.0, 1, 90.0, 12.0, 54.0, 10),
    (2, "squamous", 112.0, 1, 80.0, 6.0, 60.0, 0),
    (2, "squamous", 87.0, 0, 80.0, 3.0, 48.0, 0),
    (2, "squamous", 231.0, 0, 50.0, 8.0, 52.0, 10),
    (2, "squamous", 242.0, 1, 50.0, 1.0, 70.0, 0),
    (2, "squamous", 991.0, 1, 70.0, 7.0, 50.0, 10),
    (2, "squamous", 111.0, 1, 70.0, 3.0, 62.0, 0),
    (2, "squamous", 1.0, 1, 20.0, 21.0, 65.0, 10),
    (2, "squamous", 587.0, 1, 60.0, 3.0, 58.0, 0),
    (2, "squamous", 389.0, 1, 90.0, 2.0, 62.0, 0),
    (2, "squamous", 33.0, 1, 30.0, 6.0, 64.0, 0),
    (2, "squamous", 25.0, 1, 20.0, 36.0, 63.0, 0),
    (2, "squamous", 357.0, 1, 70.0, 13.0, 58.0, 0),
    (2, "squamous", 467.0, 1, 90.0, 2.0, 64.0, 0),
    (2, "squamous", 201.0, 1, 80.0, 28.0, 52.0, 10),
    (2, "squamous", 1.0, 1, 50.0, 7.0, 35.0, 0),
    (2, "squamous", 30.0, 1, 70.0, 11.0, 63.0, 0),
    (2, "squamous", 44.0, 1, 60.0, 13.0, 70.0, 10),
    (2, "squamous", 283.0, 1, 90.0, 2.0, 51.0, 0),
    (2, "squamous", 15.0, 1, 50.0, 13.0, 40.0, 10),
    (2, "smallcell", 25.0, 1, 30.0, 2.0, 69.0, 0),
    (2, "smallcell", 103.0, 0, 70.0, 22.0, 36.0, 10),
    (2, "smallcell", 21.0, 1, 20.0, 4.0, 71.0, 0),
    (2, "smallcell", 13.0, 1, 30.0, 2.0, 62.0, 0),
    (2, "smallcell", 87.0, 1, 60.0, 2.0, 60.0, 0),
    (2, "smallcell", 2.0, 1, 40.0, 36.0, 44.0, 10),
    (2, "smallcell", 20.0, 1, 30.0, 9.0, 54.0, 10),
    (2, "smallcell", 7.0, 1, 20.0, 11.0, 66.0, 0),
    (2, "smallcell", 24.0, 1, 60.0, 8.0, 49.0, 0),
    (2, "smallcell", 99.0, 1, 70.0, 3.0, 72.0, 0),
    (2, "smallcell", 8.0, 1, 80.0, 2.0, 68.0, 0),
    (2, "smallcell", 99.0, 1, 85.0, 4.0, 62.0, 0),
    (2, "smallcell", 61.0, 1, 70.0, 2.0, 71.0, 0),
    (2, "smallcell", 25.0, 1, 70.0, 2.0, 70.0, 0),
    (2, "smallcell", 95.0, 1, 70.0, 1.0, 61.0, 0),
    (2, "smallcell", 80.0, 1, 50.0, 17.0, 71.0, 0),
    (2, "smallcell", 51.0, 1, 30.0, 87.0, 59.0, 10),
    (2, "smallcell", 29.0, 1, 40.0, 8.0, 67.0, 0),
    (2, "adeno", 24.0, 1, 40.0, 2.0, 60.0, 0),
    (2, "adeno", 18.0, 1, 40.0, 5.0, 69.0, 10),
    (2, "adeno", 83.0, 0, 99.0, 3.0, 57.0, 0),
    (2, "adeno", 31.0, 1, 80.0, 3.0, 39.0, 0),
    (2, "adeno", 51.0, 1, 60.0, 5.0, 62.0, 0),
    (2, "adeno", 90.0, 1, 60.0, 22.0, 50.0, 10),
    (2, "adeno", 52.0, 1, 60.0, 3.0, 43.0, 0),
    (2, "adeno", 73.0, 1, 60.0, 3.0, 70.0, 0),
    (2, "adeno", 8.0, 1, 50.0, 5.0, 66.0, 0),
    (2, "adeno", 36.0, 1, 70.0, 8.0, 61.0, 0),
    (2, "adeno", 48.0, 1, 10.0, 4.0, 81.0, 0),
    (2, "adeno", 7.0, 1, 40.0, 4.0, 58.0, 0),
    (2, "adeno", 140.0, 1, 70.0, 3.0, 63.0, 0),
    (2, "adeno", 186.0, 1, 90.0, 3.0, 60.0, 0),
    (2, "adeno", 84.0, 1, 80.0, 4.0, 62.0, 10),
    (2, "adeno", 19.0, 1, 50.0, 10.0, 42.0, 0),
    (2, "adeno", 45.0, 1, 40.0, 3.0, 69.0, 0),
    (2, "adeno", 80.0, 1, 40.0, 4.0, 63.0, 0),
    (2, "large", 52.0, 1, 60.0, 4.0, 45.0, 0),
    (2, "large", 164.0, 1, 70.0, 15.0, 68.0, 10),
    (2, "large", 19.0, 1, 30.0, 4.0, 39.0, 10),
    (2, "large", 53.0, 1, 60.0, 12.0, 66.0, 0),
    (2, "large", 15.0, 1, 30.0, 5.0, 63.0, 0),
    (2, "large", 43.0, 1, 60.0, 11.0, 49.0, 10),
    (2, "large", 340.0, 1, 80.0, 10.0, 64.0, 10),
    (2, "large", 133.0, 1, 75.0, 1.0, 65.0, 0),
    (2, "large", 111.0, 1, 60.0, 5.0, 64.0, 0),
    (2, "large", 231.0, 1, 70.0, 18.0, 67.0, 10),
    (2, "large", 378.0, 1, 80.0, 4.0, 65.0, 0),
    (2, "large", 49.0, 1, 30.0, 3.0, 37.0, 0)
  ]

  fun veteranSurvival () =
    {
      trt = Tensor.fromList TensorDtype.i64 ([137], List.map (fn r => Int64.fromInt (#1 r)) veteranRows),
      celltype = Vector.fromList (List.map #2 veteranRows),
      time = Tensor.fromRealVector ([137], RealVector.fromList (List.map #3 veteranRows)),
      event = Tensor.fromList TensorDtype.i64 ([137], List.map (fn r => Int64.fromInt (#4 r)) veteranRows),
      karno = Tensor.fromRealVector ([137], RealVector.fromList (List.map #5 veteranRows)),
      diagtime = Tensor.fromRealVector ([137], RealVector.fromList (List.map #6 veteranRows)),
      age = Tensor.fromRealVector ([137], RealVector.fromList (List.map #7 veteranRows)),
      prior = Tensor.fromList TensorDtype.i64 ([137], List.map (fn r => Int64.fromInt (#8 r)) veteranRows)
    }

  fun airPassengers () =
    {
      values = Tensor.fromRealVector ([144], RealVector.fromList [
        112.0, 118.0, 132.0, 129.0, 121.0, 135.0, 148.0, 148.0, 136.0, 119.0, 104.0, 118.0,
        115.0, 126.0, 141.0, 135.0, 125.0, 149.0, 170.0, 170.0, 158.0, 133.0, 114.0, 140.0,
        145.0, 150.0, 178.0, 163.0, 172.0, 178.0, 199.0, 199.0, 184.0, 162.0, 146.0, 166.0,
        171.0, 180.0, 193.0, 181.0, 183.0, 218.0, 230.0, 242.0, 209.0, 191.0, 172.0, 194.0,
        196.0, 196.0, 236.0, 235.0, 229.0, 243.0, 264.0, 272.0, 237.0, 211.0, 180.0, 201.0,
        204.0, 188.0, 235.0, 227.0, 234.0, 264.0, 302.0, 293.0, 259.0, 229.0, 203.0, 229.0,
        242.0, 233.0, 267.0, 269.0, 270.0, 315.0, 364.0, 347.0, 312.0, 274.0, 237.0, 278.0,
        284.0, 277.0, 317.0, 313.0, 318.0, 374.0, 413.0, 405.0, 355.0, 306.0, 271.0, 306.0,
        315.0, 301.0, 356.0, 348.0, 355.0, 422.0, 465.0, 467.0, 404.0, 347.0, 305.0, 336.0,
        340.0, 318.0, 362.0, 348.0, 363.0, 435.0, 491.0, 505.0, 404.0, 359.0, 310.0, 337.0,
        360.0, 342.0, 406.0, 396.0, 420.0, 472.0, 548.0, 559.0, 463.0, 407.0, 362.0, 405.0,
        417.0, 391.0, 419.0, 461.0, 472.0, 535.0, 622.0, 606.0, 508.0, 461.0, 390.0, 432.0
      ]),
      startYear = 1949,
      freq = 12
    }

  fun nileFlow () =
    {
      values = Tensor.fromRealVector ([100], RealVector.fromList [
        1120.0, 1160.0, 963.0, 1210.0, 1160.0, 1160.0, 813.0, 1230.0, 1370.0, 1140.0,
        995.0, 935.0, 1110.0, 994.0, 1020.0, 960.0, 1180.0, 799.0, 958.0, 1140.0,
        1100.0, 1210.0, 1150.0, 1250.0, 1260.0, 1220.0, 1030.0, 1100.0, 774.0, 840.0,
        874.0, 694.0, 940.0, 833.0, 701.0, 916.0, 692.0, 1020.0, 1050.0, 969.0,
        831.0, 726.0, 456.0, 824.0, 702.0, 1120.0, 1100.0, 832.0, 764.0, 821.0,
        768.0, 845.0, 864.0, 862.0, 698.0, 845.0, 744.0, 796.0, 1040.0, 759.0,
        781.0, 865.0, 845.0, 944.0, 984.0, 897.0, 822.0, 1010.0, 771.0, 676.0,
        649.0, 846.0, 812.0, 742.0, 801.0, 1040.0, 860.0, 874.0, 848.0, 890.0,
        744.0, 749.0, 838.0, 1050.0, 918.0, 986.0, 797.0, 923.0, 975.0, 815.0,
        1020.0, 906.0, 901.0, 1170.0, 912.0, 746.0, 919.0, 718.0, 714.0, 740.0
      ]),
      startYear = 1871
    }

  fun eightSchools () =
    {
      y = Tensor.fromRealVector ([8], RealVector.fromList [28.0, 8.0, ~3.0, 7.0, ~1.0, 1.0, 18.0, 12.0]),
      sigma = Tensor.fromRealVector ([8], RealVector.fromList [15.0, 10.0, 16.0, 11.0, 9.0, 11.0, 10.0, 18.0]),
      names = Vector.fromList ["A", "B", "C", "D", "E", "F", "G", "H"]
    }

  fun radonSubset () =
    let
      (* 50 observations across 10 Minnesota counties (logRadon, floor, uranium, countyIdx) *)
      val rows = [
        (0.7885, 1.0, ~0.6890, 0), (0.7885, 0.0, ~0.6890, 0), (1.0647, 0.0, ~0.6890, 0), (0.0000, 0.0, ~0.6890, 0), (1.1314, 0.0, ~0.6890, 0),
        (0.8755, 0.0, ~0.8473, 1), (1.4586, 0.0, ~0.8473, 1), (1.0647, 0.0, ~0.8473, 1), (1.6094, 1.0, ~0.8473, 1), (1.2238, 0.0, ~0.8473, 1),
        (1.9459, 0.0, 0.5205, 2),  (2.1401, 0.0, 0.5205, 2),  (1.1314, 1.0, 0.5205, 2),  (1.7047, 0.0, 0.5205, 2),  (1.8245, 0.0, 0.5205, 2),
        (1.6677, 0.0, 0.3489, 3),  (1.0986, 1.0, 0.3489, 3),  (2.3514, 0.0, 0.3489, 3),  (1.5041, 0.0, 0.3489, 3),  (1.8871, 0.0, 0.3489, 3),
        (1.4110, 0.0, 0.0680, 4),  (0.6931, 1.0, 0.0680, 4),  (1.6094, 0.0, 0.0680, 4),  (1.2528, 0.0, 0.0680, 4),  (1.7579, 0.0, 0.0680, 4),
        (1.3863, 0.0, ~0.1120, 5), (0.8329, 1.0, ~0.1120, 5), (1.5686, 0.0, ~0.1120, 5), (1.1632, 0.0, ~0.1120, 5), (1.4351, 0.0, ~0.1120, 5),
        (1.8718, 0.0, 0.4310, 6),  (1.2809, 1.0, 0.4310, 6),  (2.0794, 0.0, 0.4310, 6),  (1.9169, 0.0, 0.4310, 6),  (1.6487, 0.0, 0.4310, 6),
        (1.1939, 0.0, ~0.2410, 7), (0.5878, 1.0, ~0.2410, 7), (1.3350, 0.0, ~0.2410, 7), (0.9555, 0.0, ~0.2410, 7), (1.4816, 0.0, ~0.2410, 7),
        (0.7419, 0.0, ~0.5820, 8), (0.1823, 1.0, ~0.5820, 8), (0.9163, 0.0, ~0.5820, 8), (0.6419, 0.0, ~0.5820, 8), (1.0296, 0.0, ~0.5820, 8),
        (1.5261, 0.0, 0.1940, 9),  (0.8755, 1.0, 0.1940, 9),  (1.7405, 0.0, 0.1940, 9),  (1.3610, 0.0, 0.1940, 9),  (1.6292, 0.0, 0.1940, 9)
      ]
    in
      {
        logRadon = Tensor.fromRealVector ([50], RealVector.fromList (List.map #1 rows)),
        floor = Tensor.fromRealVector ([50], RealVector.fromList (List.map #2 rows)),
        uranium = Tensor.fromRealVector ([50], RealVector.fromList (List.map #3 rows)),
        countyIdx = Tensor.fromList TensorDtype.i64 ([50], List.map (fn r => Int64.fromInt (#4 r)) rows),
        countyNames = Vector.fromList [
          "AITKIN", "ANOKA", "BLUE EARTH", "CLAY", "GOODHUE",
          "HENNEPIN", "MOWER", "RAMSEY", "ST LOUIS", "WASHINGTON"
        ]
      }
    end

  (* ---- Deterministic Synthetic Generators ---- *)

  fun makeLinearInference {nSamples, nFeatures, noiseStd, colinear, seed} =
    let
      val () = checkPosInt ("nSamples", nSamples, #maxSamples lim)
      val () = checkPosInt ("nFeatures", nFeatures, #maxFeatures lim)
      val () = checkMatrixBytes ("makeLinearInference", nSamples, nFeatures)
      val () = checkNonNegReal ("noiseStd", noiseStd)
      val () = checkFiniteReal ("colinear", colinear)
      val () =
        if colinear < 0.0 orelse colinear >= 1.0 then
          StatsError.fail (StatsError.InvalidConfig, "colinear must lie in [0, 1)")
        else ()
      val g0 = Random.fromSeed seed
      val betaArr = RealArray.array (nFeatures, 0.0)
      fun initBeta (j, g) =
        if j >= nFeatures then g
        else
          let val (b, g') = drawStdNormal g
          in RealArray.update (betaArr, j, b * 1.5); initBeta (j + 1, g') end
      val g1 = initBeta (0, g0)
      val rho = colinear
      val scaleInnov = Math.sqrt (1.0 - rho * rho)
      val xArr = RealArray.array (nSamples * nFeatures, 0.0)
      val yArr = RealArray.array (nSamples, 0.0)
      fun genRows (i, g) =
        if i >= nSamples then g
        else
          let
            val rowOff = i * nFeatures
            fun genCols (j, prevX, curG, dotSum) =
              if j >= nFeatures then (curG, dotSum)
              else
                let
                  val (z, gNext) = drawStdNormal curG
                  val xVal = if j = 0 then z else rho * prevX + scaleInnov * z
                in
                  RealArray.update (xArr, rowOff + j, xVal);
                  genCols (j + 1, xVal, gNext, dotSum + xVal * RealArray.sub (betaArr, j))
                end
            val (gRow, lin) = genCols (0, 0.0, g, 0.0)
            val (eps, gNext) = drawStdNormal gRow
          in
            RealArray.update (yArr, i, lin + noiseStd * eps);
            genRows (i + 1, gNext)
          end
      val _ = genRows (0, g1)
    in
      {
        x = Tensor.fromRealVector ([nSamples, nFeatures], RealArray.vector xArr),
        y = Tensor.fromRealVector ([nSamples], RealArray.vector yArr),
        beta = Tensor.fromRealVector ([nFeatures], RealArray.vector betaArr),
        sigma = noiseStd
      }
    end

  fun makeGlmData {family, nSamples, nFeatures, seed} =
    let
      val () = checkPosInt ("nSamples", nSamples, #maxSamples lim)
      val () = checkPosInt ("nFeatures", nFeatures, #maxFeatures lim)
      val () = checkMatrixBytes ("makeGlmData", nSamples, nFeatures)
      val famLower = String.map Char.toLower family
      val () =
        case famLower of
          "gaussian" => ()
        | "binomial" => ()
        | "poisson" => ()
        | "gamma" => ()
        | "negbin" => ()
        | _ => StatsError.fail (StatsError.InvalidConfig, "unknown GLM family: " ^ family)
      val g0 = Random.fromSeed seed
      val scaleB = 1.0 / Math.sqrt (Real.fromInt nFeatures)
      val betaArr = RealArray.array (nFeatures, 0.0)
      fun initBeta (j, g) =
        if j >= nFeatures then g
        else
          let val (b, g') = drawStdNormal g
          in RealArray.update (betaArr, j, b * 0.8 * scaleB); initBeta (j + 1, g') end
      val g1 = initBeta (0, g0)
      val xArr = RealArray.array (nSamples * nFeatures, 0.0)
      val yArr = RealArray.array (nSamples, 0.0)
      val dispersion =
        case famLower of
          "gaussian" => 1.0
        | "binomial" => 1.0
        | "poisson" => 1.0
        | "gamma" => 0.25
        | "negbin" => 2.0
        | _ => 1.0

      fun sampleY (eta : real, g : Random.gen) : real * Random.gen =
        (case famLower of
          "gaussian" =>
            let val (z, g') = drawStdNormal g
            in (eta + z, g') end
        | "binomial" =>
            let
              val p = Special.expit eta
              val (k, g') = Dist.sampleDiscrete (Dist.Bernoulli {p = p}) g
            in (Real.fromInt k, g') end
        | "poisson" =>
            let
              val clampedEta = Real.max (~8.0, Real.min (5.0, eta))
              val lam = Math.exp clampedEta
              val (k, g') = Dist.sampleDiscrete (Dist.Poisson {lambda = lam}) g
            in (Real.fromInt k, g') end
        | "gamma" =>
            let
              val clampedEta = Real.max (~6.0, Real.min (6.0, eta))
              val mu = Math.exp clampedEta
              val shape = 4.0
              val (v, g') = Dist.sample (Dist.GammaDist {shape = shape, rate = shape / mu}) g
            in (v, g') end
        | "negbin" =>
            let
              val clampedEta = Real.max (~6.0, Real.min (4.5, eta))
              val mu = Math.exp clampedEta
              val r = 2.0
              val p = r / (r + mu)
              val (k, g') = Dist.sampleDiscrete (Dist.NegativeBinomial {r = r, p = p}) g
            in (Real.fromInt k, g') end
        | _ => (eta, g))

      fun genRows (i, g) =
        if i >= nSamples then g
        else
          let
            val rowOff = i * nFeatures
            fun genCols (j, curG, dotSum) =
              if j >= nFeatures then (curG, dotSum)
              else
                let val (xv, gNext) = drawStdNormal curG
                in
                  RealArray.update (xArr, rowOff + j, xv);
                  genCols (j + 1, gNext, dotSum + xv * RealArray.sub (betaArr, j))
                end
            val (gRow, eta) = genCols (0, g, 0.0)
            val (yv, gNext) = sampleY (eta, gRow)
          in
            RealArray.update (yArr, i, yv);
            genRows (i + 1, gNext)
          end
      val _ = genRows (0, g1)
    in
      {
        x = Tensor.fromRealVector ([nSamples, nFeatures], RealArray.vector xArr),
        y = Tensor.fromRealVector ([nSamples], RealArray.vector yArr),
        beta = Tensor.fromRealVector ([nFeatures], RealArray.vector betaArr),
        dispersion = dispersion
      }
    end

  fun makeMixedData {nGroups, nPerGroup, nFeatures, randomSlope, tau0, tau1, sigma, seed} =
    let
      val () = checkPosInt ("nGroups", nGroups, #maxGroups lim)
      val () = checkPosInt ("nPerGroup", nPerGroup, #maxSamples lim)
      val () = checkPosInt ("nFeatures", nFeatures, #maxFeatures lim)
      val nTotal =
        IntInf.fromInt nGroups * IntInf.fromInt nPerGroup
      val () =
        if nTotal > IntInf.fromInt (#maxSamples lim) then
          StatsError.fail (StatsError.LimitExceeded, "nGroups * nPerGroup exceeds maxSamples")
        else ()
      val nObs = IntInf.toInt nTotal
      val () = checkMatrixBytes ("makeMixedData", nObs, nFeatures)
      val () = checkNonNegReal ("tau0", tau0)
      val () = checkNonNegReal ("tau1", tau1)
      val () = checkPosReal ("sigma", sigma)
      val g0 = Random.fromSeed seed
      val betaArr = RealArray.array (nFeatures, 0.0)
      fun initBeta (j, g) =
        if j >= nFeatures then g
        else
          let val (b, g') = drawStdNormal g
          in RealArray.update (betaArr, j, b); initBeta (j + 1, g') end
      val g1 = initBeta (0, g0)
      val nReCols = if randomSlope then 2 else 1
      val bArr = RealArray.array (nGroups * nReCols, 0.0)
      fun initB (grp, g) =
        if grp >= nGroups then g
        else
          let
            val (z0, gA) = drawStdNormal g
            val () = RealArray.update (bArr, grp * nReCols, tau0 * z0)
          in
            if randomSlope then
              let val (z1, gB) = drawStdNormal gA
              in
                RealArray.update (bArr, grp * nReCols + 1, tau1 * z1);
                initB (grp + 1, gB)
              end
            else initB (grp + 1, gA)
          end
      val g2 = initB (0, g1)
      val xArr = RealArray.array (nObs * nFeatures, 0.0)
      val yArr = RealArray.array (nObs, 0.0)
      val grpArr = Array.array (nObs, Int64.fromInt 0)
      fun genObs (grp, k, idx, g) =
        if grp >= nGroups then g
        else if k >= nPerGroup then genObs (grp + 1, 0, idx, g)
        else
          let
            val rowOff = idx * nFeatures
            fun genCols (j, curG, dotSum) =
              if j >= nFeatures then (curG, dotSum)
              else
                let val (xv, gNext) = drawStdNormal curG
                in
                  RealArray.update (xArr, rowOff + j, xv);
                  genCols (j + 1, gNext, dotSum + xv * RealArray.sub (betaArr, j))
                end
            val (gRow, fe) = genCols (0, g, 0.0)
            val b0 = RealArray.sub (bArr, grp * nReCols)
            val b1 =
              if randomSlope then RealArray.sub (bArr, grp * nReCols + 1) * RealArray.sub (xArr, rowOff)
              else 0.0
            val (eps, gNext) = drawStdNormal gRow
          in
            Array.update (grpArr, idx, Int64.fromInt grp);
            RealArray.update (yArr, idx, fe + b0 + b1 + sigma * eps);
            genObs (grp, k + 1, idx + 1, gNext)
          end
      val _ = genObs (0, 0, 0, g2)
    in
      {
        x = Tensor.fromRealVector ([nObs, nFeatures], RealArray.vector xArr),
        y = Tensor.fromRealVector ([nObs], RealArray.vector yArr),
        group = Tensor.fromVector TensorDtype.i64 ([nObs], Array.vector grpArr),
        beta = Tensor.fromRealVector ([nFeatures], RealArray.vector betaArr),
        bTrue = Tensor.fromRealVector ([nGroups, nReCols], RealArray.vector bArr)
      }
    end

  fun makeSurvivalData {nSamples, nFeatures, censorRate, baselineRate, baselineShape, seed} =
    let
      val () = checkPosInt ("nSamples", nSamples, #maxSamples lim)
      val () = checkPosInt ("nFeatures", nFeatures, #maxFeatures lim)
      val () = checkMatrixBytes ("makeSurvivalData", nSamples, nFeatures)
      val () = checkFiniteReal ("censorRate", censorRate)
      val () =
        if censorRate < 0.0 orelse censorRate >= 1.0 then
          StatsError.fail (StatsError.InvalidConfig, "censorRate must lie in [0, 1)")
        else ()
      val () = checkPosReal ("baselineRate", baselineRate)
      val () = checkPosReal ("baselineShape", baselineShape)
      val g0 = Random.fromSeed seed
      val betaArr = RealArray.array (nFeatures, 0.0)
      fun initBeta (j, g) =
        if j >= nFeatures then g
        else
          let val (b, g') = drawStdNormal g
          in RealArray.update (betaArr, j, 0.5 * b); initBeta (j + 1, g') end
      val g1 = initBeta (0, g0)
      val xArr = RealArray.array (nSamples * nFeatures, 0.0)
      val tArr = RealArray.array (nSamples, 0.0)
      val eArr = Array.array (nSamples, Int64.fromInt 1)
      (* Calibrate exponential censoring rate for target censor fraction *)
      val censScale = if Real.== (censorRate, 0.0) then 0.0 else censorRate / (1.0 - censorRate)
      fun genRows (i, g) =
        if i >= nSamples then g
        else
          let
            val rowOff = i * nFeatures
            fun genCols (j, curG, dotSum) =
              if j >= nFeatures then (curG, dotSum)
              else
                let val (xv, gNext) = drawStdNormal curG
                in
                  RealArray.update (xArr, rowOff + j, xv);
                  genCols (j + 1, gNext, dotSum + xv * RealArray.sub (betaArr, j))
                end
            val (gRow, eta) = genCols (0, g, 0.0)
            val (u1, gA) = Random.real gRow
            val uPos = if u1 > 1.0e~15 then u1 else 1.0e~15
            val expEta = Math.exp (Real.max (~8.0, Real.min (8.0, eta)))
            val tEvent = Math.pow (~(Math.ln uPos) / (baselineRate * expEta), 1.0 / baselineShape)
          in
            if Real.== (censorRate, 0.0) then (
              RealArray.update (tArr, i, tEvent);
              Array.update (eArr, i, Int64.fromInt 1);
              genRows (i + 1, gA)
            ) else
              let
                val (u2, gB) = Random.real gA
                val u2Pos = if u2 > 1.0e~15 then u2 else 1.0e~15
                val cRate = baselineRate * censScale
                val tCens = ~(Math.ln u2Pos) / cRate
              in
                if tEvent <= tCens then (
                  RealArray.update (tArr, i, tEvent);
                  Array.update (eArr, i, Int64.fromInt 1)
                ) else (
                  RealArray.update (tArr, i, tCens);
                  Array.update (eArr, i, Int64.fromInt 0)
                );
                genRows (i + 1, gB)
              end
          end
      val _ = genRows (0, g1)
    in
      {
        x = Tensor.fromRealVector ([nSamples, nFeatures], RealArray.vector xArr),
        time = Tensor.fromRealVector ([nSamples], RealArray.vector tArr),
        event = Tensor.fromVector TensorDtype.i64 ([nSamples], Array.vector eArr),
        beta = Tensor.fromRealVector ([nFeatures], RealArray.vector betaArr)
      }
    end

  fun checkFiniteRealVec (name : string, v : real vector) : unit =
    let
      val n = Vector.length v
      fun loop i =
        if i >= n then ()
        else if not (Real.isFinite (Vector.sub (v, i))) then
          StatsError.fail (StatsError.NonFiniteInput, name ^ " contains non-finite value")
        else loop (i + 1)
    in
      loop 0
    end

  fun makeArimaSeries {n, ar, ma, d, sigma, mean, seed} =
    let
      val () = checkPosInt ("n", n, #maxSamples lim)
      val () = checkNonNegInt ("d", d, #maxOrder lim)
      val p = Vector.length ar
      val q = Vector.length ma
      val () = checkNonNegInt ("ar order", p, #maxOrder lim)
      val () = checkNonNegInt ("ma order", q, #maxOrder lim)
      val () = checkPosReal ("sigma", sigma)
      val () = checkFiniteReal ("mean", mean)
      val () = checkFiniteRealVec ("ar", ar)
      val () = checkFiniteRealVec ("ma", ma)
      val () = checkArStationary ar
      val arSum = Vector.foldl (op +) 0.0 ar
      val intercept = mean * (1.0 - arSum)
      val burn = 100
      val total = n + burn
      val epsArr = RealArray.array (total, 0.0)
      val wArr = RealArray.array (total, 0.0)
      val g0 = Random.fromSeed seed
      fun genEps (t, g) =
        if t >= total then g
        else
          let val (z, g') = drawStdNormal g
          in RealArray.update (epsArr, t, sigma * z); genEps (t + 1, g') end
      val _ = genEps (0, g0)
      fun armaLoop t =
        if t >= total then ()
        else
          let
            fun sumAr (i, acc) =
              if i >= p orelse t - i - 1 < 0 then acc
              else sumAr (i + 1, acc + Vector.sub (ar, i) * RealArray.sub (wArr, t - i - 1))
            fun sumMa (j, acc) =
              if j >= q orelse t - j - 1 < 0 then acc
              else sumMa (j + 1, acc + Vector.sub (ma, j) * RealArray.sub (epsArr, t - j - 1))
            val wt = intercept + sumAr (0, 0.0) + RealArray.sub (epsArr, t) + sumMa (0, 0.0)
          in
            if not (Real.isFinite wt) then
              StatsError.fail (StatsError.NonStationary, "makeArimaSeries: AR process diverged (non-stationary)")
            else (
              RealArray.update (wArr, t, wt);
              armaLoop (t + 1)
            )
          end
      val () = armaLoop 0
      val yArr = RealArray.tabulate (n, fn i => RealArray.sub (wArr, burn + i))
      val innArr = RealArray.tabulate (n, fn i => RealArray.sub (epsArr, burn + i))
      fun integrateOnce () =
        let
          fun accLoop (i, s) =
            if i >= n then ()
            else
              let val s' = s + RealArray.sub (yArr, i)
              in
                if not (Real.isFinite s') then
                  StatsError.fail (StatsError.NonFiniteInput, "makeArimaSeries: integrated series overflowed")
                else (
                  RealArray.update (yArr, i, s');
                  accLoop (i + 1, s')
                )
              end
        in
          accLoop (0, 0.0)
        end
      fun integ k =
        if k >= d then ()
        else (integrateOnce (); integ (k + 1))
      val () = integ 0
    in
      {
        y = Tensor.fromRealVector ([n], RealArray.vector yArr),
        innovations = Tensor.fromRealVector ([n], RealArray.vector innArr)
      }
    end

  fun makeGarchSeries {n, omega, alpha, beta, mu, seed} =
    let
      val () = checkPosInt ("n", n, #maxSamples lim)
      val () = checkPosReal ("omega", omega)
      val () = checkFiniteReal ("mu", mu)
      val q = Vector.length alpha
      val p = Vector.length beta
      val () = checkNonNegInt ("alpha order", q, #maxOrder lim)
      val () = checkNonNegInt ("beta order", p, #maxOrder lim)
      val () = checkFiniteRealVec ("alpha", alpha)
      val () = checkFiniteRealVec ("beta", beta)
      val sumA = Vector.foldl (fn (x, acc) =>
        if x < 0.0 then StatsError.fail (StatsError.InvalidConfig, "alpha must be >= 0")
        else acc + x) 0.0 alpha
      val sumB = Vector.foldl (fn (x, acc) =>
        if x < 0.0 then StatsError.fail (StatsError.InvalidConfig, "beta must be >= 0")
        else acc + x) 0.0 beta
      val persist = sumA + sumB
      val () =
        if persist >= 1.0 then
          StatsError.fail (StatsError.NonStationary, "makeGarchSeries requires sum(alpha) + sum(beta) < 1")
        else ()
      val uncondVar = omega / (1.0 - persist)
      val () =
        if not (Real.isFinite uncondVar) orelse uncondVar <= 0.0 then
          StatsError.fail (StatsError.NonStationary, "makeGarchSeries: unconditional variance overflowed")
        else ()
      val burn = 200
      val total = n + burn
      val epsArr = RealArray.array (total, 0.0)
      val sigArr = RealArray.array (total, Math.sqrt uncondVar)
      val g0 = Random.fromSeed seed
      fun loop (t, g) =
        if t >= total then g
        else
          let
            fun sumAlpha (i, acc) =
              if i >= q then acc
              else
                let val e2 = if t - i - 1 >= 0 then let val e = RealArray.sub (epsArr, t - i - 1) in e * e end else uncondVar
                in sumAlpha (i + 1, acc + Vector.sub (alpha, i) * e2) end
            fun sumBeta (j, acc) =
              if j >= p then acc
              else
                let val s2 = if t - j - 1 >= 0 then let val s = RealArray.sub (sigArr, t - j - 1) in s * s end else uncondVar
                in sumBeta (j + 1, acc + Vector.sub (beta, j) * s2) end
            val h = omega + sumAlpha (0, 0.0) + sumBeta (0, 0.0)
            val () =
              if not (Real.isFinite h) orelse h <= 0.0 then
                StatsError.fail (StatsError.NonStationary, "makeGarchSeries: conditional variance diverged")
              else ()
            val s = Math.sqrt h
            val (z, g') = drawStdNormal g
          in
            RealArray.update (sigArr, t, s);
            RealArray.update (epsArr, t, s * z);
            loop (t + 1, g')
          end
      val _ = loop (0, g0)
    in
      {
        y = Tensor.fromRealVector ([n], RealVector.tabulate (n, fn i => mu + RealArray.sub (epsArr, burn + i))),
        sigma = Tensor.fromRealVector ([n], RealVector.tabulate (n, fn i => RealArray.sub (sigArr, burn + i)))
      }
    end

  fun makeVarSeries {n, nVars, lags, seed} =
    let
      val () = checkPosInt ("n", n, #maxSamples lim)
      val () = checkPosInt ("nVars", nVars, #maxFeatures lim)
      val () = checkPosInt ("lags", lags, #maxOrder lim)
      val () = checkMatrixBytes ("makeVarSeries.y", n + 50, nVars)
      val () = checkMatrixBytes ("makeVarSeries.coefs", nVars, nVars)
      val g0 = Random.fromSeed seed
      (* Build stable VAR(p) matrices A_1, ..., A_p with ||A_l||_inf <= 0.65 / lags *)
      fun buildCoefs (l, curG, acc) =
        if l > lags then (List.rev acc, curG)
        else
          let
            val arr = RealArray.array (nVars * nVars, 0.0)
            val diagTarget = 0.45 / Real.fromInt lags
            val offScale = 0.20 / (Real.fromInt lags * Real.fromInt (Int.max (1, nVars - 1)))
            fun fill (r, c, g) =
              if r >= nVars then g
              else if c >= nVars then fill (r + 1, 0, g)
              else
                let
                  val (u, g') = Random.real g
                  val v =
                    if r = c then diagTarget * (0.6 + 0.8 * u)
                    else offScale * (2.0 * u - 1.0)
                in
                  RealArray.update (arr, r * nVars + c, v);
                  fill (r, c + 1, g')
                end
            val nextG = fill (0, 0, curG)
          in
            buildCoefs (l + 1, nextG, Tensor.fromRealVector ([nVars, nVars], RealArray.vector arr) :: acc)
          end
      val (coefs, g1) = buildCoefs (1, g0, [])
      (* Build SPD innovation covariance Sigma = L L^T *)
      val lArr = RealArray.array (nVars * nVars, 0.0)
      fun fillL (r, c, g) =
        if r >= nVars then g
        else if c > r then fillL (r + 1, 0, g)
        else if r = c then (
          RealArray.update (lArr, r * nVars + c, 1.0);
          fillL (r, c + 1, g)
        ) else
          let val (u, g') = Random.real g
          in
            RealArray.update (lArr, r * nVars + c, 0.3 * (2.0 * u - 1.0));
            fillL (r, c + 1, g')
          end
      val g2 = fillL (0, 0, g1)
      val lMat = Tensor.fromRealVector ([nVars, nVars], RealArray.vector lArr)
      val covMat = Blas.matmul (lMat, Tensor.transpose lMat)
      val burn = 50
      val total = n + burn
      val yArr = RealArray.array (total * nVars, 0.0)
      val coefVecs = Vector.fromList (List.map Tensor.toRealVector coefs)
      fun simStep (t, g) =
        if t >= total then g
        else
          let
            val z = RealArray.array (nVars, 0.0)
            fun drawZ (j, curG) =
              if j >= nVars then curG
              else
                let val (zv, g') = drawStdNormal curG
                in RealArray.update (z, j, zv); drawZ (j + 1, g') end
            val g' = drawZ (0, g)
            val rowOff = t * nVars
            fun compRow r =
              if r >= nVars then ()
              else
                let
                  fun sumLag (l, acc) =
                    if l >= lags orelse t - l - 1 < 0 then acc
                    else
                      let
                        val aMat = Vector.sub (coefVecs, l)
                        val prevOff = (t - l - 1) * nVars
                        fun sumCol (c, s) =
                          if c >= nVars then s
                          else sumCol (c + 1, s + RealVector.sub (aMat, r * nVars + c) * RealArray.sub (yArr, prevOff + c))
                      in
                        sumLag (l + 1, acc + sumCol (0, 0.0))
                      end
                  fun sumNoise (c, s) =
                    if c > r then s
                    else sumNoise (c + 1, s + RealArray.sub (lArr, r * nVars + c) * RealArray.sub (z, c))
                in
                  RealArray.update (yArr, rowOff + r, sumLag (0, 0.0) + sumNoise (0, 0.0));
                  compRow (r + 1)
                end
          in
            compRow 0;
            simStep (t + 1, g')
          end
      val _ = simStep (0, g2)
      val outArr = RealArray.tabulate (n * nVars, fn idx => RealArray.sub (yArr, burn * nVars + idx))
    in
      {
        y = Tensor.fromRealVector ([n, nVars], RealArray.vector outArr),
        coefs = coefs,
        cov = covMat
      }
    end
end
