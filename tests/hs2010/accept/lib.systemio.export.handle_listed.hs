-- rows: lib.systemio.export.buffermodenobufferingclinebufferingcblockbufferi lib.systemio.export.filepath lib.systemio.export.handleposn lib.systemio.export.io lib.systemio.export.iomodereadmodecwritemodecappendmodecreadwritemod lib.systemio.export.seekmodeabsoluteseekcrelativeseekcseekfromend lib.systemio.data.buffermode lib.systemio.data.handle lib.systemio.data.handleposn lib.systemio.data.iomode lib.systemio.data.seekmode lib.systemio.data.io lib.systemio.type.filepath lib.systemio.export.stderr lib.systemio.export.stdin lib.systemio.export.stdout lib.systemio.export.openfile lib.systemio.export.withfile lib.systemio.export.hclose lib.systemio.export.appendfile lib.systemio.export.readfile lib.systemio.export.writefile lib.systemio.export.hfilesize lib.systemio.export.hiseof lib.systemio.export.iseof lib.systemio.export.hflush lib.systemio.export.hgetbuffering lib.systemio.export.hsetbuffering lib.systemio.export.hgetposn lib.systemio.export.hseek lib.systemio.export.hsetposn lib.systemio.export.htell lib.systemio.export.hisclosed lib.systemio.export.hisopen lib.systemio.export.hisreadable lib.systemio.export.hisseekable lib.systemio.export.hiswritable lib.systemio.export.hgetchar lib.systemio.export.hgetcontents lib.systemio.export.hgetline lib.systemio.export.hlookahead lib.systemio.export.hready lib.systemio.export.hwaitforinput lib.systemio.export.hprint lib.systemio.export.hputchar lib.systemio.export.hputstr lib.systemio.export.hputstrln lib.systemio.export.getchar lib.systemio.export.getcontents lib.systemio.export.getline lib.systemio.export.interact lib.systemio.export.print lib.systemio.export.putchar lib.systemio.export.putstr lib.systemio.export.putstrln lib.systemio.export.readio lib.systemio.export.readln
-- Report 2010 41: module System.IO exports each of these (fixIO, hSetFileSize, hIsTerminalDevice, hSetEcho, hGetEcho
-- and hShow are M14's): an import that lists every one compiles, each name is used, and the types are those the
-- Report declares (IO of one argument, FilePath a String, the four data types with their constructors).
module Main (main) where

import System.IO (IO, FilePath, Handle, HandlePosn, IOMode (ReadMode, WriteMode, AppendMode, ReadWriteMode),
                  BufferMode (NoBuffering, LineBuffering, BlockBuffering), SeekMode (AbsoluteSeek, RelativeSeek, SeekFromEnd),
                  stdin, stdout, stderr, withFile, openFile, hClose, readFile, writeFile, appendFile, hFileSize, hIsEOF,
                  isEOF, hSetBuffering, hGetBuffering, hFlush, hGetPosn, hSetPosn, hSeek, hTell, hIsOpen, hIsClosed,
                  hIsReadable, hIsWritable, hIsSeekable, hWaitForInput, hReady, hGetChar, hGetLine, hLookAhead,
                  hGetContents, hPutChar, hPutStr, hPutStrLn, hPrint, interact, putChar, putStr, putStrLn, print, getChar,
                  getLine, getContents, readIO, readLn)

io :: IO Int -> IO ()
io m = m >> return ()

path :: FilePath -> String
path p = p ++ ""

handles :: [Handle]
handles = [stdin, stdout, stderr]

posn :: HandlePosn -> HandlePosn
posn p = p

modes :: ([IOMode], [BufferMode], [SeekMode])
modes = ([ReadMode, WriteMode, AppendMode, ReadWriteMode], [NoBuffering, LineBuffering, BlockBuffering Nothing],
         [AbsoluteSeek, RelativeSeek, SeekFromEnd])

opened :: (FilePath -> IOMode -> (Handle -> IO r) -> IO r, FilePath -> IOMode -> IO Handle, Handle -> IO ())
opened = (withFile, openFile, hClose)

files :: (FilePath -> IO String, FilePath -> String -> IO (), FilePath -> String -> IO ())
files = (readFile, writeFile, appendFile)

sizes :: (Handle -> IO Integer, Handle -> IO Bool, IO Bool)
sizes = (hFileSize, hIsEOF, isEOF)

buffering :: (Handle -> BufferMode -> IO (), Handle -> IO BufferMode, Handle -> IO ())
buffering = (hSetBuffering, hGetBuffering, hFlush)

seeking :: (Handle -> IO HandlePosn, HandlePosn -> IO (), Handle -> SeekMode -> Integer -> IO (), Handle -> IO Integer)
seeking = (hGetPosn, hSetPosn, hSeek, hTell)

properties :: [Handle -> IO Bool]
properties = [hIsOpen, hIsClosed, hIsReadable, hIsWritable, hIsSeekable]

input :: (Handle -> Int -> IO Bool, Handle -> IO Bool, Handle -> IO Char, Handle -> IO String, Handle -> IO Char,
          Handle -> IO String)
input = (hWaitForInput, hReady, hGetChar, hGetLine, hLookAhead, hGetContents)

output :: (Handle -> Char -> IO (), Handle -> String -> IO (), Handle -> String -> IO (), Handle -> Int -> IO ())
output = (hPutChar, hPutStr, hPutStrLn, hPrint)

standard :: ((String -> String) -> IO (), Char -> IO (), String -> IO (), String -> IO (), Int -> IO (), IO Char,
             IO String, IO String, String -> IO Int, IO Int)
standard = (interact, putChar, putStr, putStrLn, print, getChar, getLine, getContents, readIO, readLn)

main :: IO ()
main = io (return 0)
