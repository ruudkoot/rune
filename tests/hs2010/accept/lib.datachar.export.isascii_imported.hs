-- rows: lib.datachar.export.islatin1 lib.datachar.export.iscontrol lib.datachar.export.isprint lib.datachar.export.isspace lib.datachar.export.isupper lib.datachar.export.islower lib.datachar.export.isalpha lib.datachar.export.isdigit lib.datachar.export.isoctdigit lib.datachar.export.ishexdigit lib.datachar.export.isalphanum lib.datachar.export.digittoint lib.datachar.export.inttodigit lib.datachar.export.toupper lib.datachar.export.tolower lib.datachar.export.ord lib.datachar.export.chr lib.datachar.export.readlitchar lib.datachar.export.showlitchar lib.datachar.export.lexlitchar lib.datachar.export.char lib.datachar.export.string
-- Report 19: module Char exports each of these: an explicit import of every one compiles, and each name is used.
module Main (main) where

import Data.Char as Char (isAscii, isLatin1, isControl, isPrint, isSpace, isUpper, isLower, isAlpha, isDigit, isOctDigit, isHexDigit, isAlphaNum, digitToInt, intToDigit, toUpper, toLower, ord, chr, readLitChar, showLitChar, lexLitChar, Char, String)

v0 _ = isAscii

v1 _ = isLatin1

v2 _ = isControl

v3 _ = isPrint

v4 _ = isSpace

v5 _ = isUpper

v6 _ = isLower

v7 _ = isAlpha

v8 _ = isDigit

v9 _ = isOctDigit

v10 _ = isHexDigit

v11 _ = isAlphaNum

v12 _ = digitToInt

v13 _ = intToDigit

v14 _ = toUpper

v15 _ = toLower

v16 _ = ord

v17 _ = chr

v18 _ = readLitChar

v19 _ = showLitChar

v20 _ = lexLitChar

t21 :: Char -> ()
t21 _ = ()

t22 :: String -> ()
t22 _ = ()

main :: IO ()
main = return ()
