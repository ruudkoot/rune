-- GHC's testsuite, typecheck/should_compile/T700 (rankntypes.T700 of
-- tests/hs/ext/accept, which is only checked), with a main, so that it is
-- compiled and run (the mid-proposals roadmap's M1): f and g return a
-- polymorphic value that is no function after a value argument. The only
-- values of their argument's type are bottoms and Nothing, so main gives
-- them Nothing unforced, then makes f force its argument's field, and ends
-- with status 1. GHC 9.4.7 prints the same, and ends so too.
{-# LANGUAGE RankNTypes #-}

module Main (main) where

-- These two should behave the same way

f,g :: (forall a. Maybe a) -> (forall a. a)

f x = case x of Just y -> y
g (Just y) = y

main :: IO ()
main = do
  print (length [f Nothing :: Int, g Nothing :: Int])
  print (f (Just (error "f forced its argument's field")) :: Int)
