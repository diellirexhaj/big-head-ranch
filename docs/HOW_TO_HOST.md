# How to host Big Head Ranch for your friends (the full version)

One person hosts: their PC runs the ranch and keeps the save. Everyone else joins. Up to 10 players.

**About "Spacewar":** on Steam everyone shows as "playing Spacewar". That is Steam's free test slot
(App ID 480), which lets us use Steam friends, invites and voice before the game has its own Steam page.
It is normal.

## What every friend needs
1. The **same zip** as the host. Unzip it into a **new, empty folder** (keep all files together). An older
   copy cannot join: it says "Different game version".
2. **Steam running** and logged in, and being the host's **Steam friend** (that is how the game shows up in
   the list).
3. A little free memory: close other games and big programs first. On a slow PC: Esc -> Settings ->
   Graphics "Low".

No ports or firewall settings are needed when you host through Steam.

## Hosting (you)
1. Double-click `BigHeadRanch.exe`. If Windows shows a blue warning: **More info -> Run anyway**.
2. Type your name on the title page. Click **Character** if you want to dress up your rancher.
3. Click **Host a game**.
   - The first time on the full version, tick **Start a brand-new ranch**: you start at Grandpa's run-down
     ranch with his letter. (Later, leave it unticked and your saved ranch loads.)
   - **Sandbox: lots of money, no loan** is a separate playground with its own save: nothing is locked,
     handy for looking around. Your story ranch is not touched.
4. Click **Host with Steam friends**.
5. Press **Esc**. On the right you see a big **6-letter code**. Read it out to your friends.
   Or click **Invite Steam friends** there (Steam invites can be unreliable in this test build - the code
   always works).

## Joining (your friends)
1. Open the game, type a name, click **Join a friend**.
2. Type the host's **6-letter code** and click **Join**. Or click **Find games** and click the host's game.
3. Or accept the host's Steam invite (if it does nothing, use the code).

Joining while the others already play is fine. A late joiner gets the whole ranch as it is now, a short
"story so far" card, and the gold arrow to the current story step.

## If someone cannot join
1. Check that they unzipped the **same zip** as you. "Different game version" means an older zip: send them
   the new one.
2. Check that Steam runs on both PCs and that you are Steam friends.
3. Ask them to type the code again (6 letters, from your Esc menu) and click **Join**.
4. Restart the game on their PC and try again. If it still fails, restart yours too.
5. Plan B, same house or same Wi-Fi: click **Host a game -> Host without Steam (same Wi-Fi or IP address)**.
   Press Esc to see your address. Friends type it under **Join a friend** and click **Join by IP**.
6. Plan B over the internet without Steam: forward **UDP port 24565** on your router to your PC and give
   friends your public address - or everyone installs a free VPN like Tailscale and uses the VPN address.
7. Still stuck: ask them for their log file (see the end of this page).

## During the game
- Your PC runs the ranch: keep the game open while friends play. If you quit, the ranch saves first and
  friends read "The host closed the game." and go back to the title page.
- Shared by everyone: the ranch wallet, the ranch storage, the animals, buildings and vehicles, and the
  story (one chapter for the whole ranch). Each player has their own backpack and outfit.
- Friends can hand things over (G with something in your hands) or trade (both hold G on each other).
- In the Esc menu you choose if friends can knock each other over (**Friendly knock-overs**). Nobody gets
  hurt: they tumble and get up.
- Anyone lost or stuck: Esc -> **I'm stuck - take me back to the ranch**.

## Saves
- Only the host's PC keeps the ranch. It saves when everyone sleeps, every 10 minutes, when you quit, and
  when you click **Save the ranch now** in the Esc menu.
- The save folder: `%APPDATA%\Godot\app_userdata\Big Head Ranch\saves`
  (paste that into the Windows Explorer address bar). The game keeps 3 older copies next to the save.
- A ranch from the first playtest is not loaded by the full version (new map, new start), but it is not
  deleted either: it stays in that folder under a new name (`ranch.v1.json`).
- To keep a copy yourself: copy the whole `saves` folder somewhere safe.

## Movie night (The Snow Globe Picture House)
1. Use the `movies` folder next to `BigHeadRanch.exe` (it comes in the zip).
2. Drag your video onto `tools\convert_movie.bat` - it makes an `.ogv` file in `movies` (it needs the free
   program ffmpeg; the window explains what to do if it is missing).
3. Every friend who wants to watch puts the **same file with the same name** in their own `movies` folder.
4. In the game: go to the cinema, everyone sits down (E), you start the film at the projector at the back.
Full steps: `docs\MOVIES.md` in the game folder. Only use films you are allowed to share.

## Music for everyone (Ranch Radio, press N)
- **Holly Jolly FM**: the game's own songs, everyone hears the same song.
- **Host's Mixtape**: in the radio click **Open my songs folder**, copy MP3 / OGG / WAV songs into it, pick
  **Host's Mixtape**. Your game streams it to every friend.
- **YouTube listen-along**: paste a YouTube link and click **Share**. Everyone gets a button that opens it
  in their own browser at the same moment.

## If anyone crashes
Ask them for the newest log file in `%APPDATA%\Godot\app_userdata\Big Head Ranch\logs` (`godot.log`).
Get it before they start the game again.
