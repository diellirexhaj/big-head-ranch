# Movie night at The Snow Globe Picture House

The cinema is just north of New Evergreen, on Picture House Lane (drive up the road from the Grand Bridge,
turn left at the lit marquee). Walk in, sit down in the hall (walk up to a seat, press **E**), and the host
starts a film at the **projector** at the back of the hall.

## How watching together works
- Every player plays the film from **their own PC**. Only the film's **name** and the **time** in the film are
  sent between you, never the film itself. So everybody who wants to watch needs **the same file**.
- The host picks the film and presses Play / Pause / Stop / 10 s back / 10 s forward. Everyone's screen follows.
- A friend who does not have the file sees a calm card on the screen: **"Ask the host for <film name>"**.
  As soon as they put the same file in their movies folder, their screen joins in at the right spot.
- A friend who arrives late (or walks in from outside) is put at the same second as everyone else.
- A small test film, **Snow Globe Reel**, is built into the game, so you can always try the cinema.

## Where to put films
1. Find the game folder (the folder with **BigHeadRanch.exe**).
2. Make a folder called **movies** in it (all small letters), if it is not there yet.
3. Put your film in there. It must be an **.ogv** file (see below).
4. In the game: projector, your film is in the list.

(The game also looks in its user folder: `%APPDATA%\Godot\app_userdata\Big Head Ranch\movies`.)

File names: a plain name ending in `.ogv`, for example `Our Christmas 2026.ogv`. Do not use `/ \ : * ? " < > |`
in the name. Friends must use **exactly the same name** for their copy.

## Turning a video into an .ogv film
The game can only play **Ogg Theora** films (ending `.ogv`). Most videos are `.mp4`, `.mkv` or `.mov`, so they
need converting once:

**The easy way:** drag your video onto **tools\convert_movie.bat** (in the game's tools folder).
- If the free program **ffmpeg** is on your PC, it makes `movies\<name>.ogv` for you. Long films take a while.
- If ffmpeg is not there, the window tells you the plain steps below.

**By hand:**
1. Install a free converter: **ffmpeg** (ffmpeg.org) or **VLC** (videolan.org).
2. In VLC: Media -> Convert / Save -> add your video -> Convert -> Profile **"Video - Theora + Vorbis (OGG)"**
   -> save it with the ending **.ogv**.
3. Put the .ogv in the **movies** folder.

Tips: 720p is plenty (the screen is big but the picture is shared with the whole cinema). A 2-hour film in
720p is usually 1-2 GB. Only use films you are allowed to share with your friends.

## Questions
- **The list is empty except Snow Globe Reel** - the film is not an .ogv, or not in the right folder.
- **My friend sees "Ask the host for ..."** - they need the same file, with the same name, in their movies folder.
- **No sound** - the sound comes from the hall: it is loud inside the hall, soft in the lobby, gone outside.
