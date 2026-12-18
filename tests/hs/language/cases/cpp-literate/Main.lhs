A literate module whose CPP is on: unlit as GHC's keeps the lines of
CPP, which may stand against program lines (the haskell2010 roadmap's C10).

> {-# LANGUAGE Haskell2010, CPP #-}
> module Main (main) where

#define GREETING "hello"

> main :: IO ()
> main = do
#ifdef GREETING
>   putStrLn GREETING
#else
>   putStrLn "none"
#endif
>   print 1
