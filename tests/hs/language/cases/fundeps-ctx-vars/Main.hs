{-# LANGUAGE Haskell2010, FunctionalDependencies, FlexibleInstances #-}
-- tests/hs/errors/cls.inst.ctx.vars under FunctionalDependencies: a
-- context may name a variable the head has not where the context's
-- dependencies determine it from the head's, which `Eq b` does not
module Main (main) where

class C a
instance Eq b => C [a]

main :: IO ()
main = return ()
