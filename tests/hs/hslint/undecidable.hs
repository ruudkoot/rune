{-# LANGUAGE Haskell2010, FlexibleContexts, FlexibleInstances, UndecidableInstances #-}
-- The haskell2010 roadmap's M22: under UndecidableInstances an instance's
-- context may grow, and solving `Loop [Bool]` meets a chain of instances
-- past GHC's bound of 200: refused, by the checker too
module Main (main) where

class Loop a where
  loop :: a -> Int

instance Loop [[a]] => Loop [a] where
  loop _ = 0

main :: IO ()
main = print (loop [True])
