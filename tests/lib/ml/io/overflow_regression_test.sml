(* libraries: test/unit collections binary unicode io json xml tensor tensor/io math/float math/stats ml ml/io *)
(* Regression tests ensuring integer overflow in untrusted LIBSVM .model and
   XGBoost JSON inputs raises MlError.MlError rather than uncaught Overflow. *)
structure MlIoOverflowRegressionTest =
struct
  fun isMlErr (ex : exn) : bool =
    case ex of
      MlError.MlError {code = MlError.LimitExceeded, ...} => true
    | MlError.MlError {code = MlError.InvalidFormat, ...} => true
    | _ => false

  fun testLibsvmOverflow () =
    let
      val lim = MlError.defaultLimits
      val bigInt = "99999999999999999999999999999"
      val mTotalSv =
        "svm_type c_svc\nkernel_type linear\nnr_class 2\ntotal_sv " ^ bigInt ^
        "\nrho 0\nlabel 1 0\nnr_sv 1 1\nSV\n"
      val mFeatIdx =
        "svm_type c_svc\nkernel_type linear\nnr_class 2\ntotal_sv 2\nrho 0\nlabel 1 0\nnr_sv 1 1\nSV\n" ^
        "1.0 " ^ bigInt ^ ":1.0\n-1.0 1:1.0\n"
      val mLabelI64 =
        "svm_type c_svc\nkernel_type linear\nnr_class 2\ntotal_sv 2\nrho 0\nlabel " ^ bigInt ^
        " 0\nnr_sv 1 1\nSV\n1.0 1:1.0\n-1.0 1:2.0\n"
    in
      Expect.raises ("LIBSVM total_sv integer overflow raises MlError", isMlErr,
        fn () => MlLibsvm.decodeSvcModel lim mTotalSv);
      Expect.raises ("LIBSVM SV feature index overflow raises MlError", isMlErr,
        fn () => MlLibsvm.decodeSvcModel lim mFeatIdx);
      Expect.raises ("LIBSVM Int64 label overflow raises MlError", isMlErr,
        fn () => MlLibsvm.decodeSvcModel lim mLabelI64)
    end

  fun testXgboostOverflow () =
    let
      val lim = MlError.defaultLimits
      val bigInt = "99999999999999999999999999999"
      val xgbStr =
        "{\"learner\":{\"learner_model_param\":{\"base_score\":\"0.5\",\"num_class\":\"0\",\"num_feature\":\"" ^ bigInt ^ "\"}," ^
        "\"objective\":{\"name\":\"reg:squarederror\"}," ^
        "\"gradient_booster\":{\"name\":\"gbtree\",\"model\":{\"gbtree_model_param\":{\"num_trees\":\"1\"}," ^
        "\"trees\":[{\"tree_param\":{\"num_nodes\":\"1\"},\"left_children\":[-1],\"right_children\":[-1]," ^
        "\"split_indices\":[0],\"split_conditions\":[1.0],\"default_left\":[0]}]}}}}"
      val xgbNum =
        "{\"learner\":{\"learner_model_param\":{\"base_score\":0.5,\"num_class\":0,\"num_feature\":" ^ bigInt ^ "}," ^
        "\"objective\":{\"name\":\"reg:squarederror\"}," ^
        "\"gradient_booster\":{\"name\":\"gbtree\",\"model\":{\"gbtree_model_param\":{\"num_trees\":1}," ^
        "\"trees\":[{\"tree_param\":{\"num_nodes\":1},\"left_children\":[-1],\"right_children\":[-1]," ^
        "\"split_indices\":[0],\"split_conditions\":[1.0],\"default_left\":[0]}]}}}}"
      val xgbClsAttr =
        "{\"learner\":{\"attributes\":{\"rune_classes\":\"" ^ bigInt ^ ",0\"}," ^
        "\"learner_model_param\":{\"base_score\":\"0.5\",\"num_class\":\"0\",\"num_feature\":\"2\"}," ^
        "\"objective\":{\"name\":\"binary:logistic\"}," ^
        "\"gradient_booster\":{\"name\":\"gbtree\",\"model\":{\"gbtree_model_param\":{\"num_trees\":\"1\"}," ^
        "\"trees\":[{\"tree_param\":{\"num_nodes\":\"1\"},\"left_children\":[-1],\"right_children\":[-1]," ^
        "\"split_indices\":[0],\"split_conditions\":[0.0],\"default_left\":[0]}]}}}}"
    in
      Expect.raises ("XGBoost JSON string num_feature overflow raises MlError", isMlErr,
        fn () => MlXgboostJson.decodeRegressor lim xgbStr);
      Expect.raises ("XGBoost JSON number num_feature overflow raises MlError", isMlErr,
        fn () => MlXgboostJson.decodeRegressor lim xgbNum);
      Expect.raises ("XGBoost JSON rune_classes Int64 overflow raises MlError", isMlErr,
        fn () => MlXgboostJson.decodeClassifier lim xgbClsAttr)
    end

  val tests =
    Test.describe "ml/io/overflow-regression"
      [Test.it "libsvm-int-overflow" testLibsvmOverflow,
       Test.it "xgboost-json-int-overflow" testXgboostOverflow]
end

structure MlIoOverflowRegressionTestMain =
  Main (struct val name = "ml/io/overflow-regression" val tests = MlIoOverflowRegressionTest.tests end)
val () = MlIoOverflowRegressionTestMain.main ()
