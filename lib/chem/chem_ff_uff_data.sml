(* Internal Universal Force Field (UFF) parameter table for Z = 1..103
   (Rappe et al., J. Am. Chem. Soc. 1992, 114, 10024-10035). *)
structure ChemFfUffData =
struct
  type uff_param = {
    label : string,
    atomicNum : int,
    r1 : real,      (* Single-bond covalent radius (A) *)
    theta0 : real,  (* Equilibrium valence angle (deg) *)
    x1 : real,      (* LJ vdW distance (A) *)
    d1 : real,      (* LJ vdW well depth (kcal/mol) *)
    zeta : real,    (* LJ scale parameter *)
    z1 : real,      (* Effective charge *)
    v1 : real,      (* sp3 torsional barrier (kcal/mol) *)
    u1 : real,      (* sp2 torsional barrier (kcal/mol) *)
    chi : real      (* GMP electronegativity *)
  }

  val paramsList : uff_param list = [
    {label = "H_",     atomicNum = 1,   r1 = 0.354, theta0 = 180.0,   x1 = 2.886, d1 = 0.044, zeta = 12.0,  z1 = 0.712,  v1 = 0.0, u1 = 0.0,  chi = 4.528},
    {label = "H_b",    atomicNum = 1,   r1 = 0.460, theta0 = 83.5,    x1 = 2.886, d1 = 0.044, zeta = 12.0,  z1 = 0.712,  v1 = 0.0, u1 = 0.0,  chi = 4.528},
    {label = "He4+4",  atomicNum = 2,   r1 = 0.849, theta0 = 90.0,    x1 = 2.362, d1 = 0.056, zeta = 15.24, z1 = 0.098,  v1 = 0.0, u1 = 0.0,  chi = 9.660},
    {label = "Li",     atomicNum = 3,   r1 = 1.336, theta0 = 180.0,   x1 = 2.451, d1 = 0.025, zeta = 12.0,  z1 = 1.026,  v1 = 0.0, u1 = 0.0,  chi = 3.006},
    {label = "Be3+2",  atomicNum = 4,   r1 = 1.074, theta0 = 109.47,  x1 = 2.745, d1 = 0.085, zeta = 12.0,  z1 = 1.565,  v1 = 0.0, u1 = 0.0,  chi = 4.877},
    {label = "B_3",    atomicNum = 5,   r1 = 0.838, theta0 = 109.47,  x1 = 4.083, d1 = 0.180, zeta = 12.05, z1 = 1.755,  v1 = 0.0, u1 = 0.0,  chi = 5.110},
    {label = "B_2",    atomicNum = 5,   r1 = 0.828, theta0 = 120.0,   x1 = 4.083, d1 = 0.180, zeta = 12.05, z1 = 1.755,  v1 = 0.0, u1 = 0.0,  chi = 5.110},
    {label = "C_3",    atomicNum = 6,   r1 = 0.757, theta0 = 109.47,  x1 = 3.851, d1 = 0.105, zeta = 12.73, z1 = 1.912,  v1 = 2.119, u1 = 2.0, chi = 5.343},
    {label = "C_R",    atomicNum = 6,   r1 = 0.729, theta0 = 120.0,   x1 = 3.851, d1 = 0.105, zeta = 12.73, z1 = 1.912,  v1 = 0.0, u1 = 2.0,  chi = 5.343},
    {label = "C_2",    atomicNum = 6,   r1 = 0.732, theta0 = 120.0,   x1 = 3.851, d1 = 0.105, zeta = 12.73, z1 = 1.912,  v1 = 0.0, u1 = 2.0,  chi = 5.343},
    {label = "C_1",    atomicNum = 6,   r1 = 0.706, theta0 = 180.0,   x1 = 3.851, d1 = 0.105, zeta = 12.73, z1 = 1.912,  v1 = 0.0, u1 = 0.0,  chi = 5.343},
    {label = "N_3",    atomicNum = 7,   r1 = 0.700, theta0 = 106.7,   x1 = 3.660, d1 = 0.069, zeta = 13.407, z1 = 2.544, v1 = 0.450, u1 = 2.0, chi = 6.899},
    {label = "N_R",    atomicNum = 7,   r1 = 0.699, theta0 = 120.0,   x1 = 3.660, d1 = 0.069, zeta = 13.407, z1 = 2.544, v1 = 0.0, u1 = 2.0,  chi = 6.899},
    {label = "N_2",    atomicNum = 7,   r1 = 0.685, theta0 = 111.2,   x1 = 3.660, d1 = 0.069, zeta = 13.407, z1 = 2.544, v1 = 0.0, u1 = 2.0,  chi = 6.899},
    {label = "N_1",    atomicNum = 7,   r1 = 0.656, theta0 = 180.0,   x1 = 3.660, d1 = 0.069, zeta = 13.407, z1 = 2.544, v1 = 0.0, u1 = 0.0,  chi = 6.899},
    {label = "O_3",    atomicNum = 8,   r1 = 0.658, theta0 = 104.51,  x1 = 3.500, d1 = 0.060, zeta = 14.085, z1 = 2.300, v1 = 0.018, u1 = 2.0, chi = 8.741},
    {label = "O_3_z",  atomicNum = 8,   r1 = 0.528, theta0 = 146.0,   x1 = 3.500, d1 = 0.060, zeta = 14.085, z1 = 2.300, v1 = 0.018, u1 = 2.0, chi = 8.741},
    {label = "O_R",    atomicNum = 8,   r1 = 0.680, theta0 = 110.0,   x1 = 3.500, d1 = 0.060, zeta = 14.085, z1 = 2.300, v1 = 0.0, u1 = 2.0,  chi = 8.741},
    {label = "O_2",    atomicNum = 8,   r1 = 0.634, theta0 = 120.0,   x1 = 3.500, d1 = 0.060, zeta = 14.085, z1 = 2.300, v1 = 0.0, u1 = 2.0,  chi = 8.741},
    {label = "O_1",    atomicNum = 8,   r1 = 0.639, theta0 = 180.0,   x1 = 3.500, d1 = 0.060, zeta = 14.085, z1 = 2.300, v1 = 0.0, u1 = 0.0,  chi = 8.741},
    {label = "F_",     atomicNum = 9,   r1 = 0.668, theta0 = 180.0,   x1 = 3.364, d1 = 0.050, zeta = 14.762, z1 = 1.735, v1 = 0.0, u1 = 0.0,  chi = 10.874},
    {label = "Ne4+4",  atomicNum = 10,  r1 = 0.920, theta0 = 90.0,    x1 = 3.243, d1 = 0.042, zeta = 15.44, z1 = 0.194,  v1 = 0.0, u1 = 0.0,  chi = 11.040},
    {label = "Na",     atomicNum = 11,  r1 = 1.539, theta0 = 180.0,   x1 = 2.983, d1 = 0.030, zeta = 12.0,  z1 = 1.081,  v1 = 0.0, u1 = 0.0,  chi = 2.843},
    {label = "Mg3+2",  atomicNum = 12,  r1 = 1.421, theta0 = 109.47,  x1 = 3.021, d1 = 0.111, zeta = 12.0,  z1 = 1.787,  v1 = 0.0, u1 = 0.0,  chi = 3.951},
    {label = "Al3",    atomicNum = 13,  r1 = 1.244, theta0 = 109.47,  x1 = 4.499, d1 = 0.505, zeta = 12.0,  z1 = 1.792,  v1 = 0.0, u1 = 0.0,  chi = 4.060},
    {label = "Si3",    atomicNum = 14,  r1 = 1.117, theta0 = 109.47,  x1 = 4.295, d1 = 0.402, zeta = 12.175, z1 = 2.323, v1 = 1.225, u1 = 1.25, chi = 4.168},
    {label = "P_3+3",  atomicNum = 15,  r1 = 1.101, theta0 = 93.8,    x1 = 4.147, d1 = 0.305, zeta = 12.35, z1 = 2.863,  v1 = 2.400, u1 = 1.25, chi = 5.463},
    {label = "P_3+5",  atomicNum = 15,  r1 = 1.056, theta0 = 109.47,  x1 = 4.147, d1 = 0.305, zeta = 12.35, z1 = 2.863,  v1 = 2.400, u1 = 1.25, chi = 5.463},
    {label = "P_3+q",  atomicNum = 15,  r1 = 1.056, theta0 = 109.47,  x1 = 4.147, d1 = 0.305, zeta = 12.35, z1 = 2.863,  v1 = 2.400, u1 = 1.25, chi = 5.463},
    {label = "S_3+2",  atomicNum = 16,  r1 = 1.064, theta0 = 92.1,    x1 = 4.035, d1 = 0.274, zeta = 12.525, z1 = 2.703, v1 = 0.484, u1 = 1.25, chi = 6.928},
    {label = "S_3+4",  atomicNum = 16,  r1 = 1.049, theta0 = 103.2,   x1 = 4.035, d1 = 0.274, zeta = 12.525, z1 = 2.703, v1 = 0.484, u1 = 1.25, chi = 6.928},
    {label = "S_3+6",  atomicNum = 16,  r1 = 1.027, theta0 = 109.47,  x1 = 4.035, d1 = 0.274, zeta = 12.525, z1 = 2.703, v1 = 0.484, u1 = 1.25, chi = 6.928},
    {label = "S_R",    atomicNum = 16,  r1 = 1.077, theta0 = 92.2,    x1 = 4.035, d1 = 0.274, zeta = 12.525, z1 = 2.703, v1 = 0.0, u1 = 1.25, chi = 6.928},
    {label = "S_2",    atomicNum = 16,  r1 = 0.854, theta0 = 120.0,   x1 = 4.035, d1 = 0.274, zeta = 12.525, z1 = 2.703, v1 = 0.0, u1 = 1.25, chi = 6.928},
    {label = "Cl",     atomicNum = 17,  r1 = 1.044, theta0 = 180.0,   x1 = 3.947, d1 = 0.227, zeta = 12.70, z1 = 2.348,  v1 = 0.0, u1 = 0.0,  chi = 8.564},
    {label = "Ar4+4",  atomicNum = 18,  r1 = 1.032, theta0 = 90.0,    x1 = 3.868, d1 = 0.185, zeta = 12.875, z1 = 0.300, v1 = 0.0, u1 = 0.0,  chi = 9.465},
    {label = "K_",     atomicNum = 19,  r1 = 1.953, theta0 = 180.0,   x1 = 3.812, d1 = 0.035, zeta = 12.0,  z1 = 1.165,  v1 = 0.0, u1 = 0.0,  chi = 2.421},
    {label = "Ca6+2",  atomicNum = 20,  r1 = 1.761, theta0 = 90.0,    x1 = 3.399, d1 = 0.238, zeta = 12.0,  z1 = 2.141,  v1 = 0.0, u1 = 0.0,  chi = 3.231},
    {label = "Sc3+3",  atomicNum = 21,  r1 = 1.513, theta0 = 109.47,  x1 = 3.295, d1 = 0.019, zeta = 12.0,  z1 = 2.592,  v1 = 0.0, u1 = 0.0,  chi = 3.395},
    {label = "Ti3+4",  atomicNum = 22,  r1 = 1.412, theta0 = 109.47,  x1 = 3.175, d1 = 0.017, zeta = 12.0,  z1 = 2.659,  v1 = 0.0, u1 = 0.0,  chi = 3.470},
    {label = "Ti6+4",  atomicNum = 22,  r1 = 1.412, theta0 = 90.0,    x1 = 3.175, d1 = 0.017, zeta = 12.0,  z1 = 2.659,  v1 = 0.0, u1 = 0.0,  chi = 3.470},
    {label = "V_3+5",  atomicNum = 23,  r1 = 1.402, theta0 = 109.47,  x1 = 3.144, d1 = 0.016, zeta = 12.0,  z1 = 2.679,  v1 = 0.0, u1 = 0.0,  chi = 3.650},
    {label = "Cr6+3",  atomicNum = 24,  r1 = 1.345, theta0 = 90.0,    x1 = 3.023, d1 = 0.015, zeta = 12.0,  z1 = 2.463,  v1 = 0.0, u1 = 0.0,  chi = 3.415},
    {label = "Mn6+2",  atomicNum = 25,  r1 = 1.382, theta0 = 90.0,    x1 = 2.961, d1 = 0.013, zeta = 12.0,  z1 = 2.430,  v1 = 0.0, u1 = 0.0,  chi = 3.328},
    {label = "Fe3+2",  atomicNum = 26,  r1 = 1.270, theta0 = 109.47,  x1 = 2.912, d1 = 0.013, zeta = 12.0,  z1 = 2.793,  v1 = 0.0, u1 = 0.0,  chi = 3.760},
    {label = "Fe6+2",  atomicNum = 26,  r1 = 1.335, theta0 = 90.0,    x1 = 2.912, d1 = 0.013, zeta = 12.0,  z1 = 2.793,  v1 = 0.0, u1 = 0.0,  chi = 3.760},
    {label = "Co6+3",  atomicNum = 27,  r1 = 1.241, theta0 = 90.0,    x1 = 2.872, d1 = 0.014, zeta = 12.0,  z1 = 2.847,  v1 = 0.0, u1 = 0.0,  chi = 4.105},
    {label = "Ni4+2",  atomicNum = 28,  r1 = 1.164, theta0 = 90.0,    x1 = 2.834, d1 = 0.015, zeta = 12.0,  z1 = 2.890,  v1 = 0.0, u1 = 0.0,  chi = 4.465},
    {label = "Cu3+1",  atomicNum = 29,  r1 = 1.302, theta0 = 109.47,  x1 = 3.495, d1 = 0.005, zeta = 12.0,  z1 = 1.756,  v1 = 0.0, u1 = 0.0,  chi = 4.200},
    {label = "Zn3+2",  atomicNum = 30,  r1 = 1.193, theta0 = 109.47,  x1 = 2.763, d1 = 0.124, zeta = 12.0,  z1 = 1.308,  v1 = 0.0, u1 = 0.0,  chi = 5.106},
    {label = "Ga3+3",  atomicNum = 31,  r1 = 1.260, theta0 = 109.47,  x1 = 4.383, d1 = 0.415, zeta = 12.0,  z1 = 1.821,  v1 = 0.0, u1 = 0.0,  chi = 3.641},
    {label = "Ge3",    atomicNum = 32,  r1 = 1.197, theta0 = 109.47,  x1 = 4.280, d1 = 0.379, zeta = 12.0,  z1 = 2.789,  v1 = 0.701, u1 = 0.70, chi = 4.051},
    {label = "As3+3",  atomicNum = 33,  r1 = 1.211, theta0 = 92.1,    x1 = 4.230, d1 = 0.309, zeta = 12.0,  z1 = 2.823,  v1 = 1.500, u1 = 0.70, chi = 5.188},
    {label = "Se3+2",  atomicNum = 34,  r1 = 1.190, theta0 = 90.6,    x1 = 4.205, d1 = 0.291, zeta = 12.0,  z1 = 2.764,  v1 = 0.335, u1 = 0.70, chi = 6.428},
    {label = "Br",     atomicNum = 35,  r1 = 1.192, theta0 = 180.0,   x1 = 4.189, d1 = 0.251, zeta = 12.0,  z1 = 2.519,  v1 = 0.0, u1 = 0.0,  chi = 7.790},
    {label = "Kr4+4",  atomicNum = 36,  r1 = 1.147, theta0 = 90.0,    x1 = 4.141, d1 = 0.220, zeta = 12.0,  z1 = 0.452,  v1 = 0.0, u1 = 0.0,  chi = 8.505},
    {label = "Rb",     atomicNum = 37,  r1 = 2.260, theta0 = 180.0,   x1 = 4.114, d1 = 0.040, zeta = 12.0,  z1 = 1.592,  v1 = 0.0, u1 = 0.0,  chi = 2.331},
    {label = "Sr6+2",  atomicNum = 38,  r1 = 2.052, theta0 = 90.0,    x1 = 3.641, d1 = 0.235, zeta = 12.0,  z1 = 2.449,  v1 = 0.0, u1 = 0.0,  chi = 3.024},
    {label = "Y_3+3",  atomicNum = 39,  r1 = 1.698, theta0 = 109.47,  x1 = 3.345, d1 = 0.072, zeta = 12.0,  z1 = 3.257,  v1 = 0.0, u1 = 0.0,  chi = 3.830},
    {label = "Zr3+4",  atomicNum = 40,  r1 = 1.564, theta0 = 109.47,  x1 = 3.124, d1 = 0.069, zeta = 12.0,  z1 = 3.667,  v1 = 0.0, u1 = 0.0,  chi = 3.400},
    {label = "Nb3+5",  atomicNum = 41,  r1 = 1.473, theta0 = 109.47,  x1 = 3.165, d1 = 0.059, zeta = 12.0,  z1 = 3.798,  v1 = 0.0, u1 = 0.0,  chi = 3.550},
    {label = "Mo6+6",  atomicNum = 42,  r1 = 1.467, theta0 = 90.0,    x1 = 3.052, d1 = 0.056, zeta = 12.0,  z1 = 3.706,  v1 = 0.0, u1 = 0.0,  chi = 3.465},
    {label = "Mo3+6",  atomicNum = 42,  r1 = 1.484, theta0 = 109.47,  x1 = 3.052, d1 = 0.056, zeta = 12.0,  z1 = 3.706,  v1 = 0.0, u1 = 0.0,  chi = 3.465},
    {label = "Tc6+5",  atomicNum = 43,  r1 = 1.322, theta0 = 90.0,    x1 = 2.998, d1 = 0.048, zeta = 12.0,  z1 = 3.918,  v1 = 0.0, u1 = 0.0,  chi = 3.290},
    {label = "Ru6+2",  atomicNum = 44,  r1 = 1.478, theta0 = 90.0,    x1 = 2.963, d1 = 0.056, zeta = 12.0,  z1 = 3.400,  v1 = 0.0, u1 = 0.0,  chi = 3.575},
    {label = "Rh6+3",  atomicNum = 45,  r1 = 1.332, theta0 = 90.0,    x1 = 2.929, d1 = 0.053, zeta = 12.0,  z1 = 3.508,  v1 = 0.0, u1 = 0.0,  chi = 3.975},
    {label = "Pd4+2",  atomicNum = 46,  r1 = 1.338, theta0 = 90.0,    x1 = 2.899, d1 = 0.048, zeta = 12.0,  z1 = 3.210,  v1 = 0.0, u1 = 0.0,  chi = 4.320},
    {label = "Ag1+1",  atomicNum = 47,  r1 = 1.386, theta0 = 180.0,   x1 = 3.148, d1 = 0.036, zeta = 12.0,  z1 = 1.956,  v1 = 0.0, u1 = 0.0,  chi = 4.436},
    {label = "Cd3+2",  atomicNum = 48,  r1 = 1.403, theta0 = 109.47,  x1 = 2.848, d1 = 0.228, zeta = 12.0,  z1 = 1.653,  v1 = 0.0, u1 = 0.0,  chi = 5.034},
    {label = "In3+3",  atomicNum = 49,  r1 = 1.459, theta0 = 109.47,  x1 = 4.463, d1 = 0.599, zeta = 12.0,  z1 = 2.070,  v1 = 0.0, u1 = 0.0,  chi = 3.506},
    {label = "Sn3",    atomicNum = 50,  r1 = 1.398, theta0 = 109.47,  x1 = 4.392, d1 = 0.567, zeta = 12.0,  z1 = 2.961,  v1 = 0.199, u1 = 0.20, chi = 3.987},
    {label = "Sb3+3",  atomicNum = 51,  r1 = 1.407, theta0 = 91.6,    x1 = 4.420, d1 = 0.449, zeta = 12.0,  z1 = 2.704,  v1 = 1.100, u1 = 0.20, chi = 4.899},
    {label = "Te3+2",  atomicNum = 52,  r1 = 1.386, theta0 = 90.25,   x1 = 4.470, d1 = 0.398, zeta = 12.0,  z1 = 2.882,  v1 = 0.300, u1 = 0.20, chi = 5.816},
    {label = "I_",     atomicNum = 53,  r1 = 1.382, theta0 = 180.0,   x1 = 4.500, d1 = 0.339, zeta = 12.0,  z1 = 2.650,  v1 = 0.0, u1 = 0.0,  chi = 6.822},
    {label = "Xe4+4",  atomicNum = 54,  r1 = 1.267, theta0 = 90.0,    x1 = 4.404, d1 = 0.332, zeta = 12.0,  z1 = 0.556,  v1 = 0.0, u1 = 0.0,  chi = 7.595},
    {label = "Cs",     atomicNum = 55,  r1 = 2.570, theta0 = 180.0,   x1 = 4.517, d1 = 0.045, zeta = 12.0,  z1 = 1.573,  v1 = 0.0, u1 = 0.0,  chi = 2.183},
    {label = "Ba6+2",  atomicNum = 56,  r1 = 2.277, theta0 = 90.0,    x1 = 3.703, d1 = 0.364, zeta = 12.0,  z1 = 2.727,  v1 = 0.0, u1 = 0.0,  chi = 2.814},
    {label = "La3+3",  atomicNum = 57,  r1 = 1.943, theta0 = 109.47,  x1 = 3.522, d1 = 0.017, zeta = 12.0,  z1 = 3.300,  v1 = 0.0, u1 = 0.0,  chi = 2.836},
    {label = "Ce6+3",  atomicNum = 58,  r1 = 1.841, theta0 = 90.0,    x1 = 3.556, d1 = 0.013, zeta = 12.0,  z1 = 3.300,  v1 = 0.0, u1 = 0.0,  chi = 2.774},
    {label = "Pr6+3",  atomicNum = 59,  r1 = 1.823, theta0 = 90.0,    x1 = 3.606, d1 = 0.010, zeta = 12.0,  z1 = 3.300,  v1 = 0.0, u1 = 0.0,  chi = 2.858},
    {label = "Nd6+3",  atomicNum = 60,  r1 = 1.816, theta0 = 90.0,    x1 = 3.575, d1 = 0.010, zeta = 12.0,  z1 = 3.300,  v1 = 0.0, u1 = 0.0,  chi = 2.868},
    {label = "Pm6+3",  atomicNum = 61,  r1 = 1.801, theta0 = 90.0,    x1 = 3.547, d1 = 0.009, zeta = 12.0,  z1 = 3.300,  v1 = 0.0, u1 = 0.0,  chi = 2.881},
    {label = "Sm6+3",  atomicNum = 62,  r1 = 1.780, theta0 = 90.0,    x1 = 3.520, d1 = 0.008, zeta = 12.0,  z1 = 3.300,  v1 = 0.0, u1 = 0.0,  chi = 2.911},
    {label = "Eu6+3",  atomicNum = 63,  r1 = 1.771, theta0 = 90.0,    x1 = 3.493, d1 = 0.008, zeta = 12.0,  z1 = 3.300,  v1 = 0.0, u1 = 0.0,  chi = 2.879},
    {label = "Gd6+3",  atomicNum = 64,  r1 = 1.735, theta0 = 90.0,    x1 = 3.368, d1 = 0.009, zeta = 12.0,  z1 = 3.300,  v1 = 0.0, u1 = 0.0,  chi = 3.167},
    {label = "Tb6+3",  atomicNum = 65,  r1 = 1.732, theta0 = 90.0,    x1 = 3.451, d1 = 0.007, zeta = 12.0,  z1 = 3.300,  v1 = 0.0, u1 = 0.0,  chi = 3.018},
    {label = "Dy6+3",  atomicNum = 66,  r1 = 1.710, theta0 = 90.0,    x1 = 3.428, d1 = 0.007, zeta = 12.0,  z1 = 3.300,  v1 = 0.0, u1 = 0.0,  chi = 3.056},
    {label = "Ho6+3",  atomicNum = 67,  r1 = 1.696, theta0 = 90.0,    x1 = 3.409, d1 = 0.007, zeta = 12.0,  z1 = 3.416,  v1 = 0.0, u1 = 0.0,  chi = 3.127},
    {label = "Er6+3",  atomicNum = 68,  r1 = 1.673, theta0 = 90.0,    x1 = 3.391, d1 = 0.007, zeta = 12.0,  z1 = 3.300,  v1 = 0.0, u1 = 0.0,  chi = 3.186},
    {label = "Tm6+3",  atomicNum = 69,  r1 = 1.660, theta0 = 90.0,    x1 = 3.374, d1 = 0.006, zeta = 12.0,  z1 = 3.300,  v1 = 0.0, u1 = 0.0,  chi = 3.251},
    {label = "Yb6+3",  atomicNum = 70,  r1 = 1.637, theta0 = 90.0,    x1 = 3.355, d1 = 0.228, zeta = 12.0,  z1 = 2.618,  v1 = 0.0, u1 = 0.0,  chi = 3.289},
    {label = "Lu6+3",  atomicNum = 71,  r1 = 1.671, theta0 = 90.0,    x1 = 3.640, d1 = 0.041, zeta = 12.0,  z1 = 3.271,  v1 = 0.0, u1 = 0.0,  chi = 2.963},
    {label = "Hf3+4",  atomicNum = 72,  r1 = 1.611, theta0 = 109.47,  x1 = 3.141, d1 = 0.072, zeta = 12.0,  z1 = 3.921,  v1 = 0.0, u1 = 0.0,  chi = 3.700},
    {label = "Ta3+5",  atomicNum = 73,  r1 = 1.511, theta0 = 109.47,  x1 = 3.170, d1 = 0.081, zeta = 12.0,  z1 = 4.075,  v1 = 0.0, u1 = 0.0,  chi = 5.100},
    {label = "W_6+6",  atomicNum = 74,  r1 = 1.392, theta0 = 90.0,    x1 = 3.069, d1 = 0.067, zeta = 12.0,  z1 = 3.700,  v1 = 0.0, u1 = 0.0,  chi = 4.630},
    {label = "W_3+4",  atomicNum = 74,  r1 = 1.526, theta0 = 109.47,  x1 = 3.069, d1 = 0.067, zeta = 12.0,  z1 = 3.700,  v1 = 0.0, u1 = 0.0,  chi = 4.630},
    {label = "W_3+6",  atomicNum = 74,  r1 = 1.380, theta0 = 109.47,  x1 = 3.069, d1 = 0.067, zeta = 12.0,  z1 = 3.700,  v1 = 0.0, u1 = 0.0,  chi = 4.630},
    {label = "Re6+5",  atomicNum = 75,  r1 = 1.372, theta0 = 90.0,    x1 = 2.954, d1 = 0.066, zeta = 12.0,  z1 = 3.700,  v1 = 0.0, u1 = 0.0,  chi = 3.960},
    {label = "Re3+7",  atomicNum = 75,  r1 = 1.314, theta0 = 109.47,  x1 = 2.954, d1 = 0.066, zeta = 12.0,  z1 = 3.700,  v1 = 0.0, u1 = 0.0,  chi = 3.960},
    {label = "Os6+6",  atomicNum = 76,  r1 = 1.372, theta0 = 90.0,    x1 = 3.120, d1 = 0.037, zeta = 12.0,  z1 = 3.700,  v1 = 0.0, u1 = 0.0,  chi = 5.140},
    {label = "Ir6+3",  atomicNum = 77,  r1 = 1.371, theta0 = 90.0,    x1 = 2.840, d1 = 0.073, zeta = 12.0,  z1 = 3.731,  v1 = 0.0, u1 = 0.0,  chi = 5.000},
    {label = "Pt4+2",  atomicNum = 78,  r1 = 1.364, theta0 = 90.0,    x1 = 2.754, d1 = 0.080, zeta = 12.0,  z1 = 3.382,  v1 = 0.0, u1 = 0.0,  chi = 4.790},
    {label = "Au4+3",  atomicNum = 79,  r1 = 1.262, theta0 = 90.0,    x1 = 3.293, d1 = 0.039, zeta = 12.0,  z1 = 2.625,  v1 = 0.0, u1 = 0.0,  chi = 4.894},
    {label = "Hg1+2",  atomicNum = 80,  r1 = 1.340, theta0 = 180.0,   x1 = 2.705, d1 = 0.385, zeta = 12.0,  z1 = 1.750,  v1 = 0.0, u1 = 0.0,  chi = 6.270},
    {label = "Tl3+3",  atomicNum = 81,  r1 = 1.518, theta0 = 120.0,   x1 = 4.347, d1 = 0.680, zeta = 12.0,  z1 = 2.068,  v1 = 0.0, u1 = 0.0,  chi = 3.200},
    {label = "Pb3",    atomicNum = 82,  r1 = 1.459, theta0 = 109.47,  x1 = 4.297, d1 = 0.663, zeta = 12.0,  z1 = 2.846,  v1 = 0.100, u1 = 0.10, chi = 3.900},
    {label = "Bi3+3",  atomicNum = 83,  r1 = 1.512, theta0 = 90.0,    x1 = 4.370, d1 = 0.518, zeta = 12.0,  z1 = 2.470,  v1 = 1.000, u1 = 0.10, chi = 4.690},
    {label = "Po3+2",  atomicNum = 84,  r1 = 1.500, theta0 = 90.0,    x1 = 4.709, d1 = 0.325, zeta = 12.0,  z1 = 2.330,  v1 = 0.300, u1 = 0.10, chi = 4.210},
    {label = "At",     atomicNum = 85,  r1 = 1.545, theta0 = 180.0,   x1 = 4.750, d1 = 0.284, zeta = 12.0,  z1 = 2.240,  v1 = 0.0, u1 = 0.0,  chi = 4.750},
    {label = "Rn4+4",  atomicNum = 86,  r1 = 1.420, theta0 = 90.0,    x1 = 4.765, d1 = 0.248, zeta = 12.0,  z1 = 0.583,  v1 = 0.0, u1 = 0.0,  chi = 6.370},
    {label = "Fr",     atomicNum = 87,  r1 = 2.880, theta0 = 180.0,   x1 = 4.900, d1 = 0.050, zeta = 12.0,  z1 = 1.847,  v1 = 0.0, u1 = 0.0,  chi = 2.000},
    {label = "Ra6+2",  atomicNum = 88,  r1 = 2.512, theta0 = 90.0,    x1 = 3.677, d1 = 0.404, zeta = 12.0,  z1 = 2.920,  v1 = 0.0, u1 = 0.0,  chi = 2.843},
    {label = "Ac6+3",  atomicNum = 89,  r1 = 1.983, theta0 = 90.0,    x1 = 3.478, d1 = 0.033, zeta = 12.0,  z1 = 3.900,  v1 = 0.0, u1 = 0.0,  chi = 2.835},
    {label = "Th6+4",  atomicNum = 90,  r1 = 1.721, theta0 = 90.0,    x1 = 3.396, d1 = 0.026, zeta = 12.0,  z1 = 4.202,  v1 = 0.0, u1 = 0.0,  chi = 3.175},
    {label = "Pa6+4",  atomicNum = 91,  r1 = 1.711, theta0 = 90.0,    x1 = 3.424, d1 = 0.022, zeta = 12.0,  z1 = 3.900,  v1 = 0.0, u1 = 0.0,  chi = 3.185},
    {label = "U_6+4",  atomicNum = 92,  r1 = 1.684, theta0 = 90.0,    x1 = 3.395, d1 = 0.022, zeta = 12.0,  z1 = 3.900,  v1 = 0.0, u1 = 0.0,  chi = 3.341},
    {label = "Np6+4",  atomicNum = 93,  r1 = 1.666, theta0 = 90.0,    x1 = 3.424, d1 = 0.019, zeta = 12.0,  z1 = 3.900,  v1 = 0.0, u1 = 0.0,  chi = 3.407},
    {label = "Pu6+4",  atomicNum = 94,  r1 = 1.657, theta0 = 90.0,    x1 = 3.424, d1 = 0.016, zeta = 12.0,  z1 = 3.900,  v1 = 0.0, u1 = 0.0,  chi = 3.443},
    {label = "Am6+4",  atomicNum = 95,  r1 = 1.660, theta0 = 90.0,    x1 = 3.381, d1 = 0.014, zeta = 12.0,  z1 = 3.900,  v1 = 0.0, u1 = 0.0,  chi = 3.428},
    {label = "Cm6+3",  atomicNum = 96,  r1 = 1.801, theta0 = 90.0,    x1 = 3.326, d1 = 0.013, zeta = 12.0,  z1 = 3.900,  v1 = 0.0, u1 = 0.0,  chi = 2.838},
    {label = "Bk6+3",  atomicNum = 97,  r1 = 1.761, theta0 = 90.0,    x1 = 3.339, d1 = 0.013, zeta = 12.0,  z1 = 3.900,  v1 = 0.0, u1 = 0.0,  chi = 3.015},
    {label = "Cf6+3",  atomicNum = 98,  r1 = 1.750, theta0 = 90.0,    x1 = 3.313, d1 = 0.013, zeta = 12.0,  z1 = 3.900,  v1 = 0.0, u1 = 0.0,  chi = 3.049},
    {label = "Es6+3",  atomicNum = 99,  r1 = 1.724, theta0 = 90.0,    x1 = 3.299, d1 = 0.012, zeta = 12.0,  z1 = 3.900,  v1 = 0.0, u1 = 0.0,  chi = 3.142},
    {label = "Fm6+3",  atomicNum = 100, r1 = 1.712, theta0 = 90.0,    x1 = 3.286, d1 = 0.012, zeta = 12.0,  z1 = 3.900,  v1 = 0.0, u1 = 0.0,  chi = 3.186},
    {label = "Md6+3",  atomicNum = 101, r1 = 1.689, theta0 = 90.0,    x1 = 3.274, d1 = 0.011, zeta = 12.0,  z1 = 3.900,  v1 = 0.0, u1 = 0.0,  chi = 3.274},
    {label = "No6+3",  atomicNum = 102, r1 = 1.679, theta0 = 90.0,    x1 = 3.248, d1 = 0.011, zeta = 12.0,  z1 = 3.900,  v1 = 0.0, u1 = 0.0,  chi = 3.310},
    {label = "Lw6+3",  atomicNum = 103, r1 = 1.698, theta0 = 90.0,    x1 = 3.236, d1 = 0.011, zeta = 12.0,  z1 = 3.900,  v1 = 0.0, u1 = 0.0,  chi = 3.242}
  ]

  val byLabelMap : uff_param StringMap.map =
    List.foldl (fn (p, m) => StringMap.insert (m, #label p, p)) StringMap.empty paramsList

  val defaultByZ : uff_param IntMap.map =
    List.foldl (fn (p, m) =>
      case IntMap.find (m, #atomicNum p) of
        SOME _ => m
      | NONE => IntMap.insert (m, #atomicNum p, p)) IntMap.empty paramsList

  fun lookupLabel (lbl : string) : uff_param option =
    StringMap.find (byLabelMap, lbl)

  fun fallbackForZ (z : int) : uff_param =
    case IntMap.find (defaultByZ, z) of
      SOME p => p
    | NONE =>
        let
          val rCov = ChemElement.covalentRadius z
          val r = if rCov > 0.1 then rCov else 1.5
          val vdw = ChemElement.vdwRadius z
          val x = if vdw > 0.5 then 2.0 * vdw * 0.8908987 else 3.5
          val en = case ChemElement.electronegativity z of SOME e => e * 2.0 | NONE => 3.5
        in
          {label = "X_", atomicNum = z, r1 = r, theta0 = 109.47, x1 = x, d1 = 0.05,
           zeta = 12.0, z1 = 2.0, v1 = 0.0, u1 = 0.0, chi = en}
        end
end
