(* Internal MMFF94 99-type parameter tables and empirical rule coefficients
   (Halgren, J. Comput. Chem. 1996, 17, 490-641). *)
structure ChemFfMmffData =
struct
  datatype da_kind = DaNone | DaDonor | DaAcceptor

  type mmff_atom_prop = {
    t : int,             (* MMFF94 atom type 1..99 *)
    sym : string,        (* Canonical MMFF94 type symbol *)
    atomicNum : int,
    crd : int,           (* Canonical coordination number *)
    val_ : int,          (* Canonical valence *)
    pilp : bool,         (* Has pi lone pair *)
    mltb : int,          (* Multiple bond capability 0..3 *)
    arom : bool,         (* Aromatic type *)
    lin : bool,          (* Linear sp geometry *)
    sbmb : bool,         (* Single/multiple bond alternation *)
    covRad : real,       (* Covalent radius (A) *)
    paulingEn : real,    (* Pauling electronegativity *)
    theta0 : real,       (* Default equilibrium bond angle (deg) *)
    pbci : real,         (* Empirical partial bond charge increment *)
    baseCharge : real,   (* Default formal charge *)
    vdwAlpha : real,     (* Atomic polarizability (A^3) *)
    vdwN : real,         (* Effective number of valence electrons *)
    vdwA : real,         (* Scale factor A *)
    vdwG : real,         (* Scale factor G *)
    da : da_kind         (* Hydrogen-bond donor/acceptor role *)
  }

  (* All 99 MMFF94 atom types (types 1..99) indexed at 1..99 (index 0 is dummy). *)
  val typeTable : mmff_atom_prop vector = Vector.fromList [
    {t=0,  sym="DU",   atomicNum=0,  crd=0, val_=0, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=0.75, paulingEn=2.50, theta0=109.5, pbci=0.0,   baseCharge=0.0,  vdwAlpha=1.0,   vdwN=1.0,  vdwA=3.8,  vdwG=1.2,   da=DaNone},
    {t=1,  sym="CR",   atomicNum=6,  crd=4, val_=4, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=0.77, paulingEn=2.55, theta0=109.5, pbci=0.0,   baseCharge=0.0,  vdwAlpha=1.050, vdwN=2.49, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=2,  sym="C=C",  atomicNum=6,  crd=3, val_=4, pilp=false, mltb=2, arom=false, lin=false, sbmb=false, covRad=0.73, paulingEn=2.55, theta0=120.0, pbci=0.05,  baseCharge=0.0,  vdwAlpha=1.350, vdwN=2.49, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=3,  sym="C=O",  atomicNum=6,  crd=3, val_=4, pilp=false, mltb=2, arom=false, lin=false, sbmb=false, covRad=0.73, paulingEn=2.55, theta0=120.0, pbci=0.05,  baseCharge=0.0,  vdwAlpha=1.100, vdwN=2.49, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=4,  sym="CSP",  atomicNum=6,  crd=2, val_=4, pilp=false, mltb=3, arom=false, lin=true,  sbmb=false, covRad=0.69, paulingEn=2.55, theta0=180.0, pbci=0.10,  baseCharge=0.0,  vdwAlpha=1.300, vdwN=2.49, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=5,  sym="HC",   atomicNum=1,  crd=1, val_=1, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=0.33, paulingEn=2.20, theta0=109.5, pbci=0.0,   baseCharge=0.0,  vdwAlpha=0.250, vdwN=0.80, vdwA=4.200, vdwG=1.209, da=DaNone},
    {t=6,  sym="OR",   atomicNum=8,  crd=2, val_=2, pilp=true,  mltb=0, arom=false, lin=false, sbmb=false, covRad=0.66, paulingEn=3.44, theta0=108.0, pbci=0.28,  baseCharge=0.0,  vdwAlpha=0.700, vdwN=3.15, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=7,  sym="O=C",  atomicNum=8,  crd=1, val_=2, pilp=true,  mltb=2, arom=false, lin=false, sbmb=false, covRad=0.60, paulingEn=3.44, theta0=120.0, pbci=0.62,  baseCharge=0.0,  vdwAlpha=0.650, vdwN=3.15, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=8,  sym="NR",   atomicNum=7,  crd=3, val_=3, pilp=true,  mltb=0, arom=false, lin=false, sbmb=false, covRad=0.70, paulingEn=3.04, theta0=107.0, pbci=0.32,  baseCharge=0.0,  vdwAlpha=1.150, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=9,  sym="N=C",  atomicNum=7,  crd=2, val_=3, pilp=true,  mltb=2, arom=false, lin=false, sbmb=false, covRad=0.67, paulingEn=3.04, theta0=120.0, pbci=0.35,  baseCharge=0.0,  vdwAlpha=0.900, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=10, sym="NC=O", atomicNum=7,  crd=3, val_=3, pilp=true,  mltb=1, arom=false, lin=false, sbmb=true,  covRad=0.68, paulingEn=3.04, theta0=120.0, pbci=0.35,  baseCharge=0.0,  vdwAlpha=1.000, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=11, sym="F",    atomicNum=9,  crd=1, val_=1, pilp=true,  mltb=0, arom=false, lin=false, sbmb=false, covRad=0.58, paulingEn=3.98, theta0=180.0, pbci=0.25,  baseCharge=0.0,  vdwAlpha=0.350, vdwN=3.48, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=12, sym="CL",   atomicNum=17, crd=1, val_=1, pilp=true,  mltb=0, arom=false, lin=false, sbmb=false, covRad=0.99, paulingEn=3.16, theta0=180.0, pbci=0.20,  baseCharge=0.0,  vdwAlpha=2.300, vdwN=5.10, vdwA=3.320, vdwG=1.345, da=DaNone},
    {t=13, sym="BR",   atomicNum=35, crd=1, val_=1, pilp=true,  mltb=0, arom=false, lin=false, sbmb=false, covRad=1.14, paulingEn=2.96, theta0=180.0, pbci=0.16,  baseCharge=0.0,  vdwAlpha=3.400, vdwN=6.00, vdwA=3.190, vdwG=1.359, da=DaNone},
    {t=14, sym="I",    atomicNum=53, crd=1, val_=1, pilp=true,  mltb=0, arom=false, lin=false, sbmb=false, covRad=1.33, paulingEn=2.66, theta0=180.0, pbci=0.10,  baseCharge=0.0,  vdwAlpha=5.500, vdwN=6.95, vdwA=3.080, vdwG=1.404, da=DaNone},
    {t=15, sym="S",    atomicNum=16, crd=2, val_=2, pilp=true,  mltb=0, arom=false, lin=false, sbmb=false, covRad=1.04, paulingEn=2.58, theta0=98.0,  pbci=0.12,  baseCharge=0.0,  vdwAlpha=3.000, vdwN=4.80, vdwA=3.320, vdwG=1.345, da=DaNone},
    {t=16, sym="S=C",  atomicNum=16, crd=1, val_=2, pilp=true,  mltb=2, arom=false, lin=false, sbmb=false, covRad=1.00, paulingEn=2.58, theta0=120.0, pbci=0.22,  baseCharge=0.0,  vdwAlpha=3.900, vdwN=4.80, vdwA=3.320, vdwG=1.345, da=DaNone},
    {t=17, sym="SO",   atomicNum=16, crd=3, val_=4, pilp=true,  mltb=2, arom=false, lin=false, sbmb=false, covRad=1.02, paulingEn=2.58, theta0=107.0, pbci=0.05,  baseCharge=0.0,  vdwAlpha=2.700, vdwN=4.80, vdwA=3.320, vdwG=1.345, da=DaNone},
    {t=18, sym="SO2",  atomicNum=16, crd=4, val_=6, pilp=false, mltb=2, arom=false, lin=false, sbmb=false, covRad=1.00, paulingEn=2.58, theta0=109.5, pbci= ~0.20, baseCharge=0.0,  vdwAlpha=2.100, vdwN=4.80, vdwA=3.320, vdwG=1.345, da=DaNone},
    {t=19, sym="SI",   atomicNum=14, crd=4, val_=4, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=1.17, paulingEn=1.90, theta0=109.5, pbci= ~0.10, baseCharge=0.0,  vdwAlpha=4.500, vdwN=4.20, vdwA=3.320, vdwG=1.345, da=DaNone},
    {t=20, sym="CR4R", atomicNum=6,  crd=4, val_=4, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=0.77, paulingEn=2.55, theta0=90.0,  pbci=0.0,   baseCharge=0.0,  vdwAlpha=1.050, vdwN=2.49, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=21, sym="HO",   atomicNum=1,  crd=1, val_=1, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=0.33, paulingEn=2.20, theta0=108.0, pbci= ~0.12, baseCharge=0.0,  vdwAlpha=0.150, vdwN=0.80, vdwA=4.200, vdwG=1.209, da=DaDonor},
    {t=22, sym="CR3R", atomicNum=6,  crd=4, val_=4, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=0.77, paulingEn=2.55, theta0=60.0,  pbci=0.0,   baseCharge=0.0,  vdwAlpha=1.050, vdwN=2.49, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=23, sym="HN",   atomicNum=1,  crd=1, val_=1, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=0.33, paulingEn=2.20, theta0=107.0, pbci= ~0.04, baseCharge=0.0,  vdwAlpha=0.150, vdwN=0.80, vdwA=4.200, vdwG=1.209, da=DaDonor},
    {t=24, sym="HOCO", atomicNum=1,  crd=1, val_=1, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=0.33, paulingEn=2.20, theta0=108.0, pbci= ~0.17, baseCharge=0.0,  vdwAlpha=0.150, vdwN=0.80, vdwA=4.200, vdwG=1.209, da=DaDonor},
    {t=25, sym="P",    atomicNum=15, crd=3, val_=3, pilp=true,  mltb=0, arom=false, lin=false, sbmb=false, covRad=1.10, paulingEn=2.19, theta0=98.0,  pbci= ~0.05, baseCharge=0.0,  vdwAlpha=3.600, vdwN=4.50, vdwA=3.320, vdwG=1.345, da=DaNone},
    {t=26, sym="PO",   atomicNum=15, crd=4, val_=5, pilp=false, mltb=2, arom=false, lin=false, sbmb=false, covRad=1.08, paulingEn=2.19, theta0=109.5, pbci= ~0.15, baseCharge=0.0,  vdwAlpha=2.400, vdwN=4.50, vdwA=3.320, vdwG=1.345, da=DaNone},
    {t=27, sym="HN=C", atomicNum=1,  crd=1, val_=1, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=0.33, paulingEn=2.20, theta0=120.0, pbci= ~0.04, baseCharge=0.0,  vdwAlpha=0.150, vdwN=0.80, vdwA=4.200, vdwG=1.209, da=DaDonor},
    {t=28, sym="HNCO", atomicNum=1,  crd=1, val_=1, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=0.33, paulingEn=2.20, theta0=120.0, pbci= ~0.04, baseCharge=0.0,  vdwAlpha=0.150, vdwN=0.80, vdwA=4.200, vdwG=1.209, da=DaDonor},
    {t=29, sym="HOCC", atomicNum=1,  crd=1, val_=1, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=0.33, paulingEn=2.20, theta0=108.0, pbci= ~0.17, baseCharge=0.0,  vdwAlpha=0.150, vdwN=0.80, vdwA=4.200, vdwG=1.209, da=DaDonor},
    {t=30, sym="CE4R", atomicNum=6,  crd=3, val_=4, pilp=false, mltb=2, arom=false, lin=false, sbmb=false, covRad=0.73, paulingEn=2.55, theta0=90.0,  pbci=0.10,  baseCharge=0.0,  vdwAlpha=1.350, vdwN=2.49, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=31, sym="HOH",  atomicNum=1,  crd=1, val_=1, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=0.33, paulingEn=2.20, theta0=105.0, pbci= ~0.40, baseCharge=0.0,  vdwAlpha=0.150, vdwN=0.80, vdwA=4.200, vdwG=1.209, da=DaDonor},
    {t=32, sym="O2CM", atomicNum=8,  crd=1, val_=2, pilp=true,  mltb=2, arom=false, lin=false, sbmb=true,  covRad=0.62, paulingEn=3.44, theta0=120.0, pbci=0.80,  baseCharge= ~0.5, vdwAlpha=0.750, vdwN=3.15, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=33, sym="HOS",  atomicNum=1,  crd=1, val_=1, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=0.33, paulingEn=2.20, theta0=108.0, pbci= ~0.40, baseCharge=0.0,  vdwAlpha=0.150, vdwN=0.80, vdwA=4.200, vdwG=1.209, da=DaDonor},
    {t=34, sym="N+=C", atomicNum=7,  crd=3, val_=4, pilp=false, mltb=2, arom=false, lin=false, sbmb=false, covRad=0.67, paulingEn=3.04, theta0=120.0, pbci=0.30,  baseCharge=1.0,  vdwAlpha=0.900, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=35, sym="OM",   atomicNum=8,  crd=1, val_=1, pilp=true,  mltb=0, arom=false, lin=false, sbmb=false, covRad=0.66, paulingEn=3.44, theta0=108.0, pbci=0.85,  baseCharge= ~1.0, vdwAlpha=0.850, vdwN=3.15, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=36, sym="HN+",  atomicNum=1,  crd=1, val_=1, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=0.33, paulingEn=2.20, theta0=109.5, pbci= ~0.35, baseCharge=0.0,  vdwAlpha=0.150, vdwN=0.80, vdwA=4.200, vdwG=1.209, da=DaDonor},
    {t=37, sym="CB",   atomicNum=6,  crd=3, val_=4, pilp=false, mltb=1, arom=true,  lin=false, sbmb=true,  covRad=0.73, paulingEn=2.55, theta0=120.0, pbci=0.0,   baseCharge=0.0,  vdwAlpha=1.350, vdwN=2.49, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=38, sym="NCN+", atomicNum=7,  crd=3, val_=4, pilp=false, mltb=1, arom=true,  lin=false, sbmb=true,  covRad=0.68, paulingEn=3.04, theta0=120.0, pbci=0.10,  baseCharge=1.0,  vdwAlpha=0.900, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=39, sym="NPYD", atomicNum=7,  crd=2, val_=3, pilp=true,  mltb=1, arom=true,  lin=false, sbmb=true,  covRad=0.67, paulingEn=3.04, theta0=120.0, pbci=0.31,  baseCharge=0.0,  vdwAlpha=0.870, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=40, sym="NPYL", atomicNum=7,  crd=3, val_=3, pilp=true,  mltb=0, arom=true,  lin=false, sbmb=false, covRad=0.68, paulingEn=3.04, theta0=108.0, pbci=0.25,  baseCharge=0.0,  vdwAlpha=1.000, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=41, sym="CO2M", atomicNum=6,  crd=3, val_=4, pilp=false, mltb=2, arom=false, lin=false, sbmb=false, covRad=0.73, paulingEn=2.55, theta0=120.0, pbci=0.05,  baseCharge=0.0,  vdwAlpha=1.100, vdwN=2.49, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=42, sym="NSP",  atomicNum=7,  crd=1, val_=3, pilp=true,  mltb=3, arom=false, lin=true,  sbmb=false, covRad=0.64, paulingEn=3.04, theta0=180.0, pbci=0.40,  baseCharge=0.0,  vdwAlpha=1.000, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=43, sym="NSO",  atomicNum=7,  crd=3, val_=3, pilp=true,  mltb=1, arom=false, lin=false, sbmb=true,  covRad=0.68, paulingEn=3.04, theta0=115.0, pbci=0.35,  baseCharge=0.0,  vdwAlpha=1.050, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=44, sym="STHI", atomicNum=16, crd=2, val_=2, pilp=true,  mltb=0, arom=true,  lin=false, sbmb=false, covRad=1.02, paulingEn=2.58, theta0=92.0,  pbci=0.10,  baseCharge=0.0,  vdwAlpha=3.000, vdwN=4.80, vdwA=3.320, vdwG=1.345, da=DaNone},
    {t=45, sym="NO2",  atomicNum=7,  crd=3, val_=4, pilp=false, mltb=2, arom=false, lin=false, sbmb=false, covRad=0.67, paulingEn=3.04, theta0=120.0, pbci=0.05,  baseCharge=1.0,  vdwAlpha=0.900, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=46, sym="N=O",  atomicNum=7,  crd=2, val_=3, pilp=true,  mltb=2, arom=false, lin=false, sbmb=false, covRad=0.67, paulingEn=3.04, theta0=116.0, pbci=0.25,  baseCharge=0.0,  vdwAlpha=0.900, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=47, sym="O=N",  atomicNum=8,  crd=1, val_=2, pilp=true,  mltb=2, arom=false, lin=false, sbmb=false, covRad=0.61, paulingEn=3.44, theta0=120.0, pbci=0.25,  baseCharge= ~0.5, vdwAlpha=0.650, vdwN=3.15, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=48, sym="N=N",  atomicNum=7,  crd=2, val_=3, pilp=true,  mltb=2, arom=false, lin=false, sbmb=false, covRad=0.67, paulingEn=3.04, theta0=115.0, pbci=0.40,  baseCharge=0.0,  vdwAlpha=0.900, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=49, sym="O+",   atomicNum=8,  crd=3, val_=3, pilp=true,  mltb=0, arom=false, lin=false, sbmb=false, covRad=0.66, paulingEn=3.44, theta0=112.0, pbci=0.30,  baseCharge=1.0,  vdwAlpha=0.700, vdwN=3.15, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=50, sym="HO+",  atomicNum=1,  crd=1, val_=1, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=0.33, paulingEn=2.20, theta0=110.0, pbci= ~0.40, baseCharge=0.0,  vdwAlpha=0.150, vdwN=0.80, vdwA=4.200, vdwG=1.209, da=DaDonor},
    {t=51, sym="O=+",  atomicNum=8,  crd=2, val_=3, pilp=true,  mltb=2, arom=false, lin=false, sbmb=false, covRad=0.62, paulingEn=3.44, theta0=120.0, pbci=0.30,  baseCharge=1.0,  vdwAlpha=0.650, vdwN=3.15, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=52, sym="HO=+", atomicNum=1,  crd=1, val_=1, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=0.33, paulingEn=2.20, theta0=115.0, pbci= ~0.40, baseCharge=0.0,  vdwAlpha=0.150, vdwN=0.80, vdwA=4.200, vdwG=1.209, da=DaDonor},
    {t=53, sym="=N=",  atomicNum=7,  crd=2, val_=4, pilp=false, mltb=2, arom=false, lin=true,  sbmb=false, covRad=0.65, paulingEn=3.04, theta0=180.0, pbci=0.20,  baseCharge=1.0,  vdwAlpha=0.900, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=54, sym="N+=N", atomicNum=7,  crd=2, val_=4, pilp=false, mltb=2, arom=false, lin=true,  sbmb=false, covRad=0.65, paulingEn=3.04, theta0=180.0, pbci=0.20,  baseCharge=1.0,  vdwAlpha=0.900, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=55, sym="NC=N", atomicNum=7,  crd=3, val_=3, pilp=true,  mltb=1, arom=false, lin=false, sbmb=true,  covRad=0.68, paulingEn=3.04, theta0=120.0, pbci=0.55,  baseCharge=0.0,  vdwAlpha=1.000, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=56, sym="NGD+", atomicNum=7,  crd=3, val_=4, pilp=true,  mltb=1, arom=false, lin=false, sbmb=true,  covRad=0.68, paulingEn=3.04, theta0=120.0, pbci=0.35,  baseCharge=0.333, vdwAlpha=0.900, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=57, sym="CGD+", atomicNum=6,  crd=3, val_=4, pilp=false, mltb=2, arom=false, lin=false, sbmb=false, covRad=0.73, paulingEn=2.55, theta0=120.0, pbci=0.25,  baseCharge=0.0,  vdwAlpha=1.100, vdwN=2.49, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=58, sym="NPD+", atomicNum=7,  crd=3, val_=4, pilp=false, mltb=1, arom=true,  lin=false, sbmb=true,  covRad=0.68, paulingEn=3.04, theta0=120.0, pbci=0.30,  baseCharge=1.0,  vdwAlpha=0.900, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=59, sym="OFUR", atomicNum=8,  crd=2, val_=2, pilp=true,  mltb=0, arom=true,  lin=false, sbmb=false, covRad=0.66, paulingEn=3.44, theta0=106.0, pbci=0.55,  baseCharge=0.0,  vdwAlpha=0.700, vdwN=3.15, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=60, sym="C=",   atomicNum=6,  crd=2, val_=3, pilp=false, mltb=2, arom=false, lin=true,  sbmb=false, covRad=0.71, paulingEn=2.55, theta0=180.0, pbci=0.10,  baseCharge=0.0,  vdwAlpha=1.200, vdwN=2.49, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=61, sym="NR+",  atomicNum=7,  crd=4, val_=4, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=0.70, paulingEn=3.04, theta0=109.5, pbci=0.20,  baseCharge=1.0,  vdwAlpha=0.900, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=62, sym="NM",   atomicNum=7,  crd=2, val_=2, pilp=true,  mltb=0, arom=false, lin=false, sbmb=false, covRad=0.70, paulingEn=3.04, theta0=110.0, pbci=0.70,  baseCharge= ~1.0, vdwAlpha=1.150, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=63, sym="C5A",  atomicNum=6,  crd=3, val_=4, pilp=false, mltb=1, arom=true,  lin=false, sbmb=true,  covRad=0.73, paulingEn=2.55, theta0=108.0, pbci=0.0,   baseCharge=0.0,  vdwAlpha=1.350, vdwN=2.49, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=64, sym="C5B",  atomicNum=6,  crd=3, val_=4, pilp=false, mltb=1, arom=true,  lin=false, sbmb=true,  covRad=0.73, paulingEn=2.55, theta0=108.0, pbci=0.0,   baseCharge=0.0,  vdwAlpha=1.350, vdwN=2.49, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=65, sym="N5A",  atomicNum=7,  crd=2, val_=3, pilp=true,  mltb=1, arom=true,  lin=false, sbmb=true,  covRad=0.67, paulingEn=3.04, theta0=108.0, pbci=0.55,  baseCharge=0.0,  vdwAlpha=0.870, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=66, sym="N5B",  atomicNum=7,  crd=2, val_=3, pilp=true,  mltb=1, arom=true,  lin=false, sbmb=true,  covRad=0.67, paulingEn=3.04, theta0=108.0, pbci=0.55,  baseCharge=0.0,  vdwAlpha=0.870, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=67, sym="NO",   atomicNum=7,  crd=3, val_=4, pilp=false, mltb=1, arom=false, lin=false, sbmb=false, covRad=0.68, paulingEn=3.04, theta0=120.0, pbci=0.25,  baseCharge=1.0,  vdwAlpha=0.900, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=68, sym="N5",   atomicNum=7,  crd=3, val_=3, pilp=true,  mltb=0, arom=true,  lin=false, sbmb=false, covRad=0.68, paulingEn=3.04, theta0=108.0, pbci=0.45,  baseCharge=0.0,  vdwAlpha=1.000, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=69, sym="N5AX", atomicNum=7,  crd=3, val_=4, pilp=false, mltb=1, arom=true,  lin=false, sbmb=true,  covRad=0.68, paulingEn=3.04, theta0=108.0, pbci=0.30,  baseCharge=1.0,  vdwAlpha=0.900, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=70, sym="OH2",  atomicNum=8,  crd=2, val_=2, pilp=true,  mltb=0, arom=false, lin=false, sbmb=false, covRad=0.66, paulingEn=3.44, theta0=104.5, pbci=0.70,  baseCharge=0.0,  vdwAlpha=0.700, vdwN=3.15, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=71, sym="HS",   atomicNum=1,  crd=1, val_=1, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=0.33, paulingEn=2.20, theta0=98.0,  pbci= ~0.15, baseCharge=0.0,  vdwAlpha=0.200, vdwN=0.80, vdwA=4.200, vdwG=1.209, da=DaNone},
    {t=72, sym="SM",   atomicNum=16, crd=1, val_=1, pilp=true,  mltb=0, arom=false, lin=false, sbmb=false, covRad=1.04, paulingEn=2.58, theta0=98.0,  pbci=0.35,  baseCharge= ~1.0, vdwAlpha=3.500, vdwN=4.80, vdwA=3.320, vdwG=1.345, da=DaAcceptor},
    {t=73, sym="SO2M", atomicNum=16, crd=4, val_=6, pilp=false, mltb=2, arom=false, lin=false, sbmb=false, covRad=1.00, paulingEn=2.58, theta0=109.5, pbci=0.0,   baseCharge=0.0,  vdwAlpha=2.100, vdwN=4.80, vdwA=3.320, vdwG=1.345, da=DaNone},
    {t=74, sym="SS",   atomicNum=16, crd=2, val_=2, pilp=true,  mltb=0, arom=false, lin=false, sbmb=false, covRad=1.04, paulingEn=2.58, theta0=102.0, pbci=0.15,  baseCharge=0.0,  vdwAlpha=3.000, vdwN=4.80, vdwA=3.320, vdwG=1.345, da=DaNone},
    {t=75, sym="-P=C", atomicNum=15, crd=2, val_=3, pilp=true,  mltb=2, arom=false, lin=false, sbmb=false, covRad=1.05, paulingEn=2.19, theta0=115.0, pbci=0.05,  baseCharge=0.0,  vdwAlpha=3.200, vdwN=4.50, vdwA=3.320, vdwG=1.345, da=DaNone},
    {t=76, sym="N2OX", atomicNum=7,  crd=2, val_=3, pilp=true,  mltb=2, arom=false, lin=false, sbmb=false, covRad=0.67, paulingEn=3.04, theta0=115.0, pbci=0.45,  baseCharge=0.0,  vdwAlpha=0.900, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=77, sym="HP",   atomicNum=1,  crd=1, val_=1, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=0.33, paulingEn=2.20, theta0=98.0,  pbci= ~0.05, baseCharge=0.0,  vdwAlpha=0.220, vdwN=0.80, vdwA=4.200, vdwG=1.209, da=DaNone},
    {t=78, sym="C5",   atomicNum=6,  crd=3, val_=4, pilp=false, mltb=1, arom=true,  lin=false, sbmb=true,  covRad=0.73, paulingEn=2.55, theta0=108.0, pbci=0.0,   baseCharge=0.0,  vdwAlpha=1.350, vdwN=2.49, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=79, sym="N5+",  atomicNum=7,  crd=3, val_=4, pilp=false, mltb=1, arom=true,  lin=false, sbmb=true,  covRad=0.68, paulingEn=3.04, theta0=108.0, pbci=0.10,  baseCharge=1.0,  vdwAlpha=0.900, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=80, sym="CIM+", atomicNum=6,  crd=3, val_=4, pilp=false, mltb=1, arom=true,  lin=false, sbmb=true,  covRad=0.73, paulingEn=2.55, theta0=108.0, pbci=0.10,  baseCharge=0.5,  vdwAlpha=1.350, vdwN=2.49, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=81, sym="N5M",  atomicNum=7,  crd=2, val_=3, pilp=true,  mltb=1, arom=true,  lin=false, sbmb=true,  covRad=0.67, paulingEn=3.04, theta0=108.0, pbci=0.30,  baseCharge= ~0.5, vdwAlpha=0.900, vdwN=2.82, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=82, sym="O2S",  atomicNum=8,  crd=1, val_=2, pilp=true,  mltb=2, arom=false, lin=false, sbmb=false, covRad=0.60, paulingEn=3.44, theta0=120.0, pbci=0.40,  baseCharge=0.0,  vdwAlpha=0.650, vdwN=3.15, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=83, sym="O2P",  atomicNum=8,  crd=1, val_=2, pilp=true,  mltb=2, arom=false, lin=false, sbmb=false, covRad=0.60, paulingEn=3.44, theta0=120.0, pbci=0.40,  baseCharge= ~0.5, vdwAlpha=0.700, vdwN=3.15, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=84, sym="OM2",  atomicNum=8,  crd=1, val_=2, pilp=true,  mltb=2, arom=false, lin=false, sbmb=false, covRad=0.60, paulingEn=3.44, theta0=120.0, pbci=0.40,  baseCharge= ~0.67, vdwAlpha=0.700, vdwN=3.15, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=85, sym="O+=",  atomicNum=8,  crd=2, val_=3, pilp=true,  mltb=1, arom=true,  lin=false, sbmb=true,  covRad=0.64, paulingEn=3.44, theta0=120.0, pbci=0.30,  baseCharge=1.0,  vdwAlpha=0.700, vdwN=3.15, vdwA=3.890, vdwG=1.282, da=DaNone},
    {t=86, sym="O2CM2",atomicNum=8,  crd=2, val_=2, pilp=true,  mltb=0, arom=false, lin=false, sbmb=false, covRad=0.66, paulingEn=3.44, theta0=110.0, pbci=0.65,  baseCharge=0.0,  vdwAlpha=0.700, vdwN=3.15, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=87, sym="FE+2", atomicNum=26, crd=0, val_=0, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=1.32, paulingEn=1.83, theta0=90.0,  pbci=0.0,   baseCharge=2.0,  vdwAlpha=0.450, vdwN=6.00, vdwA=2.500, vdwG=1.200, da=DaNone},
    {t=88, sym="FE+3", atomicNum=26, crd=0, val_=0, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=1.26, paulingEn=1.83, theta0=90.0,  pbci=0.0,   baseCharge=3.0,  vdwAlpha=0.350, vdwN=6.00, vdwA=2.400, vdwG=1.200, da=DaNone},
    {t=89, sym="F-",   atomicNum=9,  crd=0, val_=0, pilp=true,  mltb=0, arom=false, lin=false, sbmb=false, covRad=0.64, paulingEn=3.98, theta0=180.0, pbci=0.0,   baseCharge= ~1.0, vdwAlpha=1.200, vdwN=3.48, vdwA=3.890, vdwG=1.282, da=DaAcceptor},
    {t=90, sym="CL-",  atomicNum=17, crd=0, val_=0, pilp=true,  mltb=0, arom=false, lin=false, sbmb=false, covRad=0.99, paulingEn=3.16, theta0=180.0, pbci=0.0,   baseCharge= ~1.0, vdwAlpha=3.600, vdwN=5.10, vdwA=3.320, vdwG=1.345, da=DaAcceptor},
    {t=91, sym="BR-",  atomicNum=35, crd=0, val_=0, pilp=true,  mltb=0, arom=false, lin=false, sbmb=false, covRad=1.14, paulingEn=2.96, theta0=180.0, pbci=0.0,   baseCharge= ~1.0, vdwAlpha=4.800, vdwN=6.00, vdwA=3.190, vdwG=1.359, da=DaAcceptor},
    {t=92, sym="LI+",  atomicNum=3,  crd=0, val_=0, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=1.28, paulingEn=0.98, theta0=109.5, pbci=0.0,   baseCharge=1.0,  vdwAlpha=0.150, vdwN=2.00, vdwA=2.800, vdwG=1.200, da=DaNone},
    {t=93, sym="NA+",  atomicNum=11, crd=0, val_=0, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=1.66, paulingEn=0.93, theta0=109.5, pbci=0.0,   baseCharge=1.0,  vdwAlpha=0.300, vdwN=4.00, vdwA=3.000, vdwG=1.200, da=DaNone},
    {t=94, sym="K+",   atomicNum=19, crd=0, val_=0, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=2.03, paulingEn=0.82, theta0=109.5, pbci=0.0,   baseCharge=1.0,  vdwAlpha=0.900, vdwN=6.00, vdwA=3.300, vdwG=1.200, da=DaNone},
    {t=95, sym="ZN+2", atomicNum=30, crd=0, val_=0, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=1.22, paulingEn=1.65, theta0=109.5, pbci=0.0,   baseCharge=2.0,  vdwAlpha=0.400, vdwN=6.00, vdwA=2.500, vdwG=1.200, da=DaNone},
    {t=96, sym="CA+2", atomicNum=20, crd=0, val_=0, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=1.76, paulingEn=1.00, theta0=90.0,  pbci=0.0,   baseCharge=2.0,  vdwAlpha=0.600, vdwN=6.00, vdwA=3.100, vdwG=1.200, da=DaNone},
    {t=97, sym="CU+1", atomicNum=29, crd=0, val_=0, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=1.32, paulingEn=1.90, theta0=109.5, pbci=0.0,   baseCharge=1.0,  vdwAlpha=0.500, vdwN=6.00, vdwA=2.600, vdwG=1.200, da=DaNone},
    {t=98, sym="CU+2", atomicNum=29, crd=0, val_=0, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=1.32, paulingEn=1.90, theta0=90.0,  pbci=0.0,   baseCharge=2.0,  vdwAlpha=0.450, vdwN=6.00, vdwA=2.550, vdwG=1.200, da=DaNone},
    {t=99, sym="MG+2", atomicNum=12, crd=0, val_=0, pilp=false, mltb=0, arom=false, lin=false, sbmb=false, covRad=1.41, paulingEn=1.31, theta0=90.0,  pbci=0.0,   baseCharge=2.0,  vdwAlpha=0.200, vdwN=4.00, vdwA=2.600, vdwG=1.200, da=DaNone}
  ]

  fun getProp (t : int) : mmff_atom_prop =
    if t >= 1 andalso t <= 99 then Vector.sub (typeTable, t)
    else Vector.sub (typeTable, 1)

  (* Key reference bond parameters (t1 <= t2, bondType) -> (kb, r0) from Halgren 1996 II *)
  val explicitBonds : ((int * int * int) * (real * real)) list = [
    ((1, 1, 0),   (4.258, 1.508)),  (* CR-CR *)
    ((1, 2, 0),   (4.481, 1.498)),  (* CR-C=C *)
    ((1, 3, 0),   (4.234, 1.514)),  (* CR-C=O *)
    ((1, 4, 0),   (5.052, 1.464)),  (* CR-CSP *)
    ((1, 5, 0),   (4.766, 1.093)),  (* CR-HC *)
    ((1, 6, 0),   (5.039, 1.418)),  (* CR-OR *)
    ((1, 8, 0),   (5.107, 1.451)),  (* CR-NR *)
    ((1, 10, 0),  (4.800, 1.456)),  (* CR-NC=O *)
    ((1, 11, 0),  (6.020, 1.384)),  (* CR-F *)
    ((1, 12, 0),  (3.268, 1.790)),  (* CR-CL *)
    ((1, 13, 0),  (2.743, 1.947)),  (* CR-BR *)
    ((1, 14, 0),  (2.226, 2.137)),  (* CR-I *)
    ((1, 15, 0),  (2.976, 1.816)),  (* CR-S *)
    ((1, 18, 0),  (2.900, 1.785)),  (* CR-SO2 *)
    ((1, 37, 0),  (4.450, 1.506)),  (* CR-CB *)
    ((2, 2, 1),   (9.385, 1.333)),  (* C=C double *)
    ((2, 5, 0),   (5.049, 1.084)),  (* C=C-HC *)
    ((2, 6, 0),   (5.400, 1.365)),  (* C=C-OR *)
    ((2, 37, 0),  (4.750, 1.472)),  (* C=C-CB *)
    ((3, 5, 0),   (4.600, 1.106)),  (* C=O-HC *)
    ((3, 6, 0),   (6.017, 1.351)),  (* C=O-OR *)
    ((3, 7, 1),   (12.950, 1.222)), (* C=O double *)
    ((3, 10, 0),  (6.517, 1.362)),  (* C=O-NC=O amide *)
    ((3, 37, 0),  (4.400, 1.495)),  (* C=O-CB *)
    ((4, 4, 1),   (16.018, 1.201)), (* CSP#CSP triple *)
    ((4, 5, 0),   (5.860, 1.064)),  (* CSP-HC *)
    ((4, 42, 1),  (18.000, 1.158)), (* CSP#NSP nitrile *)
    ((5, 37, 0),  (5.060, 1.083)),  (* CB-HC *)
    ((6, 21, 0),  (7.624, 0.969)),  (* OR-HO *)
    ((6, 24, 0),  (7.500, 0.975)),  (* OR-HOCO *)
    ((6, 29, 0),  (7.550, 0.972)),  (* OR-HOCC *)
    ((6, 37, 0),  (5.550, 1.369)),  (* OR-CB *)
    ((8, 23, 0),  (6.480, 1.019)),  (* NR-HN *)
    ((8, 37, 0),  (5.500, 1.402)),  (* NR-CB *)
    ((10, 28, 0), (6.800, 1.011)),  (* NC=O-HNCO *)
    ((10, 18, 0), (4.600, 1.655)),  (* NC=O-SO2 *)
    ((15, 71, 0), (3.850, 1.341)),  (* S-HS *)
    ((18, 37, 0), (3.200, 1.770)),  (* SO2-CB *)
    ((18, 82, 1), (10.500, 1.440)), (* SO2=O2S *)
    ((20, 20, 0), (4.100, 1.545)),  (* CR4R-CR4R *)
    ((22, 22, 0), (4.200, 1.509)),  (* CR3R-CR3R *)
    ((31, 70, 0), (7.880, 0.969)),  (* HOH-OH2 water *)
    ((32, 41, 0), (9.500, 1.258)),  (* O2CM-CO2M *)
    ((32, 41, 1), (9.500, 1.258)),  (* O2CM-CO2M *)
    ((32, 45, 0), (9.420, 1.233)),  (* O2CM-NO2 *)
    ((32, 45, 1), (9.420, 1.233)),  (* O2CM-NO2 *)
    ((37, 37, 0), (6.450, 1.394)),  (* CB-CB aromatic *)
    ((37, 37, 1), (6.450, 1.394)),  (* CB-CB aromatic *)
    ((37, 39, 0), (6.950, 1.342)),  (* CB-NPYD *)
    ((37, 45, 0), (4.600, 1.472)),  (* CB-NO2 *)
    ((45, 47, 0), (10.200, 1.225)), (* NO2-O=N *)
    ((45, 47, 1), (10.200, 1.225))  (* NO2-O=N *)
  ]

  fun findExplicitBond (t1 : int, t2 : int, bt : int) : (real * real) option =
    let
      val (a, b) = if t1 <= t2 then (t1, t2) else (t2, t1)
      fun scan [] = NONE
        | scan (((x, y, k), v) :: rest) =
            if x = a andalso y = b andalso k = bt then SOME v
            else scan rest
    in
      scan explicitBonds
    end

  fun rowOfZ (z : int) : int =
    if z <= 2 then 0
    else if z <= 10 then 1
    else if z <= 18 then 2
    else if z <= 36 then 3
    else 4

  (* Empirical bond parameter rule (Halgren 1996 II: Blom-Haaland & Badger/Herschbach-Laurie) *)
  fun bondParams (t1 : int, t2 : int, bondOrderVal : real, isArom : bool) : real * real =
    let
      val bt = if isArom orelse bondOrderVal > 1.25 then 1 else 0
    in
      case findExplicitBond (t1, t2, bt) of
        SOME (kb, r0) => (kb, r0)
      | NONE =>
          let
            val p1 = getProp t1
            val p2 = getProp t2
            val rSum = #covRad p1 + #covRad p2
            val dEn = Real.abs (#paulingEn p1 - #paulingEn p2)
            val enCorr =
              if #atomicNum p1 = 1 orelse #atomicNum p2 = 1 then 0.05 * dEn
              else 0.085 * Math.pow (dEn, 1.4)
            val boCorr =
              if isArom then ~0.06
              else if bondOrderVal >= 2.8 then ~0.22
              else if bondOrderVal >= 1.8 then ~0.13
              else 0.0
            val r0 = Real.max (0.65, rSum - enCorr + boCorr)
            val c1 = if #atomicNum p1 = 1 orelse #atomicNum p2 = 1 then 4.8 else 5.2
            val boScale =
              if isArom then 1.45
              else if bondOrderVal >= 2.8 then 3.2
              else if bondOrderVal >= 1.8 then 2.1
              else 1.0
            val kb = c1 * boScale * Math.pow (1.5 / r0, 1.8)
          in
            (kb, r0)
          end
    end

  (* Empirical angle parameter rule (Halgren 1996 III) *)
  fun angleParams (tI : int, tJ : int, tK : int, ringSizeOpt : int option) : real * real * bool =
    let
      val pI = getProp tI
      val pJ = getProp tJ
      val pK = getProp tK
      val isLin = #lin pJ
      val th0 =
        case ringSizeOpt of
          SOME 3 => 60.0
        | SOME 4 => 90.0
        | SOME 5 =>
            if #arom pJ orelse #mltb pJ >= 2 then 108.0
            else 105.0
        | _ => #theta0 pJ
      fun zConst z =
        if z = 1 then 1.395
        else if z = 6 then 2.494
        else if z = 7 then 2.711
        else if z = 8 then 3.045
        else if z = 9 then 2.847
        else if z = 14 then 2.350
        else if z = 15 then 2.350
        else if z = 16 then 2.980
        else if z = 17 then 2.500
        else 2.200
      fun cConst z =
        if z = 6 then 1.016
        else if z = 7 then 1.113
        else if z = 8 then 1.250
        else if z = 15 then 0.900
        else if z = 16 then 1.050
        else 1.000
      val zi = zConst (#atomicNum pI)
      val ck = cConst (#atomicNum pJ)
      val zk = zConst (#atomicNum pK)
      val (_, rIJ) = bondParams (tI, tJ, 1.0, #arom pI andalso #arom pJ)
      val (_, rJK) = bondParams (tJ, tK, 1.0, #arom pJ andalso #arom pK)
      val thRad = th0 * Math.pi / 180.0
      val dIK = Math.sqrt (Real.max (0.5, rIJ * rIJ + rJK * rJK - 2.0 * rIJ * rJK * Math.cos thRad))
      val denom = (rIJ + rJK) * (rIJ + rJK) * dIK
      val ka =
        if isLin then 0.35
        else Real.min (1.8, Real.max (0.25, 1.75 * zi * ck * zk / (denom * 3.0)))
    in
      (ka, th0, isLin)
    end

  (* Empirical stretch-bend parameters (kba_ij, kba_jk) from Halgren 1996 III *)
  fun stretchBendParams (tI : int, tJ : int, tK : int, isLin : bool) : real * real =
    if isLin then (0.0, 0.0)
    else
      let
        val zi = #atomicNum (getProp tI)
        val zj = #atomicNum (getProp tJ)
        val zk = #atomicNum (getProp tK)
        fun pairKba (za, zc, zb) =
          if za = 1 andalso zb = 1 then 0.0
          else if za = 1 then
            if rowOfZ zc = 1 then 0.08
            else 0.05
          else if rowOfZ zc = 1 andalso rowOfZ zb = 1 then 0.18
          else if rowOfZ zc = 1 orelse rowOfZ zb = 1 then 0.12
          else 0.08
      in
        (pairKba (zi, zj, zk), pairKba (zk, zj, zi))
      end

  (* Out-of-plane wag constant k_oop for trigonal center j *)
  fun oopParam (tJ : int) : real =
    let val p = getProp tJ
    in
      if #crd p = 3 andalso (#mltb p >= 1 orelse #arom p) then
        if tJ = 3 orelse tJ = 41 orelse tJ = 57 then 0.45
        else if tJ = 10 orelse tJ = 38 orelse tJ = 45 orelse tJ = 55 orelse tJ = 56 then 0.30
        else if #arom p then 0.22
        else 0.18
      else 0.0
    end

  (* Proper torsion (V1, V2, V3) following Halgren 1996 IV rules *)
  fun torsionParams (tI : int, tJ : int, tK : int, tL : int, bondOrderVal : real, isArom : bool)
      : real * real * real =
    let
      val pJ = getProp tJ
      val pK = getProp tK
    in
      if #lin pJ orelse #lin pK then (0.0, 0.0, 0.0)
      else if isArom orelse (#arom pJ andalso #arom pK) then
        (* Aromatic ring bond: strong planar V2 *)
        (0.0, 6.5, 0.0)
      else if bondOrderVal >= 1.8 then
        (* Double bond *)
        (0.0, 14.0, 0.0)
      else if (#mltb pJ = 2 andalso #pilp pK) orelse (#mltb pK = 2 andalso #pilp pJ) then
        (* Ester, amide, carboxylic acid, enol, aniline-like conjugation *)
        if tJ = 3 andalso tK = 10 orelse tJ = 10 andalso tK = 3 then
          (0.0, 5.8, 0.0)
        else if tJ = 3 andalso tK = 6 orelse tJ = 6 andalso tK = 3 then
          (1.2, 4.0, 0.0)
        else
          (0.0, 2.5, 0.0)
      else if #mltb pJ = 0 andalso #mltb pK = 0 then
        (* sp3-sp3 single bond *)
        if #pilp pJ andalso #pilp pK then
          (* O-O, O-N, S-S gauche preference *)
          (0.0, ~2.0, 0.8)
        else if (#atomicNum pJ = 6 andalso #atomicNum pK = 6) then
          (0.2, 0.0, 0.30)
        else
          (0.0, 0.0, 0.22)
      else
        (* sp2-sp3 single bond *)
        (0.0, 0.0, 0.15)
    end

  (* Polar bond charge increment overrides: bci(ti, tj) added to q_i, subtracted from q_j *)
  fun bci (tI : int, tJ : int) : real =
    if tI = 70 andalso tJ = 31 then ~0.43
    else if tI = 31 andalso tJ = 70 then 0.43
    else if tI = 41 andalso tJ = 32 then 0.40
    else if tI = 32 andalso tJ = 41 then ~0.40
    else if tI = 45 andalso tJ = 32 then 0.02
    else if tI = 32 andalso tJ = 45 then ~0.02
    else
      let
        val pI = getProp tI
        val pJ = getProp tJ
      in
        #pbci pJ - #pbci pI
      end
end
