-- GHC's testsuite, typecheck/should_compile/tc233 (rankntypes.tc233 of
-- tests/hs/ext/accept, which is only checked), with a function that is its
-- newtype's constructor, used as a value, and a main that makes and takes
-- apart a value, so that they are compiled and run (the mid-proposals
-- roadmap's M1: an erased newtype's constructor gives its polymorphic
-- field whole). GHC 9.4.7 prints the same.

{-# LANGUAGE RankNTypes #-}

module Main (main) where

newtype Swizzle = MkSwizzle (forall a. Ord a => [a] -> [a])

swizzle :: (forall a. Ord a => [a] -> [a]) -> Swizzle
swizzle = MkSwizzle

main :: IO ()
main = do
  case MkSwizzle reverse of MkSwizzle f -> print (f "abc", f [1, 2, 3 :: Int])
  case swizzle (\xs -> filter (> minimum xs) xs) of MkSwizzle f -> putStrLn (f "abcd")
