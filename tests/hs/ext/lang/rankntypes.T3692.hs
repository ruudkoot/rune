-- GHC's testsuite, typecheck/should_compile/T3692 (rankntypes.T3692 of
-- tests/hs/ext/accept, which is only checked; its OPTIONS_GHC line left
-- out), with an instance at Int and a main that uses each of its values,
-- unforced, so that they are compiled and run (the mid-proposals roadmap's
-- M1). GHC 9.4.7 prints the same.
{-# LANGUAGE RankNTypes #-}

module Main (main) where

type Foo a b = () -> (Bar a => a)

class Bar a where {}

boo :: Foo p q
boo x = undefined

foo :: Foo a b
foo y = id (\x -> boo x) y

instance Bar Int

main :: IO ()
main = print (length [foo () :: Int, boo () :: Int])
