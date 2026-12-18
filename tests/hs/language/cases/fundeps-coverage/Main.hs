{-# LANGUAGE Haskell2010, FunctionalDependencies, FlexibleInstances #-}
-- E12's coverage.hs: the instance's determined type has a variable its
-- determining type has not, refused without UndecidableInstances (the
-- Coverage Condition, Sulzmann et al. 2007, Def. 7)
module Main (main) where

class C a b | a -> b where
  op :: a -> b

instance C [a] (Maybe b) where
  op _ = Nothing

main :: IO ()
main = return ()
