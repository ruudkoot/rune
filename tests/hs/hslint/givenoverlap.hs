{-# LANGUAGE Haskell2010, FlexibleContexts #-}
-- The haskell2010 roadmap's M22 (GHC's FailDueToGivenOverlapping): the
-- given `E [Int]` could be the wanted `E [t]` once `t` is known, so the
-- instance at `[a]` does not solve it, and `t` is ambiguous: refused, by
-- the checker too
module Main (main) where

class E a where
  eop :: a -> ()

instance E [a] where
  eop _ = ()

bar :: E [Int] => () -> ()
bar _ = eop [undefined]

main :: IO ()
main = print (bar ())
