{-# LANGUAGE Haskell2010, FunctionalDependencies #-}
-- E12's consistency.hs: two instances that agree on `a` and not on `b`
-- (the Consistency Condition, Sulzmann et al. 2007, Def. 6)
module Main (main) where

class C a b | a -> b where
  op :: a -> b

instance C Int Bool where
  op _ = True

instance C Int Char where
  op _ = 'x'

main :: IO ()
main = return ()
