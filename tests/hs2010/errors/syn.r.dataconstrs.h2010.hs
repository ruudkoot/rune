-- Report 2010 10.5: topdecl -> data [context =>] simpletype [= constrs] [deriving], and constrs -> constr1 | ... |
-- constrn (n >= 1): a type may have no constructors only where `=` is not written, so `= deriving Show` is refused.
module Main (main) where

data T a = deriving Show

main :: IO ()
main = return ()
