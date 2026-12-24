@echo off
rem Big Head Ranch - turn a video into a film for The Snow Globe Picture House.
rem Drag a video file (mp4, mkv, mov, avi...) onto this file, or run:  convert_movie.bat "my video.mp4"
rem The game can only play Ogg Theora films (.ogv). This makes one next to the game, in the "movies" folder.
setlocal
if "%~1"=="" (
  echo.
  echo  Drag a video file onto convert_movie.bat to turn it into a film for the cinema.
  echo  More help: docs\MOVIES.md
  echo.
  pause
  exit /b 1
)
set "SRC=%~1"
set "NAME=%~n1"
set "OUT=%~dp0..\movies"
if not exist "%OUT%" mkdir "%OUT%"
where ffmpeg >nul 2>nul
if errorlevel 1 (
  echo.
  echo  ffmpeg was not found on this PC, so the film cannot be made automatically.
  echo  Plain steps:
  echo   1. Install the free program ffmpeg ^(ffmpeg.org, "Windows builds"^), or the free program
  echo      HandBrake / VLC and use "Convert" to "Video - Theora + Vorbis ^(OGG^)".
  echo   2. Save the result with the ending .ogv  for example  "%NAME%.ogv"
  echo   3. Put that .ogv file in the folder "movies" next to the game ^(BigHeadRanch.exe^).
  echo   4. In the game, walk to the projector in the cinema hall and pick it from the list.
  echo  Friends who want to watch along need the SAME file in their own "movies" folder.
  echo.
  pause
  exit /b 1
)
echo.
echo  Making "%NAME%.ogv" - this can take a while for a long film. Please wait...
echo.
ffmpeg -hide_banner -loglevel warning -stats -y -i "%SRC%" -vf "scale='min(1280,iw)':-2" -c:v libtheora -q:v 6 -c:a libvorbis -q:a 4 -ac 2 "%OUT%\%NAME%.ogv"
if errorlevel 1 (
  echo.
  echo  Something went wrong while converting. Try another video file, or see docs\MOVIES.md.
  pause
  exit /b 1
)
echo.
echo  Done: movies\%NAME%.ogv
echo  Send the same file to the friends who want to watch along. In the game: projector, pick the film.
echo.
pause
