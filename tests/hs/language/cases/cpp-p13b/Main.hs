{-# LANGUAGE Haskell2010, CPP #-}
#if 0
{-# LANGUAGE TupleSections #-}
#endif
module Main (main) where

main :: IO ()
main = print (f 1)

f :: Int -> (Bool, Int)
f = (True,)
