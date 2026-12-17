-- rows: lib.r.datachar.table.lower.lower lib.r.datachar.table.lower.alnum lib.r.datachar.table.lower.alpha lib.r.datachar.table.lower.print lib.r.datachar.table.other.alnum lib.r.datachar.table.other.alpha lib.r.datachar.table.other.print lib.r.datachar.table.digit.alnum lib.r.datachar.table.digit.print lib.r.datachar.table.printable lib.r.datachar.table.nonprint lib.r.datachar.isalpha lib.r.datachar.isspace lib.r.datachar.toupper.unicode lib.r.datachar.digitreader lib.datachar.tolower lib.datachar.toupper lib.datachar.digittoint lib.datachar.inttodigit N7
-- Report 2010 16.1, 16.2: the predicates (isPrint, isAlphaNum, isAlpha, isUpper, isLower) on characters of each sort,
-- on characters whose category has stood since Unicode 3.0: lower-case letters (Latin, Greek); upper-case and
-- title-case letters; letters of no case and modifier letters, alphabetic and alphanumeric but neither upper nor
-- lower case (2010's isUpper, where 98's table made them upper case); digits, ASCII's and others; other printable
-- characters (punctuation, symbols, marks, a space); non-printing ones (controls, separators of lines and
-- paragraphs, a format character, a surrogate, private use, unassigned). isSpace of each kind of space (N7: Unicode's
-- White_Space); toUpper and toLower of letters beyond Latin-1, and of characters with no other case; digitToInt
-- of each hexadecimal digit, intToDigit of 0 to 15; a digit beyond ASCII read as no number.
module Main (main) where

import Data.Char

preds :: [Char -> Bool]
preds = [isPrint, isAlphaNum, isAlpha, isUpper, isLower]

row :: Char -> String
row c = show (ord c) ++ " " ++ concatMap (\p -> if p c then "1" else "0") preds

main :: IO ()
main = do
  putStrLn (unwords (map row "az\xDF\x3C9\x101"))
  putStrLn (unwords (map row "AZ\x3A9\x100\x1C5\x1F88"))
  putStrLn (unwords (map row "\x5D0\x4E2D\x2B0\x3005"))
  putStrLn (unwords (map row "09\x661\x967\x2163\xBD"))
  putStrLn (unwords (map row "+~\xA7\x20AC\x2200\x300 \xA0\x3000"))
  putStrLn (unwords (map row "\0\n\DEL\x85\x9F\x2028\x2029\xAD\x200E\xD800\xE000\x378"))
  print (map isSpace " \t\n\r\f\v\xA0\x1680\x2003\x202F\x3000", map isSpace "\x85\x2028\x2029", map isSpace "\x1C\x200B\xFEFFa")
  print (map toUpper "\x3C9\x101\xFF\xB5\x1C5\x1C6\x4E2D\&1+", map toLower "\x3A9\x100\x1C4\x1C5\x4E2D\&1+")
  print (map digitToInt "0123456789abcdefABCDEF", map intToDigit [0 .. 15])
  print (reads "\x661" :: [(Int, String)], reads "1\x661" :: [(Int, String)], isDigit '\x661', isAlphaNum '\x661')
