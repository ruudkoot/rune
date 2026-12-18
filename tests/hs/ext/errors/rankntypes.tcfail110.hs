-- GHC's testsuite, typecheck/should_fail/tcfail110, one of the 17 of the haskell2010
-- roadmap's E12 for RankNTypes (T5). GHC refuses it: "Expecting one more argument to `Foo a'".
{-# LANGUAGE RankNTypes #-}

module ShouldCompile where

data Foo a b = Foo { foo :: a -> b }

-- kind error in here
bar :: String -> (forall a . Foo a) -> IO ()
bar s _ = putStrLn s
