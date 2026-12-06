{-# LANGUAGE Haskell2010, MultiParamTypeClasses, FlexibleInstances, FlexibleContexts #-}
-- The haskell2010 roadmap's M22: an instance's context no smaller than
-- its head breaks the Paterson conditions, which UndecidableInstances
-- lifts: refused without it, by the checker too
module Main (main) where

class C a b where
  c :: a -> b -> Bool

instance C b a => C a b where
  c x y = c y x

main :: IO ()
main = print (c True 'x')
