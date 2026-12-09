-- Report 2010 12.3: an implementation that supports LANGUAGE supports {-# LANGUAGE Haskell2010 #-}, which names the
-- language the module is written in.
{-# LANGUAGE Haskell2010 #-}
module Main (main) where

main :: IO ()
main = print (case Just (1 :: Int) of { m | Just n <- m -> n; _ -> 0 })
