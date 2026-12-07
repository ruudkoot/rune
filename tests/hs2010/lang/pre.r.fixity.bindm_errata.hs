-- rows: pre.r.lex.idinit pre.text.lex N18
-- Report 2010 9 and 4.4.2, with 98's errata read onto the text 2010 copied (N18): =<< is infixr 1, as the erratum of
-- July 2004 completes Table 4.1, so an unparenthesised chain of it groups to the right; and lex reads an identifier
-- that begins with an underscore as one lexeme (isIdInit, erratum of February 2003), with lex's other lexemes.
module Main (main) where

main :: IO ()
main = do
  print ((\x -> [x, x * 10]) =<< (\y -> [y + 1]) =<< [1, 2 :: Int])
  print (Just . negate =<< Just . (* 2) =<< Just (3 :: Int))
  print (lex "_a b", lex "_ x", lex "a_1'z", lex "  'c' rest", lex "\"s\\n\"x", lex "<= 1", lex "12.5e3x", lex "")
