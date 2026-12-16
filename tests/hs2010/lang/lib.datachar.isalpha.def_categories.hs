-- rows: lib.datachar.isalphanum.def lib.datachar.iscontrol.def lib.datachar.isdigit.def lib.datachar.ishexdigit.def lib.datachar.islower.def lib.datachar.isoctdigit.def lib.datachar.isprint.def lib.datachar.isspace.def lib.datachar.isupper.def lib.datachar.isascii.def lib.datachar.islatin1.def lib.datachar.ord lib.datachar.chr N7
-- Report 2010 16.1, 16.3: each predicate of Data.Char against its prose, written with generalCategory: isControl the
-- non-printing characters of Latin-1 (category Control), isSpace any Unicode space character and \t \n \r \f \v
-- (N7: rhc's space characters are Unicode's White_Space, which adds U+0085, U+2028 and U+2029 to the separators of
-- category Space), isLower and isUpper the lower-case, and upper- or title-case, letters, isAlpha the letters,
-- isAlphaNum the letters and numbers, isPrint letters, numbers, marks, punctuation, symbols and spaces, isDigit,
-- isOctDigit and isHexDigit ASCII's, isAscii the first 128 and isLatin1 the first 256 characters; ord and chr are
-- fromEnum and toEnum at Char. Over Latin-1 and characters of each category beyond it (every code point is
-- hs2010/library/chars'), each line the characters where the two differ (none).
module Main (main) where

import Data.Char

letter, number :: GeneralCategory -> Bool
letter g = g `elem` [UppercaseLetter, LowercaseLetter, TitlecaseLetter, ModifierLetter, OtherLetter]
number g = g `elem` [DecimalNumber, LetterNumber, OtherNumber]

printable :: GeneralCategory -> Bool
printable g = g < LineSeparator

prose :: [(String, Char -> Bool, Char -> Bool)]
prose =
  [ ("isControl", isControl, \c -> generalCategory c == Control)
  , ("isSpace", isSpace, \c -> c `elem` "\t\n\r\f\v" || generalCategory c == Space || c `elem` "\x85\x2028\x2029")
  , ("isLower", isLower, \c -> generalCategory c == LowercaseLetter)
  , ("isUpper", isUpper, \c -> generalCategory c `elem` [UppercaseLetter, TitlecaseLetter])
  , ("isAlpha", isAlpha, letter . generalCategory)
  , ("isAlphaNum", isAlphaNum, \c -> letter (generalCategory c) || number (generalCategory c))
  , ("isPrint", isPrint, printable . generalCategory)
  , ("isDigit", isDigit, \c -> c >= '0' && c <= '9')
  , ("isOctDigit", isOctDigit, \c -> c >= '0' && c <= '7')
  , ("isHexDigit", isHexDigit, \c -> isDigit c || c >= 'a' && c <= 'f' || c >= 'A' && c <= 'F')
  , ("isAscii", isAscii, \c -> fromEnum c < 128)
  , ("isLatin1", isLatin1, \c -> fromEnum c < 256)
  , ("ord, chr", \c -> ord c == fromEnum c && chr (ord c) == c && (toEnum (ord c) :: Char) == c, const True) ]

chars :: String
chars = ['\0' .. '\xFF'] ++ "\x3000\x3007\x4E2D\xA4D0\xD800\xE000\xFEFF\xFF21\x10400\x1D7CE\x1F600\xE0001\x10FFFF\x1C5\x2B0\x300\x903\x20DD\x2160\xBD\x203F\x2010\x2045\x2046\x2018\x2019\x2200\x2C2\x2196\x2028\x2029\x200B\x1680\x2003"

main :: IO ()
main = mapM_ (\(name, p, q) -> putStrLn (name ++ ": " ++ show [fromEnum c | c <- chars, p c /= q c])) prose
