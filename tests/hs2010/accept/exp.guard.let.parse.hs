-- Report 2010 3.13's note: `| let b = not a in b :: Bool -> a` has the single parse `| (let b = not a in b :: Bool)
-- -> a`, a boolean guard whose `let` extends as far right as it can, the type read again stopping before the
-- alternative's arrow (GHC 9.4.7 refuses it: E3's guards-note).
module Main (main) where

note :: (Bool, Int) -> Bool
note x = case x of { (a,_) | let b = not a in b :: Bool -> a; _ -> True }

main :: IO ()
main = print (note (False, 1), note (True, 2))
