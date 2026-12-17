-- rows: exp.if.semi.then exp.if.semi.else lay.parseerror.thensamecol.h2010
-- Report 2010 3.6, `if exp [;] then exp [;] else exp` (DoAndIfThenElse): in a do block `then` and `else` on lines of
-- their own at the statement's indentation, each after layout's semicolon, and written ones on one line.
module Main (main) where

main :: IO ()
main = do
  let c = True
  if c
  then putStrLn "then"
  else putStrLn "else"
  if not c then putStrLn "a"; else putStrLn "b"
  r <- if c
       then return 1
       else return (2 :: Int)
  print r
