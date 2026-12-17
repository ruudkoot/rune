-- DeriveAnyClass (the haskell2010 roadmap's M21), GHC's deriving/should_compile/T12144_2 (a row of
-- tests/hs2010/corpus/extcorpus.tsv) made a program: a newtype derives a class whose superclass has an instance
-- with a context at it, and the derived instance's context is that superclass's need (C1 a); GHC 9.4.7 prints the
-- same.
module Main (main) where

class C1 a

instance C1 a => C1 (Foo a)

class C1 a => C2 a where
  c2 :: a -> String
  c2 _ = "C2 default"

newtype Foo a = Foo a deriving C2

foo :: C1 a => Foo a -> String
foo = c2

instance C1 Int

main :: IO ()
main = putStrLn (foo (Foo (1 :: Int)))
