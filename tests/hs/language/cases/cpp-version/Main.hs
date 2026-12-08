{-# LANGUAGE Haskell2010, CPP #-}
module Main (main) where

main :: IO ()
#if defined(__GLASGOW_HASKELL__) || MIN_VERSION_base(4,0,0)
main = putStrLn "ghc or base"
#else
main = putStrLn "neither: rhc"
#endif
