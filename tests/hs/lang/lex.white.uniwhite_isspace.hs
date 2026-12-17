-- rows: lib.r.char.isspace R159 R153
-- Report 2.2 and 19 (R159, R153): the lexer's uniWhite is Unicode's White_Space, and Char's isSpace recognizes only
-- the seven white characters of Latin-1, so the two part as 98's text parts them: next line (U+0085), the line
-- separator (U+2028) and the paragraph separator (U+2029) separate the lexemes of f, and isSpace of each is False.
-- None ends a line: each `+` of f after one would else begin a declaration at column 1. Each of Unicode's seventeen
-- space separators (Zs: U+0020, U+00A0, U+1680, U+2000 to U+200A, U+202F, U+205F, U+3000) separates two numbers of
-- zs, in that order; and a string gap of the three closes, its white characters being the lexer's.
module Main (main) where

import Char (isSpace)

f :: Int -> Int
f x = x+ 1 + 2 + 3

zs :: [Int]
zs = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17,　18]

gap :: String
gap = "ab\  \cd"

main :: IO ()
main = do
  print (f 0)
  print zs
  putStrLn gap
  print (map isSpace "\x85\x2028\x2029", map isSpace " \xA0")
