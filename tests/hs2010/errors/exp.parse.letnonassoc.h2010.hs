-- Report 2010 3: the let/lambda meta-rule makes `let x = True in x == x == True` a let whose body is
-- x == x == True, which fixity resolution (10.6) refuses, == being non-associative. 98's note, which gave it the
-- parse (let x = True in (x == x)) == True and conceded that a post-parsing pass may not, is gone: 98's deviation
-- R9 (tests/hs/errors/exp.parse.letnonassoc_refused) is 2010's text.
module Main (main) where

main :: IO ()
main = print (let x = True in x == x == True)
