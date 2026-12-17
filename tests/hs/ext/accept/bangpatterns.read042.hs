-- GHC's testsuite, parser/should_compile/read042 (the extension corpus,
-- tests/hs2010/corpus/extcorpus.tsv): bang patterns of statements and
-- lambdas, in parentheses and not, a strict `let`, and lazy patterns beside
-- them. GHC 9.4.7 accepts it too.
module ShouldCompile where

main1,main2,main3,main4,main5,main6,main7 :: IO ()

main1 = do
    !c <- return ()
    return ()

main2 = return () >>= \ !c -> return ()

main3 = do
    (!c) <- return ()
    return ()

main4 = return () >>= \ (!c) -> return ()

main5 = let !x = 1 in return ()

main6 = do
    ~c <- return ()
    return ()

main7 = return () >>= \ ~c -> return ()
