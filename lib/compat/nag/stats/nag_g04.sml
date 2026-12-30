(* NAG Mark 31.1 Chapter G04 compatibility facade.

   Implements: NAG_G04 *)
structure NagG04 :> NAG_G04 =
struct
  val g04bb = Doe.anovaLatinSquare
  val nag_anova_latin_square = g04bb

  val g04bc = Doe.anovaSplitPlot
  val nag_anova_split_plot = g04bc

  val g04bd = Doe.anovaBibd
  val nag_anova_bibd = g04bd

  val g04ca = HypothesisTest.anovaFactorial
  val nag_anova_factorial = g04ca

  val g04da = Doe.linearContrast
  val nag_anova_contrast = g04da

  val g04db = HypothesisTest.tukeyHsd
  val nag_anova_confid_interval = g04db

  val g04dc = Doe.newmanKeuls
  val nag_anova_newman_keuls = g04dc

  val g04dd = Doe.duncanTest
  val nag_anova_duncan = g04dd

  val g04de = Doe.scheffeTest
  val nag_anova_scheffe = g04de

  val g04ea = Doe.latinSquare
  val nag_doe_latin_square = g04ea

  val g04eb = Doe.mutuallyOrthogonalLatinSquares
  val nag_doe_mols = g04eb

  val g04ec = Doe.bibdDesign
  val nag_doe_bibd = g04ec

  val g04ed = Doe.fractionalFactorial
  val nag_doe_frac_factorial = g04ed

  val g04ee = Doe.centralComposite
  val nag_doe_ccd = g04ee

  val g04ef = Doe.boxBehnken
  val nag_doe_box_behnken = g04ef

  val g04eg = Doe.dOptimalDesign
  val nag_doe_d_optimal = g04eg
end
