(* Internal table of all 230 crystallographic space groups (530 Hall settings)
   with Hermann-Mauguin / Hall symbols and exact rational Seitz generators. *)
structure ChemSpacegroups =
struct
  type sg_entry = {
    hallNumber : int,
    number : int,
    hmShort : string,
    hmFull : string,
    hallSymbol : string,
    choice : string,
    generators : string list
  }

  val entries : sg_entry vector = Vector.fromList [
    {hallNumber = 1, number = 1, hmShort = "P1", hmFull = "P 1", hallSymbol = "P 1", choice = "", generators = []},
    {hallNumber = 2, number = 2, hmShort = "P-1", hmFull = "P -1", hallSymbol = "-P 1", choice = "", generators = ["-x,-y,-z"]},
    {hallNumber = 3, number = 3, hmShort = "P2", hmFull = "P 1 2 1", hallSymbol = "P 2y", choice = "b", generators = ["-x,y,-z"]},
    {hallNumber = 4, number = 3, hmShort = "P2", hmFull = "P 1 1 2", hallSymbol = "P 2", choice = "c", generators = ["-x,-y,z"]},
    {hallNumber = 5, number = 3, hmShort = "P2", hmFull = "P 2 1 1", hallSymbol = "P 2x", choice = "a", generators = ["x,-y,-z"]},
    {hallNumber = 6, number = 4, hmShort = "P2_1", hmFull = "P 1 2_1 1", hallSymbol = "P 2yb", choice = "b", generators = ["-x,y+1/2,-z"]},
    {hallNumber = 7, number = 4, hmShort = "P2_1", hmFull = "P 1 1 2_1", hallSymbol = "P 2c", choice = "c", generators = ["-x,-y,z+1/2"]},
    {hallNumber = 8, number = 4, hmShort = "P2_1", hmFull = "P 2_1 1 1", hallSymbol = "P 2xa", choice = "a", generators = ["x+1/2,-y,-z"]},
    {hallNumber = 9, number = 5, hmShort = "C2", hmFull = "C 1 2 1", hallSymbol = "C 2y", choice = "b1", generators = ["-x,y,-z", "x+1/2,y+1/2,z"]},
    {hallNumber = 10, number = 5, hmShort = "C2", hmFull = "A 1 2 1", hallSymbol = "A 2y", choice = "b2", generators = ["-x,y,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 11, number = 5, hmShort = "C2", hmFull = "I 1 2 1", hallSymbol = "I 2y", choice = "b3", generators = ["-x,y,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 12, number = 5, hmShort = "C2", hmFull = "A 1 1 2", hallSymbol = "A 2", choice = "c1", generators = ["-x,-y,z", "x,y+1/2,z+1/2"]},
    {hallNumber = 13, number = 5, hmShort = "C2", hmFull = "B 1 1 2", hallSymbol = "B 2", choice = "c2", generators = ["-x,-y,z", "x+1/2,y,z+1/2"]},
    {hallNumber = 14, number = 5, hmShort = "C2", hmFull = "I 1 1 2", hallSymbol = "I 2", choice = "c3", generators = ["-x,-y,z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 15, number = 5, hmShort = "C2", hmFull = "B 2 1 1", hallSymbol = "B 2x", choice = "a1", generators = ["x,-y,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 16, number = 5, hmShort = "C2", hmFull = "C 2 1 1", hallSymbol = "C 2x", choice = "a2", generators = ["x,-y,-z", "x+1/2,y+1/2,z"]},
    {hallNumber = 17, number = 5, hmShort = "C2", hmFull = "I 2 1 1", hallSymbol = "I 2x", choice = "a3", generators = ["x,-y,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 18, number = 6, hmShort = "Pm", hmFull = "P 1 m 1", hallSymbol = "P -2y", choice = "b", generators = ["x,-y,z"]},
    {hallNumber = 19, number = 6, hmShort = "Pm", hmFull = "P 1 1 m", hallSymbol = "P -2", choice = "c", generators = ["x,y,-z"]},
    {hallNumber = 20, number = 6, hmShort = "Pm", hmFull = "P m 1 1", hallSymbol = "P -2x", choice = "a", generators = ["-x,y,z"]},
    {hallNumber = 21, number = 7, hmShort = "Pc", hmFull = "P 1 c 1", hallSymbol = "P -2yc", choice = "b1", generators = ["x,-y,z+1/2"]},
    {hallNumber = 22, number = 7, hmShort = "Pc", hmFull = "P 1 n 1", hallSymbol = "P -2yac", choice = "b2", generators = ["x+1/2,-y,z+1/2"]},
    {hallNumber = 23, number = 7, hmShort = "Pc", hmFull = "P 1 a 1", hallSymbol = "P -2ya", choice = "b3", generators = ["x+1/2,-y,z"]},
    {hallNumber = 24, number = 7, hmShort = "Pc", hmFull = "P 1 1 a", hallSymbol = "P -2a", choice = "c1", generators = ["x+1/2,y,-z"]},
    {hallNumber = 25, number = 7, hmShort = "Pc", hmFull = "P 1 1 n", hallSymbol = "P -2ab", choice = "c2", generators = ["x+1/2,y+1/2,-z"]},
    {hallNumber = 26, number = 7, hmShort = "Pc", hmFull = "P 1 1 b", hallSymbol = "P -2b", choice = "c3", generators = ["x,y+1/2,-z"]},
    {hallNumber = 27, number = 7, hmShort = "Pc", hmFull = "P b 1 1", hallSymbol = "P -2xb", choice = "a1", generators = ["-x,y+1/2,z"]},
    {hallNumber = 28, number = 7, hmShort = "Pc", hmFull = "P n 1 1", hallSymbol = "P -2xbc", choice = "a2", generators = ["-x,y+1/2,z+1/2"]},
    {hallNumber = 29, number = 7, hmShort = "Pc", hmFull = "P c 1 1", hallSymbol = "P -2xc", choice = "a3", generators = ["-x,y,z+1/2"]},
    {hallNumber = 30, number = 8, hmShort = "Cm", hmFull = "C 1 m 1", hallSymbol = "C -2y", choice = "b1", generators = ["x,-y,z", "x+1/2,y+1/2,z"]},
    {hallNumber = 31, number = 8, hmShort = "Cm", hmFull = "A 1 m 1", hallSymbol = "A -2y", choice = "b2", generators = ["x,-y,z", "x,y+1/2,z+1/2"]},
    {hallNumber = 32, number = 8, hmShort = "Cm", hmFull = "I 1 m 1", hallSymbol = "I -2y", choice = "b3", generators = ["x,-y,z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 33, number = 8, hmShort = "Cm", hmFull = "A 1 1 m", hallSymbol = "A -2", choice = "c1", generators = ["x,y,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 34, number = 8, hmShort = "Cm", hmFull = "B 1 1 m", hallSymbol = "B -2", choice = "c2", generators = ["x,y,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 35, number = 8, hmShort = "Cm", hmFull = "I 1 1 m", hallSymbol = "I -2", choice = "c3", generators = ["x,y,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 36, number = 8, hmShort = "Cm", hmFull = "B m 1 1", hallSymbol = "B -2x", choice = "a1", generators = ["-x,y,z", "x+1/2,y,z+1/2"]},
    {hallNumber = 37, number = 8, hmShort = "Cm", hmFull = "C m 1 1", hallSymbol = "C -2x", choice = "a2", generators = ["-x,y,z", "x+1/2,y+1/2,z"]},
    {hallNumber = 38, number = 8, hmShort = "Cm", hmFull = "I m 1 1", hallSymbol = "I -2x", choice = "a3", generators = ["-x,y,z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 39, number = 9, hmShort = "Cc", hmFull = "C 1 c 1", hallSymbol = "C -2yc", choice = "b1", generators = ["x,-y,z+1/2", "x+1/2,y+1/2,z"]},
    {hallNumber = 40, number = 9, hmShort = "Cc", hmFull = "A 1 n 1", hallSymbol = "A -2yab", choice = "b2", generators = ["x+1/2,-y+1/2,z", "x,y+1/2,z+1/2"]},
    {hallNumber = 41, number = 9, hmShort = "Cc", hmFull = "I 1 a 1", hallSymbol = "I -2ya", choice = "b3", generators = ["x+1/2,-y,z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 42, number = 9, hmShort = "Cc", hmFull = "A 1 a 1", hallSymbol = "A -2ya", choice = "-b1", generators = ["x+1/2,-y,z", "x,y+1/2,z+1/2"]},
    {hallNumber = 43, number = 9, hmShort = "Cc", hmFull = "C 1 n 1", hallSymbol = "C -2yac", choice = "-b2", generators = ["x+1/2,-y,z+1/2", "x+1/2,y+1/2,z"]},
    {hallNumber = 44, number = 9, hmShort = "Cc", hmFull = "I 1 c 1", hallSymbol = "I -2yc", choice = "-b3", generators = ["x,-y,z+1/2", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 45, number = 9, hmShort = "Cc", hmFull = "A 1 1 a", hallSymbol = "A -2a", choice = "c1", generators = ["x+1/2,y,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 46, number = 9, hmShort = "Cc", hmFull = "B 1 1 n", hallSymbol = "B -2ab", choice = "c2", generators = ["x+1/2,y+1/2,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 47, number = 9, hmShort = "Cc", hmFull = "I 1 1 b", hallSymbol = "I -2b", choice = "c3", generators = ["x,y+1/2,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 48, number = 9, hmShort = "Cc", hmFull = "B 1 1 b", hallSymbol = "B -2b", choice = "-c1", generators = ["x,y+1/2,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 49, number = 9, hmShort = "Cc", hmFull = "A 1 1 n", hallSymbol = "A -2ab", choice = "-c2", generators = ["x+1/2,y+1/2,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 50, number = 9, hmShort = "Cc", hmFull = "I 1 1 a", hallSymbol = "I -2a", choice = "-c3", generators = ["x+1/2,y,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 51, number = 9, hmShort = "Cc", hmFull = "B b 1 1", hallSymbol = "B -2xb", choice = "a1", generators = ["-x,y+1/2,z", "x+1/2,y,z+1/2"]},
    {hallNumber = 52, number = 9, hmShort = "Cc", hmFull = "C n 1 1", hallSymbol = "C -2xac", choice = "a2", generators = ["-x+1/2,y,z+1/2", "x+1/2,y+1/2,z"]},
    {hallNumber = 53, number = 9, hmShort = "Cc", hmFull = "I c 1 1", hallSymbol = "I -2xc", choice = "a3", generators = ["-x,y,z+1/2", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 54, number = 9, hmShort = "Cc", hmFull = "C c 1 1", hallSymbol = "C -2xc", choice = "-a1", generators = ["-x,y,z+1/2", "x+1/2,y+1/2,z"]},
    {hallNumber = 55, number = 9, hmShort = "Cc", hmFull = "B n 1 1", hallSymbol = "B -2xab", choice = "-a2", generators = ["-x+1/2,y+1/2,z", "x+1/2,y,z+1/2"]},
    {hallNumber = 56, number = 9, hmShort = "Cc", hmFull = "I b 1 1", hallSymbol = "I -2xb", choice = "-a3", generators = ["-x,y+1/2,z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 57, number = 10, hmShort = "P2/m", hmFull = "P 1 2/m 1", hallSymbol = "-P 2y", choice = "b", generators = ["-x,-y,-z", "-x,y,-z"]},
    {hallNumber = 58, number = 10, hmShort = "P2/m", hmFull = "P 1 1 2/m", hallSymbol = "-P 2", choice = "c", generators = ["-x,-y,-z", "-x,-y,z"]},
    {hallNumber = 59, number = 10, hmShort = "P2/m", hmFull = "P 2/m 1 1", hallSymbol = "-P 2x", choice = "a", generators = ["-x,-y,-z", "x,-y,-z"]},
    {hallNumber = 60, number = 11, hmShort = "P2_1/m", hmFull = "P 1 2_1/m 1", hallSymbol = "-P 2yb", choice = "b", generators = ["-x,-y,-z", "-x,y+1/2,-z"]},
    {hallNumber = 61, number = 11, hmShort = "P2_1/m", hmFull = "P 1 1 2_1/m", hallSymbol = "-P 2c", choice = "c", generators = ["-x,-y,-z", "-x,-y,z+1/2"]},
    {hallNumber = 62, number = 11, hmShort = "P2_1/m", hmFull = "P 2_1/m 1 1", hallSymbol = "-P 2xa", choice = "a", generators = ["-x,-y,-z", "x+1/2,-y,-z"]},
    {hallNumber = 63, number = 12, hmShort = "C2/m", hmFull = "C 1 2/m 1", hallSymbol = "-C 2y", choice = "b1", generators = ["-x,-y,-z", "-x,y,-z", "x+1/2,y+1/2,z"]},
    {hallNumber = 64, number = 12, hmShort = "C2/m", hmFull = "A 1 2/m 1", hallSymbol = "-A 2y", choice = "b2", generators = ["-x,-y,-z", "-x,y,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 65, number = 12, hmShort = "C2/m", hmFull = "I 1 2/m 1", hallSymbol = "-I 2y", choice = "b3", generators = ["-x,-y,-z", "-x,y,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 66, number = 12, hmShort = "C2/m", hmFull = "A 1 1 2/m", hallSymbol = "-A 2", choice = "c1", generators = ["-x,-y,-z", "-x,-y,z", "x,y+1/2,z+1/2"]},
    {hallNumber = 67, number = 12, hmShort = "C2/m", hmFull = "B 1 1 2/m", hallSymbol = "-B 2", choice = "c2", generators = ["-x,-y,-z", "-x,-y,z", "x+1/2,y,z+1/2"]},
    {hallNumber = 68, number = 12, hmShort = "C2/m", hmFull = "I 1 1 2/m", hallSymbol = "-I 2", choice = "c3", generators = ["-x,-y,-z", "-x,-y,z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 69, number = 12, hmShort = "C2/m", hmFull = "B 2/m 1 1", hallSymbol = "-B 2x", choice = "a1", generators = ["-x,-y,-z", "x,-y,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 70, number = 12, hmShort = "C2/m", hmFull = "C 2/m 1 1", hallSymbol = "-C 2x", choice = "a2", generators = ["-x,-y,-z", "x,-y,-z", "x+1/2,y+1/2,z"]},
    {hallNumber = 71, number = 12, hmShort = "C2/m", hmFull = "I 2/m 1 1", hallSymbol = "-I 2x", choice = "a3", generators = ["-x,-y,-z", "x,-y,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 72, number = 13, hmShort = "P2/c", hmFull = "P 1 2/c 1", hallSymbol = "-P 2yc", choice = "b1", generators = ["-x,-y,-z", "-x,y,-z+1/2"]},
    {hallNumber = 73, number = 13, hmShort = "P2/c", hmFull = "P 1 2/n 1", hallSymbol = "-P 2yac", choice = "b2", generators = ["-x,-y,-z", "-x+1/2,y,-z+1/2"]},
    {hallNumber = 74, number = 13, hmShort = "P2/c", hmFull = "P 1 2/a 1", hallSymbol = "-P 2ya", choice = "b3", generators = ["-x,-y,-z", "-x+1/2,y,-z"]},
    {hallNumber = 75, number = 13, hmShort = "P2/c", hmFull = "P 1 1 2/a", hallSymbol = "-P 2a", choice = "c1", generators = ["-x,-y,-z", "-x+1/2,-y,z"]},
    {hallNumber = 76, number = 13, hmShort = "P2/c", hmFull = "P 1 1 2/n", hallSymbol = "-P 2ab", choice = "c2", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z"]},
    {hallNumber = 77, number = 13, hmShort = "P2/c", hmFull = "P 1 1 2/b", hallSymbol = "-P 2b", choice = "c3", generators = ["-x,-y,-z", "-x,-y+1/2,z"]},
    {hallNumber = 78, number = 13, hmShort = "P2/c", hmFull = "P 2/b 1 1", hallSymbol = "-P 2xb", choice = "a1", generators = ["-x,-y,-z", "x,-y+1/2,-z"]},
    {hallNumber = 79, number = 13, hmShort = "P2/c", hmFull = "P 2/n 1 1", hallSymbol = "-P 2xbc", choice = "a2", generators = ["-x,-y,-z", "x,-y+1/2,-z+1/2"]},
    {hallNumber = 80, number = 13, hmShort = "P2/c", hmFull = "P 2/c 1 1", hallSymbol = "-P 2xc", choice = "a3", generators = ["-x,-y,-z", "x,-y,-z+1/2"]},
    {hallNumber = 81, number = 14, hmShort = "P2_1/c", hmFull = "P 1 2_1/c 1", hallSymbol = "-P 2ybc", choice = "b1", generators = ["-x,-y,-z", "-x,y+1/2,-z+1/2"]},
    {hallNumber = 82, number = 14, hmShort = "P2_1/c", hmFull = "P 1 2_1/n 1", hallSymbol = "-P 2yn", choice = "b2", generators = ["-x,-y,-z", "-x+1/2,y+1/2,-z+1/2"]},
    {hallNumber = 83, number = 14, hmShort = "P2_1/c", hmFull = "P 1 2_1/a 1", hallSymbol = "-P 2yab", choice = "b3", generators = ["-x,-y,-z", "-x+1/2,y+1/2,-z"]},
    {hallNumber = 84, number = 14, hmShort = "P2_1/c", hmFull = "P 1 1 2_1/a", hallSymbol = "-P 2ac", choice = "c1", generators = ["-x,-y,-z", "-x+1/2,-y,z+1/2"]},
    {hallNumber = 85, number = 14, hmShort = "P2_1/c", hmFull = "P 1 1 2_1/n", hallSymbol = "-P 2n", choice = "c2", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z+1/2"]},
    {hallNumber = 86, number = 14, hmShort = "P2_1/c", hmFull = "P 1 1 2_1/b", hallSymbol = "-P 2bc", choice = "c3", generators = ["-x,-y,-z", "-x,-y+1/2,z+1/2"]},
    {hallNumber = 87, number = 14, hmShort = "P2_1/c", hmFull = "P 2_1/b 1 1", hallSymbol = "-P 2xab", choice = "a1", generators = ["-x,-y,-z", "x+1/2,-y+1/2,-z"]},
    {hallNumber = 88, number = 14, hmShort = "P2_1/c", hmFull = "P 2_1/n 1 1", hallSymbol = "-P 2xn", choice = "a2", generators = ["-x,-y,-z", "x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 89, number = 14, hmShort = "P2_1/c", hmFull = "P 2_1/c 1 1", hallSymbol = "-P 2xac", choice = "a3", generators = ["-x,-y,-z", "x+1/2,-y,-z+1/2"]},
    {hallNumber = 90, number = 15, hmShort = "C2/c", hmFull = "C 1 2/c 1", hallSymbol = "-C 2yc", choice = "b1", generators = ["-x,-y,-z", "-x,y,-z+1/2", "x+1/2,y+1/2,z"]},
    {hallNumber = 91, number = 15, hmShort = "C2/c", hmFull = "A 1 2/n 1", hallSymbol = "-A 2yab", choice = "b2", generators = ["-x,-y,-z", "-x+1/2,y+1/2,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 92, number = 15, hmShort = "C2/c", hmFull = "I 1 2/a 1", hallSymbol = "-I 2ya", choice = "b3", generators = ["-x,-y,-z", "-x+1/2,y,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 93, number = 15, hmShort = "C2/c", hmFull = "A 1 2/a 1", hallSymbol = "-A 2ya", choice = "-b1", generators = ["-x,-y,-z", "-x+1/2,y,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 94, number = 15, hmShort = "C2/c", hmFull = "C 1 2/n 1", hallSymbol = "-C 2yac", choice = "-b2", generators = ["-x,-y,-z", "-x+1/2,y,-z+1/2", "x+1/2,y+1/2,z"]},
    {hallNumber = 95, number = 15, hmShort = "C2/c", hmFull = "I 1 2/c 1", hallSymbol = "-I 2yc", choice = "-b3", generators = ["-x,-y,-z", "-x,y,-z+1/2", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 96, number = 15, hmShort = "C2/c", hmFull = "A 1 1 2/a", hallSymbol = "-A 2a", choice = "c1", generators = ["-x,-y,-z", "-x+1/2,-y,z", "x,y+1/2,z+1/2"]},
    {hallNumber = 97, number = 15, hmShort = "C2/c", hmFull = "B 1 1 2/n", hallSymbol = "-B 2ab", choice = "c2", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z", "x+1/2,y,z+1/2"]},
    {hallNumber = 98, number = 15, hmShort = "C2/c", hmFull = "I 1 1 2/b", hallSymbol = "-I 2b", choice = "c3", generators = ["-x,-y,-z", "-x,-y+1/2,z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 99, number = 15, hmShort = "C2/c", hmFull = "B 1 1 2/b", hallSymbol = "-B 2b", choice = "-c1", generators = ["-x,-y,-z", "-x,-y+1/2,z", "x+1/2,y,z+1/2"]},
    {hallNumber = 100, number = 15, hmShort = "C2/c", hmFull = "A 1 1 2/n", hallSymbol = "-A 2ab", choice = "-c2", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z", "x,y+1/2,z+1/2"]},
    {hallNumber = 101, number = 15, hmShort = "C2/c", hmFull = "I 1 1 2/a", hallSymbol = "-I 2a", choice = "-c3", generators = ["-x,-y,-z", "-x+1/2,-y,z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 102, number = 15, hmShort = "C2/c", hmFull = "B 2/b 1 1", hallSymbol = "-B 2xb", choice = "a1", generators = ["-x,-y,-z", "x,-y+1/2,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 103, number = 15, hmShort = "C2/c", hmFull = "C 2/n 1 1", hallSymbol = "-C 2xac", choice = "a2", generators = ["-x,-y,-z", "x+1/2,-y,-z+1/2", "x+1/2,y+1/2,z"]},
    {hallNumber = 104, number = 15, hmShort = "C2/c", hmFull = "I 2/c 1 1", hallSymbol = "-I 2xc", choice = "a3", generators = ["-x,-y,-z", "x,-y,-z+1/2", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 105, number = 15, hmShort = "C2/c", hmFull = "C 2/c 1 1", hallSymbol = "-C 2xc", choice = "-a1", generators = ["-x,-y,-z", "x,-y,-z+1/2", "x+1/2,y+1/2,z"]},
    {hallNumber = 106, number = 15, hmShort = "C2/c", hmFull = "B 2/n 1 1", hallSymbol = "-B 2xab", choice = "-a2", generators = ["-x,-y,-z", "x+1/2,-y+1/2,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 107, number = 15, hmShort = "C2/c", hmFull = "I 2/b 1 1", hallSymbol = "-I 2xb", choice = "-a3", generators = ["-x,-y,-z", "x,-y+1/2,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 108, number = 16, hmShort = "P222", hmFull = "P 2 2 2", hallSymbol = "P 2 2", choice = "", generators = ["-x,-y,z", "x,-y,-z"]},
    {hallNumber = 109, number = 17, hmShort = "P222_1", hmFull = "P 2 2 2_1", hallSymbol = "P 2c 2", choice = "", generators = ["-x,-y,z+1/2", "x,-y,-z"]},
    {hallNumber = 110, number = 17, hmShort = "P2_122", hmFull = "P 2_1 2 2", hallSymbol = "P 2a 2a", choice = "cab", generators = ["-x+1/2,-y,z", "x+1/2,-y,-z"]},
    {hallNumber = 111, number = 17, hmShort = "P22_12", hmFull = "P 2 2_1 2", hallSymbol = "P 2 2b", choice = "bca", generators = ["-x,-y,z", "x,-y+1/2,-z"]},
    {hallNumber = 112, number = 18, hmShort = "P2_12_12", hmFull = "P 2_1 2_1 2", hallSymbol = "P 2 2ab", choice = "", generators = ["-x,-y,z", "x+1/2,-y+1/2,-z"]},
    {hallNumber = 113, number = 18, hmShort = "P22_12_1", hmFull = "P 2 2_1 2_1", hallSymbol = "P 2bc 2", choice = "cab", generators = ["-x,-y+1/2,z+1/2", "x,-y,-z"]},
    {hallNumber = 114, number = 18, hmShort = "P2_122_1", hmFull = "P 2_1 2 2_1", hallSymbol = "P 2ac 2ac", choice = "bca", generators = ["-x+1/2,-y,z+1/2", "x+1/2,-y,-z+1/2"]},
    {hallNumber = 115, number = 19, hmShort = "P2_12_12_1", hmFull = "P 2_1 2_1 2_1", hallSymbol = "P 2ac 2ab", choice = "", generators = ["-x+1/2,-y,z+1/2", "x+1/2,-y+1/2,-z"]},
    {hallNumber = 116, number = 20, hmShort = "C222_1", hmFull = "C 2 2 2_1", hallSymbol = "C 2c 2", choice = "", generators = ["-x,-y,z+1/2", "x,-y,-z", "x+1/2,y+1/2,z"]},
    {hallNumber = 117, number = 20, hmShort = "A2_122", hmFull = "A 2_1 2 2", hallSymbol = "A 2a 2a", choice = "cab", generators = ["-x+1/2,-y,z", "x+1/2,-y,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 118, number = 20, hmShort = "B22_12", hmFull = "B 2 2_1 2", hallSymbol = "B 2 2b", choice = "bca", generators = ["-x,-y,z", "x,-y+1/2,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 119, number = 21, hmShort = "C222", hmFull = "C 2 2 2", hallSymbol = "C 2 2", choice = "", generators = ["-x,-y,z", "x,-y,-z", "x+1/2,y+1/2,z"]},
    {hallNumber = 120, number = 21, hmShort = "A222", hmFull = "A 2 2 2", hallSymbol = "A 2 2", choice = "cab", generators = ["-x,-y,z", "x,-y,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 121, number = 21, hmShort = "B222", hmFull = "B 2 2 2", hallSymbol = "B 2 2", choice = "bca", generators = ["-x,-y,z", "x,-y,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 122, number = 22, hmShort = "F222", hmFull = "F 2 2 2", hallSymbol = "F 2 2", choice = "", generators = ["-x,-y,z", "x,-y,-z", "x,y+1/2,z+1/2", "x+1/2,y,z+1/2"]},
    {hallNumber = 123, number = 23, hmShort = "I222", hmFull = "I 2 2 2", hallSymbol = "I 2 2", choice = "", generators = ["-x,-y,z", "x,-y,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 124, number = 24, hmShort = "I2_12_12_1", hmFull = "I 2_1 2_1 2_1", hallSymbol = "I 2b 2c", choice = "", generators = ["-x,-y+1/2,z", "x,-y,-z+1/2", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 125, number = 25, hmShort = "Pmm2", hmFull = "P m m 2", hallSymbol = "P 2 -2", choice = "", generators = ["-x,-y,z", "-x,y,z"]},
    {hallNumber = 126, number = 25, hmShort = "P2mm", hmFull = "P 2 m m", hallSymbol = "P -2 2", choice = "cab", generators = ["x,y,-z", "x,-y,-z"]},
    {hallNumber = 127, number = 25, hmShort = "Pm2m", hmFull = "P m 2 m", hallSymbol = "P -2 -2", choice = "bca", generators = ["x,y,-z", "-x,y,z"]},
    {hallNumber = 128, number = 26, hmShort = "Pmc2_1", hmFull = "P m c 2_1", hallSymbol = "P 2c -2", choice = "", generators = ["-x,-y,z+1/2", "-x,y,z"]},
    {hallNumber = 129, number = 26, hmShort = "Pcm2_1", hmFull = "P c m 2_1", hallSymbol = "P 2c -2c", choice = "ba-c", generators = ["-x,-y,z+1/2", "-x,y,z+1/2"]},
    {hallNumber = 130, number = 26, hmShort = "P2_1ma", hmFull = "P 2_1 m a", hallSymbol = "P -2a 2a", choice = "cab", generators = ["x+1/2,y,-z", "x+1/2,-y,-z"]},
    {hallNumber = 131, number = 26, hmShort = "P2_1am", hmFull = "P 2_1 a m", hallSymbol = "P -2 2a", choice = "-cba", generators = ["x,y,-z", "x+1/2,-y,-z"]},
    {hallNumber = 132, number = 26, hmShort = "Pb2_1m", hmFull = "P b 2_1 m", hallSymbol = "P -2 -2b", choice = "bca", generators = ["x,y,-z", "-x,y+1/2,z"]},
    {hallNumber = 133, number = 26, hmShort = "Pm2_1b", hmFull = "P m 2_1 b", hallSymbol = "P -2b -2", choice = "a-cb", generators = ["x,y+1/2,-z", "-x,y,z"]},
    {hallNumber = 134, number = 27, hmShort = "Pcc2", hmFull = "P c c 2", hallSymbol = "P 2 -2c", choice = "", generators = ["-x,-y,z", "-x,y,z+1/2"]},
    {hallNumber = 135, number = 27, hmShort = "P2aa", hmFull = "P 2 a a", hallSymbol = "P -2a 2", choice = "cab", generators = ["x+1/2,y,-z", "x,-y,-z"]},
    {hallNumber = 136, number = 27, hmShort = "Pb2b", hmFull = "P b 2 b", hallSymbol = "P -2b -2b", choice = "bca", generators = ["x,y+1/2,-z", "-x,y+1/2,z"]},
    {hallNumber = 137, number = 28, hmShort = "Pma2", hmFull = "P m a 2", hallSymbol = "P 2 -2a", choice = "", generators = ["-x,-y,z", "-x+1/2,y,z"]},
    {hallNumber = 138, number = 28, hmShort = "Pbm2", hmFull = "P b m 2", hallSymbol = "P 2 -2b", choice = "ba-c", generators = ["-x,-y,z", "-x,y+1/2,z"]},
    {hallNumber = 139, number = 28, hmShort = "P2mb", hmFull = "P 2 m b", hallSymbol = "P -2b 2", choice = "cab", generators = ["x,y+1/2,-z", "x,-y,-z"]},
    {hallNumber = 140, number = 28, hmShort = "P2cm", hmFull = "P 2 c m", hallSymbol = "P -2c 2", choice = "-cba", generators = ["x,y,-z+1/2", "x,-y,-z"]},
    {hallNumber = 141, number = 28, hmShort = "Pc2m", hmFull = "P c 2 m", hallSymbol = "P -2c -2c", choice = "bca", generators = ["x,y,-z+1/2", "-x,y,z+1/2"]},
    {hallNumber = 142, number = 28, hmShort = "Pm2a", hmFull = "P m 2 a", hallSymbol = "P -2a -2a", choice = "a-cb", generators = ["x+1/2,y,-z", "-x+1/2,y,z"]},
    {hallNumber = 143, number = 29, hmShort = "Pca2_1", hmFull = "P c a 2_1", hallSymbol = "P 2c -2ac", choice = "", generators = ["-x,-y,z+1/2", "-x+1/2,y,z+1/2"]},
    {hallNumber = 144, number = 29, hmShort = "Pbc2_1", hmFull = "P b c 2_1", hallSymbol = "P 2c -2b", choice = "ba-c", generators = ["-x,-y,z+1/2", "-x,y+1/2,z"]},
    {hallNumber = 145, number = 29, hmShort = "P2_1ab", hmFull = "P 2_1 a b", hallSymbol = "P -2b 2a", choice = "cab", generators = ["x,y+1/2,-z", "x+1/2,-y,-z"]},
    {hallNumber = 146, number = 29, hmShort = "P2_1ca", hmFull = "P 2_1 c a", hallSymbol = "P -2ac 2a", choice = "-cba", generators = ["x+1/2,y,-z+1/2", "x+1/2,-y,-z"]},
    {hallNumber = 147, number = 29, hmShort = "Pc2_1b", hmFull = "P c 2_1 b", hallSymbol = "P -2bc -2c", choice = "bca", generators = ["x,y+1/2,-z+1/2", "-x,y,z+1/2"]},
    {hallNumber = 148, number = 29, hmShort = "Pb2_1a", hmFull = "P b 2_1 a", hallSymbol = "P -2a -2ab", choice = "a-cb", generators = ["x+1/2,y,-z", "-x+1/2,y+1/2,z"]},
    {hallNumber = 149, number = 30, hmShort = "Pnc2", hmFull = "P n c 2", hallSymbol = "P 2 -2bc", choice = "", generators = ["-x,-y,z", "-x,y+1/2,z+1/2"]},
    {hallNumber = 150, number = 30, hmShort = "Pcn2", hmFull = "P c n 2", hallSymbol = "P 2 -2ac", choice = "ba-c", generators = ["-x,-y,z", "-x+1/2,y,z+1/2"]},
    {hallNumber = 151, number = 30, hmShort = "P2na", hmFull = "P 2 n a", hallSymbol = "P -2ac 2", choice = "cab", generators = ["x+1/2,y,-z+1/2", "x,-y,-z"]},
    {hallNumber = 152, number = 30, hmShort = "P2an", hmFull = "P 2 a n", hallSymbol = "P -2ab 2", choice = "-cba", generators = ["x+1/2,y+1/2,-z", "x,-y,-z"]},
    {hallNumber = 153, number = 30, hmShort = "Pb2n", hmFull = "P b 2 n", hallSymbol = "P -2ab -2ab", choice = "bca", generators = ["x+1/2,y+1/2,-z", "-x+1/2,y+1/2,z"]},
    {hallNumber = 154, number = 30, hmShort = "Pn2b", hmFull = "P n 2 b", hallSymbol = "P -2bc -2bc", choice = "a-cb", generators = ["x,y+1/2,-z+1/2", "-x,y+1/2,z+1/2"]},
    {hallNumber = 155, number = 31, hmShort = "Pmn2_1", hmFull = "P m n 2_1", hallSymbol = "P 2ac -2", choice = "", generators = ["-x+1/2,-y,z+1/2", "-x,y,z"]},
    {hallNumber = 156, number = 31, hmShort = "Pnm2_1", hmFull = "P n m 2_1", hallSymbol = "P 2bc -2bc", choice = "ba-c", generators = ["-x,-y+1/2,z+1/2", "-x,y+1/2,z+1/2"]},
    {hallNumber = 157, number = 31, hmShort = "P2_1mn", hmFull = "P 2_1 m n", hallSymbol = "P -2ab 2ab", choice = "cab", generators = ["x+1/2,y+1/2,-z", "x+1/2,-y+1/2,-z"]},
    {hallNumber = 158, number = 31, hmShort = "P2_1nm", hmFull = "P 2_1 n m", hallSymbol = "P -2 2ac", choice = "-cba", generators = ["x,y,-z", "x+1/2,-y,-z+1/2"]},
    {hallNumber = 159, number = 31, hmShort = "Pn2_1m", hmFull = "P n 2_1 m", hallSymbol = "P -2 -2bc", choice = "bca", generators = ["x,y,-z", "-x,y+1/2,z+1/2"]},
    {hallNumber = 160, number = 31, hmShort = "Pm2_1n", hmFull = "P m 2_1 n", hallSymbol = "P -2ab -2", choice = "a-cb", generators = ["x+1/2,y+1/2,-z", "-x,y,z"]},
    {hallNumber = 161, number = 32, hmShort = "Pba2", hmFull = "P b a 2", hallSymbol = "P 2 -2ab", choice = "", generators = ["-x,-y,z", "-x+1/2,y+1/2,z"]},
    {hallNumber = 162, number = 32, hmShort = "P2cb", hmFull = "P 2 c b", hallSymbol = "P -2bc 2", choice = "cab", generators = ["x,y+1/2,-z+1/2", "x,-y,-z"]},
    {hallNumber = 163, number = 32, hmShort = "Pc2a", hmFull = "P c 2 a", hallSymbol = "P -2ac -2ac", choice = "bca", generators = ["x+1/2,y,-z+1/2", "-x+1/2,y,z+1/2"]},
    {hallNumber = 164, number = 33, hmShort = "Pna2_1", hmFull = "P n a 2_1", hallSymbol = "P 2c -2n", choice = "", generators = ["-x,-y,z+1/2", "-x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 165, number = 33, hmShort = "Pbn2_1", hmFull = "P b n 2_1", hallSymbol = "P 2c -2ab", choice = "ba-c", generators = ["-x,-y,z+1/2", "-x+1/2,y+1/2,z"]},
    {hallNumber = 166, number = 33, hmShort = "P2_1nb", hmFull = "P 2_1 n b", hallSymbol = "P -2bc 2a", choice = "cab", generators = ["x,y+1/2,-z+1/2", "x+1/2,-y,-z"]},
    {hallNumber = 167, number = 33, hmShort = "P2_1cn", hmFull = "P 2_1 c n", hallSymbol = "P -2n 2a", choice = "-cba", generators = ["x+1/2,y+1/2,-z+1/2", "x+1/2,-y,-z"]},
    {hallNumber = 168, number = 33, hmShort = "Pc2_1n", hmFull = "P c 2_1 n", hallSymbol = "P -2n -2ac", choice = "bca", generators = ["x+1/2,y+1/2,-z+1/2", "-x+1/2,y,z+1/2"]},
    {hallNumber = 169, number = 33, hmShort = "Pn2_1a", hmFull = "P n 2_1 a", hallSymbol = "P -2ac -2n", choice = "a-cb", generators = ["x+1/2,y,-z+1/2", "-x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 170, number = 34, hmShort = "Pnn2", hmFull = "P n n 2", hallSymbol = "P 2 -2n", choice = "", generators = ["-x,-y,z", "-x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 171, number = 34, hmShort = "P2nn", hmFull = "P 2 n n", hallSymbol = "P -2n 2", choice = "cab", generators = ["x+1/2,y+1/2,-z+1/2", "x,-y,-z"]},
    {hallNumber = 172, number = 34, hmShort = "Pn2n", hmFull = "P n 2 n", hallSymbol = "P -2n -2n", choice = "bca", generators = ["x+1/2,y+1/2,-z+1/2", "-x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 173, number = 35, hmShort = "Cmm2", hmFull = "C m m 2", hallSymbol = "C 2 -2", choice = "", generators = ["-x,-y,z", "-x,y,z", "x+1/2,y+1/2,z"]},
    {hallNumber = 174, number = 35, hmShort = "A2mm", hmFull = "A 2 m m", hallSymbol = "A -2 2", choice = "cab", generators = ["x,y,-z", "x,-y,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 175, number = 35, hmShort = "Bm2m", hmFull = "B m 2 m", hallSymbol = "B -2 -2", choice = "bca", generators = ["x,y,-z", "-x,y,z", "x+1/2,y,z+1/2"]},
    {hallNumber = 176, number = 36, hmShort = "Cmc2_1", hmFull = "C m c 2_1", hallSymbol = "C 2c -2", choice = "", generators = ["-x,-y,z+1/2", "-x,y,z", "x+1/2,y+1/2,z"]},
    {hallNumber = 177, number = 36, hmShort = "Ccm2_1", hmFull = "C c m 2_1", hallSymbol = "C 2c -2c", choice = "ba-c", generators = ["-x,-y,z+1/2", "-x,y,z+1/2", "x+1/2,y+1/2,z"]},
    {hallNumber = 178, number = 36, hmShort = "A2_1ma", hmFull = "A 2_1 m a", hallSymbol = "A -2a 2a", choice = "cab", generators = ["x+1/2,y,-z", "x+1/2,-y,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 179, number = 36, hmShort = "A2_1am", hmFull = "A 2_1 a m", hallSymbol = "A -2 2a", choice = "-cba", generators = ["x,y,-z", "x+1/2,-y,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 180, number = 36, hmShort = "Bb2_1m", hmFull = "B b 2_1 m", hallSymbol = "B -2 -2b", choice = "bca", generators = ["x,y,-z", "-x,y+1/2,z", "x+1/2,y,z+1/2"]},
    {hallNumber = 181, number = 36, hmShort = "Bm2_1b", hmFull = "B m 2_1 b", hallSymbol = "B -2b -2", choice = "a-cb", generators = ["x,y+1/2,-z", "-x,y,z", "x+1/2,y,z+1/2"]},
    {hallNumber = 182, number = 37, hmShort = "Ccc2", hmFull = "C c c 2", hallSymbol = "C 2 -2c", choice = "", generators = ["-x,-y,z", "-x,y,z+1/2", "x+1/2,y+1/2,z"]},
    {hallNumber = 183, number = 37, hmShort = "A2aa", hmFull = "A 2 a a", hallSymbol = "A -2a 2", choice = "cab", generators = ["x+1/2,y,-z", "x,-y,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 184, number = 37, hmShort = "Bb2b", hmFull = "B b 2 b", hallSymbol = "B -2b -2b", choice = "bca", generators = ["x,y+1/2,-z", "-x,y+1/2,z", "x+1/2,y,z+1/2"]},
    {hallNumber = 185, number = 38, hmShort = "Amm2", hmFull = "A m m 2", hallSymbol = "A 2 -2", choice = "", generators = ["-x,-y,z", "-x,y,z", "x,y+1/2,z+1/2"]},
    {hallNumber = 186, number = 38, hmShort = "Bmm2", hmFull = "B m m 2", hallSymbol = "B 2 -2", choice = "ba-c", generators = ["-x,-y,z", "-x,y,z", "x+1/2,y,z+1/2"]},
    {hallNumber = 187, number = 38, hmShort = "B2mm", hmFull = "B 2 m m", hallSymbol = "B -2 2", choice = "cab", generators = ["x,y,-z", "x,-y,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 188, number = 38, hmShort = "C2mm", hmFull = "C 2 m m", hallSymbol = "C -2 2", choice = "-cba", generators = ["x,y,-z", "x,-y,-z", "x+1/2,y+1/2,z"]},
    {hallNumber = 189, number = 38, hmShort = "Cm2m", hmFull = "C m 2 m", hallSymbol = "C -2 -2", choice = "bca", generators = ["x,y,-z", "-x,y,z", "x+1/2,y+1/2,z"]},
    {hallNumber = 190, number = 38, hmShort = "Am2m", hmFull = "A m 2 m", hallSymbol = "A -2 -2", choice = "a-cb", generators = ["x,y,-z", "-x,y,z", "x,y+1/2,z+1/2"]},
    {hallNumber = 191, number = 39, hmShort = "Aem2", hmFull = "A e m 2", hallSymbol = "A 2 -2b", choice = "", generators = ["-x,-y,z", "-x,y+1/2,z", "x,y+1/2,z+1/2"]},
    {hallNumber = 192, number = 39, hmShort = "Bme2", hmFull = "B m e 2", hallSymbol = "B 2 -2a", choice = "ba-c", generators = ["-x,-y,z", "-x+1/2,y,z", "x+1/2,y,z+1/2"]},
    {hallNumber = 193, number = 39, hmShort = "B2em", hmFull = "B 2 e m", hallSymbol = "B -2a 2", choice = "cab", generators = ["x+1/2,y,-z", "x,-y,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 194, number = 39, hmShort = "C2me", hmFull = "C 2 m e", hallSymbol = "C -2a 2", choice = "-cba", generators = ["x+1/2,y,-z", "x,-y,-z", "x+1/2,y+1/2,z"]},
    {hallNumber = 195, number = 39, hmShort = "Cm2e", hmFull = "C m 2 e", hallSymbol = "C -2a -2a", choice = "bca", generators = ["x+1/2,y,-z", "-x+1/2,y,z", "x+1/2,y+1/2,z"]},
    {hallNumber = 196, number = 39, hmShort = "Ae2m", hmFull = "A e 2 m", hallSymbol = "A -2b -2b", choice = "a-cb", generators = ["x,y+1/2,-z", "-x,y+1/2,z", "x,y+1/2,z+1/2"]},
    {hallNumber = 197, number = 40, hmShort = "Ama2", hmFull = "A m a 2", hallSymbol = "A 2 -2a", choice = "", generators = ["-x,-y,z", "-x+1/2,y,z", "x,y+1/2,z+1/2"]},
    {hallNumber = 198, number = 40, hmShort = "Bbm2", hmFull = "B b m 2", hallSymbol = "B 2 -2b", choice = "ba-c", generators = ["-x,-y,z", "-x,y+1/2,z", "x+1/2,y,z+1/2"]},
    {hallNumber = 199, number = 40, hmShort = "B2mb", hmFull = "B 2 m b", hallSymbol = "B -2b 2", choice = "cab", generators = ["x,y+1/2,-z", "x,-y,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 200, number = 40, hmShort = "C2cm", hmFull = "C 2 c m", hallSymbol = "C -2c 2", choice = "-cba", generators = ["x,y,-z+1/2", "x,-y,-z", "x+1/2,y+1/2,z"]},
    {hallNumber = 201, number = 40, hmShort = "Cc2m", hmFull = "C c 2 m", hallSymbol = "C -2c -2c", choice = "bca", generators = ["x,y,-z+1/2", "-x,y,z+1/2", "x+1/2,y+1/2,z"]},
    {hallNumber = 202, number = 40, hmShort = "Am2a", hmFull = "A m 2 a", hallSymbol = "A -2a -2a", choice = "a-cb", generators = ["x+1/2,y,-z", "-x+1/2,y,z", "x,y+1/2,z+1/2"]},
    {hallNumber = 203, number = 41, hmShort = "Aea2", hmFull = "A e a 2", hallSymbol = "A 2 -2ab", choice = "", generators = ["-x,-y,z", "-x+1/2,y+1/2,z", "x,y+1/2,z+1/2"]},
    {hallNumber = 204, number = 41, hmShort = "Bbe2", hmFull = "B b e 2", hallSymbol = "B 2 -2ab", choice = "ba-c", generators = ["-x,-y,z", "-x+1/2,y+1/2,z", "x+1/2,y,z+1/2"]},
    {hallNumber = 205, number = 41, hmShort = "B2eb", hmFull = "B 2 e b", hallSymbol = "B -2ab 2", choice = "cab", generators = ["x+1/2,y+1/2,-z", "x,-y,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 206, number = 41, hmShort = "C2ce", hmFull = "C 2 c e", hallSymbol = "C -2ac 2", choice = "-cba", generators = ["x+1/2,y,-z+1/2", "x,-y,-z", "x+1/2,y+1/2,z"]},
    {hallNumber = 207, number = 41, hmShort = "Cc2e", hmFull = "C c 2 e", hallSymbol = "C -2ac -2ac", choice = "bca", generators = ["x+1/2,y,-z+1/2", "-x+1/2,y,z+1/2", "x+1/2,y+1/2,z"]},
    {hallNumber = 208, number = 41, hmShort = "Ae2a", hmFull = "A e 2 a", hallSymbol = "A -2ab -2ab", choice = "a-cb", generators = ["x+1/2,y+1/2,-z", "-x+1/2,y+1/2,z", "x,y+1/2,z+1/2"]},
    {hallNumber = 209, number = 42, hmShort = "Fmm2", hmFull = "F m m 2", hallSymbol = "F 2 -2", choice = "", generators = ["-x,-y,z", "-x,y,z", "x,y+1/2,z+1/2", "x+1/2,y,z+1/2"]},
    {hallNumber = 210, number = 42, hmShort = "F2mm", hmFull = "F 2 m m", hallSymbol = "F -2 2", choice = "cab", generators = ["x,y,-z", "x,-y,-z", "x,y+1/2,z+1/2", "x+1/2,y,z+1/2"]},
    {hallNumber = 211, number = 42, hmShort = "Fm2m", hmFull = "F m 2 m", hallSymbol = "F -2 -2", choice = "bca", generators = ["x,y,-z", "-x,y,z", "x,y+1/2,z+1/2", "x+1/2,y,z+1/2"]},
    {hallNumber = 212, number = 43, hmShort = "Fdd2", hmFull = "F d d 2", hallSymbol = "F 2 -2d", choice = "", generators = ["-x,-y,z", "-x+1/4,y+3/4,z+3/4"]},
    {hallNumber = 213, number = 43, hmShort = "F2dd", hmFull = "F 2 d d", hallSymbol = "F -2d 2", choice = "cab", generators = ["x+3/4,y+3/4,-z+1/4", "x,-y,-z"]},
    {hallNumber = 214, number = 43, hmShort = "Fd2d", hmFull = "F d 2 d", hallSymbol = "F -2d -2d", choice = "bca", generators = ["x+3/4,y+3/4,-z+1/4", "-x+1/4,y+3/4,z+3/4"]},
    {hallNumber = 215, number = 44, hmShort = "Imm2", hmFull = "I m m 2", hallSymbol = "I 2 -2", choice = "", generators = ["-x,-y,z", "-x,y,z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 216, number = 44, hmShort = "I2mm", hmFull = "I 2 m m", hallSymbol = "I -2 2", choice = "cab", generators = ["x,y,-z", "x,-y,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 217, number = 44, hmShort = "Im2m", hmFull = "I m 2 m", hallSymbol = "I -2 -2", choice = "bca", generators = ["x,y,-z", "-x,y,z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 218, number = 45, hmShort = "Iba2", hmFull = "I b a 2", hallSymbol = "I 2 -2c", choice = "", generators = ["-x,-y,z", "-x,y,z+1/2", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 219, number = 45, hmShort = "I2cb", hmFull = "I 2 c b", hallSymbol = "I -2a 2", choice = "cab", generators = ["x+1/2,y,-z", "x,-y,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 220, number = 45, hmShort = "Ic2a", hmFull = "I c 2 a", hallSymbol = "I -2b -2b", choice = "bca", generators = ["x,y+1/2,-z", "-x,y+1/2,z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 221, number = 46, hmShort = "Ima2", hmFull = "I m a 2", hallSymbol = "I 2 -2a", choice = "", generators = ["-x,-y,z", "-x+1/2,y,z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 222, number = 46, hmShort = "Ibm2", hmFull = "I b m 2", hallSymbol = "I 2 -2b", choice = "ba-c", generators = ["-x,-y,z", "-x,y+1/2,z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 223, number = 46, hmShort = "I2mb", hmFull = "I 2 m b", hallSymbol = "I -2b 2", choice = "cab", generators = ["x,y+1/2,-z", "x,-y,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 224, number = 46, hmShort = "I2cm", hmFull = "I 2 c m", hallSymbol = "I -2c 2", choice = "-cba", generators = ["x,y,-z+1/2", "x,-y,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 225, number = 46, hmShort = "Ic2m", hmFull = "I c 2 m", hallSymbol = "I -2c -2c", choice = "bca", generators = ["x,y,-z+1/2", "-x,y,z+1/2", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 226, number = 46, hmShort = "Im2a", hmFull = "I m 2 a", hallSymbol = "I -2a -2a", choice = "a-cb", generators = ["x+1/2,y,-z", "-x+1/2,y,z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 227, number = 47, hmShort = "Pmmm", hmFull = "P 2/m 2/m 2/m", hallSymbol = "-P 2 2", choice = "", generators = ["-x,-y,-z", "-x,-y,z", "x,-y,-z"]},
    {hallNumber = 228, number = 48, hmShort = "Pnnn", hmFull = "P 2/n 2/n 2/n", hallSymbol = "P 2 2 -1n", choice = "1", generators = ["-x,-y,z", "x,-y,-z", "-x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 229, number = 48, hmShort = "Pnnn", hmFull = "P 2/n 2/n 2/n", hallSymbol = "-P 2ab 2bc", choice = "2", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z", "x,-y+1/2,-z+1/2"]},
    {hallNumber = 230, number = 49, hmShort = "Pccm", hmFull = "P 2/c 2/c 2/m", hallSymbol = "-P 2 2c", choice = "", generators = ["-x,-y,-z", "-x,-y,z", "x,-y,-z+1/2"]},
    {hallNumber = 231, number = 49, hmShort = "Pmaa", hmFull = "P 2/m 2/a 2/a", hallSymbol = "-P 2a 2", choice = "cab", generators = ["-x,-y,-z", "-x+1/2,-y,z", "x,-y,-z"]},
    {hallNumber = 232, number = 49, hmShort = "Pbmb", hmFull = "P 2/b 2/m 2/b", hallSymbol = "-P 2b 2b", choice = "bca", generators = ["-x,-y,-z", "-x,-y+1/2,z", "x,-y+1/2,-z"]},
    {hallNumber = 233, number = 50, hmShort = "Pban", hmFull = "P 2/b 2/a 2/n", hallSymbol = "P 2 2 -1ab", choice = "1", generators = ["-x,-y,z", "x,-y,-z", "-x+1/2,-y+1/2,-z"]},
    {hallNumber = 234, number = 50, hmShort = "Pban", hmFull = "P 2/b 2/a 2/n", hallSymbol = "-P 2ab 2b", choice = "2", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z", "x,-y+1/2,-z"]},
    {hallNumber = 235, number = 50, hmShort = "Pncb", hmFull = "P 2/n 2/c 2/b", hallSymbol = "P 2 2 -1bc", choice = "1cab", generators = ["-x,-y,z", "x,-y,-z", "-x,-y+1/2,-z+1/2"]},
    {hallNumber = 236, number = 50, hmShort = "Pncb", hmFull = "P 2/n 2/c 2/b", hallSymbol = "-P 2b 2bc", choice = "2cab", generators = ["-x,-y,-z", "-x,-y+1/2,z", "x,-y+1/2,-z+1/2"]},
    {hallNumber = 237, number = 50, hmShort = "Pcna", hmFull = "P 2/c 2/n 2/a", hallSymbol = "P 2 2 -1ac", choice = "1bca", generators = ["-x,-y,z", "x,-y,-z", "-x+1/2,-y,-z+1/2"]},
    {hallNumber = 238, number = 50, hmShort = "Pcna", hmFull = "P 2/c 2/n 2/a", hallSymbol = "-P 2a 2c", choice = "2bca", generators = ["-x,-y,-z", "-x+1/2,-y,z", "x,-y,-z+1/2"]},
    {hallNumber = 239, number = 51, hmShort = "Pmma", hmFull = "P 2_1/m 2/m 2/a", hallSymbol = "-P 2a 2a", choice = "", generators = ["-x,-y,-z", "-x+1/2,-y,z", "x+1/2,-y,-z"]},
    {hallNumber = 240, number = 51, hmShort = "Pmmb", hmFull = "P 2/m 2_1/m 2/b", hallSymbol = "-P 2b 2", choice = "ba-c", generators = ["-x,-y,-z", "-x,-y+1/2,z", "x,-y,-z"]},
    {hallNumber = 241, number = 51, hmShort = "Pbmm", hmFull = "P 2/b 2_1/m 2/m", hallSymbol = "-P 2 2b", choice = "cab", generators = ["-x,-y,-z", "-x,-y,z", "x,-y+1/2,-z"]},
    {hallNumber = 242, number = 51, hmShort = "Pcmm", hmFull = "P 2/c 2/m 2_1/m", hallSymbol = "-P 2c 2c", choice = "-cba", generators = ["-x,-y,-z", "-x,-y,z+1/2", "x,-y,-z+1/2"]},
    {hallNumber = 243, number = 51, hmShort = "Pmcm", hmFull = "P 2/m 2/c 2_1/m", hallSymbol = "-P 2c 2", choice = "bca", generators = ["-x,-y,-z", "-x,-y,z+1/2", "x,-y,-z"]},
    {hallNumber = 244, number = 51, hmShort = "Pmam", hmFull = "P 2_1/m 2/a 2/m", hallSymbol = "-P 2 2a", choice = "a-cb", generators = ["-x,-y,-z", "-x,-y,z", "x+1/2,-y,-z"]},
    {hallNumber = 245, number = 52, hmShort = "Pnna", hmFull = "P 2/n 2_1/n 2/a", hallSymbol = "-P 2a 2bc", choice = "", generators = ["-x,-y,-z", "-x+1/2,-y,z", "x,-y+1/2,-z+1/2"]},
    {hallNumber = 246, number = 52, hmShort = "Pnnb", hmFull = "P 2_1/n 2/n 2/b", hallSymbol = "-P 2b 2n", choice = "ba-c", generators = ["-x,-y,-z", "-x,-y+1/2,z", "x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 247, number = 52, hmShort = "Pbnn", hmFull = "P 2/b 2/n 2_1/n", hallSymbol = "-P 2n 2b", choice = "cab", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z+1/2", "x,-y+1/2,-z"]},
    {hallNumber = 248, number = 52, hmShort = "Pcnn", hmFull = "P 2/c 2_1/n 2/n", hallSymbol = "-P 2ab 2c", choice = "-cba", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z", "x,-y,-z+1/2"]},
    {hallNumber = 249, number = 52, hmShort = "Pncn", hmFull = "P 2_1/n 2/c 2/n", hallSymbol = "-P 2ab 2n", choice = "bca", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z", "x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 250, number = 52, hmShort = "Pnan", hmFull = "P 2/n 2/a 2_1/n", hallSymbol = "-P 2n 2bc", choice = "a-cb", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z+1/2", "x,-y+1/2,-z+1/2"]},
    {hallNumber = 251, number = 53, hmShort = "Pmna", hmFull = "P 2/m 2/n 2_1/a", hallSymbol = "-P 2ac 2", choice = "", generators = ["-x,-y,-z", "-x+1/2,-y,z+1/2", "x,-y,-z"]},
    {hallNumber = 252, number = 53, hmShort = "Pnmb", hmFull = "P 2/n 2/m 2_1/b", hallSymbol = "-P 2bc 2bc", choice = "ba-c", generators = ["-x,-y,-z", "-x,-y+1/2,z+1/2", "x,-y+1/2,-z+1/2"]},
    {hallNumber = 253, number = 53, hmShort = "Pbmn", hmFull = "P 2_1/b 2/m 2/n", hallSymbol = "-P 2ab 2ab", choice = "cab", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z", "x+1/2,-y+1/2,-z"]},
    {hallNumber = 254, number = 53, hmShort = "Pcnm", hmFull = "P 2_1/c 2/n 2/m", hallSymbol = "-P 2 2ac", choice = "-cba", generators = ["-x,-y,-z", "-x,-y,z", "x+1/2,-y,-z+1/2"]},
    {hallNumber = 255, number = 53, hmShort = "Pncm", hmFull = "P 2/n 2_1/c 2/m", hallSymbol = "-P 2 2bc", choice = "bca", generators = ["-x,-y,-z", "-x,-y,z", "x,-y+1/2,-z+1/2"]},
    {hallNumber = 256, number = 53, hmShort = "Pman", hmFull = "P 2/m 2_1/a 2/n", hallSymbol = "-P 2ab 2", choice = "a-cb", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z", "x,-y,-z"]},
    {hallNumber = 257, number = 54, hmShort = "Pcca", hmFull = "P 2_1/c 2/c 2/a", hallSymbol = "-P 2a 2ac", choice = "", generators = ["-x,-y,-z", "-x+1/2,-y,z", "x+1/2,-y,-z+1/2"]},
    {hallNumber = 258, number = 54, hmShort = "Pccb", hmFull = "P 2/c 2_1/c 2/b", hallSymbol = "-P 2b 2c", choice = "ba-c", generators = ["-x,-y,-z", "-x,-y+1/2,z", "x,-y,-z+1/2"]},
    {hallNumber = 259, number = 54, hmShort = "Pbaa", hmFull = "P 2/b 2_1/a 2/a", hallSymbol = "-P 2a 2b", choice = "cab", generators = ["-x,-y,-z", "-x+1/2,-y,z", "x,-y+1/2,-z"]},
    {hallNumber = 260, number = 54, hmShort = "Pcaa", hmFull = "P 2/c 2/a 2_1/a", hallSymbol = "-P 2ac 2c", choice = "-cba", generators = ["-x,-y,-z", "-x+1/2,-y,z+1/2", "x,-y,-z+1/2"]},
    {hallNumber = 261, number = 54, hmShort = "Pbcb", hmFull = "P 2/b 2/c 2_1/b", hallSymbol = "-P 2bc 2b", choice = "bca", generators = ["-x,-y,-z", "-x,-y+1/2,z+1/2", "x,-y+1/2,-z"]},
    {hallNumber = 262, number = 54, hmShort = "Pbab", hmFull = "P 2_1/b 2/a 2/b", hallSymbol = "-P 2b 2ab", choice = "a-cb", generators = ["-x,-y,-z", "-x,-y+1/2,z", "x+1/2,-y+1/2,-z"]},
    {hallNumber = 263, number = 55, hmShort = "Pbam", hmFull = "P 2_1/b 2_1/a 2/m", hallSymbol = "-P 2 2ab", choice = "", generators = ["-x,-y,-z", "-x,-y,z", "x+1/2,-y+1/2,-z"]},
    {hallNumber = 264, number = 55, hmShort = "Pmcb", hmFull = "P 2/m 2_1/c 2_1/b", hallSymbol = "-P 2bc 2", choice = "cab", generators = ["-x,-y,-z", "-x,-y+1/2,z+1/2", "x,-y,-z"]},
    {hallNumber = 265, number = 55, hmShort = "Pcma", hmFull = "P 2_1/c 2/m 2_1/a", hallSymbol = "-P 2ac 2ac", choice = "bca", generators = ["-x,-y,-z", "-x+1/2,-y,z+1/2", "x+1/2,-y,-z+1/2"]},
    {hallNumber = 266, number = 56, hmShort = "Pccn", hmFull = "P 2_1/c 2_1/c 2/n", hallSymbol = "-P 2ab 2ac", choice = "", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z", "x+1/2,-y,-z+1/2"]},
    {hallNumber = 267, number = 56, hmShort = "Pnaa", hmFull = "P 2/n 2_1/a 2_1/a", hallSymbol = "-P 2ac 2bc", choice = "cab", generators = ["-x,-y,-z", "-x+1/2,-y,z+1/2", "x,-y+1/2,-z+1/2"]},
    {hallNumber = 268, number = 56, hmShort = "Pbnb", hmFull = "P 2_1/b 2/n 2_1/b", hallSymbol = "-P 2bc 2ab", choice = "bca", generators = ["-x,-y,-z", "-x,-y+1/2,z+1/2", "x+1/2,-y+1/2,-z"]},
    {hallNumber = 269, number = 57, hmShort = "Pbcm", hmFull = "P 2/b 2_1/c 2_1/m", hallSymbol = "-P 2c 2b", choice = "", generators = ["-x,-y,-z", "-x,-y,z+1/2", "x,-y+1/2,-z"]},
    {hallNumber = 270, number = 57, hmShort = "Pcam", hmFull = "P 2_1/c 2/a 2_1/m", hallSymbol = "-P 2c 2ac", choice = "ba-c", generators = ["-x,-y,-z", "-x,-y,z+1/2", "x+1/2,-y,-z+1/2"]},
    {hallNumber = 271, number = 57, hmShort = "Pmca", hmFull = "P 2_1/m 2/c 2_1/a", hallSymbol = "-P 2ac 2a", choice = "cab", generators = ["-x,-y,-z", "-x+1/2,-y,z+1/2", "x+1/2,-y,-z"]},
    {hallNumber = 272, number = 57, hmShort = "Pmab", hmFull = "P 2_1/m 2_1/a 2/b", hallSymbol = "-P 2b 2a", choice = "-cba", generators = ["-x,-y,-z", "-x,-y+1/2,z", "x+1/2,-y,-z"]},
    {hallNumber = 273, number = 57, hmShort = "Pbma", hmFull = "P 2_1/b 2_1/m 2/a", hallSymbol = "-P 2a 2ab", choice = "bca", generators = ["-x,-y,-z", "-x+1/2,-y,z", "x+1/2,-y+1/2,-z"]},
    {hallNumber = 274, number = 57, hmShort = "Pcmb", hmFull = "P 2/c 2_1/m 2_1/b", hallSymbol = "-P 2bc 2c", choice = "a-cb", generators = ["-x,-y,-z", "-x,-y+1/2,z+1/2", "x,-y,-z+1/2"]},
    {hallNumber = 275, number = 58, hmShort = "Pnnm", hmFull = "P 2_1/n 2_1/n 2/m", hallSymbol = "-P 2 2n", choice = "", generators = ["-x,-y,-z", "-x,-y,z", "x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 276, number = 58, hmShort = "Pmnn", hmFull = "P 2/m 2_1/n 2_1/n", hallSymbol = "-P 2n 2", choice = "cab", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z+1/2", "x,-y,-z"]},
    {hallNumber = 277, number = 58, hmShort = "Pnmn", hmFull = "P 2_1/n 2/m 2_1/n", hallSymbol = "-P 2n 2n", choice = "bca", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z+1/2", "x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 278, number = 59, hmShort = "Pmmn", hmFull = "P 2_1/m 2_1/m 2/n", hallSymbol = "P 2 2ab -1ab", choice = "1", generators = ["-x,-y,z", "x+1/2,-y+1/2,-z", "-x+1/2,-y+1/2,-z"]},
    {hallNumber = 279, number = 59, hmShort = "Pmmn", hmFull = "P 2_1/m 2_1/m 2/n", hallSymbol = "-P 2ab 2a", choice = "2", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z", "x+1/2,-y,-z"]},
    {hallNumber = 280, number = 59, hmShort = "Pnmm", hmFull = "P 2/n 2_1/m 2_1/m", hallSymbol = "P 2bc 2 -1bc", choice = "1cab", generators = ["-x,-y+1/2,z+1/2", "x,-y,-z", "-x,-y+1/2,-z+1/2"]},
    {hallNumber = 281, number = 59, hmShort = "Pnmm", hmFull = "P 2/n 2_1/m 2_1/m", hallSymbol = "-P 2c 2bc", choice = "2cab", generators = ["-x,-y,-z", "-x,-y,z+1/2", "x,-y+1/2,-z+1/2"]},
    {hallNumber = 282, number = 59, hmShort = "Pmnm", hmFull = "P 2_1/m 2/n 2_1/m", hallSymbol = "P 2ac 2ac -1ac", choice = "1bca", generators = ["-x+1/2,-y,z+1/2", "x+1/2,-y,-z+1/2", "-x+1/2,-y,-z+1/2"]},
    {hallNumber = 283, number = 59, hmShort = "Pmnm", hmFull = "P 2_1/m 2/n 2_1/m", hallSymbol = "-P 2c 2a", choice = "2bca", generators = ["-x,-y,-z", "-x,-y,z+1/2", "x+1/2,-y,-z"]},
    {hallNumber = 284, number = 60, hmShort = "Pbcn", hmFull = "P 2_1/b 2/c 2_1/n", hallSymbol = "-P 2n 2ab", choice = "", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z+1/2", "x+1/2,-y+1/2,-z"]},
    {hallNumber = 285, number = 60, hmShort = "Pcan", hmFull = "P 2/c 2_1/a 2_1/n", hallSymbol = "-P 2n 2c", choice = "ba-c", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z+1/2", "x,-y,-z+1/2"]},
    {hallNumber = 286, number = 60, hmShort = "Pnca", hmFull = "P 2_1/n 2_1/c 2/a", hallSymbol = "-P 2a 2n", choice = "cab", generators = ["-x,-y,-z", "-x+1/2,-y,z", "x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 287, number = 60, hmShort = "Pnab", hmFull = "P 2_1/n 2/a 2_1/b", hallSymbol = "-P 2bc 2n", choice = "-cba", generators = ["-x,-y,-z", "-x,-y+1/2,z+1/2", "x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 288, number = 60, hmShort = "Pbna", hmFull = "P 2/b 2_1/n 2_1/a", hallSymbol = "-P 2ac 2b", choice = "bca", generators = ["-x,-y,-z", "-x+1/2,-y,z+1/2", "x,-y+1/2,-z"]},
    {hallNumber = 289, number = 60, hmShort = "Pcnb", hmFull = "P 2_1/c 2_1/n 2/b", hallSymbol = "-P 2b 2ac", choice = "a-cb", generators = ["-x,-y,-z", "-x,-y+1/2,z", "x+1/2,-y,-z+1/2"]},
    {hallNumber = 290, number = 61, hmShort = "Pbca", hmFull = "P 2_1/b 2_1/c 2_1/a", hallSymbol = "-P 2ac 2ab", choice = "", generators = ["-x,-y,-z", "-x+1/2,-y,z+1/2", "x+1/2,-y+1/2,-z"]},
    {hallNumber = 291, number = 61, hmShort = "Pcab", hmFull = "P 2_1/c 2_1/a 2_1/b", hallSymbol = "-P 2bc 2ac", choice = "ba-c", generators = ["-x,-y,-z", "-x,-y+1/2,z+1/2", "x+1/2,-y,-z+1/2"]},
    {hallNumber = 292, number = 62, hmShort = "Pnma", hmFull = "P 2_1/n 2_1/m 2_1/a", hallSymbol = "-P 2ac 2n", choice = "", generators = ["-x,-y,-z", "-x+1/2,-y,z+1/2", "x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 293, number = 62, hmShort = "Pmnb", hmFull = "P 2_1/m 2_1/n 2_1/b", hallSymbol = "-P 2bc 2a", choice = "ba-c", generators = ["-x,-y,-z", "-x,-y+1/2,z+1/2", "x+1/2,-y,-z"]},
    {hallNumber = 294, number = 62, hmShort = "Pbnm", hmFull = "P 2_1/b 2_1/n 2_1/m", hallSymbol = "-P 2c 2ab", choice = "cab", generators = ["-x,-y,-z", "-x,-y,z+1/2", "x+1/2,-y+1/2,-z"]},
    {hallNumber = 295, number = 62, hmShort = "Pcmn", hmFull = "P 2_1/c 2_1/m 2_1/n", hallSymbol = "-P 2n 2ac", choice = "-cba", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z+1/2", "x+1/2,-y,-z+1/2"]},
    {hallNumber = 296, number = 62, hmShort = "Pmcn", hmFull = "P 2_1/m 2_1/c 2_1/n", hallSymbol = "-P 2n 2a", choice = "bca", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z+1/2", "x+1/2,-y,-z"]},
    {hallNumber = 297, number = 62, hmShort = "Pnam", hmFull = "P 2_1/n 2_1/a 2_1/m", hallSymbol = "-P 2c 2n", choice = "a-cb", generators = ["-x,-y,-z", "-x,-y,z+1/2", "x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 298, number = 63, hmShort = "Cmcm", hmFull = "C 2/m 2/c 2_1/m", hallSymbol = "-C 2c 2", choice = "", generators = ["-x,-y,-z", "-x,-y,z+1/2", "x,-y,-z", "x+1/2,y+1/2,z"]},
    {hallNumber = 299, number = 63, hmShort = "Ccmm", hmFull = "C 2/c 2/m 2_1/m", hallSymbol = "-C 2c 2c", choice = "ba-c", generators = ["-x,-y,-z", "-x,-y,z+1/2", "x,-y,-z+1/2", "x+1/2,y+1/2,z"]},
    {hallNumber = 300, number = 63, hmShort = "Amma", hmFull = "A 2_1/m 2/m 2/a", hallSymbol = "-A 2a 2a", choice = "cab", generators = ["-x,-y,-z", "-x+1/2,-y,z", "x+1/2,-y,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 301, number = 63, hmShort = "Amam", hmFull = "A 2_1/m 2/a 2/m", hallSymbol = "-A 2 2a", choice = "-cba", generators = ["-x,-y,-z", "-x,-y,z", "x+1/2,-y,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 302, number = 63, hmShort = "Bbmm", hmFull = "B 2/b 2_1/m 2/m", hallSymbol = "-B 2 2b", choice = "bca", generators = ["-x,-y,-z", "-x,-y,z", "x,-y+1/2,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 303, number = 63, hmShort = "Bmmb", hmFull = "B 2/m 2_1/m 2/b", hallSymbol = "-B 2b 2", choice = "a-cb", generators = ["-x,-y,-z", "-x,-y+1/2,z", "x,-y,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 304, number = 64, hmShort = "Cmce", hmFull = "C 2/m 2/c 2_1/e", hallSymbol = "-C 2ac 2", choice = "", generators = ["-x,-y,-z", "-x+1/2,-y,z+1/2", "x,-y,-z", "x+1/2,y+1/2,z"]},
    {hallNumber = 305, number = 64, hmShort = "Ccme", hmFull = "C 2/c 2/m 2_1/e", hallSymbol = "-C 2ac 2ac", choice = "ba-c", generators = ["-x,-y,-z", "-x+1/2,-y,z+1/2", "x+1/2,-y,-z+1/2", "x+1/2,y+1/2,z"]},
    {hallNumber = 306, number = 64, hmShort = "Aema", hmFull = "A 2_1/e 2/m 2/a", hallSymbol = "-A 2ab 2ab", choice = "cab", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z", "x+1/2,-y+1/2,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 307, number = 64, hmShort = "Aeam", hmFull = "A 2_1/e 2/a 2/m", hallSymbol = "-A 2 2ab", choice = "-cba", generators = ["-x,-y,-z", "-x,-y,z", "x+1/2,-y+1/2,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 308, number = 64, hmShort = "Bbem", hmFull = "B 2/b 2_1/e 2/m", hallSymbol = "-B 2 2ab", choice = "bca", generators = ["-x,-y,-z", "-x,-y,z", "x+1/2,-y+1/2,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 309, number = 64, hmShort = "Bmeb", hmFull = "B 2/m 2_1/e 2/b", hallSymbol = "-B 2ab 2", choice = "a-cb", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z", "x,-y,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 310, number = 65, hmShort = "Cmmm", hmFull = "C 2/m 2/m 2/m", hallSymbol = "-C 2 2", choice = "", generators = ["-x,-y,-z", "-x,-y,z", "x,-y,-z", "x+1/2,y+1/2,z"]},
    {hallNumber = 311, number = 65, hmShort = "Ammm", hmFull = "A 2/m 2/m 2/m", hallSymbol = "-A 2 2", choice = "cab", generators = ["-x,-y,-z", "-x,-y,z", "x,-y,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 312, number = 65, hmShort = "Bmmm", hmFull = "B 2/m 2/m 2/m", hallSymbol = "-B 2 2", choice = "bca", generators = ["-x,-y,-z", "-x,-y,z", "x,-y,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 313, number = 66, hmShort = "Cccm", hmFull = "C 2/c 2/c 2/m", hallSymbol = "-C 2 2c", choice = "", generators = ["-x,-y,-z", "-x,-y,z", "x,-y,-z+1/2", "x+1/2,y+1/2,z"]},
    {hallNumber = 314, number = 66, hmShort = "Amaa", hmFull = "A 2/m 2/a 2/a", hallSymbol = "-A 2a 2", choice = "cab", generators = ["-x,-y,-z", "-x+1/2,-y,z", "x,-y,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 315, number = 66, hmShort = "Bbmb", hmFull = "B 2/b 2/m 2/b", hallSymbol = "-B 2b 2b", choice = "bca", generators = ["-x,-y,-z", "-x,-y+1/2,z", "x,-y+1/2,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 316, number = 67, hmShort = "Cmme", hmFull = "C 2/m 2/m 2/e", hallSymbol = "-C 2a 2", choice = "", generators = ["-x,-y,-z", "-x+1/2,-y,z", "x,-y,-z", "x+1/2,y+1/2,z"]},
    {hallNumber = 317, number = 67, hmShort = "Cmme", hmFull = "C 2/m 2/m 2/e", hallSymbol = "-C 2a 2a", choice = "ba-c", generators = ["-x,-y,-z", "-x+1/2,-y,z", "x+1/2,-y,-z", "x+1/2,y+1/2,z"]},
    {hallNumber = 318, number = 67, hmShort = "Aemm", hmFull = "A 2/e 2/m 2/m", hallSymbol = "-A 2b 2b", choice = "cab", generators = ["-x,-y,-z", "-x,-y+1/2,z", "x,-y+1/2,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 319, number = 67, hmShort = "Aemm", hmFull = "A 2/e 2/m 2/m", hallSymbol = "-A 2 2b", choice = "-cba", generators = ["-x,-y,-z", "-x,-y,z", "x,-y+1/2,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 320, number = 67, hmShort = "Bmem", hmFull = "B 2/m 2/e 2/m", hallSymbol = "-B 2 2a", choice = "bca", generators = ["-x,-y,-z", "-x,-y,z", "x+1/2,-y,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 321, number = 67, hmShort = "Bmem", hmFull = "B 2/m 2/e 2/m", hallSymbol = "-B 2a 2", choice = "a-cb", generators = ["-x,-y,-z", "-x+1/2,-y,z", "x,-y,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 322, number = 68, hmShort = "Ccce", hmFull = "C 2/c 2/c 2/e", hallSymbol = "C 2 2 -1ac", choice = "1", generators = ["-x,-y,z", "x,-y,-z", "-x+1/2,-y,-z+1/2", "x+1/2,y+1/2,z"]},
    {hallNumber = 323, number = 68, hmShort = "Ccce", hmFull = "C 2/c 2/c 2/e", hallSymbol = "-C 2a 2ac", choice = "2", generators = ["-x,-y,-z", "-x+1/2,-y,z", "x+1/2,-y,-z+1/2", "x+1/2,y+1/2,z"]},
    {hallNumber = 324, number = 68, hmShort = "Ccce", hmFull = "C 2/c 2/c 2/e", hallSymbol = "C 2 2 -1ac", choice = "1ba-c", generators = ["-x,-y,z", "x,-y,-z", "-x+1/2,-y,-z+1/2", "x+1/2,y+1/2,z"]},
    {hallNumber = 325, number = 68, hmShort = "Ccce", hmFull = "C 2/c 2/c 2/e", hallSymbol = "-C 2a 2c", choice = "2ba-c", generators = ["-x,-y,-z", "-x+1/2,-y,z", "x,-y,-z+1/2", "x+1/2,y+1/2,z"]},
    {hallNumber = 326, number = 68, hmShort = "Aeaa", hmFull = "A 2/e 2/a 2/a", hallSymbol = "A 2 2 -1ab", choice = "1cab", generators = ["-x,-y,z", "x,-y,-z", "-x+1/2,-y+1/2,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 327, number = 68, hmShort = "Aeaa", hmFull = "A 2/e 2/a 2/a", hallSymbol = "-A 2a 2b", choice = "2cab", generators = ["-x,-y,-z", "-x+1/2,-y,z", "x,-y+1/2,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 328, number = 68, hmShort = "Aeaa", hmFull = "A 2/e 2/a 2/a", hallSymbol = "A 2 2 -1ab", choice = "1-cba", generators = ["-x,-y,z", "x,-y,-z", "-x+1/2,-y+1/2,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 329, number = 68, hmShort = "Aeaa", hmFull = "A 2/e 2/a 2/a", hallSymbol = "-A 2ab 2b", choice = "2-cba", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z", "x,-y+1/2,-z", "x,y+1/2,z+1/2"]},
    {hallNumber = 330, number = 68, hmShort = "Bbeb", hmFull = "B 2/b 2/e 2/b", hallSymbol = "B 2 2 -1ab", choice = "1bca", generators = ["-x,-y,z", "x,-y,-z", "-x+1/2,-y+1/2,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 331, number = 68, hmShort = "Bbcb", hmFull = "B 2/b 2/e 2/b", hallSymbol = "-B 2ab 2b", choice = "2bca", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z", "x,-y+1/2,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 332, number = 68, hmShort = "Bbeb", hmFull = "B 2/b 2/e 2/b", hallSymbol = "B 2 2 -1ab", choice = "1a-cb", generators = ["-x,-y,z", "x,-y,-z", "-x+1/2,-y+1/2,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 333, number = 68, hmShort = "Bbeb", hmFull = "B 2/b 2/e 2/b", hallSymbol = "-B 2b 2ab", choice = "2a-cb", generators = ["-x,-y,-z", "-x,-y+1/2,z", "x+1/2,-y+1/2,-z", "x+1/2,y,z+1/2"]},
    {hallNumber = 334, number = 69, hmShort = "Fmmm", hmFull = "F 2/m 2/m 2/m", hallSymbol = "-F 2 2", choice = "", generators = ["-x,-y,-z", "-x,-y,z", "x,-y,-z", "x,y+1/2,z+1/2", "x+1/2,y,z+1/2"]},
    {hallNumber = 335, number = 70, hmShort = "Fddd", hmFull = "F 2/d 2/d 2/d", hallSymbol = "F 2 2 -1d", choice = "1", generators = ["-x,-y,z", "x,-y,-z", "-x+1/4,-y+1/4,-z+1/4"]},
    {hallNumber = 336, number = 70, hmShort = "Fddd", hmFull = "F 2/d 2/d 2/d", hallSymbol = "-F 2uv 2vw", choice = "2", generators = ["-x,-y,-z", "-x+1/4,-y+1/4,z", "x,-y+1/4,-z+1/4"]},
    {hallNumber = 337, number = 71, hmShort = "Immm", hmFull = "I 2/m 2/m 2/m", hallSymbol = "-I 2 2", choice = "", generators = ["-x,-y,-z", "-x,-y,z", "x,-y,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 338, number = 72, hmShort = "Ibam", hmFull = "I 2/b 2/a 2/m", hallSymbol = "-I 2 2c", choice = "", generators = ["-x,-y,-z", "-x,-y,z", "x,-y,-z+1/2", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 339, number = 72, hmShort = "Imcb", hmFull = "I 2/m 2/c 2/b", hallSymbol = "-I 2a 2", choice = "cab", generators = ["-x,-y,-z", "-x+1/2,-y,z", "x,-y,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 340, number = 72, hmShort = "Icma", hmFull = "I 2/c 2/m 2/a", hallSymbol = "-I 2b 2b", choice = "bca", generators = ["-x,-y,-z", "-x,-y+1/2,z", "x,-y+1/2,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 341, number = 73, hmShort = "Ibca", hmFull = "I 2/b 2/c 2/a", hallSymbol = "-I 2b 2c", choice = "", generators = ["-x,-y,-z", "-x,-y+1/2,z", "x,-y,-z+1/2", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 342, number = 73, hmShort = "Icab", hmFull = "I 2/c 2/a 2/b", hallSymbol = "-I 2a 2b", choice = "ba-c", generators = ["-x,-y,-z", "-x+1/2,-y,z", "x,-y+1/2,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 343, number = 74, hmShort = "Imma", hmFull = "I 2/m 2/m 2/a", hallSymbol = "-I 2b 2", choice = "", generators = ["-x,-y,-z", "-x,-y+1/2,z", "x,-y,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 344, number = 74, hmShort = "Immb", hmFull = "I 2/m 2/m 2/b", hallSymbol = "-I 2a 2a", choice = "ba-c", generators = ["-x,-y,-z", "-x+1/2,-y,z", "x+1/2,-y,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 345, number = 74, hmShort = "Ibmm", hmFull = "I 2/b 2/m 2/m", hallSymbol = "-I 2c 2c", choice = "cab", generators = ["-x,-y,-z", "-x,-y,z+1/2", "x,-y,-z+1/2", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 346, number = 74, hmShort = "Icmm", hmFull = "I 2/c 2/m 2/m", hallSymbol = "-I 2 2b", choice = "-cba", generators = ["-x,-y,-z", "-x,-y,z", "x,-y+1/2,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 347, number = 74, hmShort = "Imcm", hmFull = "I 2/m 2/c 2/m", hallSymbol = "-I 2 2a", choice = "bca", generators = ["-x,-y,-z", "-x,-y,z", "x+1/2,-y,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 348, number = 74, hmShort = "Imam", hmFull = "I 2/m 2/a 2/m", hallSymbol = "-I 2c 2", choice = "a-cb", generators = ["-x,-y,-z", "-x,-y,z+1/2", "x,-y,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 349, number = 75, hmShort = "P4", hmFull = "P 4", hallSymbol = "P 4", choice = "", generators = ["-y,x,z"]},
    {hallNumber = 350, number = 76, hmShort = "P4_1", hmFull = "P 4_1", hallSymbol = "P 4w", choice = "", generators = ["-y,x,z+1/4"]},
    {hallNumber = 351, number = 77, hmShort = "P4_2", hmFull = "P 4_2", hallSymbol = "P 4c", choice = "", generators = ["-y,x,z+1/2"]},
    {hallNumber = 352, number = 78, hmShort = "P4_3", hmFull = "P 4_3", hallSymbol = "P 4cw", choice = "", generators = ["-y,x,z+3/4"]},
    {hallNumber = 353, number = 79, hmShort = "I4", hmFull = "I 4", hallSymbol = "I 4", choice = "", generators = ["-y,x,z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 354, number = 80, hmShort = "I4_1", hmFull = "I 4_1", hallSymbol = "I 4bw", choice = "", generators = ["-y,x+1/2,z+1/4", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 355, number = 81, hmShort = "P-4", hmFull = "P -4", hallSymbol = "P -4", choice = "", generators = ["y,-x,-z"]},
    {hallNumber = 356, number = 82, hmShort = "I-4", hmFull = "I -4", hallSymbol = "I -4", choice = "", generators = ["y,-x,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 357, number = 83, hmShort = "P4/m", hmFull = "P 4/m", hallSymbol = "-P 4", choice = "", generators = ["-x,-y,-z", "-y,x,z"]},
    {hallNumber = 358, number = 84, hmShort = "P4_2/m", hmFull = "P 4_2/m", hallSymbol = "-P 4c", choice = "", generators = ["-x,-y,-z", "-y,x,z+1/2"]},
    {hallNumber = 359, number = 85, hmShort = "P4/n", hmFull = "P 4/n", hallSymbol = "P 4ab -1ab", choice = "1", generators = ["-y+1/2,x+1/2,z", "-x+1/2,-y+1/2,-z"]},
    {hallNumber = 360, number = 85, hmShort = "P4/n", hmFull = "P 4/n", hallSymbol = "-P 4a", choice = "2", generators = ["-x,-y,-z", "-y+1/2,x,z"]},
    {hallNumber = 361, number = 86, hmShort = "P4_2/n", hmFull = "P 4_2/n", hallSymbol = "P 4n -1n", choice = "1", generators = ["-y+1/2,x+1/2,z+1/2", "-x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 362, number = 86, hmShort = "P4_2/n", hmFull = "P 4_2/n", hallSymbol = "-P 4bc", choice = "2", generators = ["-x,-y,-z", "-y,x+1/2,z+1/2"]},
    {hallNumber = 363, number = 87, hmShort = "I4/m", hmFull = "I 4/m", hallSymbol = "-I 4", choice = "", generators = ["-x,-y,-z", "-y,x,z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 364, number = 88, hmShort = "I4_1/a", hmFull = "I 4_1/a", hallSymbol = "I 4bw -1bw", choice = "1", generators = ["-y,x+1/2,z+1/4", "-x,-y+1/2,-z+1/4"]},
    {hallNumber = 365, number = 88, hmShort = "I4_1/a", hmFull = "I 4_1/a", hallSymbol = "-I 4ad", choice = "2", generators = ["-x,-y,-z", "-y+3/4,x+1/4,z+1/4"]},
    {hallNumber = 366, number = 89, hmShort = "P422", hmFull = "P 4 2 2", hallSymbol = "P 4 2", choice = "", generators = ["-y,x,z", "x,-y,-z"]},
    {hallNumber = 367, number = 90, hmShort = "P42_12", hmFull = "P 4 2_1 2", hallSymbol = "P 4ab 2ab", choice = "", generators = ["-y+1/2,x+1/2,z", "x+1/2,-y+1/2,-z"]},
    {hallNumber = 368, number = 91, hmShort = "P4_122", hmFull = "P 4_1 2 2", hallSymbol = "P 4w 2c", choice = "", generators = ["-y,x,z+1/4", "x,-y,-z+1/2"]},
    {hallNumber = 369, number = 92, hmShort = "P4_12_12", hmFull = "P 4_1 2_1 2", hallSymbol = "P 4abw 2nw", choice = "", generators = ["-y+1/2,x+1/2,z+1/4", "x+1/2,-y+1/2,-z+3/4"]},
    {hallNumber = 370, number = 93, hmShort = "P4_222", hmFull = "P 4_2 2 2", hallSymbol = "P 4c 2", choice = "", generators = ["-y,x,z+1/2", "x,-y,-z"]},
    {hallNumber = 371, number = 94, hmShort = "P4_22_12", hmFull = "P 4_2 2_1 2", hallSymbol = "P 4n 2n", choice = "", generators = ["-y+1/2,x+1/2,z+1/2", "x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 372, number = 95, hmShort = "P4_322", hmFull = "P 4_3 2 2", hallSymbol = "P 4cw 2c", choice = "", generators = ["-y,x,z+3/4", "x,-y,-z+1/2"]},
    {hallNumber = 373, number = 96, hmShort = "P4_32_12", hmFull = "P 4_3 2_1 2", hallSymbol = "P 4nw 2abw", choice = "", generators = ["-y+1/2,x+1/2,z+3/4", "x+1/2,-y+1/2,-z+1/4"]},
    {hallNumber = 374, number = 97, hmShort = "I422", hmFull = "I 4 2 2", hallSymbol = "I 4 2", choice = "", generators = ["-y,x,z", "x,-y,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 375, number = 98, hmShort = "I4_122", hmFull = "I 4_1 2 2", hallSymbol = "I 4bw 2bw", choice = "", generators = ["-y,x+1/2,z+1/4", "x,-y+1/2,-z+1/4", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 376, number = 99, hmShort = "P4mm", hmFull = "P 4 m m", hallSymbol = "P 4 -2", choice = "", generators = ["-y,x,z", "-x,y,z"]},
    {hallNumber = 377, number = 100, hmShort = "P4bm", hmFull = "P 4 b m", hallSymbol = "P 4 -2ab", choice = "", generators = ["-y,x,z", "-x+1/2,y+1/2,z"]},
    {hallNumber = 378, number = 101, hmShort = "P4_2cm", hmFull = "P 4_2 c m", hallSymbol = "P 4c -2c", choice = "", generators = ["-y,x,z+1/2", "-x,y,z+1/2"]},
    {hallNumber = 379, number = 102, hmShort = "P4_2nm", hmFull = "P 4_2 n m", hallSymbol = "P 4n -2n", choice = "", generators = ["-y+1/2,x+1/2,z+1/2", "-x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 380, number = 103, hmShort = "P4cc", hmFull = "P 4 c c", hallSymbol = "P 4 -2c", choice = "", generators = ["-y,x,z", "-x,y,z+1/2"]},
    {hallNumber = 381, number = 104, hmShort = "P4nc", hmFull = "P 4 n c", hallSymbol = "P 4 -2n", choice = "", generators = ["-y,x,z", "-x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 382, number = 105, hmShort = "P4_2mc", hmFull = "P 4_2 m c", hallSymbol = "P 4c -2", choice = "", generators = ["-y,x,z+1/2", "-x,y,z"]},
    {hallNumber = 383, number = 106, hmShort = "P4_2bc", hmFull = "P 4_2 b c", hallSymbol = "P 4c -2ab", choice = "", generators = ["-y,x,z+1/2", "-x+1/2,y+1/2,z"]},
    {hallNumber = 384, number = 107, hmShort = "I4mm", hmFull = "I 4 m m", hallSymbol = "I 4 -2", choice = "", generators = ["-y,x,z", "-x,y,z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 385, number = 108, hmShort = "I4cm", hmFull = "I 4 c m", hallSymbol = "I 4 -2c", choice = "", generators = ["-y,x,z", "-x,y,z+1/2", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 386, number = 109, hmShort = "I4_1md", hmFull = "I 4_1 m d", hallSymbol = "I 4bw -2", choice = "", generators = ["-y,x+1/2,z+1/4", "-x,y,z"]},
    {hallNumber = 387, number = 110, hmShort = "I4_1cd", hmFull = "I 4_1 c d", hallSymbol = "I 4bw -2c", choice = "", generators = ["-y,x+1/2,z+1/4", "-x,y,z+1/2"]},
    {hallNumber = 388, number = 111, hmShort = "P-42m", hmFull = "P -4 2 m", hallSymbol = "P -4 2", choice = "", generators = ["y,-x,-z", "x,-y,-z"]},
    {hallNumber = 389, number = 112, hmShort = "P-42c", hmFull = "P -4 2 c", hallSymbol = "P -4 2c", choice = "", generators = ["y,-x,-z", "x,-y,-z+1/2"]},
    {hallNumber = 390, number = 113, hmShort = "P-42_1m", hmFull = "P -4 2_1 m", hallSymbol = "P -4 2ab", choice = "", generators = ["y,-x,-z", "x+1/2,-y+1/2,-z"]},
    {hallNumber = 391, number = 114, hmShort = "P-42_1c", hmFull = "P -4 2_1 c", hallSymbol = "P -4 2n", choice = "", generators = ["y,-x,-z", "x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 392, number = 115, hmShort = "P-4m2", hmFull = "P -4 m 2", hallSymbol = "P -4 -2", choice = "", generators = ["y,-x,-z", "-x,y,z"]},
    {hallNumber = 393, number = 116, hmShort = "P-4c2", hmFull = "P -4 c 2", hallSymbol = "P -4 -2c", choice = "", generators = ["y,-x,-z", "-x,y,z+1/2"]},
    {hallNumber = 394, number = 117, hmShort = "P-4b2", hmFull = "P -4 b 2", hallSymbol = "P -4 -2ab", choice = "", generators = ["y,-x,-z", "-x+1/2,y+1/2,z"]},
    {hallNumber = 395, number = 118, hmShort = "P-4n2", hmFull = "P -4 n 2", hallSymbol = "P -4 -2n", choice = "", generators = ["y,-x,-z", "-x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 396, number = 119, hmShort = "I-4m2", hmFull = "I -4 m 2", hallSymbol = "I -4 -2", choice = "", generators = ["y,-x,-z", "-x,y,z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 397, number = 120, hmShort = "I-4c2", hmFull = "I -4 c 2", hallSymbol = "I -4 -2c", choice = "", generators = ["y,-x,-z", "-x,y,z+1/2", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 398, number = 121, hmShort = "I-42m", hmFull = "I -4 2 m", hallSymbol = "I -4 2", choice = "", generators = ["y,-x,-z", "x,-y,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 399, number = 122, hmShort = "I-42d", hmFull = "I -4 2 d", hallSymbol = "I -4 2bw", choice = "", generators = ["y,-x,-z", "x,-y+1/2,-z+1/4"]},
    {hallNumber = 400, number = 123, hmShort = "P4/mmm", hmFull = "P 4/m 2/m 2/m", hallSymbol = "-P 4 2", choice = "", generators = ["-x,-y,-z", "-y,x,z", "x,-y,-z"]},
    {hallNumber = 401, number = 124, hmShort = "P4/mcc", hmFull = "P 4/m 2/c 2/c", hallSymbol = "-P 4 2c", choice = "", generators = ["-x,-y,-z", "-y,x,z", "x,-y,-z+1/2"]},
    {hallNumber = 402, number = 125, hmShort = "P4/nbm", hmFull = "P 4/n 2/b 2/m", hallSymbol = "P 4 2 -1ab", choice = "1", generators = ["-y,x,z", "x,-y,-z", "-x+1/2,-y+1/2,-z"]},
    {hallNumber = 403, number = 125, hmShort = "P4/nbm", hmFull = "P 4/n 2/b 2/m", hallSymbol = "-P 4a 2b", choice = "2", generators = ["-x,-y,-z", "-y+1/2,x,z", "x,-y+1/2,-z"]},
    {hallNumber = 404, number = 126, hmShort = "P4/nnc", hmFull = "P 4/n 2/n 2/c", hallSymbol = "P 4 2 -1n", choice = "1", generators = ["-y,x,z", "x,-y,-z", "-x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 405, number = 126, hmShort = "P4/nnc", hmFull = "P 4/n 2/n 2/c", hallSymbol = "-P 4a 2bc", choice = "2", generators = ["-x,-y,-z", "-y+1/2,x,z", "x,-y+1/2,-z+1/2"]},
    {hallNumber = 406, number = 127, hmShort = "P4/mbm", hmFull = "P 4/m 2_1/b m", hallSymbol = "-P 4 2ab", choice = "", generators = ["-x,-y,-z", "-y,x,z", "x+1/2,-y+1/2,-z"]},
    {hallNumber = 407, number = 128, hmShort = "P4/mnc", hmFull = "P 4/m 2_1/n c", hallSymbol = "-P 4 2n", choice = "", generators = ["-x,-y,-z", "-y,x,z", "x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 408, number = 129, hmShort = "P4/nmm", hmFull = "P 4/n 2_1/m m", hallSymbol = "P 4ab 2ab -1ab", choice = "1", generators = ["-y+1/2,x+1/2,z", "x+1/2,-y+1/2,-z", "-x+1/2,-y+1/2,-z"]},
    {hallNumber = 409, number = 129, hmShort = "P4/nmm", hmFull = "P 4/n 2_1/m m", hallSymbol = "-P 4a 2a", choice = "2", generators = ["-x,-y,-z", "-y+1/2,x,z", "x+1/2,-y,-z"]},
    {hallNumber = 410, number = 130, hmShort = "P4/ncc", hmFull = "P 4/n 2_1/c c", hallSymbol = "P 4ab 2n -1ab", choice = "1", generators = ["-y+1/2,x+1/2,z", "x+1/2,-y+1/2,-z+1/2", "-x+1/2,-y+1/2,-z"]},
    {hallNumber = 411, number = 130, hmShort = "P4/ncc", hmFull = "P 4/n 2_1/c c", hallSymbol = "-P 4a 2ac", choice = "2", generators = ["-x,-y,-z", "-y+1/2,x,z", "x+1/2,-y,-z+1/2"]},
    {hallNumber = 412, number = 131, hmShort = "P4_2/mmc", hmFull = "P 4_2/m 2/m 2/c", hallSymbol = "-P 4c 2", choice = "", generators = ["-x,-y,-z", "-y,x,z+1/2", "x,-y,-z"]},
    {hallNumber = 413, number = 132, hmShort = "P4_2/mcm", hmFull = "P 4_2/m 2/c 2/m", hallSymbol = "-P 4c 2c", choice = "", generators = ["-x,-y,-z", "-y,x,z+1/2", "x,-y,-z+1/2"]},
    {hallNumber = 414, number = 133, hmShort = "P4_2/nbc", hmFull = "P 4_2/n 2/b 2/c", hallSymbol = "P 4n 2c -1n", choice = "1", generators = ["-y+1/2,x+1/2,z+1/2", "x,-y,-z+1/2", "-x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 415, number = 133, hmShort = "P4_2/nbc", hmFull = "P 4_2/n 2/b 2/c", hallSymbol = "-P 4ac 2b", choice = "2", generators = ["-x,-y,-z", "-y+1/2,x,z+1/2", "x,-y+1/2,-z"]},
    {hallNumber = 416, number = 134, hmShort = "P4_2/nnm", hmFull = "P 4_2/n 2/n 2/m", hallSymbol = "P 4n 2 -1n", choice = "1", generators = ["-y+1/2,x+1/2,z+1/2", "x,-y,-z", "-x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 417, number = 134, hmShort = "P4_2/nnm", hmFull = "P 4_2/n 2/n 2/m", hallSymbol = "-P 4ac 2bc", choice = "2", generators = ["-x,-y,-z", "-y+1/2,x,z+1/2", "x,-y+1/2,-z+1/2"]},
    {hallNumber = 418, number = 135, hmShort = "P4_2/mbc", hmFull = "P 4_2/m 2_1/b 2/c", hallSymbol = "-P 4c 2ab", choice = "", generators = ["-x,-y,-z", "-y,x,z+1/2", "x+1/2,-y+1/2,-z"]},
    {hallNumber = 419, number = 136, hmShort = "P4_2/mnm", hmFull = "P 4_2/m 2_1/n 2/m", hallSymbol = "-P 4n 2n", choice = "", generators = ["-x,-y,-z", "-y+1/2,x+1/2,z+1/2", "x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 420, number = 137, hmShort = "P4_2/nmc", hmFull = "P 4_2/n 2_1/m 2/c", hallSymbol = "P 4n 2n -1n", choice = "1", generators = ["-y+1/2,x+1/2,z+1/2", "x+1/2,-y+1/2,-z+1/2", "-x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 421, number = 137, hmShort = "P4_2/nmc", hmFull = "P 4_2/n 2_1/m 2/c", hallSymbol = "-P 4ac 2a", choice = "2", generators = ["-x,-y,-z", "-y+1/2,x,z+1/2", "x+1/2,-y,-z"]},
    {hallNumber = 422, number = 138, hmShort = "P4_2/ncm", hmFull = "P 4_2/n 2_1/c 2/m", hallSymbol = "P 4n 2ab -1n", choice = "1", generators = ["-y+1/2,x+1/2,z+1/2", "x+1/2,-y+1/2,-z", "-x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 423, number = 138, hmShort = "P4_2/ncm", hmFull = "P 4_2/n 2_1/c 2/m", hallSymbol = "-P 4ac 2ac", choice = "2", generators = ["-x,-y,-z", "-y+1/2,x,z+1/2", "x+1/2,-y,-z+1/2"]},
    {hallNumber = 424, number = 139, hmShort = "I4/mmm", hmFull = "I 4/m 2/m 2/m", hallSymbol = "-I 4 2", choice = "", generators = ["-x,-y,-z", "-y,x,z", "x,-y,-z", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 425, number = 140, hmShort = "I4/mcm", hmFull = "I 4/m 2/c 2/m", hallSymbol = "-I 4 2c", choice = "", generators = ["-x,-y,-z", "-y,x,z", "x,-y,-z+1/2", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 426, number = 141, hmShort = "I4_1/amd", hmFull = "I 4_1/a 2/m 2/d", hallSymbol = "I 4bw 2bw -1bw", choice = "1", generators = ["-y,x+1/2,z+1/4", "x,-y+1/2,-z+1/4", "-x,-y+1/2,-z+1/4"]},
    {hallNumber = 427, number = 141, hmShort = "I4_1/amd", hmFull = "I 4_1/a 2/m 2/d", hallSymbol = "-I 4bd 2", choice = "2", generators = ["-x,-y,-z", "-y+1/4,x+3/4,z+1/4", "x,-y,-z"]},
    {hallNumber = 428, number = 142, hmShort = "I4_1/acd", hmFull = "I 4_1/a 2/c 2/d", hallSymbol = "I 4bw 2aw -1bw", choice = "1", generators = ["-y,x+1/2,z+1/4", "x+1/2,-y,-z+1/4", "-x,-y+1/2,-z+1/4"]},
    {hallNumber = 429, number = 142, hmShort = "I4_1/acd", hmFull = "I 4_1/a 2/c 2/d", hallSymbol = "-I 4bd 2c", choice = "2", generators = ["-x,-y,-z", "-y+1/4,x+3/4,z+1/4", "x,-y,-z+1/2"]},
    {hallNumber = 430, number = 143, hmShort = "P3", hmFull = "P 3", hallSymbol = "P 3", choice = "", generators = ["-y,x-y,z"]},
    {hallNumber = 431, number = 144, hmShort = "P3_1", hmFull = "P 3_1", hallSymbol = "P 31", choice = "", generators = ["-y,x-y,z+1/3"]},
    {hallNumber = 432, number = 145, hmShort = "P3_2", hmFull = "P 3_2", hallSymbol = "P 32", choice = "", generators = ["-y,x-y,z+2/3"]},
    {hallNumber = 433, number = 146, hmShort = "R3", hmFull = "R 3", hallSymbol = "R 3", choice = "H", generators = ["-y,x-y,z", "x+2/3,y+1/3,z+1/3"]},
    {hallNumber = 434, number = 146, hmShort = "R3", hmFull = "R 3", hallSymbol = "P 3*", choice = "R", generators = ["z,x,y"]},
    {hallNumber = 435, number = 147, hmShort = "P-3", hmFull = "P -3", hallSymbol = "-P 3", choice = "", generators = ["-x,-y,-z", "-y,x-y,z"]},
    {hallNumber = 436, number = 148, hmShort = "R-3", hmFull = "R -3", hallSymbol = "-R 3", choice = "H", generators = ["-x,-y,-z", "-y,x-y,z", "x+2/3,y+1/3,z+1/3"]},
    {hallNumber = 437, number = 148, hmShort = "R-3", hmFull = "R -3", hallSymbol = "-P 3*", choice = "R", generators = ["-x,-y,-z", "z,x,y"]},
    {hallNumber = 438, number = 149, hmShort = "P312", hmFull = "P 3 1 2", hallSymbol = "P 3 2", choice = "", generators = ["-y,x-y,z", "-y,-x,-z"]},
    {hallNumber = 439, number = 150, hmShort = "P321", hmFull = "P 3 2 1", hallSymbol = "P 3 2\"", choice = "", generators = ["-y,x-y,z", "y,x,-z"]},
    {hallNumber = 440, number = 151, hmShort = "P3_112", hmFull = "P 3_1 1 2", hallSymbol = "P 31 2 (0 0 4)", choice = "", generators = ["-y,x-y,z+1/3", "-y,-x,-z+2/3"]},
    {hallNumber = 441, number = 152, hmShort = "P3_121", hmFull = "P 3_1 2 1", hallSymbol = "P 31 2\"", choice = "", generators = ["-y,x-y,z+1/3", "y,x,-z"]},
    {hallNumber = 442, number = 153, hmShort = "P3_212", hmFull = "P 3_2 1 2", hallSymbol = "P 32 2 (0 0 2)", choice = "", generators = ["-y,x-y,z+2/3", "-y,-x,-z+1/3"]},
    {hallNumber = 443, number = 154, hmShort = "P3_221", hmFull = "P 3_2 2 1", hallSymbol = "P 32 2\"", choice = "", generators = ["-y,x-y,z+2/3", "y,x,-z"]},
    {hallNumber = 444, number = 155, hmShort = "R32", hmFull = "R 3 2", hallSymbol = "R 3 2\"", choice = "H", generators = ["-y,x-y,z", "y,x,-z", "x+2/3,y+1/3,z+1/3"]},
    {hallNumber = 445, number = 155, hmShort = "R32", hmFull = "R 3 2", hallSymbol = "P 3* 2", choice = "R", generators = ["z,x,y", "-y,-x,-z"]},
    {hallNumber = 446, number = 156, hmShort = "P3m1", hmFull = "P 3 m 1", hallSymbol = "P 3 -2\"", choice = "", generators = ["-y,x-y,z", "-y,-x,z"]},
    {hallNumber = 447, number = 157, hmShort = "P31m", hmFull = "P 3 1 m", hallSymbol = "P 3 -2", choice = "", generators = ["-y,x-y,z", "y,x,z"]},
    {hallNumber = 448, number = 158, hmShort = "P3c1", hmFull = "P 3 c 1", hallSymbol = "P 3 -2\"c", choice = "", generators = ["-y,x-y,z", "-y,-x,z+1/2"]},
    {hallNumber = 449, number = 159, hmShort = "P31c", hmFull = "P 3 1 c", hallSymbol = "P 3 -2c", choice = "", generators = ["-y,x-y,z", "y,x,z+1/2"]},
    {hallNumber = 450, number = 160, hmShort = "R3m", hmFull = "R 3 m", hallSymbol = "R 3 -2\"", choice = "H", generators = ["-y,x-y,z", "-y,-x,z", "x+2/3,y+1/3,z+1/3"]},
    {hallNumber = 451, number = 160, hmShort = "R3m", hmFull = "R 3 m", hallSymbol = "P 3* -2", choice = "R", generators = ["z,x,y", "y,x,z"]},
    {hallNumber = 452, number = 161, hmShort = "R3c", hmFull = "R 3 c", hallSymbol = "R 3 -2\"c", choice = "H", generators = ["-y,x-y,z", "-y,-x,z+1/2", "x+2/3,y+1/3,z+1/3"]},
    {hallNumber = 453, number = 161, hmShort = "R3c", hmFull = "R 3 c", hallSymbol = "P 3* -2n", choice = "R", generators = ["z,x,y", "y+1/2,x+1/2,z+1/2"]},
    {hallNumber = 454, number = 162, hmShort = "P-31m", hmFull = "P -3 1 2/m", hallSymbol = "-P 3 2", choice = "", generators = ["-x,-y,-z", "-y,x-y,z", "-y,-x,-z"]},
    {hallNumber = 455, number = 163, hmShort = "P-31c", hmFull = "P -3 1 2/c", hallSymbol = "-P 3 2c", choice = "", generators = ["-x,-y,-z", "-y,x-y,z", "-y,-x,-z+1/2"]},
    {hallNumber = 456, number = 164, hmShort = "P-3m1", hmFull = "P -3 2/m 1", hallSymbol = "-P 3 2\"", choice = "", generators = ["-x,-y,-z", "-y,x-y,z", "y,x,-z"]},
    {hallNumber = 457, number = 165, hmShort = "P-3c1", hmFull = "P -3 2/c 1", hallSymbol = "-P 3 2\"c", choice = "", generators = ["-x,-y,-z", "-y,x-y,z", "y,x,-z+1/2"]},
    {hallNumber = 458, number = 166, hmShort = "R-3m", hmFull = "R -3 2/m", hallSymbol = "-R 3 2\"", choice = "H", generators = ["-x,-y,-z", "-y,x-y,z", "y,x,-z", "x+2/3,y+1/3,z+1/3"]},
    {hallNumber = 459, number = 166, hmShort = "R-3m", hmFull = "R -3 2/m", hallSymbol = "-P 3* 2", choice = "R", generators = ["-x,-y,-z", "z,x,y", "-y,-x,-z"]},
    {hallNumber = 460, number = 167, hmShort = "R-3c", hmFull = "R -3 2/c", hallSymbol = "-R 3 2\"c", choice = "H", generators = ["-x,-y,-z", "-y,x-y,z", "y,x,-z+1/2", "x+2/3,y+1/3,z+1/3"]},
    {hallNumber = 461, number = 167, hmShort = "R-3c", hmFull = "R -3 2/c", hallSymbol = "-P 3* 2n", choice = "R", generators = ["-x,-y,-z", "z,x,y", "-y+1/2,-x+1/2,-z+1/2"]},
    {hallNumber = 462, number = 168, hmShort = "P6", hmFull = "P 6", hallSymbol = "P 6", choice = "", generators = ["x-y,x,z"]},
    {hallNumber = 463, number = 169, hmShort = "P6_1", hmFull = "P 6_1", hallSymbol = "P 61", choice = "", generators = ["x-y,x,z+1/6"]},
    {hallNumber = 464, number = 170, hmShort = "P6_5", hmFull = "P 6_5", hallSymbol = "P 65", choice = "", generators = ["x-y,x,z+5/6"]},
    {hallNumber = 465, number = 171, hmShort = "P6_2", hmFull = "P 6_2", hallSymbol = "P 62", choice = "", generators = ["x-y,x,z+1/3"]},
    {hallNumber = 466, number = 172, hmShort = "P6_4", hmFull = "P 6_4", hallSymbol = "P 64", choice = "", generators = ["x-y,x,z+2/3"]},
    {hallNumber = 467, number = 173, hmShort = "P6_3", hmFull = "P 6_3", hallSymbol = "P 6c", choice = "", generators = ["x-y,x,z+1/2"]},
    {hallNumber = 468, number = 174, hmShort = "P-6", hmFull = "P -6", hallSymbol = "P -6", choice = "", generators = ["-x+y,-x,-z"]},
    {hallNumber = 469, number = 175, hmShort = "P6/m", hmFull = "P 6/m", hallSymbol = "-P 6", choice = "", generators = ["-x,-y,-z", "x-y,x,z"]},
    {hallNumber = 470, number = 176, hmShort = "P6_3/m", hmFull = "P 6_3/m", hallSymbol = "-P 6c", choice = "", generators = ["-x,-y,-z", "x-y,x,z+1/2"]},
    {hallNumber = 471, number = 177, hmShort = "P622", hmFull = "P 6 2 2", hallSymbol = "P 6 2", choice = "", generators = ["x-y,x,z", "-y,-x,-z"]},
    {hallNumber = 472, number = 178, hmShort = "P6_122", hmFull = "P 6_1 2 2", hallSymbol = "P 61 2 (0 0 5)", choice = "", generators = ["x-y,x,z+1/6", "-y,-x,-z+5/6"]},
    {hallNumber = 473, number = 179, hmShort = "P6_522", hmFull = "P 6_5 2 2", hallSymbol = "P 65 2 (0 0 1)", choice = "", generators = ["x-y,x,z+5/6", "-y,-x,-z+1/6"]},
    {hallNumber = 474, number = 180, hmShort = "P6_222", hmFull = "P 6_2 2 2", hallSymbol = "P 62 2 (0 0 4)", choice = "", generators = ["x-y,x,z+1/3", "-y,-x,-z+2/3"]},
    {hallNumber = 475, number = 181, hmShort = "P6_422", hmFull = "P 6_4 2 2", hallSymbol = "P 64 2 (0 0 2)", choice = "", generators = ["x-y,x,z+2/3", "-y,-x,-z+1/3"]},
    {hallNumber = 476, number = 182, hmShort = "P6_322", hmFull = "P 6_3 2 2", hallSymbol = "P 6c 2c", choice = "", generators = ["x-y,x,z+1/2", "-y,-x,-z+1/2"]},
    {hallNumber = 477, number = 183, hmShort = "P6mm", hmFull = "P 6 m m", hallSymbol = "P 6 -2", choice = "", generators = ["x-y,x,z", "y,x,z"]},
    {hallNumber = 478, number = 184, hmShort = "P6cc", hmFull = "P 6 c c", hallSymbol = "P 6 -2c", choice = "", generators = ["x-y,x,z", "y,x,z+1/2"]},
    {hallNumber = 479, number = 185, hmShort = "P6_3cm", hmFull = "P 6_3 c m", hallSymbol = "P 6c -2", choice = "", generators = ["x-y,x,z+1/2", "y,x,z"]},
    {hallNumber = 480, number = 186, hmShort = "P6_3mc", hmFull = "P 6_3 m c", hallSymbol = "P 6c -2c", choice = "", generators = ["x-y,x,z+1/2", "y,x,z+1/2"]},
    {hallNumber = 481, number = 187, hmShort = "P-6m2", hmFull = "P -6 m 2", hallSymbol = "P -6 2", choice = "", generators = ["-x+y,-x,-z", "-y,-x,-z"]},
    {hallNumber = 482, number = 188, hmShort = "P-6c2", hmFull = "P -6 c 2", hallSymbol = "P -6c 2", choice = "", generators = ["-x+y,-x,-z+1/2", "-y,-x,-z"]},
    {hallNumber = 483, number = 189, hmShort = "P-62m", hmFull = "P -6 2 m", hallSymbol = "P -6 -2", choice = "", generators = ["-x+y,-x,-z", "y,x,z"]},
    {hallNumber = 484, number = 190, hmShort = "P-62c", hmFull = "P -6 2 c", hallSymbol = "P -6c -2c", choice = "", generators = ["-x+y,-x,-z+1/2", "y,x,z+1/2"]},
    {hallNumber = 485, number = 191, hmShort = "P6/mmm", hmFull = "P 6/m 2/m 2/m", hallSymbol = "-P 6 2", choice = "", generators = ["-x,-y,-z", "x-y,x,z", "-y,-x,-z"]},
    {hallNumber = 486, number = 192, hmShort = "P6/mcc", hmFull = "P 6/m 2/c 2/c", hallSymbol = "-P 6 2c", choice = "", generators = ["-x,-y,-z", "x-y,x,z", "-y,-x,-z+1/2"]},
    {hallNumber = 487, number = 193, hmShort = "P6_3/mcm", hmFull = "P 6_3/m 2/c 2/m", hallSymbol = "-P 6c 2", choice = "", generators = ["-x,-y,-z", "x-y,x,z+1/2", "-y,-x,-z"]},
    {hallNumber = 488, number = 194, hmShort = "P6_3/mmc", hmFull = "P 6_3/m 2/m 2/c", hallSymbol = "-P 6c 2c", choice = "", generators = ["-x,-y,-z", "x-y,x,z+1/2", "-y,-x,-z+1/2"]},
    {hallNumber = 489, number = 195, hmShort = "P23", hmFull = "P 2 3", hallSymbol = "P 2 2 3", choice = "", generators = ["-x,-y,z", "x,-y,-z", "z,x,y"]},
    {hallNumber = 490, number = 196, hmShort = "F23", hmFull = "F 2 3", hallSymbol = "F 2 2 3", choice = "", generators = ["-x,-y,z", "x,-y,-z", "z,x,y", "x,y+1/2,z+1/2"]},
    {hallNumber = 491, number = 197, hmShort = "I23", hmFull = "I 2 3", hallSymbol = "I 2 2 3", choice = "", generators = ["-x,-y,z", "x,-y,-z", "z,x,y", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 492, number = 198, hmShort = "P2_13", hmFull = "P 2_1 3", hallSymbol = "P 2ac 2ab 3", choice = "", generators = ["-x+1/2,-y,z+1/2", "x+1/2,-y+1/2,-z", "z,x,y"]},
    {hallNumber = 493, number = 199, hmShort = "I2_13", hmFull = "I 2_1 3", hallSymbol = "I 2b 2c 3", choice = "", generators = ["-x,-y+1/2,z", "x,-y,-z+1/2", "z,x,y"]},
    {hallNumber = 494, number = 200, hmShort = "Pm-3", hmFull = "P 2/m -3", hallSymbol = "-P 2 2 3", choice = "", generators = ["-x,-y,-z", "-x,-y,z", "x,-y,-z", "z,x,y"]},
    {hallNumber = 495, number = 201, hmShort = "Pn-3", hmFull = "P 2/n -3", hallSymbol = "P 2 2 3 -1n", choice = "1", generators = ["-x,-y,z", "x,-y,-z", "z,x,y", "-x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 496, number = 201, hmShort = "Pn-3", hmFull = "P 2/n -3", hallSymbol = "-P 2ab 2bc 3", choice = "2", generators = ["-x,-y,-z", "-x+1/2,-y+1/2,z", "x,-y+1/2,-z+1/2", "z,x,y"]},
    {hallNumber = 497, number = 202, hmShort = "Fm-3", hmFull = "F 2/m -3", hallSymbol = "-F 2 2 3", choice = "", generators = ["-x,-y,-z", "-x,-y,z", "x,-y,-z", "z,x,y", "x,y+1/2,z+1/2"]},
    {hallNumber = 498, number = 203, hmShort = "Fd-3", hmFull = "F 2/d -3", hallSymbol = "F 2 2 3 -1d", choice = "1", generators = ["-x,-y,z", "x,-y,-z", "z,x,y", "-x+1/4,-y+1/4,-z+1/4"]},
    {hallNumber = 499, number = 203, hmShort = "Fd-3", hmFull = "F 2/d -3", hallSymbol = "-F 2uv 2vw 3", choice = "2", generators = ["-x,-y,-z", "-x+1/4,-y+1/4,z", "x,-y+1/4,-z+1/4", "z,x,y"]},
    {hallNumber = 500, number = 204, hmShort = "Im-3", hmFull = "I 2/m -3", hallSymbol = "-I 2 2 3", choice = "", generators = ["-x,-y,-z", "-x,-y,z", "x,-y,-z", "z,x,y", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 501, number = 205, hmShort = "Pa-3", hmFull = "P 2_1/a -3", hallSymbol = "-P 2ac 2ab 3", choice = "", generators = ["-x,-y,-z", "-x+1/2,-y,z+1/2", "x+1/2,-y+1/2,-z", "z,x,y"]},
    {hallNumber = 502, number = 206, hmShort = "Ia-3", hmFull = "I 2_1/a -3", hallSymbol = "-I 2b 2c 3", choice = "", generators = ["-x,-y,-z", "-x,-y+1/2,z", "x,-y,-z+1/2", "z,x,y"]},
    {hallNumber = 503, number = 207, hmShort = "P432", hmFull = "P 4 3 2", hallSymbol = "P 4 2 3", choice = "", generators = ["-y,x,z", "x,-y,-z", "z,x,y"]},
    {hallNumber = 504, number = 208, hmShort = "P4_232", hmFull = "P 4_2 3 2", hallSymbol = "P 4n 2 3", choice = "", generators = ["-y+1/2,x+1/2,z+1/2", "x,-y,-z", "z,x,y"]},
    {hallNumber = 505, number = 209, hmShort = "F432", hmFull = "F 4 3 2", hallSymbol = "F 4 2 3", choice = "", generators = ["-y,x,z", "x,-y,-z", "z,x,y", "x,y+1/2,z+1/2"]},
    {hallNumber = 506, number = 210, hmShort = "F4_132", hmFull = "F 4_1 3 2", hallSymbol = "F 4d 2 3", choice = "", generators = ["-y+1/4,x+1/4,z+1/4", "x,-y,-z", "z,x,y"]},
    {hallNumber = 507, number = 211, hmShort = "I432", hmFull = "I 4 3 2", hallSymbol = "I 4 2 3", choice = "", generators = ["-y,x,z", "x,-y,-z", "z,x,y", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 508, number = 212, hmShort = "P4_332", hmFull = "P 4_3 3 2", hallSymbol = "P 4acd 2ab 3", choice = "", generators = ["-y+3/4,x+1/4,z+3/4", "x+1/2,-y+1/2,-z", "z,x,y"]},
    {hallNumber = 509, number = 213, hmShort = "P4_132", hmFull = "P 4_1 3 2", hallSymbol = "P 4bd 2ab 3", choice = "", generators = ["-y+1/4,x+3/4,z+1/4", "x+1/2,-y+1/2,-z", "z,x,y"]},
    {hallNumber = 510, number = 214, hmShort = "I4_132", hmFull = "I 4_1 3 2", hallSymbol = "I 4bd 2c 3", choice = "", generators = ["-y+1/4,x+3/4,z+1/4", "x,-y,-z+1/2", "z,x,y"]},
    {hallNumber = 511, number = 215, hmShort = "P-43m", hmFull = "P -4 3 m", hallSymbol = "P -4 2 3", choice = "", generators = ["y,-x,-z", "x,-y,-z", "z,x,y"]},
    {hallNumber = 512, number = 216, hmShort = "F-43m", hmFull = "F -4 3 m", hallSymbol = "F -4 2 3", choice = "", generators = ["y,-x,-z", "x,-y,-z", "z,x,y", "x,y+1/2,z+1/2"]},
    {hallNumber = 513, number = 217, hmShort = "I-43m", hmFull = "I -4 3 m", hallSymbol = "I -4 2 3", choice = "", generators = ["y,-x,-z", "x,-y,-z", "z,x,y", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 514, number = 218, hmShort = "P-43n", hmFull = "P -4 3 n", hallSymbol = "P -4n 2 3", choice = "", generators = ["y+1/2,-x+1/2,-z+1/2", "x,-y,-z", "z,x,y"]},
    {hallNumber = 515, number = 219, hmShort = "F-43c", hmFull = "F -4 3 c", hallSymbol = "F -4a 2 3", choice = "", generators = ["y+1/2,-x,-z", "x,-y,-z", "z,x,y"]},
    {hallNumber = 516, number = 220, hmShort = "I-43d", hmFull = "I -4 3 d", hallSymbol = "I -4bd 2c 3", choice = "", generators = ["y+1/4,-x+3/4,-z+1/4", "x,-y,-z+1/2", "z,x,y"]},
    {hallNumber = 517, number = 221, hmShort = "Pm-3m", hmFull = "P 4/m -3 2/m", hallSymbol = "-P 4 2 3", choice = "", generators = ["-x,-y,-z", "-y,x,z", "x,-y,-z", "z,x,y"]},
    {hallNumber = 518, number = 222, hmShort = "Pn-3n", hmFull = "P 4/n -3 2/n", hallSymbol = "P 4 2 3 -1n", choice = "1", generators = ["-y,x,z", "x,-y,-z", "z,x,y", "-x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 519, number = 222, hmShort = "Pn-3n", hmFull = "P 4/n -3 2/n", hallSymbol = "-P 4a 2bc 3", choice = "2", generators = ["-x,-y,-z", "-y+1/2,x,z", "x,-y+1/2,-z+1/2", "z,x,y"]},
    {hallNumber = 520, number = 223, hmShort = "Pm-3n", hmFull = "P 4_2/m -3 2/n", hallSymbol = "-P 4n 2 3", choice = "", generators = ["-x,-y,-z", "-y+1/2,x+1/2,z+1/2", "x,-y,-z", "z,x,y"]},
    {hallNumber = 521, number = 224, hmShort = "Pn-3m", hmFull = "P 4_2/n -3 2/m", hallSymbol = "P 4n 2 3 -1n", choice = "1", generators = ["-y+1/2,x+1/2,z+1/2", "x,-y,-z", "z,x,y", "-x+1/2,-y+1/2,-z+1/2"]},
    {hallNumber = 522, number = 224, hmShort = "Pn-3m", hmFull = "P 4_2/n -3 2/m", hallSymbol = "-P 4bc 2bc 3", choice = "2", generators = ["-x,-y,-z", "-y,x+1/2,z+1/2", "x,-y+1/2,-z+1/2", "z,x,y"]},
    {hallNumber = 523, number = 225, hmShort = "Fm-3m", hmFull = "F 4/m -3 2/m", hallSymbol = "-F 4 2 3", choice = "", generators = ["-x,-y,-z", "-y,x,z", "x,-y,-z", "z,x,y", "x,y+1/2,z+1/2"]},
    {hallNumber = 524, number = 226, hmShort = "Fm-3c", hmFull = "F 4/m -3 2/c", hallSymbol = "-F 4a 2 3", choice = "", generators = ["-x,-y,-z", "-y+1/2,x,z", "x,-y,-z", "z,x,y"]},
    {hallNumber = 525, number = 227, hmShort = "Fd-3m", hmFull = "F 4_1/d -3 2/m", hallSymbol = "F 4d 2 3 -1d", choice = "1", generators = ["-y+1/4,x+1/4,z+1/4", "x,-y,-z", "z,x,y", "-x+1/4,-y+1/4,-z+1/4"]},
    {hallNumber = 526, number = 227, hmShort = "Fd-3m", hmFull = "F 4_1/d -3 2/m", hallSymbol = "-F 4vw 2vw 3", choice = "2", generators = ["-x,-y,-z", "-y,x+1/4,z+1/4", "x,-y+1/4,-z+1/4", "z,x,y"]},
    {hallNumber = 527, number = 228, hmShort = "Fd-3c", hmFull = "F 4_1/d -3 2/c", hallSymbol = "F 4d 2 3 -1ad", choice = "1", generators = ["-y+1/4,x+1/4,z+1/4", "x,-y,-z", "z,x,y", "-x+3/4,-y+1/4,-z+1/4"]},
    {hallNumber = 528, number = 228, hmShort = "Fd-3c", hmFull = "F 4_1/d -3 2/c", hallSymbol = "-F 4ud 2vw 3", choice = "2", generators = ["-x,-y,-z", "-y+1/2,x+1/4,z+1/4", "x,-y+1/4,-z+1/4", "z,x,y"]},
    {hallNumber = 529, number = 229, hmShort = "Im-3m", hmFull = "I 4/m -3 2/m", hallSymbol = "-I 4 2 3", choice = "", generators = ["-x,-y,-z", "-y,x,z", "x,-y,-z", "z,x,y", "x+1/2,y+1/2,z+1/2"]},
    {hallNumber = 530, number = 230, hmShort = "Ia-3d", hmFull = "I 4_1/a -3 2/d", hallSymbol = "-I 4bd 2c 3", choice = "", generators = ["-x,-y,-z", "-y+1/4,x+3/4,z+1/4", "x,-y,-z+1/2", "z,x,y"]}
  ]

  val defaultHallByNumber : int vector = Vector.fromList [
    0, 1, 2, 3, 6, 9, 18, 21, 30, 39, 57, 60, 63, 72, 81,
    90, 108, 109, 112, 115, 116, 119, 122, 123, 124, 125, 128, 134, 137, 143,
    149, 155, 161, 164, 170, 173, 176, 182, 185, 191, 197, 203, 209, 212, 215,
    218, 221, 227, 228, 230, 233, 239, 245, 251, 257, 263, 266, 269, 275, 278,
    284, 290, 292, 298, 304, 310, 313, 316, 322, 334, 335, 337, 338, 341, 343,
    349, 350, 351, 352, 353, 354, 355, 356, 357, 358, 359, 361, 363, 364, 366,
    367, 368, 369, 370, 371, 372, 373, 374, 375, 376, 377, 378, 379, 380, 381,
    382, 383, 384, 385, 386, 387, 388, 389, 390, 391, 392, 393, 394, 395, 396,
    397, 398, 399, 400, 401, 402, 404, 406, 407, 408, 410, 412, 413, 414, 416,
    418, 419, 420, 422, 424, 425, 426, 428, 430, 431, 432, 433, 435, 436, 438,
    439, 440, 441, 442, 443, 444, 446, 447, 448, 449, 450, 452, 454, 455, 456,
    457, 458, 460, 462, 463, 464, 465, 466, 467, 468, 469, 470, 471, 472, 473,
    474, 475, 476, 477, 478, 479, 480, 481, 482, 483, 484, 485, 486, 487, 488,
    489, 490, 491, 492, 493, 494, 495, 497, 498, 500, 501, 502, 503, 504, 505,
    506, 507, 508, 509, 510, 511, 512, 513, 514, 515, 516, 517, 518, 520, 521,
    523, 524, 525, 527, 529, 530
  ]

  fun lookupHallNumber (h : int) : sg_entry option =
    if h >= 1 andalso h <= Vector.length entries then
      SOME (Vector.sub (entries, h - 1))
    else NONE

  fun lookupNumber (n : int) : sg_entry option =
    if n >= 1 andalso n <= 230 then
      lookupHallNumber (Vector.sub (defaultHallByNumber, n))
    else NONE

  fun isSpace (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  fun trim (s : string) : string =
    Substring.string
      (Substring.dropr isSpace (Substring.dropl isSpace (Substring.full s)))

  fun normHall (s : string) : string =
    let
      val n = String.size s
      fun go (i, prevWs, acc) =
        if i >= n then String.implode (List.rev acc)
        else
          let val c = String.sub (s, i)
          in
            if isSpace c then
              if prevWs orelse List.null acc then go (i + 1, true, acc)
              else go (i + 1, true, #" " :: acc)
            else go (i + 1, false, c :: acc)
          end
    in
      trim (go (0, false, []))
    end

  fun normHm (s : string) : string =
    let
      val n = String.size s
      fun go (i, acc) =
        if i >= n then String.implode (List.rev acc)
        else
          let val c = String.sub (s, i)
          in
            if isSpace c orelse c = #"_" then go (i + 1, acc)
            else go (i + 1, c :: acc)
          end
    in
      go (0, [])
    end

  fun toLower (s : string) : string = String.map Char.toLower s

  fun legacyAlias (k : string) : string =
    let val lk = toLower k
    in
      if lk = "ccca" then "Ccce"
      else if lk = "cmca" then "Cmce"
      else if lk = "aba2" then "Aea2"
      else if lk = "abm2" then "Aem2"
      else if lk = "bm2a" orelse lk = "bma2" then "Bme2"
      else if lk = "cm2a" then "Cm2e"
      else if lk = "c2mb" then "C2me"
      else if lk = "cmmb" then "Cmme"
      else if lk = "ccmb" then "Ccce"
      else k
    end

  fun splitChoice (s : string) : string * string option =
    let
      val n = String.size s
      fun findColon i =
        if i >= n then NONE
        else if String.sub (s, i) = #":" then SOME i
        else findColon (i + 1)
    in
      case findColon 0 of
        NONE => (s, NONE)
      | SOME idx =>
          (trim (String.substring (s, 0, idx)),
           SOME (trim (String.substring (s, idx + 1, n - idx - 1))))
    end

  fun findFirstEntry (pred : sg_entry -> bool) : sg_entry option =
    let
      val len = Vector.length entries
      fun go i =
        if i >= len then NONE
        else
          let val e = Vector.sub (entries, i)
          in if pred e then SOME e else go (i + 1)
          end
    in
      go 0
    end

  fun lookupSymbol (sym : string) : sg_entry option =
    let
      val raw = trim sym
    in
      if raw = "" then NONE
      else
        let val nh = normHall raw
        in
          case findFirstEntry (fn e => normHall (#hallSymbol e) = nh) of
            SOME e => SOME e
          | NONE =>
              let
                val (base, choiceOpt) = splitChoice raw
                val key0 = normHm base
                val key = normHm (legacyAlias key0)
                val lkey = toLower key
                fun matchChoice e =
                  case choiceOpt of
                    NONE => true
                  | SOME ch => toLower (#choice e) = toLower ch
                fun matchExact e =
                  matchChoice e andalso
                  (normHm (#hmShort e) = key orelse normHm (#hmFull e) = key)
                fun matchLower e =
                  matchChoice e andalso
                  (toLower (normHm (#hmShort e)) = lkey
                   orelse toLower (normHm (#hmFull e)) = lkey)
              in
                case findFirstEntry matchExact of
                  SOME e => SOME e
                | NONE => findFirstEntry matchLower
              end
        end
    end
end
