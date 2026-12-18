A literate module that asks for CPP beside a name rhc refuses: GHC's
unlit reads its header, whose refusal is said, where the Report's would
fail at the line of CPP beside a program line (the haskell2010 roadmap's
C10).

> {-# LANGUAGE Haskell2010, CPP, TemplateHaskell #-}
> module Main (main) where

> main :: IO ()
> main = do
#ifdef NONE
>   print 0
#endif
>   print 1
